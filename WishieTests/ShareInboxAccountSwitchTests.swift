//
//  ShareInboxAccountSwitchTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

/// The session expires with shares still queued, then someone signs in: `SessionStore` and the processor
/// together, on a real folder-backed inbox.
struct ShareInboxAccountSwitchTests {
    private static let now = Date(timeIntervalSince1970: 1_000 + 3_600)

    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("share/inbox", isDirectory: true)
    }

    private func cleanUp(_ root: URL) {
        try? FileManager.default.removeItem(at: root.deletingLastPathComponent().deletingLastPathComponent())
    }

    private func session(_ userId: String) -> AuthSession {
        AuthSession(accessToken: "a-\(userId)", refreshToken: "r-\(userId)", userId: userId, email: "\(userId)@example.com")
    }

    private func pending(id: String, userId: String) -> PendingShareItem {
        PendingShareItem(
            version: PendingShareItem.currentVersion, id: id, userId: userId, wishlistId: "w1", wishlistName: "Birthday",
            url: "https://shopee.vn/p/\(id)", name: "Lamp \(id)", imageFile: nil,
            createdAt: Date(timeIntervalSince1970: 1_000), attemptCount: 0
        )
    }

    private func makeProcessor(inbox: ShareInboxStore, service: MockWishlistService, store: SessionStore) -> ShareInboxProcessor {
        ShareInboxProcessor(
            inbox: inbox, service: service, metadata: MockProductMetadataService(), stash: InMemoryShareReportStash(),
            allowsWebViewFallback: { false },
            now: { Self.now },
            currentUserId: { await store.current()?.userId }
        )
    }

    @Test func anotherAccountSigningInDeletesTheOldAccountsShares() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let inbox = ShareInboxStore(root: root)
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: inbox)
        await store.save(session("u1"))
        try await inbox.add(pending(id: "old", userId: "u1"), imageJPEG: Data([1, 2, 3]))

        await store.clear()
        await store.save(session("u2"))
        await store.waitForQueuedWork()
        let service = MockWishlistService()
        _ = await makeProcessor(inbox: inbox, service: service, store: store).drain()

        #expect(await inbox.pendingItems().isEmpty)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] == [])
        #expect(service.addedItems.isEmpty)
    }

    @Test func sameAccountSigningBackInKeepsAndSendsItsShares() async throws {
        let root = makeRoot()
        defer { cleanUp(root) }
        let inbox = ShareInboxStore(root: root)
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: inbox)
        await store.save(session("u1"))
        try await inbox.add(pending(id: "mine", userId: "u1"), imageJPEG: nil)

        await store.clear()
        await store.save(session("u1"))
        await store.waitForQueuedWork()
        let service = MockWishlistService()
        let report = await makeProcessor(inbox: inbox, service: service, store: store).drain()

        #expect(service.addedItems.map(\.id) == ["mine"])
        #expect(report.added.count == 1)
        #expect(await inbox.pendingItems().isEmpty)
    }
}
