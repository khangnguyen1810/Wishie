//
//  AuthLayoutTests.swift
//  WishieTests
//

import Testing
import CoreGraphics
@testable import Wishie

struct AuthLayoutTests {
    @Test(arguments: [
        (0, AuthLayoutMode.phone), (402, .phone), (599, .phone),
        (600, .column), (834, .column), (999, .column),
        (1000, .split), (1194, .split),
    ] as [(CGFloat, AuthLayoutMode)])
    func modeDependsOnWidth(width: CGFloat, expected: AuthLayoutMode) {
        #expect(AuthLayout.mode(for: width) == expected)
    }
}
