//
//  WidgetSnapshotBuilder.swift
//  Wishie
//

import Foundation

/// Turns Home's `(wishlist, owner profile)` pairs into the snapshot the widget reads.
enum WidgetSnapshotBuilder {
    static let maxItemsPerList = 5

    static func build(
        userId: String,
        owned: [(WishlistModel, UserModel)],
        joined: [(WishlistModel, UserModel)],
        now: Date
    ) -> WidgetSnapshot {
        let ownLists = owned.filter { !$0.0.isArchived }.map { makeWishlist($0.0, profile: $0.1, isOwn: true) }
        let friendLists = joined.filter { !$0.0.isArchived }.map { makeWishlist($0.0, profile: $0.1, isOwn: false) }
        return WidgetSnapshot(
            version: WidgetSnapshot.currentVersion,
            userId: userId,
            generatedAt: now,
            wishlists: ownLists + friendLists
        )
    }

    private static func makeWishlist(_ wishlist: WishlistModel, profile: UserModel, isOwn: Bool) -> WidgetWishlist {
        let ownerName = isOwn ? "" : HomeCardSummary.ownerFirstName(profile: profile, wishlist: wishlist)
        return WidgetWishlist(
            id: wishlist.id,
            name: wishlist.name,
            dueDate: wishlist.dueDate,
            theme: wishlist.theme.rawValue,
            isOwn: isOwn,
            ownerFirstName: ownerName.isEmpty ? nil : ownerName,
            itemCount: wishlist.items.count,
            pickedCount: wishlist.items.filter(\.isPicked).count,
            items: topItems(of: wishlist)
        )
    }

    private static func topItems(of wishlist: WishlistModel) -> [WidgetItem] {
        let summary = HomeCardSummary(wishlist: wishlist, currentUserId: nil)
        guard let top = summary.topItem else { return [] }
        return ([top] + summary.otherItems).prefix(maxItemsPerList).map {
            WidgetItem(id: $0.id, name: $0.name, isMostDesired: $0.isMostDesired, imageURL: $0.image, imageFile: nil)
        }
    }
}
