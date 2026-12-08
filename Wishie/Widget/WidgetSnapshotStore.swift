//
//  WidgetSnapshotStore.swift
//  Wishie
//

import CryptoKit
import Foundation
import OSLog
import SDWebImage
import WidgetKit

protocol WidgetSnapshotWriting: Sendable {
    func write(_ snapshot: WidgetSnapshot) async
    func setAccount(userId: String) async
    func clearAll() async
}

/// Used when the App Group container isn't available, so a misconfigured entitlement never breaks the app.
struct NoopWidgetSnapshotWriter: WidgetSnapshotWriting {
    func write(_ snapshot: WidgetSnapshot) async {}
    func setAccount(userId: String) async {}
    func clearAll() async {}
}

protocol ImageFetching: Sendable {
    func data(for url: URL) async throws -> Data
}

/// SDWebImage's disk/memory cache first (Home already downloaded most images), then the network.
struct DefaultImageFetcher: ImageFetching {
    func data(for url: URL) async throws -> Data {
        let key = SDWebImageManager.shared.cacheKey(for: url)
        if let key, let cached = SDImageCache.shared.diskImageData(forKey: key) {
            return cached
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

actor WidgetSnapshotStore: WidgetSnapshotWriting {
    static let shared: any WidgetSnapshotWriting = {
        guard let root = WidgetStorage.rootDirectory() else { return NoopWidgetSnapshotWriter() }
        return WidgetSnapshotStore(root: root, images: DefaultImageFetcher())
    }()

    private static let logger = Logger(subsystem: "com.khangnguyen.Wishie", category: "WidgetSnapshotStore")
    private static let filePolicy: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]

    private let root: URL
    private let images: any ImageFetching
    private let reloadTimelines: @Sendable () -> Void
    /// Bumped by every `write` and `clearAll`. `write` suspends on image fetches (actor reentrancy), so a
    /// write whose generation is no longer current is stale and must not touch the disk.
    private var generation = 0

    init(
        root: URL,
        images: any ImageFetching,
        reloadTimelines: @escaping @Sendable () -> Void = { WidgetCenter.shared.reloadAllTimelines() }
    ) {
        self.root = root
        self.images = images
        self.reloadTimelines = reloadTimelines
    }

    private var imagesDirectory: URL {
        root.appendingPathComponent(WidgetStorage.imagesDirectoryName, isDirectory: true)
    }

    func write(_ snapshot: WidgetSnapshot) async {
        generation += 1
        let myGeneration = generation
        // A write racing a logout's `clearAll` must not re-create the signed-out user's files.
        guard WidgetSnapshotReader(root: root).accountUserId() == snapshot.userId else { return }
        do {
            try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        } catch {
            Self.logger.error("Cannot create widget directory: \(error.localizedDescription, privacy: .public)")
            return
        }

        var resolved: [WidgetWishlist] = []
        for wishlist in snapshot.wishlists {
            var items: [WidgetItem] = []
            for item in wishlist.items {
                items.append(await resolvingImage(of: item, generation: myGeneration))
            }
            resolved.append(WidgetWishlist(
                id: wishlist.id, name: wishlist.name, dueDate: wishlist.dueDate, theme: wishlist.theme,
                isOwn: wishlist.isOwn, ownerFirstName: wishlist.ownerFirstName,
                itemCount: wishlist.itemCount, pickedCount: wishlist.pickedCount, items: items
            ))
        }
        // A newer write or a clearAll started while we were fetching: drop this one.
        guard myGeneration == generation else { return }
        guard WidgetSnapshotReader(root: root).accountUserId() == snapshot.userId else { return }
        let final = WidgetSnapshot(
            version: snapshot.version, userId: snapshot.userId,
            generatedAt: snapshot.generatedAt, wishlists: resolved
        )

        do {
            let data = try WidgetStorage.makeEncoder().encode(final)
            try data.write(to: root.appendingPathComponent(WidgetStorage.snapshotFileName), options: Self.filePolicy)
        } catch {
            Self.logger.error("Cannot write widget snapshot: \(error.localizedDescription, privacy: .public)")
            return
        }

        removeOrphanImages(keeping: Set(resolved.flatMap(\.items).compactMap(\.imageFile)))
        reloadTimelines()
    }

    func setAccount(userId: String) async {
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let data = try WidgetStorage.makeEncoder().encode(WidgetAccountMarker(userId: userId))
            try data.write(to: root.appendingPathComponent(WidgetStorage.accountFileName), options: Self.filePolicy)
        } catch {
            Self.logger.error("Cannot write widget account marker: \(error.localizedDescription, privacy: .public)")
        }
    }

    func clearAll() async {
        generation += 1
        do {
            if FileManager.default.fileExists(atPath: root.path) {
                try FileManager.default.removeItem(at: root)
            }
        } catch {
            Self.logger.error("Cannot clear widget data: \(error.localizedDescription, privacy: .public)")
        }
        reloadTimelines()
    }

    // MARK: - Images

    private func resolvingImage(of item: WidgetItem, generation myGeneration: Int) async -> WidgetItem {
        guard let source = item.imageURL, let url = URL(string: source) else { return withImageFile(nil, of: item) }
        let fileName = "\(item.id)-\(Self.stableHash(source)).jpg"
        let fileURL = imagesDirectory.appendingPathComponent(fileName)

        if FileManager.default.fileExists(atPath: fileURL.path) {
            return withImageFile(fileName, of: item)
        }
        do {
            let raw = try await images.data(for: url)
            // No suspension between this check and the file write below.
            guard myGeneration == generation else { return withImageFile(nil, of: item) }
            guard let jpeg = ImageDownsampler.jpeg(from: raw) else {
                Self.logger.error("Undecodable widget image for item \(item.id, privacy: .private)")
                return withImageFile(nil, of: item)
            }
            try jpeg.write(to: fileURL, options: Self.filePolicy)
            return withImageFile(fileName, of: item)
        } catch {
            Self.logger.error("Widget image failed: \(error.localizedDescription, privacy: .public)")
            return withImageFile(nil, of: item)
        }
    }

    private func withImageFile(_ fileName: String?, of item: WidgetItem) -> WidgetItem {
        WidgetItem(id: item.id, name: item.name, isMostDesired: item.isMostDesired,
                   imageURL: item.imageURL, imageFile: fileName)
    }

    private func removeOrphanImages(keeping keep: Set<String>) {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: imagesDirectory.path)) ?? []
        for name in names where !keep.contains(name) {
            try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(name))
        }
    }

    /// `hashValue` is seeded per launch, so a SHA256 prefix keeps file names stable across launches.
    private static func stableHash(_ string: String) -> String {
        SHA256.hash(data: Data(string.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}
