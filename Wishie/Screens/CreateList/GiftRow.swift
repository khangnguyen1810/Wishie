//
//  GiftRow.swift
//  Wishie
//

import SwiftUI

/// One gift in the Create "Your gifts" list: thumbnail, name, price · shop, and the top-wish star.
/// Tapping the row edits the gift; the star is its own 44pt button.
struct GiftRow: View {
    let item: WishlistItem
    let theme: GradientTheme
    let onEdit: () -> Void
    let onToggleTopWish: () -> Void
    @ScaledMetric(relativeTo: .body) private var starSize: CGFloat = 36

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onEdit) {
                HStack(spacing: 12) {
                    GiftThumbnail(item: item, theme: theme)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name.isEmpty ? "Untitled gift" : item.name)
                            .font(.wishies(.bold, 15))
                            .foregroundStyle(Color.obInk)
                            .lineLimit(1)
                        Text(GiftCaption.text(price: item.price, link: item.itemLink))
                            .font(.wishies(.bold, 13))
                            .foregroundStyle(HomePalette.mutedText)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Edit gift")

            Button(action: onToggleTopWish) {
                Image(systemName: item.isMostDesired ? "star.fill" : "star")
                    .font(.wishiesSymbol(18, weight: .bold))
                    .foregroundStyle(item.isMostDesired ? Color.obInk : HomePalette.barStrong)
                    .frame(width: starSize, height: starSize)
                    .background {
                        if item.isMostDesired {
                            Circle().fill(HomePalette.topWish)
                        }
                    }
                    .frame(width: max(44, starSize), height: max(44, starSize))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.isMostDesired ? "Top wish" : "Mark as top wish")
            .accessibilityAddTraits(item.isMostDesired ? .isSelected : [])
            .sensoryFeedback(.selection, trigger: item.isMostDesired)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.wishieWhite))
        .overlay(alignment: .topLeading) {
            if item.isMostDesired {
                TopWishBadge()
                    .offset(x: 12, y: -8)
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, item.isMostDesired ? 8 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: item.isMostDesired)
    }
}

/// 64pt gift photo; without one, the theme's pale tile with a gift glyph.
struct GiftThumbnail: View {
    let item: WishlistItem
    let theme: GradientTheme
    var size: CGFloat = 64

    private var hasImage: Bool { item.localImage != nil || !(item.image ?? "").isEmpty }

    var body: some View {
        ZStack {
            Color(hex: theme.tile)
            if hasImage {
                WishieProductImage(localImage: item.localImage, url: item.image, placeholderSize: size * 0.4)
            } else {
                Image(systemName: "gift")
                    .font(.wishiesSymbol(size * 0.38, weight: .light))
                    .foregroundStyle(Color.obInk)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        // The tile is fixed, so the glyph stops growing before it would fill it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }
}

/// The Home "Top wish" capsule.
struct TopWishBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
                .font(.wishiesSymbol(9, weight: .bold))
            Text("Top wish")
                .font(.wishies(.bold, 11))
        }
        .foregroundStyle(Color.obInk)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .frame(minHeight: 20)
        .background(Capsule().fill(HomePalette.topWish))
    }
}

/// Placeholder row while a pasted link is being read: shimmers between the two pale tones.
struct GiftSkeletonRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBright = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 8) {
                Capsule().frame(width: 160, height: 14)
                Capsule().frame(width: 100, height: 11)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(isBright ? HomePalette.emptyTile : HomePalette.track)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.wishieWhite))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                isBright = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reading the product link")
    }
}

#Preview {
    VStack(spacing: 10) {
        GiftRow(
            item: WishlistItem(name: "Nintendo Switch 2", isMostDesired: true, itemLink: "https://www.herogame.vn/switch", price: "đ1,390,000"),
            theme: .mint,
            onEdit: {},
            onToggleTopWish: {}
        )
        GiftRow(item: WishlistItem(name: "Kindle Paperwhite"), theme: .mint, onEdit: {}, onToggleTopWish: {})
        GiftSkeletonRow()
    }
    .padding(20)
    .background(Color.obScreenBg)
}
