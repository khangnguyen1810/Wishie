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

    private let loadedList = WishlistModel(
        id: "w1", name: "Birthday", userCreateId: "owner", members: ["owner": .owner, "friend": .member]
    )

    /// `list: nil` leaves the view model as it is when the detail request failed.
    private func makeViewModel(list: WishlistModel?) -> WishlistDetailViewController {
        let viewModel = WishlistDetailViewController(
            wishlistService: service,
            authService: MockAuthenticateService(),
            productMetadataService: MockProductMetadataService()
        )
        if let list { viewModel.wishlistInfo = list }
        return viewModel
    }

    @Test func ownerOpensTheQRScreen() async {
        let viewModel = makeViewModel(list: loadedList)

        await viewModel.shareWishlist(wishlistId: "w1", currentUserId: "owner")

        #expect(viewModel.isSharing)
        #expect(!viewModel.showOwnerOnlyShareNotice)
    }

    @Test func memberIsStoppedBeforeTheQRScreenOpens() async {
        let viewModel = makeViewModel(list: loadedList)

        await viewModel.shareWishlist(wishlistId: "w1", currentUserId: "friend")

        #expect(!viewModel.isSharing)
        #expect(viewModel.showOwnerOnlyShareNotice)
        #expect(service.inviteCodeRequestedWishlistIds.isEmpty)
    }

    @Test func ownerOfAnUnloadedListGetsItLoadedBeforeTheQRScreenOpens() async {
        service.getWishlistResult = .success(loadedList)
        let viewModel = makeViewModel(list: nil)

        await viewModel.shareWishlist(wishlistId: "w1", currentUserId: "owner")

        #expect(viewModel.isSharing)
        #expect(viewModel.wishlistInfo.id == "w1")
        #expect(!viewModel.isShowLoading)
    }

    @Test func memberOfAnUnloadedListIsStillStopped() async {
        service.getWishlistResult = .success(loadedList)
        let viewModel = makeViewModel(list: nil)

        await viewModel.shareWishlist(wishlistId: "w1", currentUserId: "friend")

        #expect(!viewModel.isSharing)
        #expect(viewModel.showOwnerOnlyShareNotice)
    }

    @Test func aFailedReloadShowsTheLoadErrorInsteadOfTheQRScreen() async {
        service.getWishlistResult = .failure(.server(statusCode: 500, message: "x"))
        let viewModel = makeViewModel(list: nil)

        await viewModel.shareWishlist(wishlistId: "w1", currentUserId: "owner")

        #expect(!viewModel.isSharing)
        #expect(!viewModel.showOwnerOnlyShareNotice)
        #expect(viewModel.isShowError)
    }
}
