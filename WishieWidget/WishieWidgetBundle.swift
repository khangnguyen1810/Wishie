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
            WishMoodboardPlaceholderView(entry: entry)
        }
        .configurationDisplayName("Wish Moodboard")
        .description("Your next wishlist at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

/// Temporary until the moodboard layouts land.
private struct WishMoodboardPlaceholderView: View {
    let entry: WishMoodboardEntry

    var body: some View {
        Text(title)
            .font(.wishiesDisplay(.bold, 16))
            .foregroundStyle(Color.obInk)
            .containerBackground(Color.obScreenBg, for: .widget)
    }

    private var title: String {
        switch entry.content {
        case .signedOut: return "Sign in to see your wishlists"
        case .noLists: return "Make your first wishlist"
        case .wishlist(let list, _): return list.name
        }
    }
}

#Preview(as: .systemSmall) {
    WishMoodboardWidget()
} timeline: {
    WishMoodboardEntry.sample(now: .now)
    WishMoodboardEntry(date: .now, content: .signedOut)
}
