//
//  ShareInboxStoreTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

struct ShareInboxStoreTests {
    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("share/inbox", isDirectory: true)
    }

    private func cleanUp(_ root: URL) {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent().deletingLastPathComponent())
    }

    private func makeItem(
        id: String = UUID().uuidString,
        userId: String = "user-1",
        createdAt: Date = Date(timeIntervalSince1970: 1_000)
    ) -> PendingShareItem {
        PendingShareItem(
            version: PendingShareItem.currentVersion,
            id: id,
            userId: userId,
            wishlistId: "list-1",
            wishlistName: "Birthday",
            url: "https://example.com/p",
            name: "Lamp",
            imageFile: nil,
            createdAt: createdAt,
            attemptCount: 0
        )
    }

    private func fileNames(in root: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
    }

    @Test func addThenListReturnsItemsOldestFirst() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        let base = Date(timeIntervalSince1970: 1_000)
        let newer = makeItem(createdAt: base.addingTimeInterval(10))
        let older = makeItem(createdAt: base)

        try await store.add(newer, imageJPEG: nil)
        try await store.add(older, imageJPEG: nil)

        #expect(await store.pendingItems().map(\.id) == [older.id, newer.id])
    }

    @Test func addWritesImageBesideJSON() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        let item = makeItem()

        try await store.add(item, imageJPEG: Data([1, 2, 3]))

        let stored = try #require(await store.pendingItems().first)
        #expect(stored.imageFile == "\(item.id).jpg")
        #expect(await store.imageData(for: stored) == Data([1, 2, 3]))
    }

    @Test func jsonWithoutFinishedImageIsStillReadable() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        let item = makeItem()

        try await store.add(item, imageJPEG: nil)

        let stored = try #require(await store.pendingItems().first)
        #expect(stored.id == item.id)
        #expect(await store.imageData(for: stored) == nil)
    }

    private func writeRawItem(version: Int, to root: URL) throws -> URL {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("raw.json")
        let json = """
        {"version": \(version), "id": "raw", "userId": "u", "wishlistId": "w", "wishlistName": "n",
         "url": "https://example.com", "name": "x", "createdAt": "2026-12-10T00:00:00Z", "attemptCount": 0}
        """
        try Data(json.utf8).write(to: file)
        return file
    }

    @Test func newerVersionIsSkippedAndLeftOnDisk() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let file = try writeRawItem(version: 99, to: root)
        let store = ShareInboxStore(root: root)

        #expect(await store.pendingItems().isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test(arguments: [0, PendingShareItem.currentVersion])
    func currentOrOlderVersionIsListed(version: Int) async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        _ = try writeRawItem(version: version, to: root)
        let store = ShareInboxStore(root: root)

        #expect(await store.pendingItems().map(\.id) == ["raw"])
    }

    @Test func corruptFileIsSkipped() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: root.appendingPathComponent("x.json"))
        let store = ShareInboxStore(root: root)

        #expect(await store.pendingItems().isEmpty)
    }

    @Test func capRejectsTwentyFirst() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        for _ in 0..<ShareInboxStore.maxItems {
            try await store.add(makeItem(), imageJPEG: nil)
        }

        await #expect(throws: ShareInboxError.full) {
            try await store.add(makeItem(), imageJPEG: nil)
        }
        #expect(await store.pendingItems().count == ShareInboxStore.maxItems)
    }

    /// Another account's leftovers (kept after its session expired) must not use up this account's room.
    @Test func capCountsOnlyTheAddingAccountsItems() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        for _ in 0..<ShareInboxStore.maxItems {
            try await store.add(makeItem(userId: "user-old"), imageJPEG: nil)
        }

        try await store.add(makeItem(userId: "user-1"), imageJPEG: nil)

        #expect(await store.pendingItems().filter { $0.userId == "user-1" }.count == 1)
    }

    @Test func capStillRejectsTheAddingAccountsTwentyFirstAmongOtherAccountsItems() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        try await store.add(makeItem(userId: "user-old"), imageJPEG: nil)
        for _ in 0..<ShareInboxStore.maxItems {
            try await store.add(makeItem(userId: "user-1"), imageJPEG: nil)
        }

        await #expect(throws: ShareInboxError.full) {
            try await store.add(makeItem(userId: "user-1"), imageJPEG: nil)
        }
    }

    @Test func removeItemsNotOwnedByDeletesOtherAccountsJSONAndImages() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        let mine = makeItem(id: "mine", userId: "user-1")
        let theirs = makeItem(id: "theirs", userId: "user-old")
        try await store.add(mine, imageJPEG: Data([1]))
        try await store.add(theirs, imageJPEG: Data([2]))
        try Data("not json".utf8).write(to: root.appendingPathComponent("junk.json"))

        await store.removeItems(notOwnedBy: "user-1")

        #expect(await store.pendingItems().map(\.id) == ["mine"])
        // Unreadable files are left alone, as everywhere else in the store.
        #expect(Set(fileNames(in: root)) == ["mine.json", "mine.jpg", "junk.json"])
    }

    @Test func removeItemsNotOwnedByDeletesAnotherAccountsNewerVersionItem() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let file = try writeRawItem(version: PendingShareItem.currentVersion + 1, to: root)
        let store = ShareInboxStore(root: root)

        await store.removeItems(notOwnedBy: "user-1")

        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func updatePersistsAttemptCount() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        var item = makeItem()
        try await store.add(item, imageJPEG: nil)

        item.attemptCount = 3
        await store.update(item)

        #expect(await store.pendingItems().first?.attemptCount == 3)
    }

    @Test func updateAfterRemoveDoesNotRecreateItem() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        var item = makeItem()
        try await store.add(item, imageJPEG: nil)

        await store.remove(id: item.id)
        item.attemptCount = 1
        await store.update(item)

        #expect(fileNames(in: root).isEmpty)
        #expect(await store.pendingItems().isEmpty)
    }

    @Test func updateAfterRemoveAllDoesNotRecreateItem() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        var item = makeItem()
        try await store.add(item, imageJPEG: nil)

        await store.removeAll()
        item.attemptCount = 1
        await store.update(item)

        #expect(fileNames(in: root).isEmpty)
    }

    @Test func removeDeletesJSONAndImage() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        let item = makeItem()
        try await store.add(item, imageJPEG: Data([9]))

        await store.remove(id: item.id)

        #expect(fileNames(in: root).isEmpty)
        #expect(await store.pendingItems().isEmpty)
    }

    @Test func removeAllEmptiesFolder() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let store = ShareInboxStore(root: root)
        try await store.add(makeItem(), imageJPEG: Data([1]))
        try await store.add(makeItem(), imageJPEG: nil)

        await store.removeAll()

        #expect(fileNames(in: root).isEmpty)
    }
}
