import Foundation

protocol ProductMetadataServiceProtocol: Sendable {
    func fetchMetadata(from urlString: String) async throws -> ProductMetadata
}

final class ProductMetadataService: ProductMetadataServiceProtocol {

    private let makeLinkPresentationExtractor: @MainActor @Sendable () -> MetadataExtracting
    private let makeWebViewExtractor: @MainActor @Sendable () -> MetadataExtracting

    /// Extractors are built per extraction rather than injected as instances:
    /// both hold state for the duration of one extraction, and callers such as
    /// `GiftSuggestionViewModel` fetch several links concurrently.
    init(
        makeLinkPresentationExtractor: @escaping @MainActor @Sendable () -> MetadataExtracting = { LinkPresentationMetadataExtractor() },
        makeWebViewExtractor: @escaping @MainActor @Sendable () -> MetadataExtracting = { WebViewMetadataExtractor() }
    ) {
        self.makeLinkPresentationExtractor = makeLinkPresentationExtractor
        self.makeWebViewExtractor = makeWebViewExtractor
    }

    func fetchMetadata(from urlString: String) async throws -> ProductMetadata {
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        guard url.scheme == "https" || url.scheme == "http" else {
            throw URLError(.badURL)
        }
        return try await resolve(url: url)
    }

    @MainActor
    private func resolve(url: URL) async throws -> ProductMetadata {
        let linkPresentationResult = try? await makeLinkPresentationExtractor().extract(from: url)

        // LinkPresentation is enough only when it produced both a title and an
        // image; it never produces a price, and the gift suggestion flow
        // requires an image.
        if let linkPresentationResult, linkPresentationResult.hasImage {
            return linkPresentationResult
        }

        do {
            return try await makeWebViewExtractor().extract(from: url)
        } catch {
            // The WebView extractor is the more capable of the two, so its
            // failure is the more informative error to surface.
            guard let linkPresentationResult else { throw error }
            return linkPresentationResult
        }
    }
}
