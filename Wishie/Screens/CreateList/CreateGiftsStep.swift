//
//  CreateGiftsStep.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 15/12/25.
//

import SwiftUI

/// Sheets the Gifts step opens. Presented by `CreateWishListScreen`: the step's views are list
/// rows, and a `.sheet` on them would be attached once per row.
enum CreateGiftSheet: Identifiable {
    case pasteLink
    case editor(WishlistItem, isNew: Bool)
    case suggestions

    var id: String {
        switch self {
        case .pasteLink: "pasteLink"
        case .editor(let item, _): "editor-\(item.id)"
        case .suggestions: "suggestions"
        }
    }
}

/// Step 2: add gifts by link, by hand or from suggestions; star the top wish.
/// Every top-level view here is one row of the step's list.
struct CreateGiftsStep: View {
    @EnvironmentObject private var viewModel: CreateWishlistViewModel
    @Binding var sheet: CreateGiftSheet?

    private var hasRows: Bool { !viewModel.items.isEmpty || viewModel.isFetchingMetadata }

    var body: some View {
        if hasRows {
            AddGiftActions(
                onPasteLink: { sheet = .pasteLink },
                onManual: { sheet = .editor(WishlistItem(), isNew: true) }
            )
            .padding(.bottom, 20)

            giftsHeader
                .padding(.bottom, 12)

            ForEach(viewModel.items) { item in
                giftRow(item)
                    .padding(.bottom, 10)
            }

            if viewModel.isFetchingMetadata {
                GiftSkeletonRow()
                    .padding(.bottom, 10)
            }

            SuggestionsEntryRow { sheet = .suggestions }
                .padding(.top, 6)
        } else {
            Button { sheet = .pasteLink } label: {
                WishPlaceholderCard(variant: .myList, mosaicHeight: 150, badgeSize: 48)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Paste a product link for your first wish")
            .padding(.bottom, 16)

            EmptyGiftActionRow(
                systemImage: "link",
                title: "Paste a product link",
                caption: "We grab the photo, name and price",
                isPrimary: true
            ) { sheet = .pasteLink }
                .padding(.bottom, 10)
            EmptyGiftActionRow(
                systemImage: "plus",
                title: "Add manually",
                caption: "Name, photo, price"
            ) { sheet = .editor(WishlistItem(), isNew: true) }
                .padding(.bottom, 10)
            EmptyGiftActionRow(
                systemImage: "sparkles",
                title: "Get gift suggestions",
                caption: "Based on your interests"
            ) { sheet = .suggestions }
        }
    }

    private var giftsHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Your gifts")
                .font(.wishies(.bold, 14))
                .foregroundStyle(Color.obInk)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Text("\(viewModel.items.count) · tap ★ for top wish")
                .font(.wishies(.bold, 13))
                .foregroundStyle(HomePalette.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func giftRow(_ item: WishlistItem) -> some View {
        GiftRow(
            item: item,
            theme: viewModel.selectedTheme,
            onEdit: { sheet = .editor(item, isNew: false) },
            onToggleTopWish: { viewModel.toggleTopWish(itemId: item.id) }
        )
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                withAnimation { viewModel.deleteGift(itemId: item.id) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            Button { sheet = .editor(item, isNew: false) } label: {
                Label("Edit", systemImage: "pencil")
            }
            Button { viewModel.toggleTopWish(itemId: item.id) } label: {
                Label(item.isMostDesired ? "Remove top wish" : "Mark as top wish",
                      systemImage: item.isMostDesired ? "star.slash" : "star")
            }
            Button(role: .destructive) {
                withAnimation { viewModel.deleteGift(itemId: item.id) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

/// "Paste a link" (coral) and "Add manually" (white) side by side; stacked at accessibility sizes.
struct AddGiftActions: View {
    @ScaledMetric(relativeTo: .body) private var iconTileSize: CGFloat = 32
    let onPasteLink: () -> Void
    let onManual: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: count)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            card(
                systemImage: "link",
                title: "Paste a link",
                caption: "Photo, name, price auto",
                isPrimary: true,
                action: onPasteLink
            )
            card(
                systemImage: "plus",
                title: "Add manually",
                caption: "Type it in",
                isPrimary: false,
                action: onManual
            )
        }
    }

    private func card(
        systemImage: String,
        title: String,
        caption: String,
        isPrimary: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: systemImage)
                    .font(.wishiesSymbol(15, weight: .bold))
                    .foregroundStyle(isPrimary ? Color.wishieWhite : HomePalette.accent)
                    .frame(width: iconTileSize, height: iconTileSize)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isPrimary ? Color.wishieWhite.opacity(0.25) : HomePalette.emptyTile)
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.wishies(.bold, 15))
                    Text(caption)
                        .font(.wishies(.medium, 12))
                        .opacity(isPrimary ? 0.9 : 1)
                        .foregroundStyle(isPrimary ? Color.wishieWhite : HomePalette.mutedText)
                }
            }
            .foregroundStyle(isPrimary ? Color.wishieWhite : Color.obInk)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isPrimary ? HomePalette.accent : Color.wishieWhite)
            )
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.borderless)
        .accessibilityElement(children: .combine)
    }
}

