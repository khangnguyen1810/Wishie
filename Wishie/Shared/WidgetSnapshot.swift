//
//  WidgetSnapshot.swift
//  Wishie
//

import Foundation

/// What the app hands to the home-screen widget. Foundation-only: it also compiles into the widget extension.
struct WidgetSnapshot: Codable, Sendable, Equatable {
    /// Bump on a breaking change; the widget ignores snapshots with an unknown version.
    static let currentVersion = 1

    let version: Int
    /// Account the snapshot belongs to.
    let userId: String
    let generatedAt: Date
    /// Non-archived lists, own and joined.
    let wishlists: [WidgetWishlist]
}

struct WidgetWishlist: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let dueDate: Date
    /// `GradientTheme` raw value.
    let theme: String
    let isOwn: Bool
    /// Friends' lists only.
    let ownerFirstName: String?
    let itemCount: Int
    let pickedCount: Int
    /// Top wish first, then list order; at most five.
    let items: [WidgetItem]
}

struct WidgetItem: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let isMostDesired: Bool
    /// Source URL the app downloads from; the widget never loads it.
    let imageURL: String?
    /// File name inside the App Group images folder, filled in once the image is downloaded.
    let imageFile: String?
}
