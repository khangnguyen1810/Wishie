import Foundation

/// Deep links that the widget (and later other surfaces) use to open a screen in the app.
enum WidgetLink: Equatable, Sendable {
    case wishlist(id: String)
    case create

    private static let scheme = "wishie"
    private static let wishlistHost = "wishlist"
    private static let createHost = "create"

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme else { return nil }
        switch url.host?.lowercased() {
        case Self.wishlistHost:
            let id = url.pathComponents.dropFirst().first ?? ""
            guard !id.isEmpty else { return nil }
            self = .wishlist(id: id)
        case Self.createHost:
            self = .create
        default:
            return nil
        }
    }

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .wishlist(let id):
            components.host = Self.wishlistHost
            components.path = "/" + id
        case .create:
            components.host = Self.createHost
        }
        // Scheme and host are constants and the path is percent-encoded by URLComponents, so this cannot fail.
        return components.url ?? URL(fileURLWithPath: "/")
    }
}
