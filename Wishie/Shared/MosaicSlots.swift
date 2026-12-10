//
//  MosaicSlots.swift
//  Wishie
//

import Foundation

/// What one mosaic tile shows.
enum MosaicSlot: Equatable, Sendable {
    case item(WidgetItem)
    case more(Int)
    case empty
}

enum MosaicSlots {
    /// Always returns exactly `capacity` slots, so layouts can index them without bounds checks.
    /// The snapshot can disagree with itself (`itemCount` larger than `items`), so the "+N" tile
    /// is only used when the list overflows and never goes negative.
    static func make(items: [WidgetItem], itemCount: Int, capacity: Int) -> [MosaicSlot] {
        guard capacity > 0 else { return [] }
        let overflows = itemCount > capacity
        let visibleCount = overflows ? capacity - 1 : capacity
        var slots = items.prefix(visibleCount).map(MosaicSlot.item)
        let shownCount = slots.count
        // Pad before the "+N" tile so it always lands in the last position.
        slots += Array(repeating: .empty, count: visibleCount - shownCount)
        if overflows {
            slots.append(.more(max(itemCount - shownCount, 0)))
        }
        return slots
    }
}
