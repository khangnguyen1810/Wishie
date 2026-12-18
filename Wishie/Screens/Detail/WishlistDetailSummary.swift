//
//  WishlistDetailSummary.swift
//  Wishie
//

import Foundation

/// Everything the iPad Wishlist Detail shows around the items (stat tiles, friends row, byline),
/// derived without touching SwiftUI. Stores only plain values, so it stays `Sendable`
/// even though `WishlistModel` (it holds `UIImage`s) is not.
struct WishlistDetailSummary: Sendable {
    let itemCount: Int
    let pickedCount: Int
    let dueText: String
    /// Joined friends that have a loaded profile, sorted by member id. Excludes the owner and the viewer.
    let friends: [UserModel]
    /// Joined friends including those without a loaded profile (they get no avatar circle).
    let friendCount: Int
    let bylineText: String
    let accessibilitySummary: String
    /// Members see "Only you so far" instead of the owner's invite prompt.
    private let isViewerMember: Bool

    init(
        wishlist: WishlistModel,
        ownerName: String,
        currentUserId: String?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        itemCount = wishlist.items.count
        pickedCount = wishlist.items.filter(\.isPicked).count

        let friendIds = wishlist.members
            .filter { $0.value == .member && $0.key != currentUserId }
            .map(\.key)
            .sorted()
        friendCount = friendIds.count
        friends = friendIds.compactMap { wishlist.memberProfiles[$0] }

        let isSameYear = calendar.component(.year, from: wishlist.dueDate) == calendar.component(.year, from: now)
        dueText = Self.string(from: wishlist.dueDate, format: isSameYear ? "d MMM" : "d MMM yyyy", calendar: calendar)
        let spokenDate = Self.string(from: wishlist.dueDate, format: isSameYear ? "d MMMM" : "d MMMM yyyy", calendar: calendar)

        let description = wishlist.description.trimmingCharacters(in: .whitespacesAndNewlines)
        let owner = ownerName.trimmingCharacters(in: .whitespacesAndNewlines)
        // Lists reached by route can lack an owner name; never show a dangling "by ".
        bylineText = [owner.isEmpty ? "" : "by \(owner)", description]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        let label = itemCount == 1 ? "item" : "items"
        accessibilitySummary = "\(itemCount) \(label), \(pickedCount) of \(itemCount) picked, due \(spokenDate)"
        isViewerMember = currentUserId.map { wishlist.members[$0] == .member } ?? false
    }

    var itemsLabel: String { itemCount == 1 ? "item" : "items" }

    var pickedText: String { "\(pickedCount)/\(itemCount)" }

    var friendsTitle: String {
        switch friendCount {
        case 0: return isViewerMember ? "Only you so far" : "No friends yet"
        case 1: return "1 friend joined"
        case let count: return "\(count) friends joined"
        }
    }

    var friendsSubtitle: String {
        guard friendCount > 0 else {
            return isViewerMember ? "Nobody has picked a gift yet" : "Share the QR to invite them"
        }
        switch pickedCount {
        case 0: return "Nobody has picked a gift yet"
        case 1: return "1 gift picked"
        case let count: return "\(count) gifts picked"
        }
    }

    private static func string(from date: Date, format: String, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
