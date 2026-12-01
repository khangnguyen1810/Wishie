import Foundation
import UIKit
@testable import Wishie

// @unchecked: test double with mutable recording state. Each test owns its instance and only
// reads it after awaiting the call under test, so the accesses never overlap.
final class MockProductMetadataService: ProductMetadataServiceProtocol, @unchecked Sendable {
    /// Map of URL -> result. Missing URL or `.failure` simulates a dead/invalid link.
    var results: [String: Result<ProductMetadata, Error>] = [:]

    func fetchMetadata(from urlString: String) async throws -> ProductMetadata {
        switch results[urlString] {
        case .success(let metadata): return metadata
        case .failure(let error): throw error
        case .none: throw URLError(.badURL)
        }
    }

    static func metadata(for url: String, localImage: UIImage? = nil) -> ProductMetadata {
        ProductMetadata(
            title: "Title \(url)",
            productDescription: "Desc",
            imageUrl: "https://img/\(url).jpg",
            productUrl: url,
            price: "$10",
            localImage: localImage
        )
    }
}
