//
//  MosaicSlotsTests.swift
//  WishieTests
//

import Testing
@testable import Wishie

struct MosaicSlotsTests {
    private func item(_ id: Int) -> WidgetItem {
        WidgetItem(id: "i\(id)", name: "Item \(id)", isMostDesired: false, imageURL: nil, imageFile: nil)
    }

    private func items(_ count: Int) -> [WidgetItem] { (0..<count).map(item) }

    @Test(arguments: [3, 4, 5])
    func overflowWithEmptyItemsStillFillsCapacity(capacity: Int) {
        let slots = MosaicSlots.make(items: [], itemCount: 9, capacity: capacity)
        #expect(slots.count == capacity)
        #expect(slots.last == .more(9))
        #expect(slots.dropLast().allSatisfy { $0 == .empty })
    }

    @Test
    func overflowShowsItemsThenRemainingCount() {
        let slots = MosaicSlots.make(items: items(5), itemCount: 9, capacity: 4)
        #expect(slots == [.item(item(0)), .item(item(1)), .item(item(2)), .more(6)])
    }

    @Test
    func exactFitHasNoMoreTile() {
        let slots = MosaicSlots.make(items: items(4), itemCount: 4, capacity: 4)
        #expect(slots == items(4).map(MosaicSlot.item))
    }

    @Test
    func fewerItemsPadWithEmpty() {
        let slots = MosaicSlots.make(items: items(2), itemCount: 2, capacity: 5)
        #expect(slots == [.item(item(0)), .item(item(1)), .empty, .empty, .empty])
    }

    @Test
    func zeroItemCountIsAllEmpty() {
        #expect(MosaicSlots.make(items: [], itemCount: 0, capacity: 3) == [.empty, .empty, .empty])
    }

    @Test
    func moreCountNeverNegative() {
        let slots = MosaicSlots.make(items: items(5), itemCount: 5, capacity: 3)
        #expect(slots == [.item(item(0)), .item(item(1)), .more(3)])
    }
}
