//
//  PhotoCropStateTests.swift
//  WishieTests
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import CoreGraphics
import Testing
@testable import Wishie

struct PhotoCropStateTests {
    private static let imageSizes = [
        CGSize(width: 4000, height: 3000),
        CGSize(width: 3000, height: 4000),
        CGSize(width: 1000, height: 1000),
        CGSize(width: 5000, height: 400)
    ]

    /// How far the photo reaches past each frame edge; negative means a visible gap.
    private func smallestOverhang(_ state: PhotoCropState) -> CGFloat {
        let isSideways = state.quarterTurns % 2 != 0
        let width = (isSideways ? state.imageSize.height : state.imageSize.width) * state.scale
        let height = (isSideways ? state.imageSize.width : state.imageSize.height) * state.scale
        let horizontal = (width - 1) / 2 - abs(state.offset.width)
        let vertical = (height - 1 / state.frameRatio) / 2 - abs(state.offset.height)
        return min(horizontal, vertical)
    }

    @Test(arguments: imageSizes, [CGFloat(1), CGFloat(4) / 3])
    func photoAlwaysCoversTheFrame(imageSize: CGSize, ratio: CGFloat) {
        var state = PhotoCropState(imageSize: imageSize, frameRatio: ratio)
        for _ in 0..<4 {
            #expect(smallestOverhang(state) > -0.0001)
            state.setZoom(2)
            state.move(by: CGSize(width: 50, height: -50))
            #expect(smallestOverhang(state) > -0.0001)
            state.setZoom(1)
            #expect(smallestOverhang(state) > -0.0001)
            state.rotate()
        }
    }

    @Test func zoomStaysBetweenOneAndThree() {
        var state = PhotoCropState(imageSize: CGSize(width: 400, height: 300), frameRatio: 1)
        state.setZoom(0.2)
        #expect(state.zoom == 1)
        state.setZoom(9)
        #expect(state.zoom == 3)
    }

    @Test func fourRotationsReturnToTheStart() {
        var state = PhotoCropState(imageSize: CGSize(width: 1000, height: 1000), frameRatio: 1)
        state.setZoom(2)
        state.move(by: CGSize(width: 0.2, height: 0.1))
        let start = state
        state.rotate()
        #expect(state.offset == CGSize(width: 0.1, height: -0.2))
        for _ in 0..<3 { state.rotate() }
        #expect(state.offset == start.offset)
        #expect(state.quarterTurns % 4 == 0)
    }

    @Test func flippingTwiceReturnsToTheStart() {
        var state = PhotoCropState(imageSize: CGSize(width: 400, height: 300), frameRatio: 1)
        state.move(by: CGSize(width: 0.1, height: 0))
        let start = state
        state.flip()
        #expect(state.offset.width == -start.offset.width)
        #expect(state.isFlipped)
        state.flip()
        #expect(state == start)
    }

    @Test func resetClearsEveryEdit() {
        let start = PhotoCropState(imageSize: CGSize(width: 400, height: 300), frameRatio: 1)
        var state = start
        state.setZoom(2)
        state.move(by: CGSize(width: 0.1, height: 0.1))
        state.rotate()
        state.flip()
        state.reset()
        #expect(state == start)
    }
}
