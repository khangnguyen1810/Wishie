import Testing
import Foundation
import UIKit
@testable import Wishie

@MainActor
struct WishlistDetailViewControllerAddSuggestedItemTests {

    @Test func addSuggestedItemUploadsLocalImageAndClearsIt() async throws {
        // One instance for both the input and the `===` check: `UIImage(systemName:)` isn't
        // guaranteed to return the same object twice, which made this test flaky.
        let image = try #require(UIImage(systemName: "gift"))
        let wishlistService = MockWishlistService()
        wishlistService.uploadResult = .success("https://uploaded.example.com/from-gift-suggestion.jpg")
        let controller = WishlistDetailViewController(
            wishlistService: wishlistService,
            authService: MockAuthenticateService(),
            productMetadataService: MockProductMetadataService()
        )
        let item = WishlistItem(
            name: "Mechanical Keyboard",
            description: "Clicky keys",
            image: nil,
            localImage: image,
            itemLink: "https://ex.com/kb",
            price: "$80"
        )

        try await controller.addSuggestedItem(item, wishlistId: "wishlist-1")

        #expect(wishlistService.uploadCallCount == 1)
        #expect(wishlistService.lastUploadedImage === image)
        #expect(wishlistService.addedItems.count == 1)
        #expect(wishlistService.addedItems.first?.image == "https://uploaded.example.com/from-gift-suggestion.jpg")
        #expect(wishlistService.addedItems.first?.localImage == nil)
    }
}
