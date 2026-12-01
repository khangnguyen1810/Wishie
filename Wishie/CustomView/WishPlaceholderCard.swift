//
//  WishPlaceholderCard.swift
//  Wishie
//

import SwiftUI

/// An empty wishlist card in the shape of a real Home card: a big white tile with the call to
/// action, two pale side tiles and grey bars standing in for the name and date.
/// Shared by the Home empty state and the empty "Add gift ideas" step of Create.
struct WishPlaceholderCard: View {
    enum Variant {
        /// Coral "+" circle, "Your first wish".
        case myList
        /// Dark QR tile and an owner line, "A friend's wishes".
        case friends
    }

    var variant: Variant = .myList
    var mosaicHeight: CGFloat = 236
    var badgeSize: CGFloat = 56

    private var isMyList: Bool { variant == .myList }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                HStack(spacing: 6) {
                    primaryTile
                    VStack(spacing: 6) {
                        paleTile {
                            Image(systemName: "gift")
                                .font(.wishiesSymbol(24, weight: .light))
                                .foregroundStyle(HomePalette.placeholderIcon)
                        }
                        paleTile { EmptyView() }
                    }
                    .frame(width: (proxy.size.width - 12) / 3)
                }
            }
            .frame(height: mosaicHeight)

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    if !isMyList {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(Color.wishieWhite)
                                .frame(width: 24, height: 24)
                                .overlay {
                                    Image(systemName: "person")
                                        .font(.wishiesSymbol(12, weight: .semibold))
                                        .foregroundStyle(HomePalette.placeholderIcon)
                                }
                            bar(HomePalette.barSoft, height: 12, fraction: 0.3)
                        }
                    }
                    bar(HomePalette.barStrong, height: 18, fraction: 0.58)
                    bar(HomePalette.barSoft, height: 12, fraction: isMyList ? 0.4 : 0.44)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                RoundedRectangle(cornerRadius: 10)
                    .fill(HomePalette.barSoft)
                    .frame(width: 44, height: 40)
            }
            .padding(EdgeInsets(top: 14, leading: 12, bottom: 10, trailing: 12))
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(HomePalette.track))
        // Decorative and fixed-size: the glyphs grow with Dynamic Type only as far as the tiles fit.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
    }

    private var primaryTile: some View {
        VStack(spacing: 10) {
            Group {
                if isMyList {
                    Image(systemName: "plus")
                        .font(.wishiesSymbol(badgeSize * 0.43, weight: .bold))
                        .foregroundStyle(Color.wishieWhite)
                        .frame(width: badgeSize, height: badgeSize)
                        .background(Circle().fill(HomePalette.accent))
                } else {
                    Image(systemName: "qrcode")
                        .font(.wishiesSymbol(badgeSize * 0.46, weight: .medium))
                        .foregroundStyle(Color.obScreenBg)
                        .frame(width: badgeSize, height: badgeSize)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.obInk))
                }
            }
            Text(isMyList ? "Your first wish" : "A friend's wishes")
                .font(.wishies(.bold, 15))
                .foregroundStyle(Color.obInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.wishieWhite))
    }

    private func paleTile<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(HomePalette.emptyTile)
            .overlay { content() }
    }

    private func bar(_ color: Color, height: CGFloat, fraction: CGFloat) -> some View {
        GeometryReader { proxy in
            Capsule()
                .fill(color)
                .frame(width: proxy.size.width * fraction)
        }
        .frame(height: height)
    }
}

#Preview {
    VStack(spacing: 20) {
        WishPlaceholderCard()
        WishPlaceholderCard(variant: .myList, mosaicHeight: 150, badgeSize: 48)
    }
    .padding(20)
    .background(Color.obScreenBg)
}
