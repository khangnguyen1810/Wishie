//
//  Route.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 30/12/25.
//

import Foundation

enum Route: Hashable {
    case createNew
    case scanQRCode
    /// Carries the created list so the success screen can show its card without a refetch.
    case createSuccess(wishlist: WishlistModel)
    case qrCodeScreen(wishlistId: String)
    case wishListInfoScreen(preview: WishlistJoinPreview)
    case wishListDetailScreen(wishlistId: String, isFromInfo: Bool)
    case editProfile
    case editInterests
    case editWishItem(wishlistId: String, isEdit: Bool, wishItem: WishlistItem)
    case editWishlistInfo(wishlistId: String, user: UserModel)
    case archivedWishlists
}
