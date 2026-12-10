import Testing
import Foundation
@testable import Wishie

struct WidgetRefresherTests {
    private func makeSession(signedIn: Bool) async -> SessionStore {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        if signedIn {
            await store.save(AuthSession(accessToken: "a", refreshToken: "r", userId: "me", email: "me@example.com"))
        }
        return store
    }

    @Test func refresh_noSession_returnsFalseWithoutFetching() async {
        let service = MockWishlistService()
        service.wishlistsResult = .success([WishlistModel(id: "owned", name: "Mine", userCreateId: "me", members: ["me": .owner])])
        let writer = MockWidgetSnapshotWriter()
        let refresher = WidgetRefresher(service: service, session: await makeSession(signedIn: false), writer: writer)

        let didRefresh = await refresher.refresh()

        #expect(didRefresh == false)
        #expect(await writer.snapshots.isEmpty)
    }

    @Test func refresh_fetchFails_keepsOldSnapshot() async {
        let service = MockWishlistService()
        service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "boom", code: nil))
        let writer = MockWidgetSnapshotWriter()
        let refresher = WidgetRefresher(service: service, session: await makeSession(signedIn: true), writer: writer)

        let didRefresh = await refresher.refresh()

        #expect(didRefresh == false)
        #expect(await writer.snapshots.isEmpty)
    }

    @Test func refresh_success_writesSnapshot() async {
        let service = MockWishlistService()
        service.wishlistsResult = .success([
            WishlistModel(id: "owned", name: "Mine", userCreateId: "me", members: ["me": .owner]),
            WishlistModel(id: "joined", name: "Theirs", userCreateId: "friend", members: ["me": .member, "friend": .owner])
        ])
        service.profilesById = ["me": UserModel(dictionary: ["firstName": "Me"]), "friend": UserModel(dictionary: ["firstName": "Friend"])]
        let writer = MockWidgetSnapshotWriter()
        let refresher = WidgetRefresher(service: service, session: await makeSession(signedIn: true), writer: writer)

        let didRefresh = await refresher.refresh()

        #expect(didRefresh)
        let snapshots = await writer.snapshots
        #expect(snapshots.count == 1)
        #expect(snapshots.first?.userId == "me")
        #expect(snapshots.first?.wishlists.map(\.id) == ["owned", "joined"])
    }
}
