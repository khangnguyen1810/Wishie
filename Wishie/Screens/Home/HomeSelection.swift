//
//  HomeSelection.swift
//  Wishie
//

import Foundation

/// Everything the Home split layout needs to decide which wishlist to open on its own.
struct HomeAutoSelectionInput: Equatable {
    var mode: WindowLayoutMode
    var path: [Route]
    var isListReady: Bool
    var isTutorialActive: Bool
    var tabWishlists: [WishlistModel]
    var createdWishlistId: String?
    /// A list the user just closed (deleted, archived, left, or no longer a member). Lists can be
    /// stale when the follow-up reload fails, so it is never reopened automatically from them.
    var excludedWishlistId: String? = nil
}

/// Pure rules for which wishlist is selected in the Home split layout and when the sidebar shows.
enum HomeSelection {
    /// The wishlist whose detail is the topmost detail in the stack, if any.
    static func openWishlistId(in path: [Route]) -> String? {
        guard let index = lastDetailIndex(in: path),
              case let .wishListDetailScreen(wishlistId, _) = path[index] else { return nil }
        return wishlistId
    }

    /// The sidebar stays visible for Home and a wishlist detail; every other screen covers the window.
    static func showsSidebar(mode: WindowLayoutMode, path: [Route]) -> Bool {
        guard mode == .split else { return false }
        guard let last = path.last else { return true }
        if case .wishListDetailScreen = last { return true }
        return false
    }

    /// Featured (nearest upcoming) entry first, then the rest in their original order.
    static func displayOrder<T>(
        _ entries: [T],
        today: Date = Date(),
        calendar: Calendar = .current,
        wishlist: (T) -> WishlistModel
    ) -> [T] {
        let split = HomeCardSummary.splitFeatured(entries, today: today, calendar: calendar, wishlist: wishlist)
        guard let featured = split.featured else { return [] }
        return [featured] + split.rest
    }

    static func automaticSelection(_ input: HomeAutoSelectionInput, today: Date = Date()) -> String? {
        guard input.mode == .split, input.path.isEmpty, !input.isTutorialActive else { return nil }
        if let createdWishlistId = input.createdWishlistId { return createdWishlistId }
        guard input.isListReady else { return nil }
        let candidates = input.tabWishlists.filter { $0.id != input.excludedWishlistId }
        return displayOrder(candidates, today: today) { $0 }.first?.id
    }

    /// Pops the topmost detail and everything above it. A detail reached from the join flow
    /// clears the whole stack so the user doesn't land back on the join screens.
    static func pathAfterClosingDetail(_ path: [Route]) -> [Route] {
        guard let index = lastDetailIndex(in: path) else { return path }
        if case .wishListDetailScreen(_, true) = path[index] { return [] }
        return Array(path[..<index])
    }

    private static func lastDetailIndex(in path: [Route]) -> Int? {
        path.lastIndex { route in
            if case .wishListDetailScreen = route { return true }
            return false
        }
    }
}
