//
//  ShareListOptions.swift
//  Wishie
//

import Foundation

/// One row in the share extension's list picker. Foundation-only: it compiles into the share extension.
struct ShareListOption: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    /// `GradientTheme` raw value.
    let theme: String
    /// Same short countdown as the widget's compact card, e.g. "12d", "Today", "Past".
    let daysLeftText: String
}

/// What the share extension can offer, derived from the widget snapshot in the App Group.
enum ShareListState: Equatable, Sendable {
    case signedOut
    case noLists
    case ready(options: [ShareListOption], preselectedId: String)

    /// Own lists only (the snapshot already excludes archived ones): due today or later ascending,
    /// then past lists with the most recent first. Preselects `lastUsedId` when it is still offered.
    static func make(
        snapshot: WidgetSnapshot?,
        accountUserId: String?,
        lastUsedId: String?,
        now: Date,
        calendar: Calendar
    ) -> ShareListState {
        guard let snapshot, let accountUserId, snapshot.userId == accountUserId else { return .signedOut }

        let ownLists = snapshot.wishlists.filter(\.isOwn)
        let isUpcoming = { (list: WidgetWishlist) in
            WishlistRules.daysBetween(now, list.dueDate, calendar: calendar) >= 0
        }
        let upcoming = ownLists.filter(isUpcoming).sorted { $0.dueDate < $1.dueDate }
        let past = ownLists.filter { !isUpcoming($0) }.sorted { $0.dueDate > $1.dueDate }

        let options = (upcoming + past).map { list in
            ShareListOption(
                id: list.id,
                name: list.name,
                theme: list.theme,
                daysLeftText: WishlistRules.countdown(to: list.dueDate, today: now, calendar: calendar).short
            )
        }
        guard let first = options.first else { return .noLists }

        let preselectedId = options.first { $0.id == lastUsedId }?.id ?? first.id
        return .ready(options: options, preselectedId: preselectedId)
    }
}