/// 60pt row of the empty Gifts step. The primary one is coral with white text.
struct EmptyGiftActionRow: View {
    let systemImage: String
    let title: String
    let caption: String
    var isPrimary: Bool = false
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var iconTileSize: CGFloat = 36

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.wishiesSymbol(16, weight: .bold))
                    .foregroundStyle(isPrimary ? Color.wishieWhite : HomePalette.accent)
                    .frame(width: iconTileSize, height: iconTileSize)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(isPrimary ? Color.wishieWhite.opacity(0.25) : HomePalette.emptyTile)
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.wishies(.bold, 15))
                        .foregroundStyle(isPrimary ? Color.wishieWhite : Color.obInk)
                    Text(caption)
                        .font(.wishies(.medium, 12))
                        .foregroundStyle(isPrimary ? Color.wishieWhite.opacity(0.9) : HomePalette.mutedText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.wishiesSymbol(13, weight: .bold))
                    .foregroundStyle(isPrimary ? Color.wishieWhite.opacity(0.8) : HomePalette.placeholderIcon)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 60)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isPrimary ? HomePalette.accent : Color.wishieWhite)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.borderless)
        .accessibilityElement(children: .combine)
    }
}

/// "Need ideas? Get suggestions" under the gift list.
struct SuggestionsEntryRow: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.wishiesSymbol(15, weight: .bold))
                    .foregroundStyle(HomePalette.accent)
                Text("Need ideas? Get suggestions")
                    .font(.wishies(.bold, 15))
                    .foregroundStyle(Color.obInk)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(HomePalette.track))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.borderless)
    }
}

#Preview("With gifts") {
    let viewModel = CreateWishlistViewModel()
    viewModel.items = [
        WishlistItem(name: "Nintendo Switch 2", isMostDesired: true, itemLink: "https://www.herogame.vn/switch", price: "đ1,390,000"),
        WishlistItem(name: "Kindle Paperwhite", price: "đ3,490,000"),
        WishlistItem(name: "Film camera")
    ]
    return CreateStepScaffold(headline: "Add gift ideas", subtitle: "Photos and prices help friends pick.", container: .list) {
        CreateGiftsStep(sheet: .constant(nil))
    } dock: {
        WishiePrimaryButton(title: "Next: pick a vibe") {}
    }
    .background(Color.obScreenBg)
    .environmentObject(viewModel)
}

#Preview("Empty") {
    CreateStepScaffold(headline: "Add gift ideas", subtitle: "Start with the one you want most.", container: .list) {
        CreateGiftsStep(sheet: .constant(nil))
    } dock: {
        Text("Skip, I'll add gifts later").font(.wishies(.bold, 15))
    }
    .background(Color.obScreenBg)
    .environmentObject(CreateWishlistViewModel())
}
