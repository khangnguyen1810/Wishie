// WishieTests/HomeViewModelGetListWishlistTests.swift
import Testing
import Foundation
@testable import Wishie

extension UserDefaultsSharingTests {
    @MainActor
    @Suite
    struct HomeViewModelGetListWishlistTests {
    @Test func splitsOwnedAndJoinedWishlistsByRole() async throws {
        UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
        defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
        let mock = MockWishlistService()
        mock.wishlistsResult = .success([
            WishlistModel(id: "owned", name: "Mine", userCreateId: "me", members: ["me": .owner]),
            WishlistModel(id: "joined", name: "Theirs", userCreateId: "friend", members: ["me": .member, "friend": .owner])
        ])
        mock.profilesById = ["me": UserModel(dictionary: ["firstName": "Me"]), "friend": UserModel(dictionary: ["firstName": "Friend"])]
        let viewModel = HomeViewModel(service: mock, snapshotWriter: MockWidgetSnapshotWriter())

        await viewModel.getListWishlist()

        #expect(viewModel.myWishlists.map(\.0.id) == ["owned"])
        #expect(viewModel.myFriendWishlists.map(\.0.id) == ["joined"])
        #expect(viewModel.myFriendWishlists.first?.1.firstName == "Friend")
        #expect(viewModel.isGettingList == false)
    }

    @Test func excludesArchivedWishlistsFromBothLists() async throws {
        UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
        defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
        let mock = MockWishlistService()
        mock.wishlistsResult = .success([
            WishlistModel(id: "archived", name: "Old", userCreateId: "me", members: ["me": .owner], isArchived: true)
        ])
        mock.profilesById = ["me": UserModel()]
        let viewModel = HomeViewModel(service: mock, snapshotWriter: MockWidgetSnapshotWriter())

        await viewModel.getListWishlist()

        #expect(viewModel.myWishlists.isEmpty)
        #expect(viewModel.myFriendWishlists.isEmpty)
    }

    @Test func keepsWishlistsWhenOwnerProfileFetchFails() async throws {
        UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
        defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
        let mock = MockWishlistService()
        mock.wishlistsResult = .success([
            WishlistModel(id: "owned", name: "Mine", userCreateId: "me", members: ["me": .owner], ownerName: "Me")
        ])
        // No profile fetch can succeed (e.g. the profiles endpoint isn't available yet) — the
        // wishlist itself must still show up, using the ownerName already on WishlistResponse.
        mock.getProfileError = WishieError.server(statusCode: 404, message: "Not found", code: nil)

        let viewModel = HomeViewModel(service: mock, snapshotWriter: MockWidgetSnapshotWriter())
        await viewModel.getListWishlist()

        #expect(viewModel.myWishlists.map(\.0.id) == ["owned"])
        #expect(viewModel.myWishlists.first?.1.firstName == "Me")
    }

    @Test func surfacesWishieErrorMessageOnFailure() async throws {
        UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
        defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
        let mock = MockWishlistService()
        mock.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Server exploded", code: nil))
        let viewModel = HomeViewModel(service: mock, snapshotWriter: MockWidgetSnapshotWriter())

        await viewModel.getListWishlist()

        #expect(viewModel.errorMessage == "Server exploded")
        #expect(viewModel.isGettingList == false)
    }

    @Test func successfulLoad_writesSnapshotWithOwnedAndJoined() async throws {
        UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
        defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
        let mock = MockWishlistService()
        mock.wishlistsResult = .success([
            WishlistModel(id: "owned", name: "Mine", userCreateId: "me", members: ["me": .owner]),
            WishlistModel(id: "joined", name: "Theirs", userCreateId: "friend", members: ["me": .member, "friend": .owner])
        ])
        mock.profilesById = ["me": UserModel(dictionary: ["firstName": "Me"]), "friend": UserModel(dictionary: ["firstName": "Friend"])]
        let writer = MockWidgetSnapshotWriter()
        let viewModel = HomeViewModel(service: mock, snapshotWriter: writer)

        await viewModel.getListWishlist()
        await writer.waitUntil { !$0.snapshots.isEmpty }

        let snapshots = await writer.snapshots
        #expect(snapshots.count == 1)
        #expect(snapshots.first?.userId == "me")
        #expect(Set(snapshots.first?.wishlists.map(\.id) ?? []) == ["owned", "joined"])
    }

    @Test func failedLoad_doesNotWriteSnapshot() async throws {
        UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
        defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
        let mock = MockWishlistService()
        mock.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "boom", code: nil))
        let writer = MockWidgetSnapshotWriter()
        let viewModel = HomeViewModel(service: mock, snapshotWriter: writer)

        await viewModel.getListWishlist()
        for _ in 0..<20 { await Task.yield() }

        #expect(await writer.snapshots.isEmpty)
    }

    @Test func sessionExpiredLoad_doesNotWriteSnapshot() async throws {
        UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
        defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
        let mock = MockWishlistService()
        mock.wishlistsResult = .failure(WishieError.sessionExpired)
        let writer = MockWidgetSnapshotWriter()
        let viewModel = HomeViewModel(service: mock, snapshotWriter: writer)

        await viewModel.getListWishlist()
        for _ in 0..<20 { await Task.yield() }

        #expect(viewModel.isSessionExpired)
        #expect(await writer.snapshots.isEmpty)
    }
    }
}
