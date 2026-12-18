//
//  WishlistDetailWideHeader.swift
//  Wishie
//

import SwiftUI

/// The header of the iPad wishlist detail: action buttons, title, byline and stat tiles.
struct WishlistDetailWideHeader: View {
    /// How wide the title block asks to be beside the stat tiles. `ViewThatFits` compares ideal
    /// widths, so without a cap any long name or description would push the tiles below the title.
    private static let titleBlockIdealWidth: CGFloat = 280
    /// Height of the collapsed, tappable byline (its 44pt tap target).
    private static let collapsedBylineHeight: CGFloat = 44

    let title: String
    let summary: WishlistDetailSummary
    let theme: GradientTheme
    let showsBackButton: Bool
    let showsEdit: Bool
    let titleFocus: AccessibilityFocusState<Bool>.Binding
    let onBack: () -> Void
    let onEdit: () -> Void
    let onShare: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isBylineExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            buttonRow
            titleAndStats
        }
        .padding(.top, 22)
        .padding(.horizontal, 32)
        .padding(.bottom, 56)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottom) {
            // Reaches far above the header so overscrolling at the top shows the theme colour,
            // not the cream behind the scroll view. A background never affects layout.
            Color(hex: theme.primary).lightened(by: 0.45)
                .padding(.top, -1000)
                .ignoresSafeArea(edges: .top)
        }
        // Spoken order: back, title, byline, stats, then Edit and Share QR (see `sortPriority`).
        .accessibilityElement(children: .contain)
        // A new list must not inherit the previous list's expanded byline.
        .onChange(of: summary.bylineText) { _, _ in isBylineExpanded = false }
    }

    // MARK: - Buttons

    private var buttonRow: some View {
        HStack(spacing: 10) {
            if showsBackButton {
                backButton
            }
            Spacer(minLength: 0)
            if showsEdit {
                pill(icon: "pen", text: "Edit", foreground: Color.obInk, fill: Color.white.opacity(0.7), action: onEdit)
            }
            pill(icon: "qr_icon", text: "Share QR", foreground: .white, fill: Color.obInk, action: onShare)
        }
        .clearingWindowControls()
    }

    private var backButton: some View {
        Button(action: onBack) {
            Circle()
                .fill(Color(hex: theme.secondary))
                .frame(width: 40, height: 40)
                .overlay {
                    Image("back_icon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 17)
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
        .accessibilitySortPriority(SortPriority.back)
    }

    private func pill(icon: String, text: String, foreground: Color, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(icon)
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                Text(text)
                    .font(.wishies(.bold, 15))
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(Capsule().fill(fill))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Title and stats

    @ViewBuilder
    private var titleAndStats: some View {
        if dynamicTypeSize.isAccessibilitySize {
            stackedLayout
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .tilesBottom, spacing: 24) {
                    titleBlock
                        .frame(minWidth: 0, idealWidth: Self.titleBlockIdealWidth, maxWidth: .infinity, alignment: .leading)
                    statTiles
                }
                stackedLayout
            }
        }
    }

    private var stackedLayout: some View {
        VStack(alignment: .leading, spacing: 14) {
            titleBlock
            statTiles
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.wishiesDisplay(.extraBold, 40))
                .foregroundStyle(Color.obInk)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(titleFocus)
                .accessibilitySortPriority(SortPriority.content)
            if !summary.bylineText.isEmpty {
                byline
                    .accessibilitySortPriority(SortPriority.content)
                    // Tiles line up with the collapsed byline, so expanding it grows downward
                    // without moving them.
                    .alignmentGuide(.tilesBottom) { d in d[.top] + min(d.height, Self.collapsedBylineHeight) }
            }
        }
    }

    @ViewBuilder
    private var byline: some View {
        if isBylineExpanded {
            bylineButton(isExpanded: true)
        } else {
            // Only the one-line form fits when the text isn't truncated; otherwise fall back to the tappable form.
            ViewThatFits(in: .horizontal) {
                bylineText.lineLimit(1).fixedSize(horizontal: true, vertical: false)
                bylineButton(isExpanded: false)
            }
        }
    }

    private var bylineText: Text {
        Text(summary.bylineText)
            .font(.wishies(.medium, 15))
            .foregroundStyle(Color.obInk)
    }

    private func bylineButton(isExpanded: Bool) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { isBylineExpanded.toggle() }
        } label: {
            bylineText
                .lineLimit(isExpanded ? nil : 1)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(isExpanded ? "Shows less" : "Shows the full description")
    }

    private var statTiles: some View {
        HStack(spacing: 10) {
            WishlistStatTile(value: "\(summary.itemCount)", label: summary.itemsLabel)
            WishlistStatTile(value: summary.pickedText, label: "picked")
            WishlistStatTile(value: summary.dueText, label: "due date")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.accessibilitySummary)
        .accessibilitySortPriority(SortPriority.content)
    }

    /// Higher is read first; Edit and Share QR keep the default 0 and come last.
    private enum SortPriority {
        static let back: Double = 2
        static let content: Double = 1
    }
}

private extension VerticalAlignment {
    /// Bottom of the title block's collapsed content, which the stat tiles sit on.
    enum TilesBottom: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d[.bottom] }
    }

    static let tilesBottom = VerticalAlignment(TilesBottom.self)
}

#if DEBUG
private struct HeaderPreviewHost: View {
    let title: String
    var description: String = ""
    var asMember = false
    var showsBack = false
    @AccessibilityFocusState private var focus: Bool

    var body: some View {
        let wishlist = WishlistModel(
            name: title,
            description: description,
            items: [WishlistItem(name: "Book", isPicked: true), WishlistItem(name: "Mug"), WishlistItem(name: "Lamp")],
            userCreateId: "owner",
            members: asMember ? ["owner": .owner, "me": .member] : ["owner": .owner]
        )
        WishlistDetailWideHeader(
            title: title,
            summary: WishlistDetailSummary(wishlist: wishlist, ownerName: "Anna", currentUserId: asMember ? "me" : "owner"),
            theme: .coral,
            showsBackButton: showsBack,
            showsEdit: !asMember,
            titleFocus: $focus,
            onBack: {},
            onEdit: {},
            onShare: {}
        )
    }
}

private let previewLongDescription = "A long wish for the whole family with lots of details about sizes, colours and where to buy each thing, so nobody gets it wrong."

#Preview("Owner split, short", traits: .fixedLayout(width: 854, height: 300)) {
    HeaderPreviewHost(title: "Anna's Birthday", description: "Turning 30")
}

#Preview("Owner split, long name and description", traits: .fixedLayout(width: 854, height: 340)) {
    HeaderPreviewHost(title: "A very long birthday wishlist name for Anna", description: previewLongDescription)
}

#Preview("Split, 40-char name and 120-char description", traits: .fixedLayout(width: 854, height: 340)) {
    HeaderPreviewHost(
        title: "Anna's thirtieth birthday wishlist 2026!",
        description: "Cosy things for the new flat, books by her favourite authors, and a few small treats for our trip to Lisbon next spring."
    )
}

#Preview("Member column, back", traits: .fixedLayout(width: 720, height: 300)) {
    HeaderPreviewHost(title: "Anna's Birthday", description: previewLongDescription, asMember: true, showsBack: true)
}

#Preview("Accessibility XXL", traits: .fixedLayout(width: 854, height: 700)) {
    HeaderPreviewHost(title: "Anna's Birthday", description: "Turning 30", showsBack: true)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
