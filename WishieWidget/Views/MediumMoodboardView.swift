//
//  MediumMoodboardView.swift
//  WishieWidget
//

import SwiftUI
import WidgetKit

struct MediumMoodboardView: View {
    let list: WidgetWishlist
    let date: Date

    @Environment(\.redactionReasons) private var redactionReasons

    /// Share of the content width the mosaic takes (186 of 318 on the design canvas).
    private let mosaicShare: CGFloat = 0.585

    var body: some View {
        let presentation = WishlistPresentation(list: list, now: date)
        GeometryReader { proxy in
            HStack(spacing: 12) {
                MoodboardMosaic(list: list, palette: presentation.palette, layout: .medium)
                    .frame(width: (proxy.size.width - 20) * mosaicShare)
                details(presentation)
            }
            .padding(10)
        }
        .foregroundStyle(presentation.palette.ink)
        .widgetURL(WidgetLink.wishlist(id: list.id).url)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel(isRedacted: redactionReasons.contains(.privacy)))
    }

    private func details(_ presentation: WishlistPresentation) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            CountdownBlock(countdown: presentation.countdown, palette: presentation.palette, valueSize: 34, captionSize: 11)
            Spacer(minLength: 4)
            VStack(alignment: .leading, spacing: 1) {
                if let ownerLine = presentation.ownerLine {
                    Text(ownerLine)
                        .font(.wishies(.bold, 11))
                        .foregroundStyle(presentation.palette.secondaryInk)
                        .lineLimit(1)
                        .privacySensitive()
                }
                Text(list.name)
                    .font(.wishiesDisplay(.extraBold, 18))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .privacySensitive()
                Text("\(presentation.weekdayDateText) · \(presentation.statusText)")
                    .font(.wishies(.bold, 12))
                    .foregroundStyle(presentation.palette.secondaryInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .privacySensitive()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 4)
    }
}

/// Big counter with its caption ("12" / "days left", or "Today!" / "Past" alone). Stays visible while locked.
struct CountdownBlock: View {
    let countdown: WishCountdown
    let palette: WidgetPalette
    let valueSize: CGFloat
    let captionSize: CGFloat

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(countdown.value)
                .font(.wishiesDisplay(.extraBold, valueSize))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !countdown.caption.isEmpty {
                Text(countdown.caption)
                    .font(.wishies(.bold, captionSize))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }
        }
    }
}
