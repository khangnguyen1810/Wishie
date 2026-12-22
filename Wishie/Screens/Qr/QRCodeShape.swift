//
//  QRCodeShape.swift
//  Wishie
//

import SwiftUI

/// Draws a QR code as one path: square modules, with the three corner eyes rounded.
struct QRCodeShape: Shape {
    let matrix: QRCodeMatrix
    /// Module edges snap to this grid. Between pixels, hairline gaps would show up in the code.
    let displayScale: CGFloat

    func path(in rect: CGRect) -> Path {
        let module = min(rect.width, rect.height) / CGFloat(matrix.size)

        func edge(_ index: Int) -> CGFloat {
            (CGFloat(index) * module * displayScale).rounded() / displayScale
        }
        func square(column: Int, row: Int, length: Int) -> CGRect {
            CGRect(
                x: rect.minX + edge(column),
                y: rect.minY + edge(row),
                width: edge(column + length) - edge(column),
                height: edge(row + length) - edge(row)
            )
        }

        var modules = Path()
        for row in 0..<matrix.size {
            for column in 0..<matrix.size
            where matrix.isDark(row: row, column: column) && !matrix.isEye(row: row, column: column) {
                modules.addRect(square(column: column, row: row, length: 1))
            }
        }

        let farEdge = matrix.size - QRCodeMatrix.eyeSize
        for (column, row) in [(0, 0), (farEdge, 0), (0, farEdge)] {
            let outer = Path(roundedRect: square(column: column, row: row, length: 7), cornerRadius: module * 2.2)
            let hole = Path(roundedRect: square(column: column + 1, row: row + 1, length: 5), cornerRadius: module * 1.2)
            modules.addPath(outer.subtracting(hole))
            modules.addRoundedRect(
                in: square(column: column + 2, row: row + 2, length: 3),
                cornerSize: CGSize(width: module * 0.9, height: module * 0.9)
            )
        }
        return modules
    }
}
