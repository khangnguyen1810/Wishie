import Foundation

protocol ProductMetadataServiceProtocol: Sendable {
    /// `allowsWebViewFallback: false` uses LinkPresentation only: a WKWebView is slow and can hang
    /// while the app is in the background.
    func fetchMetadata(from urlString: String, allowsWebViewFallback: Bool) async throws -> ProductMetadata
}

extension ProductMetadataServiceProtocol {
    func fetchMetadata(from urlString: String) async throws -> ProductMetadata {
        try await fetchMetadata(from: urlString, allowsWebViewFallback: true)
    }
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

    func fetchMetadata(from urlString: String, allowsWebViewFallback: Bool) async throws -> ProductMetadata {
        guard let url = URL(string: urlString) else {
            throw URLError(.badURL)
        }
        guard url.scheme == "https" || url.scheme == "http" else {
            throw URLError(.badURL)
        }
        return try await resolve(url: url, allowsWebViewFallback: allowsWebViewFallback)
    }

    @MainActor
    private func resolve(url: URL, allowsWebViewFallback: Bool) async throws -> ProductMetadata {
        guard allowsWebViewFallback else {
            return try await makeLinkPresentationExtractor().extract(from: url)
        }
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
