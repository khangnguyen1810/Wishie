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

extension WishMoodboardEntry {
    /// Gallery and placeholder content: a built-in list, never the user's data.
    static func sample(now: Date) -> WishMoodboardEntry {
        let dueDate = Calendar.current.date(byAdding: .day, value: 12, to: now) ?? now
        let itemNames = ["Film camera", "Silk scarf", "Vinyl record", "Plant pot", "Candle"]
        let items = itemNames.enumerated().map { index, name in
            WidgetItem(id: "sample-\(index)", name: name, isMostDesired: index == 0, imageURL: nil, imageFile: nil)
        }
        let list = WidgetWishlist(
            id: "sample",
            name: "Birthday Bash",
            dueDate: dueDate,
            theme: GradientTheme.coral.rawValue,
            isOwn: true,
            ownerFirstName: nil,
            itemCount: 9,
            pickedCount: 2,
            items: items
        )
        return WishMoodboardEntry(date: now, content: .wishlist(list, upNext: []))
    }
}
