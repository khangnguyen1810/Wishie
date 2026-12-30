//
//  WishlistDetailViewControllerShareTests.swift
//  WishieTests
//

import Testing
import Foundation
@testable import Wishie

@MainActor
@Suite
struct WishlistDetailViewControllerShareTests {
    private let service = MockWishlistService()

    private func makeViewModel(members: [String: WishlistRole]) -> WishlistDetailViewController {
        let viewModel = WishlistDetailViewController(
            wishlistService: service,
            authService: MockAuthenticateService(),
            productMetadataService: MockProductMetadataService()
        )
        viewModel.wishlistInfo = WishlistModel(id: "w1", name: "Birthday", userCreateId: "owner", members: members)
        return viewModel
    }

    @Test func ownerOpensTheQRScreen() {
        let viewModel = makeViewModel(members: ["owner": .owner, "friend": .member])

        viewModel.shareWishlist(currentUserId: "owner")

        #expect(viewModel.isSharing)
        #expect(!viewModel.showOwnerOnlyShareNotice)
    }

    @Test func memberIsStoppedBeforeTheQRScreenOpens() {
        let viewModel = makeViewModel(members: ["owner": .owner, "friend": .member])

        viewModel.shareWishlist(currentUserId: "friend")

        #expect(!viewModel.isSharing)
        #expect(viewModel.showOwnerOnlyShareNotice)
        #expect(service.inviteCodeRequestedWishlistIds.isEmpty)
    }

    /// Before the list has loaded its members are empty. That must not lock out the owner; the
    /// server still answers 403 on the QR screen if it turns out to be a member.
    @Test func unknownRoleIsLeftToTheServer() {
        let viewModel = makeViewModel(members: [:])

        viewModel.shareWishlist(currentUserId: "owner")

        #expect(viewModel.isSharing)
        #expect(!viewModel.showOwnerOnlyShareNotice)
    }
}
