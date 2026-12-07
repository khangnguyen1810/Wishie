//
//  JoinPreviewComponents.swift
//  Wishie
//
//  Pieces of the "Friendly Invite" join preview: who invited you, which list, and its numbers.
//

import SwiftUI

// MARK: - Hero

/// Owner avatar, "Khang Nguyễn invited you" and the subtitle, read by VoiceOver as one header.
struct JoinInviteHero: View {
    let theme: GradientTheme
    let ownerInitial: String?
    let headline: String
    let subtitle: String
    let accessibilityLabel: String
    /// Drives the one-time avatar pop; the parent sets it on appear (and leaves it on under Reduce Motion).
    var hasAppeared: Bool = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            avatar
                .scaleEffect(hasAppeared ? 1 : 0.9)
                .padding(.bottom, 10)
            Text(headline)
                .font(.wishiesDisplay(.extraBold, 30, relativeTo: .largeTitle))
                .foregroundStyle(Color.obInk)
                .multilineTextAlignment(.center)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                .minimumScaleFactor(0.8)
            Text(subtitle)
                .font(.wishies(.bold, 15, relativeTo: .body))
                .foregroundStyle(HomePalette.mutedText)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .padding(.bottom, 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var avatar: some View {
        if let ownerInitial {
            Text(ownerInitial)
                .font(.wishiesDisplay(.extraBold, 30))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(Color(hex: theme.ink))
                .frame(width: 72, height: 72)
                .background(Circle().fill(Color.wishieWhite))
                // Double ring: a screen-coloured gap, then the theme colour.
                .padding(3)
                .background(Circle().fill(Color.obScreenBg))
                .padding(2)
                .background(Circle().fill(Color(hex: theme.primary)))
        } else {
            Image(systemName: "gift.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 28, height: 28)
                .foregroundStyle(Color(hex: theme.primary))
                .frame(width: 72, height: 72)
                .background(Circle().fill(Color(hex: theme.tile)))
        }
    }
}

// MARK: - Wishlist card

/// Which list and whose: mosaic, owner line and name. Numbers live in the stat tiles instead.
struct JoinPreviewCard: View {
    let theme: GradientTheme
    let name: String
    let ownerName: String?
    let ownerLine: String?
    let filledTileCount: Int
    let accessibilityLabel: String

    var body: some View {
        WishlistCompactCardShell(theme: theme) {
            WishlistCompactMosaic { index in
                if index < filledTileCount {
                    ZStack {
                        Color.wishieWhite
                        Image(systemName: "gift")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 16, height: 16)
                            .foregroundStyle(Color.obInk)
                    }
                } else {
                    Color(hex: theme.tile)
                }
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                if let ownerName, let ownerLine {
                    HStack(spacing: 7) {
                        HomeOwnerAvatar(avatarUrl: nil, fallbackName: ownerName, size: 20)
                        Text(ownerLine)
                            .font(.wishies(.bold, 12, relativeTo: .caption))
                            .lineLimit(2)
                    }
                }
                Text(name)
                    .font(.wishiesDisplay(.extraBold, 19, relativeTo: .title2))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Stat tiles

/// Gifts, countdown and due date. Three equal columns, or full-width rows at accessibility sizes.
struct JoinStatTiles: View {
    /// Stable tile identity: the labels change with the date and can repeat, so they can't be ids.
    private enum Kind: CaseIterable {
        case gifts, countdown, dueDate
    }

    let gifts: JoinStat
    let countdown: JoinStat
    let dueDate: JoinStat

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 8) {
                ForEach(Kind.allCases, id: \.self) { JoinStatTile(stat: stat($0), isRow: true) }
            }
        } else {
            HStack(spacing: 8) {
                ForEach(Kind.allCases, id: \.self) { JoinStatTile(stat: stat($0), isRow: false) }
            }
            // Equal heights when one caption wraps.
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stat(_ kind: Kind) -> JoinStat {
        switch kind {
        case .gifts: gifts
        case .countdown: countdown
        case .dueDate: dueDate
        }
    }
}

struct JoinStatTile: View {
    let stat: JoinStat
    let isRow: Bool

    var body: some View {
        Group {
            if isRow {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    value
                    caption
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
            } else {
                VStack(spacing: 0) {
                    value
                    caption
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)
            }
        }
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.wishieWhite))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stat.accessibilityLabel)
    }

    private var value: some View {
        Text(stat.value)
            .font(.wishiesDisplay(.extraBold, 22, relativeTo: .title2))
            .foregroundStyle(Color.obInk)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var caption: some View {
        Text(stat.caption)
            .font(.wishies(.bold, 12, relativeTo: .caption))
            .foregroundStyle(HomePalette.mutedText)
    }
}

// MARK: - Description

/// The owner's note in curly quotes, capped at four lines with a "Read more" toggle when it's longer.
struct JoinDescriptionBlock: View {
    let text: String

    @State private var isExpanded = false
    @State private var fullHeight: CGFloat = 0
    @State private var cappedHeight: CGFloat = 0

    private static let collapsedLineLimit = 4
    private var quoted: String { "\u{201C}\(text)\u{201D}" }
    private var isTruncatable: Bool { fullHeight > cappedHeight + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            quoteText
                .lineLimit(isExpanded ? nil : Self.collapsedLineLimit)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Two hidden copies measure the text with and without the cap, independent of
                // `isExpanded`, so the toggle stays visible after expanding.
                .background(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        measuring(lineLimit: nil) { fullHeight = $0 }
                        measuring(lineLimit: Self.collapsedLineLimit) { cappedHeight = $0 }
                    }
                    .hidden()
                    .accessibilityHidden(true)
                }
            if isTruncatable {
                Button(isExpanded ? "Show less" : "Read more") {
                    isExpanded.toggle()
                }
                .font(.wishies(.bold, 14, relativeTo: .callout))
                .foregroundStyle(Color.obInk)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(HomePalette.track))
    }

    private var quoteText: some View {
        Text(quoted)
            // Nunito SemiBold isn't bundled; Medium is the closest weight we ship.
            .font(.wishies(.medium, 15, relativeTo: .body))
            .foregroundStyle(Color.obInk)
    }

    private func measuring(lineLimit: Int?, onHeight: @escaping (CGFloat) -> Void) -> some View {
        quoteText
            .lineLimit(lineLimit)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
    }
}
