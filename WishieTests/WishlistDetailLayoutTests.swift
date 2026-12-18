//
//  WishlistDetailLayoutTests.swift
//  WishieTests
//

import Testing
@testable import Wishie

struct WishlistDetailLayoutTests {
    @Test(arguments: [
        (WindowLayoutMode.phone, false, 2),
        (WindowLayoutMode.phone, true, 2),
        (WindowLayoutMode.column, false, 3),
        (WindowLayoutMode.column, true, 2),
        (WindowLayoutMode.split, false, 4),
        (WindowLayoutMode.split, true, 2)
    ])
    func itemColumnCount(mode: WindowLayoutMode, isAccessibilitySize: Bool, expected: Int) {
        #expect(WishlistDetailLayout.itemColumnCount(mode: mode, isAccessibilitySize: isAccessibilitySize) == expected)
    }
}
