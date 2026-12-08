//
//  HomeCardSummary.swift
//  Wishie
//

import Foundation

/// Everything the Home moodboard cards show about one wishlist, derived without touching SwiftUI.
struct HomeCardSummary {
    let wishlist: WishlistModel
    let currentUserId: String?

    typealias Countdown = WishCountdown

    // MARK: - Items

    var topItem: WishlistItem? {
        wishlist.items.first(where: \.isMostDesired) ?? wishlist.items.first
    }

    var isTopItemMostDesired: Bool {
        topItem?.isMostDesired ?? false
    }

    /// Items after the top wish, in list order.
    var otherItems: [WishlistItem] {
        guard let topItem else { return [] }
        return wishlist.items.filter { $0.id != topItem.id }
    }

    /// Items the featured card's three tiles can't show, rendered as "+N" on the last tile.
    var extraCount: Int {
        max(0, wishlist.items.count - 3)
    }

    func isPickedByMe(_ item: WishlistItem) -> Bool {
        guard let currentUserId, item.isPicked else { return false }
        return item.pickedUserId == currentUserId
    }

    // MARK: - Text

    func statusText(isOwnList: Bool) -> String {
        WishlistRules.statusText(
            isOwn: isOwnList,
            itemCount: wishlist.items.count,
            pickedCount: wishlist.items.filter(\.isPicked).count
        )
    }

    /// Footer status of a list that isn't saved yet (Create preview): nobody can have picked anything.
    var draftStatusText: String {
        switch wishlist.items.count {
        case 0: return "No gifts yet"
        case 1: return "1 gift"
        case let count: return "\(count) gifts"
        }
    }

    func countdown(today: Date = Date(), calendar: Calendar = .current) -> Countdown {
        Self.countdown(to: wishlist.dueDate, today: today, calendar: calendar)
    }

    /// Countdown to any date, for screens that have a due date but no `WishlistModel` (join preview).
    static func countdown(to dueDate: Date, today: Date = Date(), calendar: Calendar = .current) -> Countdown {
        WishlistRules.countdown(to: dueDate, today: today, calendar: calendar)
    }

    static func ownerFirstName(profile: UserModel, wishlist: WishlistModel) -> String {
        profile.firstName.isEmpty ? (wishlist.ownerName ?? "") : profile.firstName
    }

    // MARK: - List-level helpers

    /// The featured card is the nearest wishlist due today or later; with nothing upcoming, the first one.
    static func splitFeatured<T>(
        _ entries: [T],
        today: Date = Date(),
        calendar: Calendar = .current,
        wishlist: (T) -> WishlistModel
    ) -> (featured: T?, rest: [T]) {
        let dueDates = entries.map { wishlist($0).dueDate }
        guard let index = WishlistRules.featuredIndex(dueDates: dueDates, today: today, calendar: calendar) else {
            return (nil, [])
        }
        var rest = entries
        let featured = rest.remove(at: index)
        return (featured, rest)
    }

    static func subtitle(
        isMyList: Bool,
        mine: [WishlistModel],
        friends: [WishlistModel],
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        if !isMyList {
            let owners = Set(friends.map(ownerId))
            if !owners.isEmpty {
                return owners.count == 1 ? "1 friend is wishing" : "\(owners.count) friends are wishing"
            }
        }
        let upcoming = mine.filter { WishlistRules.daysBetween(today, $0.dueDate, calendar: calendar) >= 0 }.count
        switch upcoming {
        case 0: return "What are you wishing for?"
        case 1: return "1 wishlist coming up"
        default: return "\(upcoming) wishlists coming up"
        }
    }

    private static func ownerId(_ wishlist: WishlistModel) -> String {
        wishlist.members.first { $0.value == .owner }?.key ?? wishlist.userCreateId
    }
}
