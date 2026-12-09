//
//  MoodboardMosaic.swift
//  WishieWidget
//

import SwiftUI
import UIKit

enum MosaicLayout {
    /// 2×2.
    case small
    /// 3×2 with the top wish spanning 2×2.
    case medium
    /// 4×2 with the top wish spanning 2×2.
    case large

    /// Tiles available, including the "+N" tile.
    fileprivate var capacity: Int {
        switch self {
        case .small: return 4
        case .medium: return 3
        case .large: return 5
        }
    }
}

private struct MosaicPlacement: Identifiable {
    let id: Int
    let slot: MosaicSlot
    let column: Int
    let row: Int
    var columnSpan = 1
    var rowSpan = 1
    var isFeatured = false
}

/// Item tiles in a grid; the last tile reads "+N" when the list has more items than fit.
struct MoodboardMosaic: View {
    let list: WidgetWishlist
    let palette: WidgetPalette
    let layout: MosaicLayout

    private let gap: CGFloat = 6

    var body: some View {
        Group {
            if list.itemCount == 0 {
                EmptyGiftTile(palette: palette, glyphSize: layout == .small ? 26 : 44)
            } else {
                grid
            }
        }
        // Gift names and pictures are the surprise: hidden while the device is locked.
        .privacySensitive()
        .accessibilityHidden(true)
    }

    private var grid: some View {
        let columns = CGFloat(columnCount)
        let rows: CGFloat = 2
        return GeometryReader { proxy in
            let cellWidth = (proxy.size.width - gap * (columns - 1)) / columns
            let cellHeight = (proxy.size.height - gap * (rows - 1)) / rows
            ZStack(alignment: .topLeading) {
                ForEach(placements) { placement in
                    MosaicTile(
                        slot: placement.slot,
                        palette: palette,
                        isFeatured: placement.isFeatured,
                        isCompact: layout == .small
                    )
                    .frame(
                        width: cellWidth * CGFloat(placement.columnSpan) + gap * CGFloat(placement.columnSpan - 1),
                        height: cellHeight * CGFloat(placement.rowSpan) + gap * CGFloat(placement.rowSpan - 1)
                    )
                    .offset(
                        x: (cellWidth + gap) * CGFloat(placement.column),
                        y: (cellHeight + gap) * CGFloat(placement.row)
                    )
                }
            }
        }
    }

    private var columnCount: Int {
        switch layout {
        case .small: return 2
        case .medium: return 3
        case .large: return 4
        }
    }

    private var slots: [MosaicSlot] {
        MosaicSlots.make(items: list.items, itemCount: list.itemCount, capacity: layout.capacity)
    }

    private var placements: [MosaicPlacement] {
        let slots = slots
        switch layout {
        case .small:
            return slots.enumerated().map { index, slot in
                MosaicPlacement(id: index, slot: slot, column: index % 2, row: index / 2)
            }
        case .medium:
            return [
                MosaicPlacement(id: 0, slot: slots[0], column: 0, row: 0, columnSpan: 2, rowSpan: 2, isFeatured: true),
                MosaicPlacement(id: 1, slot: slots[1], column: 2, row: 0),
                MosaicPlacement(id: 2, slot: slots[2], column: 2, row: 1),
            ]
        case .large:
            return [
                MosaicPlacement(id: 0, slot: slots[0], column: 0, row: 0, columnSpan: 2, rowSpan: 2, isFeatured: true),
                MosaicPlacement(id: 1, slot: slots[1], column: 2, row: 0),
                MosaicPlacement(id: 2, slot: slots[2], column: 3, row: 0),
                MosaicPlacement(id: 3, slot: slots[3], column: 2, row: 1),
                MosaicPlacement(id: 4, slot: slots[4], column: 3, row: 1),
            ]
        }
    }
}

private struct MosaicTile: View {
    let slot: MosaicSlot
    let palette: WidgetPalette
    let isFeatured: Bool
    let isCompact: Bool

    private var glyphSize: CGFloat { isFeatured ? 44 : (isCompact ? 24 : 22) }

    var body: some View {
        switch slot {
        case .item(let item):
            ItemTile(item: item, palette: palette, glyphSize: glyphSize, showsTopWishBadge: isFeatured && item.isMostDesired)
        case .more(let count):
            Text("+\(count)")
                .font(.wishiesDisplay(.extraBold, isCompact ? 18 : 16))
                .foregroundStyle(palette.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        case .empty:
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.tile)
        }
    }
}

private struct ItemTile: View {
    let item: WidgetItem
    let palette: WidgetPalette
    let glyphSize: CGFloat
    let showsTopWishBadge: Bool

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .topLeading) {
                if showsTopWishBadge { TopWishBadge(palette: palette) }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let image = WidgetItemImage.load(item) {
            Color.clear.overlay {
                Image(uiImage: image).resizable().scaledToFill()
            }
        } else {
            // No picture downloaded yet: a tinted tile with a gift glyph.
            palette.tile.overlay {
                Image(systemName: "gift")
                    .font(.wishiesSymbol(glyphSize, weight: .regular))
                    .foregroundStyle(palette.ink)
            }
        }
    }
}

private struct TopWishBadge: View {
    let palette: WidgetPalette

    var body: some View {
        Text("Top wish")
            .font(.wishies(.bold, 10))
            .foregroundStyle(palette.tile)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(palette.ink, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .padding(6)
    }
}

/// A list with no items: one big tile with the gift glyph and a hint.
private struct EmptyGiftTile: View {
    let palette: WidgetPalette
    let glyphSize: CGFloat

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "gift")
                .font(.wishiesSymbol(glyphSize))
            Text("No gifts yet")
                .font(.wishies(.bold, 11))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(palette.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.tile, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Reads the pictures the app saved into the App Group. Synchronous on purpose: WidgetKit renders a snapshot once.
enum WidgetItemImage {
    private static let reader = WidgetStorage.rootDirectory().map(WidgetSnapshotReader.init(root:))

    static func load(_ item: WidgetItem) -> UIImage? {
        guard let fileName = item.imageFile, let url = reader?.imageURL(for: fileName) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}
