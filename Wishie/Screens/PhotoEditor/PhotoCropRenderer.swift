//
//  PhotoCropRenderer.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import UIKit

/// The heavy ends of the photo editor, both off the main actor: decoding the picked photo and drawing the crop.
enum PhotoCropRenderer {
    /// Sharp enough for a 3x zoom, without holding a 48 MP bitmap in memory.
    static let maxDecodedPixel = 3072

    /// Upright (EXIF applied) and one point per pixel. `nil` when the data isn't a readable image.
    @concurrent
    static func decode(_ data: Data) async -> UIImage? {
        ImageDownsampler.image(from: data, maxPixel: maxDecodedPixel).map {
            UIImage(cgImage: $0, scale: 1, orientation: .up)
        }
    }

    /// The same for a photo that is already a `UIImage`: from the camera, a product link or the image cache.
    @concurrent
    static func prepare(_ image: UIImage) async -> UIImage {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let longSide = max(pixels.width, pixels.height)
        if longSide <= CGFloat(maxDecodedPixel), image.scale == 1, image.imageOrientation == .up { return image }

        let shrink = min(1, CGFloat(maxDecodedPixel) / longSide)
        let size = CGSize(
            width: max(1, (pixels.width * shrink).rounded()),
            height: max(1, (pixels.height * shrink).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Never larger than the photo's own pixels inside the frame.
    @concurrent
    static func render(_ image: UIImage, state: PhotoCropState, maxWidth: CGFloat) async -> UIImage {
        let width = max(1, min(maxWidth, 1 / state.scale).rounded())
        let size = CGSize(width: width, height: max(1, (width / state.frameRatio).rounded()))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            // The upload is a JPEG, which would turn transparent areas black.
            UIColor.white.setFill()
            renderer.fill(CGRect(origin: .zero, size: size))

            let context = renderer.cgContext
            context.translateBy(
                x: size.width / 2 + state.offset.width * width,
                y: size.height / 2 + state.offset.height * width
            )
            context.scaleBy(x: state.isFlipped ? -1 : 1, y: 1)
            context.rotate(by: CGFloat(state.quarterTurns) * .pi / 2)

            let drawn = CGSize(
                width: state.imageSize.width * state.scale * width,
                height: state.imageSize.height * state.scale * width
            )
            image.draw(in: CGRect(x: -drawn.width / 2, y: -drawn.height / 2, width: drawn.width, height: drawn.height))
        }
    }
}
