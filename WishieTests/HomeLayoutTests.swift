//
//  HomeLayoutTests.swift
//  WishieTests
//

import Testing
import SwiftUI
@testable import Wishie

struct HomeLayoutTests {
    @Test(arguments: [
        (0, -1.0), (1, 1.0), (2, 0.8), (3, -0.8), (4, -1.0), (5, 1.0),
    ] as [(Int, Double)])
    func gridTiltRepeatsEveryFourCards(index: Int, degrees: Double) {
        #expect(HomeLayout.gridTilt(at: index) == .degrees(degrees))
    }
}
