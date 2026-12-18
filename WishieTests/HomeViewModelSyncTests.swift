// WishieTests/HomeViewModelSyncTests.swift
import Testing
import Foundation
@testable import Wishie

extension UserDefaultsSharingTests {
    @MainActor
    @Suite
    struct HomeViewModelSyncTests {
        private static let owned = WishlistModel(id: "owned", name: "Mine", userCreateId: "me", members: ["me": .owner])
        private static let joined = WishlistModel(id: "joined", name: "Theirs", userCreateId: "friend", members: ["me": .member, "friend": .owner])

        private func makeViewModel(writer: MockWidgetSnapshotWriter = MockWidgetSnapshotWriter()) -> (HomeViewModel, MockWishlistService) {
            let mock = MockWishlistService()
            mock.wishlistsResult = .success([Self.owned, Self.joined])
            mock.profilesById = [
                "me": UserModel(dictionary: ["firstName": "Me"]),
                "friend": UserModel(dictionary: ["firstName": "Friend"])
            ]
            return (HomeViewModel(service: mock, snapshotWriter: writer), mock)
        }

        private func renamed(_ wishlist: WishlistModel) -> WishlistModel {
            var copy = wishlist
            copy.name = "Renamed"
            return copy
        }

        @Test func updatedWishlistReplacesItsCopyInMyLists() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let (viewModel, _) = makeViewModel()
            await viewModel.getListWishlist()
            let ownerBefore = viewModel.myWishlists[0].1

            viewModel.applyUpdatedWishlist(renamed(Self.owned))

            #expect(viewModel.myWishlists[0].0.name == "Renamed")
            #expect(viewModel.myWishlists[0].1 == ownerBefore)
        }

        @Test func updatedWishlistReplacesItsCopyInFriendsLists() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let (viewModel, _) = makeViewModel()
            await viewModel.getListWishlist()
            let ownerBefore = viewModel.myFriendWishlists[0].1

            viewModel.applyUpdatedWishlist(renamed(Self.joined))

            #expect(viewModel.myFriendWishlists[0].0.name == "Renamed")
            #expect(viewModel.myFriendWishlists[0].1 == ownerBefore)
        }

        @Test func unknownIdChangesNothing() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let (viewModel, _) = makeViewModel()
            await viewModel.getListWishlist()
            let mineBefore = viewModel.myWishlists.map(\.0)
            let friendsBefore = viewModel.myFriendWishlists.map(\.0)

            let ghost = WishlistModel(id: "ghost", name: "Renamed", userCreateId: "me", members: ["me": .owner])
            viewModel.applyUpdatedWishlist(ghost)

            #expect(viewModel.myWishlists.map(\.0) == mineBefore)
            #expect(viewModel.myFriendWishlists.map(\.0) == friendsBefore)
        }

        @Test func changedWishlistRewritesTheWidgetSnapshot() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let writer = MockWidgetSnapshotWriter()
            let (viewModel, _) = makeViewModel(writer: writer)
            await viewModel.getListWishlist()
            await writer.waitUntil { $0.snapshots.count >= 1 }

            viewModel.applyUpdatedWishlist(renamed(Self.owned))
            await writer.waitUntil { $0.snapshots.count >= 2 }

            #expect(await writer.snapshots.count == 2)
        }

        @Test func unchangedWishlistDoesNotRewriteTheSnapshot() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let writer = MockWidgetSnapshotWriter()
            let (viewModel, _) = makeViewModel(writer: writer)
            await viewModel.getListWishlist()
            await writer.waitUntil { $0.snapshots.count >= 1 }

            viewModel.applyUpdatedWishlist(Self.owned)
            await writer.waitUntil(timeout: .milliseconds(300)) { $0.snapshots.count > 1 }

            #expect(await writer.snapshots.count == 1)
        }

        @Test func silentReloadNeverSetsIsGettingList() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let (viewModel, mock) = makeViewModel()
            await viewModel.getListWishlist()
            viewModel.showsOverlayOnReload = false
            let gate = AsyncGate()
            mock.getUserWishlistsGate = gate

            let reload = Task { await viewModel.getListWishlist() }
            await gate.waitUntilEntered()
            #expect(!viewModel.isGettingList)
            gate.open()
            await reload.value

            #expect(!viewModel.isGettingList)
        }

        @Test func firstLoadStillShowsOverlayWhenReloadsAreSilent() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let (viewModel, mock) = makeViewModel()
            viewModel.showsOverlayOnReload = false
            let gate = AsyncGate()
            mock.getUserWishlistsGate = gate

            let load = Task { await viewModel.getListWishlist() }
            await gate.waitUntilEntered()
            #expect(viewModel.isGettingList)
            gate.open()
            await load.value
        }

        @Test func entryFindsListsInEitherTab() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let (viewModel, _) = makeViewModel()
            await viewModel.getListWishlist()

            #expect(viewModel.entry(for: "owned") != nil)
            #expect(viewModel.entry(for: "joined") != nil)
            #expect(viewModel.entry(for: "x") == nil)
        }

        @Test func deleteReturnsTrueAndReloadsBeforeReturning() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let (viewModel, mock) = makeViewModel()
            await viewModel.getListWishlist()

            mock.wishlistsResult = .success([])
            let didDelete = await viewModel.deleteWishlist(wishlistId: "owned")

            #expect(didDelete)
            #expect(viewModel.myWishlists.isEmpty)
        }
    }
}
