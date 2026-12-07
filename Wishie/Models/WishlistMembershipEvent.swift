//
//  WishlistMembershipEvent.swift
//  Wishie
//

import Foundation

extension Notification.Name {
    /// Posted after the current user leaves a wishlist. `userInfo[WishlistMembershipEvent.wishlistIdKey]`
    /// holds the wishlist id, so a Detail screen still showing that list can close itself.
    static let wishieDidLeaveWishlist = Notification.Name("wishieDidLeaveWishlist")
}

enum WishlistMembershipEvent {
    static let wishlistIdKey = "wishlistId"

    static func leftWishlistId(from notification: Notification) -> String? {
        notification.userInfo?[wishlistIdKey] as? String
    }
}
