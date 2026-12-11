import Foundation
import UIKit
import LinkPresentation
import os

/// Fetches link metadata via `LPMetadataProvider`.
///
/// Faster than `WebViewMetadataExtractor` (measured 1.5–4.2s against 9–13.5s)
/// and returns a decoded image, but `LPLinkMetadata` carries no price or
/// description, so `ProductMetadataService` still falls back to the WebView
/// extractor when this yields too little.
@MainActor
final class LinkPresentationMetadataExtractor: MetadataExtracting {

    /// Measured worst case was 4.2s; 10s leaves headroom without making a
    /// failing link block the UI for the 30s default.
    private let timeout: TimeInterval = 10

    /// `LPMetadataProvider.timeout` bounds only the metadata fetch, and
    /// `NSItemProvider.loadObject` has no timeout of its own, so a stalled image
    /// transfer would otherwise hang the whole extraction.
    private static let imageLoadTimeout: TimeInterval = 5

    func extract(from url: URL) async throws -> ProductMetadata {
        let linkMetadata = try await fetchLinkMetadata(for: url)
        let image = await Self.loadImage(from: linkMetadata.imageProvider)

        return try LinkPresentationMetadataMapper.map(
            linkMetadata,
            requestedURL: url,
            image: image
        )
    }

    /// For the share extension: `localImage` stays nil and the image comes back as a JPEG of at most
    /// `maxPixel` on the long side, built from the provider's encoded bytes. A full-size `UIImage` of a
    /// large product photo is enough to push the extension past its ~120 MB memory limit.
    func extractWithThumbnail(
        from url: URL,
        maxPixel: Int,
        quality: Double
    ) async throws -> (metadata: ProductMetadata, thumbnailJPEG: Data?) {
        let linkMetadata = try await fetchLinkMetadata(for: url)
        let metadata = try LinkPresentationMetadataMapper.map(linkMetadata, requestedURL: url, image: nil)
        guard let imageProvider = linkMetadata.imageProvider else { return (metadata, nil) }
        let thumbnail = await ImageDownsampler.jpeg(from: imageProvider, maxPixel: maxPixel, quality: quality)
        return (metadata, thumbnail)
    }

    private func fetchLinkMetadata(for url: URL) async throws -> LPLinkMetadata {
        // LPMetadataProvider is single-use, so this is created per extraction.
        let provider = LPMetadataProvider()
        provider.timeout = timeout
        return try await provider.startFetchingMetadata(for: url)
    }

    private static func loadImage(from provider: NSItemProvider?) async -> UIImage? {
        guard let provider, provider.canLoadObject(ofClass: UIImage.self) else { return nil }

        // The completion handler runs on an arbitrary queue and the deadline fires
        // on another, so the guard against a double resume has to be thread-safe.
        let hasResumed = OSAllocatedUnfairLock(initialState: false)

        return await withCheckedContinuation { continuation in
            @Sendable func resumeOnce(with image: UIImage?) {
                let alreadyResumed = hasResumed.withLock { resumed -> Bool in
                    defer { resumed = true }
                    return resumed
                }
                guard !alreadyResumed else { return }
                continuation.resume(returning: image)
            }

            let progress = provider.loadObject(ofClass: UIImage.self) { object, _ in
                resumeOnce(with: object as? UIImage)
            }

            Task {
                try? await Task.sleep(nanoseconds: UInt64(imageLoadTimeout * 1_000_000_000))
                // Stop the transfer too, so a stalled load doesn't keep decoding after we gave up.
                progress.cancel()
                resumeOnce(with: nil)
            }
        }
    }
}
