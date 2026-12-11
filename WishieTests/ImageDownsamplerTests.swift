//
//  ImageDownsamplerTests.swift
//  WishieTests
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Wishie

struct ImageDownsamplerTests {
    /// A real-size product photo: decoding it to a full-size bitmap is what pushed the share extension past its memory limit.
    private static func encodedImage(width: Int, height: Int, type: UTType) throws -> Data {
        // Grayscale keeps the test's own bitmap at 48 MB instead of 192 MB.
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.setFillColor(gray: 0.6, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return output as Data
    }

    private static func pixelSize(of jpeg: Data) throws -> (width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        return (width, height)
    }

    @Test(arguments: [(8000, 6000, 600, 450), (6000, 8000, 450, 600)])
    func providerImageIsThumbnailedToTheLongSide(width: Int, height: Int, expectedWidth: Int, expectedHeight: Int) async throws {
        let data = try Self.encodedImage(width: width, height: height, type: .png)
        let provider = NSItemProvider(item: data as NSData, typeIdentifier: UTType.png.identifier)

        let jpeg = try #require(await ImageDownsampler.jpeg(from: provider, maxPixel: 600, quality: 0.8))

        let size = try Self.pixelSize(of: jpeg)
        #expect(size.width == expectedWidth)
        #expect(size.height == expectedHeight)
    }

    @Test func providerWithoutImageGivesNil() async {
        let provider = NSItemProvider(item: "not an image" as NSString, typeIdentifier: UTType.plainText.identifier)

        let jpeg = await ImageDownsampler.jpeg(from: provider, maxPixel: 600, quality: 0.8)

        #expect(jpeg == nil)
    }
}

/// A provider whose loader never answers until the test lets it, to check the timeout path.
private final class StalledLoad: @unchecked Sendable {
    // @unchecked: written once by the provider's load handler before the test reads it after the timeout.
    var completion: (@Sendable (Data?, (any Error)?) -> Void)?
    let progress = Progress(totalUnitCount: 1)
}

extension ImageDownsamplerTests {
    @Test func stalledProviderGivesNilAfterTheTimeoutAndResumesOnce() async throws {
        let stalled = StalledLoad()
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { completion in
            stalled.completion = completion
            return stalled.progress
        }

        let jpeg = await ImageDownsampler.jpeg(from: provider, maxPixel: 600, quality: 0.8, timeout: .milliseconds(100))

        #expect(jpeg == nil)
        // Giving up cancels the transfer instead of leaving it running in the background.
        #expect(stalled.progress.isCancelled)
        // The bytes arriving after the deadline must not resume the continuation a second time (a crash).
        let late = try Self.encodedImage(width: 10, height: 10, type: .png)
        stalled.completion?(late, nil)
        try await Task.sleep(for: .milliseconds(100))
    }
}
