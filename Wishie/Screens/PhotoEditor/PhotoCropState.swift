//
//  PhotoCropState.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import CoreGraphics

/// Which editor a photo picker opens: a round frame for faces, a 4:3 card with previews for gifts.
enum PhotoEditorStyle: Equatable, Sendable {
    case avatar
    case gift(name: String)

    /// Width over height.
    var frameRatio: CGFloat {
        switch self {
        case .avatar: 1
        case .gift: 4 / 3
        }
    }

    var maxOutputWidth: CGFloat {
        switch self {
        case .avatar: 1024
        case .gift: 1600
        }
    }
}

/// How a photo sits in its crop frame. Lengths are in frame widths, so the canvas, the small previews
/// and the exported image all draw the same crop at their own size.
struct PhotoCropState: Equatable, Sendable {
    static let zoomRange: ClosedRange<CGFloat> = 1...3

    let imageSize: CGSize
    let frameRatio: CGFloat

    /// 1 just fills the frame.
    private(set) var zoom: CGFloat = 1
    /// From the frame's center to the photo's center.
    private(set) var offset: CGSize = .zero
    /// Clockwise, and never wrapped to 0...3, so an animated turn always takes the short way round.
    private(set) var quarterTurns = 0
    /// Applied after the rotation, so it mirrors what is on screen.
    private(set) var isFlipped = false

    init(imageSize: CGSize, frameRatio: CGFloat) {
        self.imageSize = imageSize
        self.frameRatio = frameRatio
    }

    /// Frame widths per image point.
    var scale: CGFloat {
        max(1 / turnedImageSize.width, 1 / frameRatio / turnedImageSize.height) * zoom
    }

    mutating func setZoom(_ newZoom: CGFloat) {
        let clamped = min(max(newZoom, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        // Scale the offset too, so zooming keeps whatever is in the middle of the frame there.
        let factor = clamped / zoom
        offset = CGSize(width: offset.width * factor, height: offset.height * factor)
        zoom = clamped
        clampOffset()
    }

    mutating func move(by delta: CGSize) {
        offset.width += delta.width
        offset.height += delta.height
        clampOffset()
    }

    /// A quarter turn counterclockwise on screen.
    mutating func rotate() {
        // The flip is applied after the rotation, so a mirrored photo has to turn the other way.
        quarterTurns += isFlipped ? 1 : -1
        offset = CGSize(width: offset.height, height: -offset.width)
        clampOffset()
    }

    mutating func flip() {
        isFlipped.toggle()
        offset.width = -offset.width
    }

    mutating func reset() {
        self = PhotoCropState(imageSize: imageSize, frameRatio: frameRatio)
    }

    private var turnedImageSize: CGSize {
        quarterTurns.isMultiple(of: 2) ? imageSize : CGSize(width: imageSize.height, height: imageSize.width)
    }

    private mutating func clampOffset() {
        let limitX = max(0, (turnedImageSize.width * scale - 1) / 2)
        let limitY = max(0, (turnedImageSize.height * scale - 1 / frameRatio) / 2)
        offset.width = min(max(offset.width, -limitX), limitX)
        offset.height = min(max(offset.height, -limitY), limitY)
    }
}
