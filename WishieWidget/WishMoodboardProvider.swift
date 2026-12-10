//
//  WishMoodboardProvider.swift
//  WishieWidget
//

import Foundation
import WidgetKit

struct WishMoodboardEntry: TimelineEntry {
    let date: Date
    let content: WidgetContent
}

/// Thin adapter: reads the snapshot and lets `WidgetEntryResolver` decide every entry.
struct WishMoodboardProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WishMoodboardEntry {
        .sample(now: Date())
    }

    func snapshot(for configuration: SelectWishlistIntent, in context: Context) async -> WishMoodboardEntry {
        let now = Date()
        guard !context.isPreview else { return .sample(now: now) }
        return makeEntries(for: configuration, dates: [now]).first ?? .sample(now: now)
    }

    func timeline(for configuration: SelectWishlistIntent, in context: Context) async -> Timeline<WishMoodboardEntry> {
        let dates = WidgetEntryResolver.timelineDates(now: Date(), calendar: .current)
        return Timeline(entries: makeEntries(for: configuration, dates: dates), policy: .atEnd)
    }

    private func makeEntries(for configuration: SelectWishlistIntent, dates: [Date]) -> [WishMoodboardEntry] {
        let reader = WidgetStorage.rootDirectory().map(WidgetSnapshotReader.init(root:))
        let snapshot = reader?.snapshot()
        let accountUserId = reader?.accountUserId()
        let selectedId = configuration.wishlist?.selectedWishlistId
        return dates.map { date in
            let content = WidgetEntryResolver.resolve(
                snapshot: snapshot,
                accountUserId: accountUserId,
                selectedId: selectedId,
                now: date,
                calendar: .current
            )
            return WishMoodboardEntry(date: date, content: content)
        }
    }
}
