import Testing
import Foundation
@testable import Wishie

@MainActor
struct WishlistDetailViewControllerAddItemTests {

    @Test func successfulAddReloadsTheList() async {
        let wishlistService = MockWishlistService()
        wishlistService.getWishlistResult = .success(WishlistModel(id: "w1", name: "Reloaded", userCreateId: "me"))
        let controller = WishlistDetailViewController(
            wishlistService: wishlistService,
            authService: MockAuthenticateService(),
            productMetadataService: MockProductMetadataService()
        )
        controller.newItemName = "Lego"

        await controller.addNewWishlistItem(wishlistId: "w1")

        #expect(wishlistService.addedItems.count == 1)
        #expect(wishlistService.getWishlistCallCount == 1)
        #expect(controller.wishlistInfo.name == "Reloaded")
    }

    @Test func failedAddDoesNotReload() async {
        let wishlistService = MockWishlistService()
        wishlistService.addWishlistItemResult = .failure(.server(statusCode: 500, message: "Boom", error: "Internal"))
        let controller = WishlistDetailViewController(
            wishlistService: wishlistService,
            authService: MockAuthenticateService(),
            productMetadataService: MockProductMetadataService()
        )
        controller.newItemName = "Lego"

        await controller.addNewWishlistItem(wishlistId: "w1")

        #expect(wishlistService.getWishlistCallCount == 0)
        #expect(controller.isShowError)
    }

    @Test func loadingStaysOnWhileThePostAddReloadIsInFlight() async {
        let wishlistService = MockWishlistService()
        let controller = WishlistDetailViewController(
            wishlistService: wishlistService,
            authService: MockAuthenticateService(),
            productMetadataService: MockProductMetadataService()
        )
        controller.newItemName = "Lego"
        var wasLoadingDuringReload: Bool?
        wishlistService.onGetWishlist = { wasLoadingDuringReload = controller.isShowLoading }

        await controller.addNewWishlistItem(wishlistId: "w1")

        #expect(wasLoadingDuringReload == true)
        #expect(!controller.isShowLoading)
    }

    @Test func failedReloadAfterSuccessfulAddIsNotReportedAsAddFailure() async {
        let wishlistService = MockWishlistService()
        wishlistService.getWishlistResult = .failure(.server(statusCode: 500, message: "Boom", error: "Internal"))
        let controller = WishlistDetailViewController(
            wishlistService: wishlistService,
            authService: MockAuthenticateService(),
            productMetadataService: MockProductMetadataService()
        )
        controller.newItemName = "Lego"

        await controller.addNewWishlistItem(wishlistId: "w1")

        #expect(wishlistService.addedItems.count == 1)
        #expect(wishlistService.getWishlistCallCount == 1)
        #expect(!controller.isShowError)
        #expect(!controller.isShowLoading)
    }
}
