//
//  QRCodeGeneratorTests.swift
//  WishieTests
//

import Testing
import Foundation
@testable import Wishie

@Suite
struct QRCodeGeneratorTests {
    @Test func matrixIsSquareWithoutAQuietZone() throws {
        let matrix = try #require(QRCodeGenerator.matrix(from: "https://wishie-web.vercel.app/join/K7XQPM2Z"))

        // QR sizes are 21, 25, 29... modules; a leftover border would break the rule.
        #expect((matrix.size - 21) % 4 == 0)
        #expect(matrix.isDark(row: 0, column: 0))
        #expect(matrix.isDark(row: 0, column: matrix.size - 1))
        #expect(matrix.isDark(row: matrix.size - 1, column: 0))
    }

    @Test func eyesAreTheThreeCornersOnly() throws {
        let matrix = try #require(QRCodeGenerator.matrix(from: "https://wishie-web.vercel.app/join/K7XQPM2Z"))
        let last = matrix.size - 1

        #expect(matrix.isEye(row: 0, column: 0))
        #expect(matrix.isEye(row: 6, column: last))
        #expect(matrix.isEye(row: last, column: 6))
        #expect(!matrix.isEye(row: last, column: last))
        #expect(!matrix.isEye(row: 7, column: 0))
    }
}
