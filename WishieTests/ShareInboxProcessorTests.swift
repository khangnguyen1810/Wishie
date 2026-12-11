//
//  ShareInboxProcessorTests.swift
//  WishieTests
//

import Foundation
import Testing
import UIKit
import os
@testable import Wishie

struct ShareInboxProcessorTests {
    private static let url = "https://shopee.vn/p/1"
    private static let otherURL = "https://shopee.vn/p/2"

    private func pending(
        id: String = UUID().uuidString,
        url: String = Self.url,
        name: String = "Lamp",
        list: String = "w1",
        user: String = "u1",
        createdAt: Date = Date(timeIntervalSince1970: 1_000),
        attemptCount: Int = 0
    ) -> PendingShareItem {
        PendingShareItem(
            version: PendingShareItem.currentVersion,
            id: id,
            userId: user,
            wishlistId: list,
            wishlistName: "Birthday",
            url: url,
            name: name,
            imageFile: nil,
            createdAt: createdAt,
            attemptCount: attemptCount
        )
    }

    private func makeProcessor(
        inbox: MockShareInboxStore,
        service: MockWishlistService = MockWishlistService(),
        metadata: MockProductMetadataService = MockProductMetadataService(),
        stash: InMemoryShareReportStash = InMemoryShareReportStash(),
        allowsWebViewFallback: Bool = true,
        userId: String? = "u1"
    ) -> ShareInboxProcessor {
        ShareInboxProcessor(
            inbox: inbox, service: service, metadata: metadata, stash: stash,
            allowsWebViewFallback: { allowsWebViewFallback },
            currentUserId: { userId }
        )
    }

