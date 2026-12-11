//
//  ShareInboxProcessor.swift
//  Wishie
//

import Foundation
import OSLog
import UIKit

struct AddedItem: Equatable, Sendable, Codable {
    let wishlistId: String
    let wishlistName: String
    /// The item was already in the list (same link, or the server already had this id).
    let wasDuplicate: Bool
}

struct FailedItem: Equatable, Sendable, Codable {
    let name: String
    let wishlistName: String
    /// Plain-language reason, ready to show in a dialog.
    let reason: String
}

/// What one drain did, for the toast / failure dialog. Items kept for a retry appear in neither list.
struct ShareDrainReport: Equatable, Sendable, Codable {
    var added: [AddedItem] = []
    var failed: [FailedItem] = []

    var isEmpty: Bool { added.isEmpty && failed.isEmpty }

    func merged(with other: ShareDrainReport) -> ShareDrainReport {
        ShareDrainReport(added: added + other.added, failed: failed + other.failed)
    }
}

/// Uploads the items the share extension left in the App Group inbox to the user's wishlists.
actor ShareInboxProcessor {
    static let maxAttempts = 5
    /// An item that still can't be sent this long after it was shared is reported as failed, so one
    /// share that never gets through can't hold the queue (and the user's hopes) forever.
    /// Age alone never removes an item: it is checked only after a try that didn't get it in.
    static let maxAge: TimeInterval = 7 * 24 * 60 * 60
    /// Server failures in a row (counted attempts) that stop a drain: one is likely about that item,
    /// two in a row are likely the server, and trying more items would spend their attempts too.
    static let maxServerFailuresInARow = 2

    static let shared = ShareInboxProcessor(
        inbox: ShareInboxStore.appGroupRoot().map { ShareInboxStore(root: $0) as any ShareInboxStoring }
            ?? UnavailableShareInbox(),
        service: WishlistService(),
        metadata: ProductMetadataService(),
        currentUserId: { await SessionStore.shared.current()?.userId }
    )

    private static let logger = Logger(subsystem: "com.khangnguyen.Wishie", category: "ShareInboxProcessor")

    private enum Disposition {
        case done(wasDuplicate: Bool)
        case permanent(reason: String)
        /// `countsAsAttempt` is true when the server answered, or the request couldn't even be built on
        /// the device. A request that never got there (offline, timeout, cut off while the app was
        /// suspended) says nothing about the item, so it can't count towards `maxAttempts` or an
        /// offline spell would silently delete the user's shares; `maxAge` bounds those instead.
        case transient(countsAsAttempt: Bool)
        /// The session expired or was signed out mid-drain: every later request would fail the same
        /// way, and the item waits, uncounted and however old, for its account to sign in again.
        /// Pending items survive an expired session (an explicit sign-out deletes them, see
        /// `SessionStore.signOut()`, and so does a different account signing in, see `SessionStore.save`)
        /// and are only ever sent with their own account's token.
        case sessionLost
    }

    private let inbox: any ShareInboxStoring
    private let service: any WishlistServiceProtocol
    private let metadataService: any ProductMetadataServiceProtocol
    private let currentUserId: @Sendable () async -> String?
    private let allowsWebViewFallback: @Sendable () async -> Bool
    private let now: @Sendable () -> Date
    private let stash: any ShareReportStashing
    private var running: Task<ShareDrainReport, Never>?

    init(
        inbox: any ShareInboxStoring,
        service: any WishlistServiceProtocol,
        metadata: any ProductMetadataServiceProtocol,
        stash: any ShareReportStashing = FileShareReportStash.shared,
        allowsWebViewFallback: @escaping @Sendable () async -> Bool = { await ShareInboxProcessor.isAppActive() },
        now: @escaping @Sendable () -> Date = { Date() },
        currentUserId: @escaping @Sendable () async -> String?
    ) {
        self.inbox = inbox
        self.service = service
        self.metadataService = metadata
        self.stash = stash
        self.allowsWebViewFallback = allowsWebViewFallback
        self.now = now
        self.currentUserId = currentUserId
    }

    /// Checked per item, so a foreground drain that outlives the app going to the background stops using the WebView too.
    private static func isAppActive() async -> Bool {
        await MainActor.run { UIApplication.shared.applicationState == .active }
    }

    /// Single flight: a call made while a drain is running waits for that drain and gets its report,
    /// so foreground and background triggers never upload the same item twice.
    /// Every caller of a run gets the same report, so the run records it in the stash itself, once;
    /// callers must read what to show from the stash, not from the returned report.
    func drain() async -> ShareDrainReport {
        if let running { return await running.value }
        let task = Task { await self.drainOnce() }
        running = task
        let report = await task.value
        running = nil
        return report
    }

    /// What the next drain would upload for the signed-in account, for the progress toast.
    func pendingItems() async -> [PendingShareItem] {
        guard let userId = await currentUserId() else { return [] }
        return await inbox.pendingItems().filter { $0.userId == userId }
    }

    private func drainOnce() async -> ShareDrainReport {
        guard let userId = await currentUserId() else { return ShareDrainReport() }
        // Never another account's items: `SessionStore` deletes them when this account signs in.
        let items = await inbox.pendingItems()
            .filter { $0.userId == userId }
            .sorted { $0.createdAt < $1.createdAt }

        var report = ShareDrainReport()
        var linksByList: [String: Result<Set<String>, any Error>] = [:]
        var serverFailuresInARow = 0
        drainLoop: for item in items {
            // The drain outlives sign-out: never send account A's items with account B's token.
            guard await currentUserId() == userId else { break }
            if linksByList[item.wishlistId] == nil {
                linksByList[item.wishlistId] = await existingLinks(in: item.wishlistId)
            }
            let disposition: Disposition
            switch linksByList[item.wishlistId] ?? .success([]) {
            case .failure(let error):
                disposition = Self.disposition(for: error, item: item)
            case .success(let links):
                let link = Self.linkKey(item.url)
                if let link, links.contains(link) {
                    disposition = .done(wasDuplicate: true)
                } else {
                    guard let added = await add(item, as: userId) else { break drainLoop }
                    disposition = added
                    if case .done = disposition, let link {
                        linksByList[item.wishlistId] = .success(links.union([link]))
                    }
                }
            }
            switch await settle(item, disposition, into: &report) {
            case .next:
                serverFailuresInARow = 0
            case .nextAfterServerFailure:
                serverFailuresInARow += 1
                guard serverFailuresInARow < Self.maxServerFailuresInARow else { break drainLoop }
            case .stop:
                break drainLoop
            }
        }
        // Under the run's user: the items belong to that account even if another one signed in meanwhile.
        if !report.isEmpty {
            stash.merge(report, userId: userId)
        }
        return report
    }

    /// Normalised links already in the list, so a product shared twice isn't added twice.
    /// Keeps the raw error: a cancellation or `URLError` must stay recognisable for `disposition(for:item:)`.
    private func existingLinks(in wishlistId: String) async -> Result<Set<String>, any Error> {
        let result: Result<WishlistModel, any Error>
        do {
            result = try await service.getWishlist(by: wishlistId).mapError { $0 as any Error }
        } catch {
            result = .failure(error)
        }
        return result.map { Set($0.items.compactMap { Self.linkKey($0.itemLink) }) }
    }

    /// Returns `nil`, without uploading, when the signed-in account changed during the metadata fetch.
    private func add(_ item: PendingShareItem, as userId: String) async -> Disposition? {
        // Metadata is best effort: the item still goes in with what the extension captured.
        let metadata = try? await metadataService.fetchMetadata(
            from: item.url, allowsWebViewFallback: await allowsWebViewFallback()
        )
        // The WebView fallback can take seconds, long enough to sign out and in as someone else.
        guard await currentUserId() == userId else { return nil }
        do {
            let imageURL = try await imageURL(for: item, metadata: metadata, at: now())
            // Reusing the pending id turns a retry after an unknown outcome into a 409, not a second item.
            let wishlistItem = WishlistItem(
                id: item.id,
                name: Self.itemName(for: item, metadata: metadata),
                description: metadata?.productDescription ?? "",
                image: imageURL,
                itemLink: item.url,
                price: metadata?.price
            )
            switch try await service.addWishlistItem(wishlistId: item.wishlistId, item: wishlistItem) {
            case .success:
                return .done(wasDuplicate: false)
            case .failure(let error):
                return Self.disposition(for: error, item: item)
            }
        } catch {
            return Self.disposition(for: error, item: item)
        }
    }

    /// Inbox JPEG first, then the image LinkPresentation decoded, then the page's image URL.
    /// A rejected image (see `isRejectedUpload`) is dropped, not the item, and so is one whose upload
    /// failure would otherwise end the item (its last attempt, or past `maxAge`). Other upload errors
    /// are thrown so the item is retried.
    private func imageURL(for item: PendingShareItem, metadata: ProductMetadata?, at date: Date) async throws -> String? {
        let image: UIImage?
        if let data = await inbox.imageData(for: item), let decoded = UIImage(data: data) {
            image = decoded
        } else {
            image = metadata?.localImage
        }
        guard let image else { return metadata?.imageUrl }
        do {
            return try await service.upload(wishlistId: item.wishlistId, image: image)
        } catch {
            let wishieError = WishieError(error)
            if Self.isRejectedUpload(wishieError) {
                Self.logger.error("Image upload rejected for shared item \(item.id, privacy: .public): \(wishieError.localizedDescription, privacy: .private)")
                return metadata?.imageUrl
            }
            if Self.endsItem(Self.disposition(for: error, item: item), item, at: date) {
                Self.logger.error("Giving up the image of shared item \(item.id, privacy: .public): \(wishieError.localizedDescription, privacy: .private)")
                return metadata?.imageUrl
            }
            // The raw error, so a `URLError` still reads as "never reached the server".
            throw error
        }
    }

    private enum Next {
        case next
        /// The server answered with a retryable error: maybe this item, maybe the server.
        case nextAfterServerFailure
        /// Offline or no session: the next items would fail the same way.
        case stop
    }

    private static let gaveUpReason = "Couldn't reach Wishie. Try adding it again."
    private static let expiredReason = "Couldn't reach Wishie for a week. Try adding it again."

    private func settle(_ item: PendingShareItem, _ disposition: Disposition, into report: inout ShareDrainReport) async -> Next {
        switch disposition {
        case .done(let wasDuplicate):
            await inbox.remove(id: item.id)
            report.added.append(AddedItem(wishlistId: item.wishlistId, wishlistName: item.wishlistName, wasDuplicate: wasDuplicate))
            return .next
        case .permanent(let reason):
            Self.logger.error("Dropping shared item \(item.id, privacy: .public): \(reason, privacy: .private)")
            await inbox.remove(id: item.id)
            report.failed.append(failedItem(item, reason: reason))
            return .next
        case .sessionLost:
            return .stop
        case .transient(let countsAsAttempt):
            let next: Next = countsAsAttempt ? .nextAfterServerFailure : .stop
            if countsAsAttempt, item.attemptCount + 1 >= Self.maxAttempts {
                Self.logger.error("Dropping shared item \(item.id, privacy: .public) after \(Self.maxAttempts) attempts")
                await inbox.remove(id: item.id)
                report.failed.append(failedItem(item, reason: Self.gaveUpReason))
                return next
            }
            if Self.isExpired(item, at: now()) {
                Self.logger.error("Dropping shared item \(item.id, privacy: .public): unsent after \(Self.maxAge, privacy: .public)s")
                await inbox.remove(id: item.id)
                report.failed.append(failedItem(item, reason: Self.expiredReason))
                // The next item finds out for itself whether the network is down; an old one must not hold it back.
                return countsAsAttempt ? next : .next
            }
            if countsAsAttempt {
                var retry = item
                retry.attemptCount += 1
                await inbox.update(retry)
            }
            return next
        }
    }

    /// Whether `settle` would remove the item for this outcome.
    private static func endsItem(_ disposition: Disposition, _ item: PendingShareItem, at date: Date) -> Bool {
        guard case .transient(let countsAsAttempt) = disposition else { return false }
        return (countsAsAttempt && item.attemptCount + 1 >= maxAttempts) || isExpired(item, at: date)
    }

    private static func isExpired(_ item: PendingShareItem, at date: Date) -> Bool {
        date.timeIntervalSince(item.createdAt) > maxAge
    }

    private func failedItem(_ item: PendingShareItem, reason: String) -> FailedItem {
        let edited = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = edited.isEmpty ? (URL(string: item.url)?.host() ?? item.url) : edited
        return FailedItem(name: name, wishlistName: item.wishlistName, reason: reason)
    }

    private static func disposition(for error: any Error, item: PendingShareItem) -> Disposition {
        // `SessionStore` throws it when a sign-out overtook the token refresh this request waited on.
        // (A background run whose time runs out isn't cancelled: see `WidgetBackgroundRefresh`.)
        if error is CancellationError {
            return .sessionLost
        }
        // Never reached the server: offline, timeout, or cut off while the app was suspended.
        if error is URLError {
            return .transient(countsAsAttempt: false)
        }
        switch WishieError(error) {
        case .server(statusCode: 409, _, _, _):
            // wishie-server answers 409 when an item with this client id already exists.
            return .done(wasDuplicate: true)
        case .server(statusCode: 404, _, _, _):
            return .permanent(reason: "The list \(item.wishlistName) was deleted or archived.")
        case .server(statusCode: 403, _, _, _):
            return .permanent(reason: "You can no longer add to \(item.wishlistName).")
        case .server(statusCode: 400, let message, _, _), .server(statusCode: 422, let message, _, _):
            return .permanent(reason: message)
        case .server(statusCode: 401, _, _, _), .unauthorized, .sessionExpired:
            return .sessionLost
        case .transport:
            // `APIClient`/`APIService` wrap URLSession failures (offline, timeout, connection lost) as transport.
            // Failures building the request on the device come as `.unknown` and count (see `APIService.noResponseError`).
            return .transient(countsAsAttempt: false)
        case .server, .invalidResponse, .unknown:
            return .transient(countsAsAttempt: true)
        }
    }

    /// The server refused this image itself (bad format, 413 too large, ...): retrying sends the same bytes again.
    /// Auth, timeout and rate-limit answers are about the moment, not the image, so they are retried.
    private static func isRejectedUpload(_ error: WishieError) -> Bool {
        guard case .server(let statusCode, _, _, _) = error else { return false }
        return (400..<500).contains(statusCode) && ![401, 408, 429].contains(statusCode)
    }

    private static func itemName(for item: PendingShareItem, metadata: ProductMetadata?) -> String {
        let edited = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !edited.isEmpty { return edited }
        if let title = metadata?.title.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            return title
        }
        return URL(string: item.url)?.host() ?? item.url
    }

    private static func linkKey(_ link: String) -> String? {
        URL(string: link).flatMap(ShareURLNormalizer.normalize)?.absoluteString
    }
}

/// Stands in when the App Group container is missing (misconfigured build), so the app keeps working
/// with an inbox that is always empty instead of crashing.
private struct UnavailableShareInbox: ShareInboxStoring {
    func pendingItems() async -> [PendingShareItem] { [] }
    func add(_ item: PendingShareItem, imageJPEG: Data?) async throws(ShareInboxError) { throw .unavailable }
    func update(_ item: PendingShareItem) async {}
    func remove(id: String) async {}
    func imageData(for item: PendingShareItem) async -> Data? { nil }
    func removeAll() async {}
    func removeItems(notOwnedBy userId: String) async {}
}
