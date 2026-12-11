import Foundation

/// Cleans URLs received from the share sheet. Foundation only: also compiled into the share extension.
enum ShareURLNormalizer {
    private static let trackingNames: Set<String> = ["spm", "sp_atk", "xptdk", "smtt", "fbclid", "gclid"]
    private static let trackingPrefixes = ["utm_", "share_"]

    /// Returns the URL without tracking parameters and fragment, or nil if it is not http(s).
    static func normalize(_ url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.fragment = nil
        // Work on the encoded items: assigning `queryItems` re-encodes every value (`%2B` turns into `+`).
        if let items = components.percentEncodedQueryItems {
            let kept = items.filter { !isTracking($0.name.removingPercentEncoding ?? $0.name) }
            if kept.count != items.count {
                components.percentEncodedQueryItems = kept.isEmpty ? nil : kept
            }
        }
        return components.url
    }

    /// Returns the first link in free-form shared text that passes `normalize`.
    static func firstURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range)
            .lazy
            .compactMap { $0.url }
            .compactMap { normalize($0) }
            .first
    }

    private static func isTracking(_ name: String) -> Bool {
        let lowered = name.lowercased()
        return trackingNames.contains(lowered) || trackingPrefixes.contains { lowered.hasPrefix($0) }
    }
}
