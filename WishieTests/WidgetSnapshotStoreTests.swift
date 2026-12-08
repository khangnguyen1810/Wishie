import Foundation
import ImageIO
import Testing
import UIKit
@testable import Wishie

@Suite struct WidgetSnapshotStoreTests {
    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var count: Int { lock.withLock { value } }
        func increment() { lock.withLock { value += 1 } }
    }

    private struct StubImages: ImageFetching {
        let counter: Counter
        let data: Data?
        func data(for url: URL) async throws -> Data {
            counter.increment()
            guard let data else { throw URLError(.notConnectedToInternet) }
            return data
        }
    }

    private struct Fixture {
        let root: URL
        let fetches = Counter()
        let reloads = Counter()
        let store: WidgetSnapshotStore
        let reader: WidgetSnapshotReader

        init(imageData: Data? = Fixture.largePNG()) {
            root = FileManager.default.temporaryDirectory
                .appendingPathComponent("WidgetStoreTests-\(UUID().uuidString)", isDirectory: true)
            let reloads = self.reloads
            store = WidgetSnapshotStore(
                root: root,
                images: StubImages(counter: fetches, data: imageData),
                reloadTimelines: { reloads.increment() }
            )
            reader = WidgetSnapshotReader(root: root)
        }

        func cleanUp() { try? FileManager.default.removeItem(at: root) }

        static func largePNG() -> Data {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 400))
            return renderer.pngData { ctx in
                UIColor.red.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 800, height: 400))
            }
        }
    }

    private static func snapshot(imageURLs: [String?] = ["https://example.com/a.png"], userId: String = "u1") -> WidgetSnapshot {
        let items = imageURLs.enumerated().map { index, url in
            WidgetItem(id: "item\(index)", name: "Gift \(index)", isMostDesired: index == 0, imageURL: url, imageFile: nil)
        }
        let list = WidgetWishlist(
            id: "w1", name: "Birthday", dueDate: Date(timeIntervalSince1970: 1_800_000_000), theme: "coral",
            isOwn: true, ownerFirstName: nil, itemCount: items.count, pickedCount: 0, items: items
        )
        return WidgetSnapshot(
            version: WidgetSnapshot.currentVersion, userId: userId,
            generatedAt: Date(timeIntervalSince1970: 1_700_000_000), wishlists: [list]
        )
    }

    @Test func write_thenRead_roundTrips() async throws {
        let fx = Fixture(); defer { fx.cleanUp() }
        await fx.store.write(Self.snapshot(imageURLs: [nil]))
        let read = try #require(fx.reader.snapshot())
        #expect(read == Self.snapshot(imageURLs: [nil]))
    }

    @Test func write_downsamplesImagesAndFillsImageFile() async throws {
        let fx = Fixture(); defer { fx.cleanUp() }
        await fx.store.write(Self.snapshot())
        let read = try #require(fx.reader.snapshot())
        let file = try #require(read.wishlists[0].items[0].imageFile)
        let url = try #require(fx.reader.imageURL(for: file))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(props[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(props[kCGImagePropertyPixelHeight] as? Int)
        #expect(max(width, height) <= 200)
    }

    @Test func write_failedImage_leavesImageFileNil() async throws {
        let fx = Fixture(imageData: nil); defer { fx.cleanUp() }
        await fx.store.write(Self.snapshot())
        let read = try #require(fx.reader.snapshot())
        #expect(read.wishlists[0].items[0].imageFile == nil)
    }

    @Test func write_reusesExistingImageWithoutFetching() async {
        let fx = Fixture(); defer { fx.cleanUp() }
        await fx.store.write(Self.snapshot())
        await fx.store.write(Self.snapshot())
        #expect(fx.fetches.count == 1)
    }

    @Test func write_removesOrphanImages() async throws {
        let fx = Fixture(); defer { fx.cleanUp() }
        await fx.store.write(Self.snapshot())
        let first = try #require(fx.reader.snapshot()?.wishlists[0].items[0].imageFile)
        await fx.store.write(Self.snapshot(imageURLs: ["https://example.com/b.png"]))
        let second = try #require(fx.reader.snapshot()?.wishlists[0].items[0].imageFile)
        #expect(first != second)
        #expect(fx.reader.imageURL(for: first) == nil)
        #expect(fx.reader.imageURL(for: second) != nil)
    }

    @Test func write_reloadsTimelinesOnce() async {
        let fx = Fixture(); defer { fx.cleanUp() }
        await fx.store.write(Self.snapshot())
        #expect(fx.reloads.count == 1)
    }

    @Test func read_corruptJSON_isNil() throws {
        let fx = Fixture(); defer { fx.cleanUp() }
        try FileManager.default.createDirectory(at: fx.root, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: fx.root.appendingPathComponent("snapshot.json"))
        #expect(fx.reader.snapshot() == nil)
    }

    @Test func read_otherVersion_isNil() async throws {
        let fx = Fixture(); defer { fx.cleanUp() }
        let old = Self.snapshot(imageURLs: [nil])
        let other = WidgetSnapshot(version: WidgetSnapshot.currentVersion + 1, userId: old.userId,
                                   generatedAt: old.generatedAt, wishlists: old.wishlists)
        await fx.store.write(other)
        #expect(fx.reader.snapshot() == nil)
    }

    @Test func imageURL_missingFile_isNil() {
        let fx = Fixture(); defer { fx.cleanUp() }
        #expect(fx.reader.imageURL(for: "nope.jpg") == nil)
    }

    @Test func clearAll_removesSnapshotImagesAndAccount() async throws {
        let fx = Fixture(); defer { fx.cleanUp() }
        await fx.store.setAccount(userId: "u1")
        await fx.store.write(Self.snapshot())
        let file = try #require(fx.reader.snapshot()?.wishlists[0].items[0].imageFile)
        await fx.store.clearAll()
        #expect(fx.reader.snapshot() == nil)
        #expect(fx.reader.accountUserId() == nil)
        #expect(fx.reader.imageURL(for: file) == nil)
    }

    @Test func setAccount_thenAccountUserId_matches() async {
        let fx = Fixture(); defer { fx.cleanUp() }
        await fx.store.setAccount(userId: "user-42")
        #expect(fx.reader.accountUserId() == "user-42")
    }
}
