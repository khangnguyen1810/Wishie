//
//  WidgetPreviews.swift
//  WishieWidget
//

import SwiftUI
import WidgetKit

/// Own, friend's, zero items, signed out, no lists, plus every theme at least once.
private func previewEntries(now: Date = .now) -> [WishMoodboardEntry] {
    let upNext = WidgetSampleData.upNext(now: now)
    let lists: [WidgetWishlist] = [
        WidgetSampleData.list(now: now),
        WidgetSampleData.list(
            name: "Housewarming", theme: .mint, daysAhead: 30, isOwn: false, ownerFirstName: "Minh",
            itemCount: 10, pickedCount: 6, now: now
        ),
        WidgetSampleData.list(name: "Baby shower", theme: .grape, itemCount: 0, pickedCount: 0, now: now),
        WidgetSampleData.list(name: "Anniversary", theme: .gold, daysAhead: 0, itemCount: 3, pickedCount: 1, now: now),
        WidgetSampleData.list(name: "Graduation", theme: .green, daysAhead: -2, itemCount: 12, pickedCount: 12, now: now),
    ]
    let wishlists = lists.map { WishMoodboardEntry(date: now, content: .wishlist($0, upNext: upNext)) }
    return wishlists + [
        WishMoodboardEntry(date: now, content: .signedOut),
        WishMoodboardEntry(date: now, content: .noLists),
    ]
}

#Preview("Small", as: .systemSmall) {
    WishMoodboardWidget()
} timeline: {
    for entry in previewEntries() { entry }
}

#Preview("Medium", as: .systemMedium) {
    WishMoodboardWidget()
} timeline: {
    for entry in previewEntries() { entry }
}

#Preview("Large", as: .systemLarge) {
    WishMoodboardWidget()
} timeline: {
    for entry in previewEntries() { entry }
}

#Preview("Lock Screen", as: .accessoryRectangular) {
    WishMoodboardWidget()
} timeline: {
    for entry in previewEntries() { entry }
}

#Preview("Small redacted") {
    WishMoodboardFamilyView(entry: .sample(now: .now), family: .systemSmall)
        .redacted(reason: .privacy)
        .frame(width: 158, height: 158)
}

#Preview("Medium redacted") {
    WishMoodboardFamilyView(entry: .sample(now: .now), family: .systemMedium)
        .redacted(reason: .privacy)
        .frame(width: 338, height: 158)
}

#Preview("Large redacted") {
    WishMoodboardFamilyView(entry: .sample(now: .now), family: .systemLarge)
        .redacted(reason: .privacy)
        .frame(width: 338, height: 354)
}

#Preview("Lock Screen redacted") {
    WishMoodboardFamilyView(entry: .sample(now: .now), family: .accessoryRectangular)
        .redacted(reason: .privacy)
        .frame(width: 170, height: 72)
}
