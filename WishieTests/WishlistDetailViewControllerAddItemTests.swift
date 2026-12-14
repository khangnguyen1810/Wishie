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
}
