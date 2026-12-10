//
//  WidgetEntryResolver.swift
//  Wishie
//

import Foundation

/// What a widget entry shows. Foundation-only: shared with the widget extension.
enum WidgetContent: Equatable, Sendable {
    case signedOut
    case noLists
    /// `upNext`: up to two other upcoming lists by due date (Large layout).
    case wishlist(WidgetWishlist, upNext: [WidgetWishlist])
}

/// Every decision the widget timeline makes, kept pure so it is tested from the app's test target.
enum WidgetEntryResolver {
    private static let upNextLimit = 2
    private static let midnightCount = 7

    static func resolve(
        snapshot: WidgetSnapshot?,
        accountUserId: String?,
        selectedId: String?,
        now: Date,
        calendar: Calendar
    ) -> WidgetContent {
        guard let lists = visibleLists(snapshot: snapshot, accountUserId: accountUserId) else { return .signedOut }
        guard let shown = selectedList(in: lists, id: selectedId) ?? nextUp(in: lists, now: now, calendar: calendar)
        else { return .noLists }
        return .wishlist(shown, upNext: upNext(in: lists, excluding: shown.id, now: now, calendar: calendar))
    }

    /// `now`, then the next seven local midnights so the countdown rolls over without the app.
    static func timelineDates(now: Date, calendar: Calendar) -> [Date] {
        let startOfToday = calendar.startOfDay(for: now)
        let midnights = (1...midnightCount).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: startOfToday).map { calendar.startOfDay(for: $0) }
        }
        return [now] + midnights
    }

    /// Lists offered in the widget's edit sheet: upcoming by due date, then past ones, most recent first.
    static func configurableLists(
        snapshot: WidgetSnapshot?, accountUserId: String?, now: Date, calendar: Calendar
    ) -> [WidgetWishlist] {
        let lists = visibleLists(snapshot: snapshot, accountUserId: accountUserId) ?? []
        let isUpcoming = { (list: WidgetWishlist) in WishlistRules.daysBetween(now, list.dueDate, calendar: calendar) >= 0 }
        let upcoming = lists.filter(isUpcoming).sorted { $0.dueDate < $1.dueDate }
        let past = lists.filter { !isUpcoming($0) }.sorted { $0.dueDate > $1.dueDate }
        return upcoming + past
    }

    /// Subtitle for a list in the edit sheet.
    static func ownerLabel(for list: WidgetWishlist) -> String {
        guard !list.isOwn else { return "Your list" }
        guard let owner = list.ownerFirstName, !owner.isEmpty else { return "A friend's list" }
        return "\(owner)'s list"
    }

    /// `nil` means signed out: a snapshot left over from another account (or with no active session) must never show.
    private static func visibleLists(snapshot: WidgetSnapshot?, accountUserId: String?) -> [WidgetWishlist]? {
        guard let snapshot, let accountUserId, snapshot.userId == accountUserId else { return nil }
        return snapshot.wishlists
    }

    private static func selectedList(in lists: [WidgetWishlist], id: String?) -> WidgetWishlist? {
        guard let id else { return nil }
        return lists.first { $0.id == id }
    }

    /// Same rule as Home's featured card, over own and joined lists together.
    private static func nextUp(in lists: [WidgetWishlist], now: Date, calendar: Calendar) -> WidgetWishlist? {
        WishlistRules.featuredIndex(dueDates: lists.map(\.dueDate), today: now, calendar: calendar).map { lists[$0] }
    }

    private static func upNext(
        in lists: [WidgetWishlist], excluding shownId: String, now: Date, calendar: Calendar
    ) -> [WidgetWishlist] {
        let upcoming = lists.enumerated().filter { _, list in
            list.id != shownId && WishlistRules.daysBetween(now, list.dueDate, calendar: calendar) >= 0
        }
        // Index breaks due-date ties so the order stays the snapshot's order.
        let sorted = upcoming.sorted { lhs, rhs in
            lhs.element.dueDate == rhs.element.dueDate
                ? lhs.offset < rhs.offset
                : lhs.element.dueDate < rhs.element.dueDate
        }
        return sorted.prefix(upNextLimit).map(\.element)
    }
}
