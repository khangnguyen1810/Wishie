//
//  WishieWidgetBundle.swift
//  WishieWidget
//

import SwiftUI
import WidgetKit

@main
struct WishieWidgetBundle: WidgetBundle {
    var body: some Widget {
        WishMoodboardWidget()
    }
}

struct WishMoodboardWidget: Widget {
    static let kind = "WishMoodboard"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: SelectWishlistIntent.self, provider: WishMoodboardProvider()) { entry in
            WishMoodboardEntryView(entry: entry)
        }
        .configurationDisplayName("Wish Moodboard")
        .description("Your next wishlist at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
        // Layouts pad themselves to match the design canvas.
        .contentMarginsDisabled()
    }
}
