// WishieTests/HomeViewModelLeaveWishlistTests.swift
import Testing
import Foundation
@testable import Wishie

extension UserDefaultsSharingTests {
    @MainActor
    @Suite
    struct HomeViewModelLeaveWishlistTests {
        @Test func leavingRefreshesTheListSoTheLeftWishlistDisappears() async throws {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mock = MockWishlistService()
            mock.wishlistsResult = .success([
                WishlistModel(id: "joined", name: "Theirs", userCreateId: "friend", members: ["me": .member, "friend": .owner])
            ])
            mock.profilesById = ["friend": UserModel(dictionary: ["firstName": "Friend"])]
            let viewModel = HomeViewModel(service: mock)
            await viewModel.getListWishlist()
            #expect(viewModel.myFriendWishlists.map(\.0.id) == ["joined"])

            // After leaving, the backend no longer returns the wishlist for this user.
            mock.wishlistsResult = .success([])
            await viewModel.leaveWishlist(wishlistId: "joined")

            #expect(mock.leftWishlistIds == ["joined"])
            #expect(viewModel.myFriendWishlists.isEmpty)
            #expect(viewModel.isShowError == false)
        }

        @Test func surfacesTheErrorMessageWhenLeavingFails() async throws {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let mock = MockWishlistService()
            mock.leaveWishlistResult = .failure(.server(statusCode: 404, message: "Not a member of this wishlist", error: "Not Found"))
            let viewModel = HomeViewModel(service: mock)

            await viewModel.leaveWishlist(wishlistId: "joined")

            #expect(viewModel.errorMessage == "Not a member of this wishlist")
            #expect(viewModel.isShowError)
        }

        @Test func leavingAnnouncesTheLeftWishlistSoAnOpenDetailScreenCanClose() async throws {
            let center = NotificationCenter()
            let received = LeftWishlistRecorder()
            let token = center.addObserver(forName: .wishieDidLeaveWishlist, object: nil, queue: nil) { note in
                received.append(note.userInfo?[WishlistMembershipEvent.wishlistIdKey] as? String)
            }
            defer { center.removeObserver(token) }
            let viewModel = HomeViewModel(service: MockWishlistService(), notificationCenter: center)

            await viewModel.leaveWishlist(wishlistId: "joined")

            #expect(received.ids == ["joined"])
        }

        @Test func aFailedLeaveDoesNotAnnounceAnything() async throws {
            let center = NotificationCenter()
            let received = LeftWishlistRecorder()
            let token = center.addObserver(forName: .wishieDidLeaveWishlist, object: nil, queue: nil) { note in
                received.append(note.userInfo?[WishlistMembershipEvent.wishlistIdKey] as? String)
            }
            defer { center.removeObserver(token) }
            let mock = MockWishlistService()
            mock.leaveWishlistResult = .failure(.server(statusCode: 403, message: "Owner cannot leave", error: "Forbidden"))
            let viewModel = HomeViewModel(service: mock, notificationCenter: center)

            await viewModel.leaveWishlist(wishlistId: "mine")

            #expect(received.ids.isEmpty)
        }
    }
}

/// Collects ids from a `NotificationCenter` observer block, which is `@Sendable`.
private final class LeftWishlistRecorder: @unchecked Sendable {
    // @unchecked: `post` delivers synchronously on the posting thread and each test reads `ids`
    // only after awaiting the call that posts, so there is no concurrent access; the lock is belt
    // and braces.
    private let lock = NSLock()
    private var storage: [String?] = []
    var ids: [String?] { lock.withLock { storage } }
    func append(_ id: String?) { lock.withLock { storage.append(id) } }
}