    private func jpegData() throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { _ in }
        return try #require(image.jpegData(compressionQuality: 0.8))
    }

    @Test func successUploadsAndRemoves() async throws {
        let item = pending()
        let inbox = MockShareInboxStore(items: [item])
        let service = MockWishlistService()
        let metadata = MockProductMetadataService()
        metadata.results[Self.url] = .success(MockProductMetadataService.metadata(for: Self.url))

        let report = await makeProcessor(inbox: inbox, service: service, metadata: metadata).drain()

        #expect(service.addedItems.count == 1)
        let added = try #require(service.addedItems.first)
        #expect(added.id == item.id)
        #expect(added.itemLink == Self.url)
        #expect(added.price == "$10")
        #expect(await inbox.removedIds == [item.id])
        #expect(report.added == [AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: false)])
        #expect(report.failed.isEmpty)
    }

    @Test func editedNameWins() async throws {
        let inbox = MockShareInboxStore(items: [pending(name: "Giày sinh nhật")])
        let service = MockWishlistService()
        let metadata = MockProductMetadataService()
        metadata.results[Self.url] = .success(MockProductMetadataService.metadata(for: Self.url))

        _ = await makeProcessor(inbox: inbox, service: service, metadata: metadata).drain()

        #expect(service.addedItems.first?.name == "Giày sinh nhật")
    }

    @Test func emptyNameFallsBackToTitleThenHost() async throws {
        let withMetadata = MockWishlistService()
        let metadata = MockProductMetadataService()
        metadata.results[Self.url] = .success(MockProductMetadataService.metadata(for: Self.url))
        _ = await makeProcessor(
            inbox: MockShareInboxStore(items: [pending(name: "")]), service: withMetadata, metadata: metadata
        ).drain()
        #expect(withMetadata.addedItems.first?.name == "Title \(Self.url)")

        let withoutMetadata = MockWishlistService()
        _ = await makeProcessor(
            inbox: MockShareInboxStore(items: [pending(name: "")]), service: withoutMetadata
        ).drain()
        #expect(withoutMetadata.addedItems.first?.name == "shopee.vn")
    }

    @Test func metadataFailureStillAdds() async throws {
        let inbox = MockShareInboxStore(items: [pending()])
        let service = MockWishlistService()

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.addedItems.count == 1)
        #expect(service.addedItems.first?.image == nil)
        #expect(report.added.count == 1)
    }

    @Test func inboxImageIsUploadedFirst() async throws {
        let item = pending()
        let inbox = MockShareInboxStore(items: [item], images: [item.id: try jpegData()])
        let service = MockWishlistService()

        _ = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.uploadCallCount == 1)
        #expect(service.lastUploadWishlistId == "w1")
        #expect(service.addedItems.first?.image == "https://uploaded.example.com/img.jpg")
    }

    /// A rejected image (bad format, too large) must not cost the user the item itself.
    @Test(arguments: [400, 413, 422])
    func rejectedImageUploadFallsBackToRemoteImage(statusCode: Int) async throws {
        let item = pending()
        let inbox = MockShareInboxStore(items: [item], images: [item.id: try jpegData()])
        let service = MockWishlistService()
        service.uploadResult = .failure(.server(statusCode: statusCode, message: "Rejected"))
        let metadata = MockProductMetadataService()
        metadata.results[Self.url] = .success(MockProductMetadataService.metadata(for: Self.url))

        let report = await makeProcessor(inbox: inbox, service: service, metadata: metadata).drain()

        #expect(service.uploadCallCount == 1)
        #expect(service.addedItems.map(\.id) == [item.id])
        #expect(service.addedItems.first?.image == "https://img/\(Self.url).jpg")
        #expect(await inbox.removedIds == [item.id])
        #expect(await inbox.updated.isEmpty)
        #expect(report.added == [AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: false)])
        #expect(report.failed.isEmpty)
    }

    @Test func rejectedImageUploadWithoutMetadataAddsItemWithoutImage() async throws {
        let item = pending()
        let inbox = MockShareInboxStore(items: [item], images: [item.id: try jpegData()])
        let service = MockWishlistService()
        service.uploadResult = .failure(.server(statusCode: 413, message: "Payload Too Large"))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.addedItems.map(\.id) == [item.id])
        #expect(service.addedItems.first?.image == nil)
        #expect(await inbox.removedIds == [item.id])
        #expect(report.added.count == 1)
    }

    @Test(arguments: [
        WishieError.server(statusCode: 503, message: "Service Unavailable"),
        .server(statusCode: 429, message: "Too Many Requests"),
        .server(statusCode: 408, message: "Request Timeout")
    ])
    func transientImageUploadFailureKeepsItemForRetry(error: WishieError) async throws {
        let item = pending()
        let inbox = MockShareInboxStore(items: [item], images: [item.id: try jpegData()])
        let service = MockWishlistService()
        service.uploadResult = .failure(error)
        let metadata = MockProductMetadataService()
        metadata.results[Self.url] = .success(MockProductMetadataService.metadata(for: Self.url))

        let report = await makeProcessor(inbox: inbox, service: service, metadata: metadata).drain()

        #expect(service.addedItems.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(await inbox.updated.map(\.attemptCount) == [1])
        #expect(report.isEmpty)
    }

    @Test func remoteImageUsedWhenNoLocal() async throws {
        let inbox = MockShareInboxStore(items: [pending()])
        let service = MockWishlistService()
        let metadata = MockProductMetadataService()
        metadata.results[Self.url] = .success(MockProductMetadataService.metadata(for: Self.url, localImage: nil))

        _ = await makeProcessor(inbox: inbox, service: service, metadata: metadata).drain()

        #expect(service.uploadCallCount == 0)
        #expect(service.addedItems.first?.image == "https://img/\(Self.url).jpg")
    }

    @Test func duplicateLinkIsSkipped() async throws {
        let item = pending()
        let inbox = MockShareInboxStore(items: [item])
        let service = MockWishlistService()
        service.getWishlistResult = .success(WishlistModel(
            id: "w1", name: "Birthday",
            items: [WishlistItem(name: "Lamp", itemLink: "\(Self.url)?utm_source=x")],
            userCreateId: "u1"
        ))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.addedItems.isEmpty)
        #expect(await inbox.removedIds == [item.id])
        #expect(report.added == [AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: true)])
    }

    @Test func detailFetchedOncePerList() async throws {
        let inbox = MockShareInboxStore(items: [
            pending(url: Self.url, createdAt: Date(timeIntervalSince1970: 1)),
            pending(url: Self.otherURL, createdAt: Date(timeIntervalSince1970: 2))
        ])
        let service = MockWishlistService()

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.getWishlistCallCount == 1)
        #expect(service.addedItems.map(\.itemLink) == [Self.url, Self.otherURL])
        #expect(report.added.count == 2)
    }

    @Test(arguments: [
        (404, "The list Birthday was deleted or archived."),
        (403, "You can no longer add to Birthday."),
        (400, "name must be shorter than or equal to 100 characters")
    ])
    func missingListIsPermanentAndReported(statusCode: Int, reason: String) async throws {
        let item = pending()
        let inbox = MockShareInboxStore(items: [item])
        let service = MockWishlistService()
        let message = statusCode == 400 ? reason : "Not found"
        service.addWishlistItemResult = .failure(.server(statusCode: statusCode, message: message))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(await inbox.removedIds == [item.id])
        #expect(report.added.isEmpty)
        #expect(report.failed == [FailedItem(name: "Lamp", wishlistName: "Birthday", reason: reason)])
    }

    @Test func listFetchFailureAppliesToEveryItemOfThatList() async throws {
        let first = pending(url: Self.url, createdAt: Date(timeIntervalSince1970: 1))
        let second = pending(url: Self.otherURL, createdAt: Date(timeIntervalSince1970: 2))
        let inbox = MockShareInboxStore(items: [first, second])
        let service = MockWishlistService()
        service.getWishlistResult = .failure(.server(statusCode: 404, message: "Not found"))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        let reason = "The list Birthday was deleted or archived."
        #expect(service.getWishlistCallCount == 1)
        #expect(service.addedItems.isEmpty)
        #expect(await inbox.removedIds == [first.id, second.id])
        #expect(report.failed == [
            FailedItem(name: "Lamp", wishlistName: "Birthday", reason: reason),
            FailedItem(name: "Lamp", wishlistName: "Birthday", reason: reason)
        ])
    }

    /// The device never reached the server (offline, timeout, connection lost when the background
    /// time ran out): nothing is wrong with the item, so the try costs it nothing.
    @Test(arguments: [
        "The Internet connection appears to be offline.",
        "The request timed out.",
        "The network connection was lost.",
        "cancelled"
    ])
    func offlineKeepsItemsUncountedAndStopsDrain(message: String) async throws {
        let first = pending(url: Self.url, createdAt: Date(timeIntervalSince1970: 1), attemptCount: 4)
        let second = pending(url: Self.otherURL, createdAt: Date(timeIntervalSince1970: 2))
        let inbox = MockShareInboxStore(items: [second, first])
        let service = MockWishlistService()
        service.addWishlistItemResult = .failure(.transport(message))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.addedItems.map(\.id) == [first.id])
        #expect(await inbox.updated.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(report.isEmpty)
    }

    @Test func offlineListFetchKeepsItemUncounted() async throws {
        let item = pending(attemptCount: 4)
        let inbox = MockShareInboxStore(items: [item])
        let service = MockWishlistService()
        service.getWishlistResult = .failure(.transport("The Internet connection appears to be offline."))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(await inbox.updated.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(report.isEmpty)
    }

    /// Raw errors that never reached the server: the background task's time ran out (the request is
    /// cancelled) or URLSession reported an offline device before `APIClient` wrapped it.
    @Test(arguments: [
        CancellationError() as any Error,
        URLError(.cancelled),
        URLError(.notConnectedToInternet),
        URLError(.timedOut),
        URLError(.networkConnectionLost)
    ])
    func backgroundExpiryOrOfflineThrowKeepsItemUncounted(error: any Error) async throws {
        let item = pending(attemptCount: 4)
        let inbox = MockShareInboxStore(items: [item])
        let service = MockWishlistService()
        service.addWishlistItemError = error

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(await inbox.updated.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(report.isEmpty)
    }

    @Test func transientImageUploadTransportFailureKeepsItemUncounted() async throws {
        let item = pending(attemptCount: 4)
        let inbox = MockShareInboxStore(items: [item], images: [item.id: try jpegData()])
        let service = MockWishlistService()
        service.uploadResult = .failure(.transport("The network connection was lost."))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.addedItems.isEmpty)
        #expect(await inbox.updated.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(report.isEmpty)
    }

    /// A signed-out or expired session says nothing about the item: it waits for the next sign-in.
    @Test(arguments: [
        WishieError.sessionExpired,
        .unauthorized(nil),
        .unauthorized(.server(statusCode: 401, message: "Unauthorized")),
        .server(statusCode: 401, message: "Unauthorized")
    ])
    func expiredSessionKeepsItemsUncountedAndStopsDrain(error: WishieError) async throws {
        let first = pending(url: Self.url, createdAt: Date(timeIntervalSince1970: 1), attemptCount: 4)
        let second = pending(url: Self.otherURL, createdAt: Date(timeIntervalSince1970: 2))
        let inbox = MockShareInboxStore(items: [first, second])
        let service = MockWishlistService()
        service.addWishlistItemResult = .failure(error)

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.addedItems.map(\.id) == [first.id])
        #expect(await inbox.updated.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(report.isEmpty)
    }

    @Test func expiredSessionOnListFetchStopsDrain() async throws {
        let first = pending(url: Self.url, list: "w1", createdAt: Date(timeIntervalSince1970: 1))
        let second = pending(url: Self.otherURL, list: "w2", createdAt: Date(timeIntervalSince1970: 2))
        let inbox = MockShareInboxStore(items: [first, second])
        let service = MockWishlistService()
        service.getWishlistResult = .failure(.sessionExpired)

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.getWishlistCallCount == 1)
        #expect(await inbox.updated.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(report.isEmpty)
    }

    /// A WKWebView can hang once the app is in the background, so a background drain uses LinkPresentation only.
    @Test(arguments: [true, false])
    func webViewFallbackFollowsTheAppState(isActive: Bool) async throws {
        let inbox = MockShareInboxStore(items: [pending()])
        let metadata = MockProductMetadataService()
        metadata.results[Self.url] = .success(MockProductMetadataService.metadata(for: Self.url))

        _ = await makeProcessor(inbox: inbox, metadata: metadata, allowsWebViewFallback: isActive).drain()

        #expect(metadata.webViewFallbackFlags == [isActive])
    }

    @Test func fifthTransientFailureIsPermanent() async throws {
        let item = pending(attemptCount: 4)
        let inbox = MockShareInboxStore(items: [item])
        let service = MockWishlistService()
        service.addWishlistItemResult = .failure(.server(statusCode: 503, message: "Service Unavailable"))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(await inbox.removedIds == [item.id])
        #expect(await inbox.updated.isEmpty)
        #expect(report.failed == [
            FailedItem(name: "Lamp", wishlistName: "Birthday", reason: "Couldn't reach Wishie. Try adding it again.")
        ])
    }

    @Test func duplicateIdConflictCountsAsAdded() async throws {
        let item = pending()
        let inbox = MockShareInboxStore(items: [item])
        let service = MockWishlistService()
        service.addWishlistItemResult = .failure(.server(statusCode: 409, message: "An item with this id already exists"))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(await inbox.removedIds == [item.id])
        #expect(report.added == [AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: true)])
        #expect(report.failed.isEmpty)
    }

    @Test func otherAccountItemsAreLeftAlone() async throws {
        let inbox = MockShareInboxStore(items: [pending(user: "u2")])
        let service = MockWishlistService()

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(service.getWishlistCallCount == 0)
        #expect(service.uploadCallCount == 0)
        #expect(service.addedItems.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(await inbox.updated.isEmpty)
        #expect(report.isEmpty)
    }

    /// Calls to `currentUserId`: 1 at drain start, then per item 1 at the top of the loop and 1 after metadata.
    @Test(arguments: [(1, 0), (2, 0), (3, 1)])
    func accountSwitchMidDrainStopsBeforeTouchingOtherItems(callsAsFirstUser: Int, expectedAdded: Int) async throws {
        let first = pending(url: Self.url, createdAt: Date(timeIntervalSince1970: 1))
        let second = pending(url: Self.otherURL, createdAt: Date(timeIntervalSince1970: 2))
        let inbox = MockShareInboxStore(items: [first, second])
        let service = MockWishlistService()
        let calls = OSAllocatedUnfairLock(initialState: 0)
        let stash = InMemoryShareReportStash()
        let processor = ShareInboxProcessor(
            inbox: inbox, service: service, metadata: MockProductMetadataService(), stash: stash,
            currentUserId: {
                calls.withLock { count in
                    count += 1
                    return count <= callsAsFirstUser ? "u1" : "u2"
                }
            }
        )

        let report = await processor.drain()

        #expect(service.addedItems.map(\.id) == Array([first.id].prefix(expectedAdded)))
        #expect(await inbox.removedIds == Array([first.id].prefix(expectedAdded)))
        #expect(await inbox.updated.isEmpty)
        #expect(report.added.count == expectedAdded)
        #expect(report.failed.isEmpty)
        // Recorded for the account the drain ran for, even though another one is signed in now.
        #expect(stash.mergeCount == (expectedAdded == 0 ? 0 : 1))
        #expect(stash.take(userId: "u1") == (expectedAdded == 0 ? nil : report))
    }

    @Test func whitespaceNameIsReportedAsHost() async throws {
        let inbox = MockShareInboxStore(items: [pending(name: "  ")])
        let service = MockWishlistService()
        service.addWishlistItemResult = .failure(.server(statusCode: 404, message: "Not found"))

        let report = await makeProcessor(inbox: inbox, service: service).drain()

        #expect(report.failed.map(\.name) == ["shopee.vn"])
    }

    @Test func signedOutDoesNothing() async throws {
        let inbox = MockShareInboxStore(items: [pending()])
        let service = MockWishlistService()

        let report = await makeProcessor(inbox: inbox, service: service, userId: nil).drain()

        #expect(service.getWishlistCallCount == 0)
        #expect(service.addedItems.isEmpty)
        #expect(await inbox.removedIds.isEmpty)
        #expect(report.isEmpty)
    }

    @Test func runRecordsItsReportInTheStash() async throws {
        let inbox = MockShareInboxStore(items: [pending()])
        let stash = InMemoryShareReportStash()

        let report = await makeProcessor(inbox: inbox, stash: stash).drain()

        #expect(stash.mergeCount == 1)
        #expect(stash.take(userId: "u1") == report)
        #expect(report.added.count == 1)
    }

    @Test func emptyRunRecordsNothing() async throws {
        let stash = InMemoryShareReportStash()

        _ = await makeProcessor(inbox: MockShareInboxStore(items: [pending(user: "u2")]), stash: stash).drain()
        _ = await makeProcessor(inbox: MockShareInboxStore(items: [pending()]), stash: stash, userId: nil).drain()

        #expect(stash.mergeCount == 0)
    }

    /// Joining callers (a foreground drain during a background one) share one run, and that run is recorded once.
    @Test func concurrentDrainsUploadAndRecordOnce() async throws {
        let inbox = MockShareInboxStore(items: [pending()])
        let service = MockWishlistService()
        let gate = AsyncGate()
        service.addWishlistItemGate = gate
        let stash = InMemoryShareReportStash()
        let processor = makeProcessor(inbox: inbox, service: service, stash: stash)

        let first = Task { await processor.drain() }
        await gate.waitUntilEntered()
        let second = Task { await processor.drain() }
        // Give the second caller time to join; any interleaving must still record a single report.
        for _ in 0..<20 { await Task.yield() }
        gate.open()
        let reports = await (first.value, second.value)

        #expect(service.addedItems.count == 1)
        #expect(reports.0.added.count == 1)
        #expect(stash.mergeCount == 1)
        #expect(stash.take(userId: "u1")?.added.count == 1)
    }
}
