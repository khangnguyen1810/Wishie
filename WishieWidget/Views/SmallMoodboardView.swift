//
//  SmallMoodboardView.swift
//  WishieWidget
//

import SwiftUI
import WidgetKit

struct SmallMoodboardView: View {
    let list: WidgetWishlist
    let date: Date

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let presentation = WishlistPresentation(list: list, now: date)
        VStack(spacing: 8) {
            MoodboardMosaic(list: list, palette: presentation.palette, layout: .small)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(list.name)
                    .font(.wishiesDisplay(.bold, 14))
                    .lineLimit(1)
                    .privacySensitive()
                Spacer(minLength: 0)
                Text(presentation.countdown.short)
                    .font(.wishiesDisplay(.extraBold, 14))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
            }
            .padding(.horizontal, 2)
        }
        .padding(10)
        .foregroundStyle(presentation.palette.ink)
        .widgetURL(WidgetLink.wishlist(id: list.id).url)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel(isRedacted: redactionReasons.contains(.privacy)))
    }
}
