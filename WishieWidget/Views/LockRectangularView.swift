//
//  LockRectangularView.swift
//  WishieWidget
//

import SwiftUI
import WidgetKit

struct LockRectangularView: View {
    let list: WidgetWishlist
    let date: Date

    @Environment(\.redactionReasons) private var redactionReasons

    private var isRedacted: Bool { redactionReasons.contains(.privacy) }

    var body: some View {
        let presentation = WishlistPresentation(list: list, now: date)
        content(presentation)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(WidgetLink.wishlist(id: list.id).url)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(presentation.accessibilityLabel(isRedacted: isRedacted))
    }

    @ViewBuilder
    private func content(_ presentation: WishlistPresentation) -> some View {
        if isRedacted {
            // Locked: hide the lines instead of showing placeholder bars, so it reads as a clean mark + countdown.
            Text("Wishie · \(presentation.countdown.short)")
                .font(.wishiesDisplay(.bold, 15))
                .lineLimit(1)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(list.name)
                        .font(.wishiesDisplay(.bold, 15))
                        .lineLimit(1)
                        .privacySensitive()
                    Spacer(minLength: 0)
                    Text(presentation.countdown.short)
                        .font(.wishies(.bold, 12))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .layoutPriority(1)
                }
                ProgressView(value: presentation.pickedFraction)
                    .progressViewStyle(.linear)
                    .privacySensitive()
                Text(presentation.statusText)
                    .font(.wishies(.bold, 11))
                    .lineLimit(1)
                    .privacySensitive()
            }
        }
    }
}
