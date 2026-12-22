//
//  GiftTicketContent.swift
//  Wishie
//

import Foundation

/// The wording and theme of a gift ticket.
struct GiftTicketContent: Equatable {
    let name: String
    let date: String
    let giftCount: String
    let theme: GradientTheme
    let accessibilityLabel: String

    init(wishlist: WishlistModel, calendar: Calendar = .current) {
        name = wishlist.name
        theme = wishlist.theme
        date = Self.format(wishlist.dueDate, "d MMM yyyy", calendar: calendar)
        giftCount = switch wishlist.items.count {
        case 0: "No gifts yet"
        case 1: "1 gift idea"
        default: "\(wishlist.items.count) gift ideas"
        }
        let spokenDate = Self.format(wishlist.dueDate, "d MMMM yyyy", calendar: calendar)
        accessibilityLabel = "\(name), due \(spokenDate), \(giftCount)"
    }

    /// Fixed English wording to match the rest of the app's copy.
    private static func format(_ date: Date, _ pattern: String, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
