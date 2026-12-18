//
//  WishlistDetailWideBody.swift
//  Wishie
//

import SwiftUI

/// The wishlist detail on iPad (`column` and `split`): header, content sheet and add button.
/// Sheets and dialogs stay on `WishlistDetailView` so they survive switching to the phone body.
struct WishlistDetailWideBody: View {
    let wishlist: WishlistModel
    let summary: WishlistDetailSummary
    let mostDesiredItem: WishlistItem?
    let isOwner: Bool
    let showsBackButton: Bool
    let addButtonNamespace: Namespace.ID
    let titleFocus: AccessibilityFocusState<Bool>.Binding
    let onBack: () -> Void
    /// `nil` hides the Edit button, for hosts that cannot open the edit screen.
    let onEdit: (() -> Void)?
    let onShare: () -> Void
    let onAdd: () -> Void
    let onSelectItem: (WishlistItem) -> Void

    @Environment(\.windowLayoutMode) private var layoutMode
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                WishlistDetailWideHeader(
                    title: wishlist.name,
                    summary: summary,
                    theme: wishlist.theme,
                    showsBackButton: showsBackButton,
                    showsEdit: isOwner && onEdit != nil,
                    titleFocus: titleFocus,
                    onBack: onBack,
                    onEdit: { onEdit?() },
                    onShare: onShare
                )
                contentSheet
            }
        }
        // Overscrolling past the bottom shows the sheet colour, not white.
        .background(Color.obScreenBg)
        .overlay(alignment: .bottomTrailing) {
            if isOwner { addButton }
        }
    }

    // MARK: - Content sheet

    private var contentSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            topPickAndFriends
            itemsSection
        }
        .frame(maxWidth: layoutMode == .column ? WishlistDetailLayout.contentMaxWidth : .infinity)
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
        .padding(.horizontal, 32)
        .padding(.bottom, 120)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                .fill(Color.obScreenBg)
        )
        .padding(.top, -32)
    }

    // MARK: - Top pick and friends

    @ViewBuilder
    private var topPickAndFriends: some View {
        let friendsCard = WishlistFriendsCard(summary: summary, theme: wishlist.theme)
            .frame(maxWidth: .infinity, alignment: .leading)
        if let mostDesiredItem {
            let topPick = TopPickCard(item: mostDesiredItem) { onSelectItem(mostDesiredItem) }
                .equatable()
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 16) {
                    topPick
                    friendsCard
                }
            } else {
                TopPickRowLayout(spacing: 16, leadingShare: 1.4) {
                    topPick
                    friendsCard
                }
            }
        } else {
            friendsCard
        }
    }

    // MARK: - Items

    private var itemsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("All wishes · \(wishlist.items.count)")
                .font(.wishies(.bold, 17))
                .foregroundStyle(Color.obInk)
                .accessibilityAddTraits(.isHeader)
            if wishlist.items.isEmpty {
                emptyState
            } else {
                itemGrid
            }
        }
    }

    private var itemGrid: some View {
        let columnCount = WishlistDetailLayout.itemColumnCount(
            mode: layoutMode,
            isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
        )
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: columnCount)
        return LazyVGrid(columns: columns, spacing: 14) {
            ForEach(wishlist.items, id: \.self) { item in
                Button {
                    onSelectItem(item)
                } label: {
                    WishItemCard(item: item, theme: wishlist.theme)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image("gift_img")
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .accessibilityHidden(true)
            Text(isOwner ? "No wishes yet. Tap + to add the first one." : "No wishes yet.")
                .font(.wishies(.medium, 15))
                .foregroundStyle(Color.darkGrey)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    // MARK: - Add button

    private var addButton: some View {
        Button(action: onAdd) {
            Image(systemName: "plus")
                .font(.wishiesSymbol(24, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Circle().fill(Color.obInk))
                .matchedTransitionSource(id: "addButton", in: addButtonNamespace)
        }
        .buttonStyle(.plain)
        .shadow(color: .obInk.opacity(0.25), radius: 10, y: 8)
        .padding(.trailing, 32)
        .padding(.bottom, 28)
        .accessibilityLabel("Add a wish")
    }
}

/// Lays out Top pick and the friends card side by side, splitting the width by `leadingShare` : 1.
/// `TopPickCard` fills whatever width it is offered, so an `HStack` alone can't hold the ratio.
private struct TopPickRowLayout: Layout {
    let spacing: CGFloat
    let leadingShare: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.reduce(spacing) { $0 + $1.sizeThatFits(.unspecified).width }
        let widths = columnWidths(totalWidth: width, count: subviews.count)
        let height = zip(subviews, widths)
            .map { subview, width in subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
            .max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = columnWidths(totalWidth: bounds.width, count: subviews.count)
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(
                at: CGPoint(x: x, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: width, height: nil)
            )
            x += width + spacing
        }
    }

    /// The first view takes `leadingShare` parts and every other view one part.
    private func columnWidths(totalWidth: CGFloat, count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        let available = max(totalWidth - spacing * CGFloat(count - 1), 0)
        let parts = leadingShare + CGFloat(count - 1)
        return (0..<count).map { index in
            available * (index == 0 ? leadingShare : 1) / parts
        }
    }
}

#if DEBUG
private struct WideBodyPreviewHost: View {
    var asMember = false
    var hasItems = true
    @Namespace private var namespace
    @AccessibilityFocusState private var focus: Bool

    var body: some View {
        let items = hasItems ? [
            WishlistItem(name: "Blush Duo", isMostDesired: true, price: "$32"),
            WishlistItem(name: "Lego Botanical Orchid", isPicked: true, price: "$49.99"),
            WishlistItem(name: "Ceramic mug", price: "$12"),
            WishlistItem(name: "Scented candle"),
            WishlistItem(name: "A very long gift name that keeps going well past two lines of text", price: "$5"),
            WishlistItem(name: "Wool scarf", price: "$40")
        ] : []
        let wishlist = WishlistModel(
            name: "Noel 2027",
            description: "Noel celebration",
            items: items,
            userCreateId: "owner",
            members: asMember
                ? ["owner": .owner, "me": .member, "mia": .member]
                : ["owner": .owner, "mia": .member, "leo": .member],
            memberProfiles: [
                "mia": UserModel(dictionary: ["firstName": "Mia"]),
                "leo": UserModel(dictionary: ["firstName": "Leo"])
            ]
        )
        WishlistDetailWideBody(
            wishlist: wishlist,
            summary: WishlistDetailSummary(wishlist: wishlist, ownerName: "Khang", currentUserId: asMember ? "me" : "owner"),
            mostDesiredItem: items.first(where: \.isMostDesired),
            isOwner: !asMember,
            showsBackButton: false,
            addButtonNamespace: namespace,
            titleFocus: $focus,
            onBack: {},
            onEdit: {},
            onShare: {},
            onAdd: {},
            onSelectItem: { _ in }
        )
    }
}

#Preview("Owner, split pane", traits: .fixedLayout(width: 854, height: 834)) {
    WideBodyPreviewHost()
        .environment(\.windowLayoutMode, .split)
}

#Preview("Member, split pane", traits: .fixedLayout(width: 854, height: 834)) {
    WideBodyPreviewHost(asMember: true)
        .environment(\.windowLayoutMode, .split)
}

#Preview("Owner, column, no items", traits: .fixedLayout(width: 720, height: 1194)) {
    WideBodyPreviewHost(hasItems: false)
        .environment(\.windowLayoutMode, .column)
}

#Preview("Member, column", traits: .fixedLayout(width: 720, height: 1194)) {
    WideBodyPreviewHost(asMember: true)
        .environment(\.windowLayoutMode, .column)
}

#Preview("Owner, accessibility size", traits: .fixedLayout(width: 854, height: 834)) {
    WideBodyPreviewHost()
        .environment(\.windowLayoutMode, .split)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
