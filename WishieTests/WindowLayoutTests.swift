//
//  WindowLayoutTests.swift
//  WishieTests
//

import Testing
import CoreGraphics
@testable import Wishie

struct WindowLayoutTests {
    @Test(arguments: [
        (0, WindowLayoutMode.phone), (402, .phone), (599, .phone),
        (600, .column), (834, .column), (999, .column),
        (1000, .split), (1194, .split),
    ] as [(CGFloat, WindowLayoutMode)])
    func modeDependsOnWidth(width: CGFloat, expected: WindowLayoutMode) {
        #expect(WindowLayout.mode(for: width) == expected)
    }
}
