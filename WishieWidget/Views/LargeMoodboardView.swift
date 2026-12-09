//
//  LargeMoodboardView.swift
//  WishieWidget
//

import SwiftUI
import WidgetKit

struct LargeMoodboardView: View {
    let list: WidgetWishlist
    let upNext: [WidgetWishlist]
    let date: Date

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let presentation = WishlistPresentation(list: list, now: date)
        VStack(spacing: 8) {
            card(presentation)
            ForEach(upNext) { next in
                UpNextRow(list: next, date: date)
            }
        }
        .padding(10)
        .widgetURL(WidgetLink.wishlist(id: list.id).url)
    }

    private func card(_ presentation: WishlistPresentation) -> some View {
        VStack(spacing: 8) {
            MoodboardMosaic(list: list, palette: presentation.palette, layout: .large)
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    if let ownerLine = presentation.ownerLine {
                        Text(ownerLine)
                            .font(.wishies(.bold, 11))
                            .foregroundStyle(presentation.palette.secondaryInk)
                            .lineLimit(1)
                            .privacySensitive()
                    }
                    Text(list.name)
                        .font(.wishiesDisplay(.extraBold, 20))
                        .lineLimit(1)
                        .privacySensitive()
                    Text("\(presentation.weekdayDateText) · \(presentation.statusText)")
                        .font(.wishies(.bold, 12))
                        .foregroundStyle(presentation.palette.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .privacySensitive()
                }
                Spacer(minLength: 0)
                CountdownBlock(countdown: presentation.countdown, palette: presentation.palette, valueSize: 32, captionSize: 11)
                    .layoutPriority(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(presentation.palette.ink)
        .background(presentation.palette.soft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel(isRedacted: redactionReasons.contains(.privacy)))
    }
}

/// Compact row for another upcoming list; taps open that list.
private struct UpNextRow: View {
    let list: WidgetWishlist
    let date: Date

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let presentation = WishlistPresentation(list: list, now: date)
        Link(destination: WidgetLink.wishlist(id: list.id).url) {
            HStack(spacing: 10) {
                MiniMosaic(list: list, palette: presentation.palette)
                VStack(alignment: .leading, spacing: 1) {
                    Text(list.name)
                        .font(.wishiesDisplay(.bold, 15))
                        .lineLimit(1)
                        .privacySensitive()
                    Text("\(presentation.shortDateText) · \(presentation.statusText)")
                        .font(.wishies(.bold, 11))
                        .foregroundStyle(presentation.palette.secondaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .privacySensitive()
                }
                Spacer(minLength: 0)
                Text(presentation.countdown.short)
                    .font(.wishiesDisplay(.extraBold, 16))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .foregroundStyle(presentation.palette.ink)
            .background(presentation.palette.tile, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.accessibilityLabel(isRedacted: redactionReasons.contains(.privacy)))
    }
}

/// 44pt checkerboard of white and `soft` cells: a colour hint of the list, no gift content, so it is not privacy sensitive.
private struct MiniMosaic: View {
    let list: WidgetWishlist
    let palette: WidgetPalette

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 3) { cell(isWhite: true); cell(isWhite: false) }
            HStack(spacing: 3) { cell(isWhite: false); cell(isWhite: true) }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    private func cell(isWhite: Bool) -> some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(isWhite ? Color.wishieWhite : palette.soft)
    }
}
