//
//  WishMoodboardEntryView.swift
//  WishieWidget
//

import SwiftUI
import WidgetKit

/// Picks the layout for the widget family and the entry's content, and owns the container background.
struct WishMoodboardEntryView: View {
    let entry: WishMoodboardEntry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        WishMoodboardFamilyView(entry: entry, family: family)
    }
}

/// The layout for an explicit family. `widgetFamily` is read-only in the environment, so previews of
/// redacted states go through here.
struct WishMoodboardFamilyView: View {
    let entry: WishMoodboardEntry
    let family: WidgetFamily

    var body: some View {
        content
            .containerBackground(for: .widget) { background }
    }

    @ViewBuilder
    private var content: some View {
        switch entry.content {
        case .signedOut:
            SignedOutWidgetView(family: family)
        case .noLists:
            NoListsWidgetView(family: family)
        case .wishlist(let list, let upNext):
            wishlistView(list, upNext: upNext)
        }
    }

    @ViewBuilder
    private func wishlistView(_ list: WidgetWishlist, upNext: [WidgetWishlist]) -> some View {
        switch family {
        case .accessoryRectangular:
            LockRectangularView(list: list, date: entry.date)
        case .systemMedium:
            MediumMoodboardView(list: list, date: entry.date)
        case .systemLarge:
            LargeMoodboardView(list: list, upNext: upNext, date: entry.date)
        default:
            SmallMoodboardView(list: list, date: entry.date)
        }
    }

    private var background: Color {
        if family == .accessoryRectangular { return .clear }
        guard case .wishlist(let list, _) = entry.content else { return Color.obScreenBg }
        // Large sits the theme card on a white sheet; the others are the theme colour edge to edge.
        return family == .systemLarge ? Color.wishieWhite : WidgetPalette(themeRawValue: list.theme).soft
    }
}
