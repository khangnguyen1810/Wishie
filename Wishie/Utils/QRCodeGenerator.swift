//
//  QRCodeGenerator.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 21/1/26.
//

import CoreImage
import CoreImage.CIFilterBuiltins

/// The modules of a QR code without its quiet zone, so views can draw it in any colour.
struct QRCodeMatrix: Equatable, Sendable {
    /// Width of a corner eye, in modules.
    static let eyeSize = 7

    let size: Int
    /// Row by row, from the top left.
    private let modules: [Bool]

    init?(size: Int, modules: [Bool]) {
        guard size > 2 * Self.eyeSize, modules.count == size * size else { return nil }
        self.size = size
        self.modules = modules
    }

    func isDark(row: Int, column: Int) -> Bool {
        modules[row * size + column]
    }

    /// Whether the module belongs to one of the three corner squares scanners look for.
    func isEye(row: Int, column: Int) -> Bool {
        let farEdge = size - Self.eyeSize
        return (row < Self.eyeSize && (column < Self.eyeSize || column >= farEdge))
            || (row >= farEdge && column < Self.eyeSize)
    }
}

enum QRCodeGenerator {
    static func matrix(from string: String) -> QRCodeMatrix? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"

        // One pixel per module, plus a one-module border that is dropped below.
        guard let output = filter.outputImage else { return nil }
        let width = Int(output.extent.width)
        let bytesPerRow = width * 4
        guard width > 2 else { return nil }

        var pixels = [UInt8](repeating: 0, count: bytesPerRow * width)
        CIContext().render(
            output,
            toBitmap: &pixels,
            rowBytes: bytesPerRow,
            bounds: output.extent,
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )

        var modules: [Bool] = []
        for row in 1..<(width - 1) {
            for column in 1..<(width - 1) {
                modules.append(pixels[row * bytesPerRow + column * 4] < 128)
            }
        }
        return QRCodeMatrix(size: width - 2, modules: modules)
    }
}
