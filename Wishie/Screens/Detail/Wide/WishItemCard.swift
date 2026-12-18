//
//  WishItemCard.swift
//  Wishie
//

import SwiftUI
import DotLottie
import SDWebImageSwiftUI

/// An item tile for the iPad grid. Has no tap handler: the parent wraps it in a `Button`
/// so VoiceOver reads it as one button.
struct WishItemCard: View {
    let item: WishlistItem
    let theme: GradientTheme
    let currentUserId: String?

    private var accent: Color { Color(hex: theme.secondary) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            image
            Text(item.name)
                .font(.wishies(.bold, 14))
                .foregroundStyle(Color.obInk)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            if let price = item.price, !price.isEmpty {
                Text(price)
                    .font(.wishies(.bold, 13))
                    .foregroundStyle(Color.detailPriceInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    item.isPicked ? accent : Color.detailCardBorder,
                    lineWidth: item.isPicked ? 2 : 1
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var image: some View {
        Color(hex: theme.primary).lightened(by: 0.8)
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                WebImage(url: URL(string: item.image ?? ""), content: { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }, placeholder: {
                    DotLottieAnimation(
                        fileName: "giftloading",
                        config: AnimationConfig(autoplay: true, loop: true)
                    )
                    .view()
                    .frame(width: 30, height: 30)
                })
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .topTrailing) {
                if item.isPicked { pickedBadge }
            }
    }

    private var pickedBadge: some View {
        HStack(spacing: 3) {
            Text("🎁")
                .font(.wishies(.bold, 9.5))
            Text("Picked")
                .font(.wishies(.bold, 9.5))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(accent))
        .padding(8)
    }

    private var accessibilityText: String {
        var parts = [item.name]
        if let price = item.price, !price.isEmpty { parts.append(price) }
        if item.isPicked { parts.append("picked") }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    let items = [
        WishlistItem(name: "Lego Botanical Orchid", isPicked: true, price: "$49.99"),
        WishlistItem(name: "Ceramic mug", price: "$12"),
        WishlistItem(name: "Scented candle"),
        WishlistItem(name: "A very long gift name that keeps going well past two lines of text", price: "$5")
    ]
    return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
        ForEach(items) { item in
            WishItemCard(item: item, theme: .coral, currentUserId: nil)
        }
    }
    .padding()
    .background(Color.obScreenBg)
}
