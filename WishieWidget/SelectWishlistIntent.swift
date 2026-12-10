//
//  SelectWishlistIntent.swift
//  WishieWidget
//

import AppIntents
import WidgetKit

struct SelectWishlistIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Wishlist"
    static let description = IntentDescription("Show one wishlist, or the one due next.")

    /// `nil` (or the Next up choice) follows the nearest due date.
    @Parameter(title: "Wishlist")
    var wishlist: WishlistEntity?

    init() {}

    init(wishlist: WishlistEntity?) {
        self.wishlist = wishlist
    }
}
