//
//  ImageDownsampler.swift
//  Wishie
//

import Foundation
import ImageIO
import os
import UniformTypeIdentifiers

/// Shrinks images straight from their encoded bytes with ImageIO, so the full-size bitmap is never
/// decoded: the widget (about 30 MB) and the share extension (about 120 MB) can't afford one.
enum ImageDownsampler {
    /// `NSItemProvider` has no timeout of its own, so a stalled transfer would otherwise hang the caller.
    static let providerLoadTimeout: Duration = .seconds(5)

    /// Upright (EXIF applied), with its long side at most `maxPixel`. Smaller images keep their size.
    static func image(from data: Data, maxPixel: Int) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }

        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions)
    }

    static func jpeg(from data: Data, maxPixel: Int = 200, quality: Double = 0.8) -> Data? {
        guard let image = image(from: data, maxPixel: maxPixel) else { return nil }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        let properties = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// Reads the provider's original encoded bytes (never a `UIImage`) and thumbnails them off the caller's actor.
    /// `nonsending`: `NSItemProvider` isn't `Sendable`, so it stays on the caller's actor and only the bytes move.
    nonisolated(nonsending)
    static func jpeg(
        from provider: NSItemProvider, maxPixel: Int, quality: Double, timeout: Duration = providerLoadTimeout
    ) async -> Data? {
        guard let data = await imageData(from: provider, timeout: timeout) else { return nil }
        return await thumbnail(of: data, maxPixel: maxPixel, quality: quality)
    }

    @concurrent
    private static func thumbnail(of data: Data, maxPixel: Int, quality: Double) async -> Data? {
        jpeg(from: data, maxPixel: maxPixel, quality: quality)
    }

    nonisolated(nonsending)
    private static func imageData(from provider: NSItemProvider, timeout: Duration) async -> Data? {
        guard let typeId = provider.registeredTypeIdentifiers.first(where: {
            UTType($0)?.conforms(to: .image) == true
        }) else { return nil }

        // The completion handler runs on an arbitrary queue and the deadline fires on another,
        // so the guard against a double resume has to be thread-safe.
        let hasResumed = OSAllocatedUnfairLock(initialState: false)
        return await withCheckedContinuation { continuation in
            @Sendable func resumeOnce(with data: Data?) {
                let alreadyResumed = hasResumed.withLock { resumed -> Bool in
                    defer { resumed = true }
                    return resumed
                }
                guard !alreadyResumed else { return }
                continuation.resume(returning: data)
            }

            let progress = provider.loadDataRepresentation(forTypeIdentifier: typeId) { data, _ in
                resumeOnce(with: data)
            }
            Task {
                try? await Task.sleep(for: timeout)
                // Stop the transfer too, so a stalled load doesn't keep the bytes coming after we gave up.
                progress.cancel()
                resumeOnce(with: nil)
            }
        }
    }
}
