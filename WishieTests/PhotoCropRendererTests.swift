//
//  PhotoCropRendererTests.swift
//  WishieTests
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import Testing
import UIKit
@testable import Wishie

struct PhotoCropRendererTests {
    private enum Corner { case topLeft, topRight, bottomLeft, bottomRight }

    /// Red top-left, green top-right, blue bottom-left, black bottom-right.
    private func quadrants(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            let colors: [(UIColor, CGFloat, CGFloat)] = [(.red, 0, 0), (.green, 1, 0), (.blue, 0, 1), (.black, 1, 1)]
            for (color, column, row) in colors {
                color.setFill()
                context.fill(CGRect(x: column * width / 2, y: row * height / 2, width: width / 2, height: height / 2))
            }
        }
    }

    private func color(of image: UIImage, at corner: Corner) throws -> [Int] {
        let cgImage = try #require(image.cgImage)
        let (width, height) = (cgImage.width, cgImage.height)
        let x = corner == .topLeft || corner == .bottomLeft ? width / 8 : width * 7 / 8
        let y = corner == .topLeft || corner == .topRight ? height / 8 : height * 7 / 8
        let pixel = try #require(cgImage.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try #require(CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return bytes.prefix(3).map { $0 > 127 ? 1 : 0 }
    }

    private let red = [1, 0, 0]
    private let green = [0, 1, 0]
    private let blue = [0, 0, 1]

    @Test func outputIsCappedAndKeepsTheFrameRatio() async {
        let state = PhotoCropState(imageSize: CGSize(width: 3000, height: 3000), frameRatio: 4 / 3)
        let output = await PhotoCropRenderer.render(quadrants(width: 3000, height: 3000), state: state, maxWidth: 1600)
        #expect(output.size == CGSize(width: 1600, height: 1200))
        #expect(output.scale == 1)
    }

    @Test func smallPhotosAreNotUpscaled() async {
        var state = PhotoCropState(imageSize: CGSize(width: 400, height: 400), frameRatio: 1)
        state.setZoom(2)
        let output = await PhotoCropRenderer.render(quadrants(width: 400, height: 400), state: state, maxWidth: 1024)
        #expect(output.size == CGSize(width: 200, height: 200))
    }

    @Test func rotateTurnsCounterclockwise() async throws {
        var state = PhotoCropState(imageSize: CGSize(width: 400, height: 400), frameRatio: 1)
        state.rotate()
        let output = await PhotoCropRenderer.render(quadrants(width: 400, height: 400), state: state, maxWidth: 400)
        #expect(try color(of: output, at: .bottomLeft) == red)
        #expect(try color(of: output, at: .topLeft) == green)
    }

    @Test func rotateStillTurnsCounterclockwiseOnceFlipped() async throws {
        var state = PhotoCropState(imageSize: CGSize(width: 400, height: 400), frameRatio: 1)
        state.flip()
        state.rotate()
        let output = await PhotoCropRenderer.render(quadrants(width: 400, height: 400), state: state, maxWidth: 400)
        // Flipped: green, red over black, blue. Then a counterclockwise turn brings red to the top left.
        #expect(try color(of: output, at: .topLeft) == red)
        #expect(try color(of: output, at: .topRight) == blue)
        #expect(try color(of: output, at: .bottomLeft) == green)
    }

    @Test func flipMirrorsWhatIsOnScreenAfterARotation() async throws {
        var state = PhotoCropState(imageSize: CGSize(width: 400, height: 400), frameRatio: 1)
        state.rotate()
        state.flip()
        let output = await PhotoCropRenderer.render(quadrants(width: 400, height: 400), state: state, maxWidth: 400)
        #expect(try color(of: output, at: .topRight) == green)
        #expect(try color(of: output, at: .bottomRight) == red)
    }

    @Test func movingRightShowsMoreOfTheLeftSide() async throws {
        var state = PhotoCropState(imageSize: CGSize(width: 800, height: 400), frameRatio: 1)
        state.move(by: CGSize(width: 1, height: 0))
        let output = await PhotoCropRenderer.render(quadrants(width: 800, height: 400), state: state, maxWidth: 400)
        #expect(try color(of: output, at: .topRight) == red)
        #expect(try color(of: output, at: .bottomRight) == blue)
    }

    @Test func transparentPhotosGetAWhiteBackground() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let clear = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: format).image { _ in }
        let state = PhotoCropState(imageSize: clear.size, frameRatio: 1)
        let output = await PhotoCropRenderer.render(clear, state: state, maxWidth: 100)
        #expect(try color(of: output, at: .topLeft) == [1, 1, 1])
    }

    @Test func decodingAppliesTheCameraOrientation() async throws {
        let cgImage = try #require(quadrants(width: 400, height: 200).cgImage)
        // `.right` is what a portrait iPhone photo carries: the pixels need a clockwise turn.
        let data = try #require(UIImage(cgImage: cgImage, scale: 1, orientation: .right).jpegData(compressionQuality: 1))
        let decoded = try #require(await PhotoCropRenderer.decode(data))
        #expect(decoded.size == CGSize(width: 200, height: 400))
        #expect(try color(of: decoded, at: .topRight) == red)
    }

    @Test func decodingShrinksLargePhotos() async throws {
        let data = try #require(quadrants(width: 4000, height: 2000).jpegData(compressionQuality: 0.5))
        let decoded = try #require(await PhotoCropRenderer.decode(data))
        #expect(decoded.size == CGSize(width: 3072, height: 1536))
    }

    @Test func unreadableDataDecodesToNothing() async {
        #expect(await PhotoCropRenderer.decode(Data("not a photo".utf8)) == nil)
    }

    @Test func preparingACameraPhotoTurnsItUprightAndShrinksIt() async throws {
        let cgImage = try #require(quadrants(width: 4000, height: 2000).cgImage)
        let prepared = await PhotoCropRenderer.prepare(UIImage(cgImage: cgImage, scale: 1, orientation: .right))
        #expect(prepared.size == CGSize(width: 1536, height: 3072))
        #expect(prepared.scale == 1)
        #expect(prepared.imageOrientation == .up)
        #expect(try color(of: prepared, at: .topRight) == red)
    }

    @Test func preparingCountsPixelsRatherThanPoints() async throws {
        let cgImage = try #require(quadrants(width: 600, height: 300).cgImage)
        let prepared = await PhotoCropRenderer.prepare(UIImage(cgImage: cgImage, scale: 3, orientation: .up))
        #expect(prepared.size == CGSize(width: 600, height: 300))
    }
}
