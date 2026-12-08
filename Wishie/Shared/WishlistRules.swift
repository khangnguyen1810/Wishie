//
//  WishlistRules.swift
//  Wishie
//

import Foundation

/// Time left until a wishlist's due date. Shared with the widget, so it must stay Foundation-only.
enum WishCountdown: Equatable, Sendable {
    case daysLeft(Int)
    case today
    case past

    /// Big counter on the featured card.
    var value: String {
        switch self {
        case .daysLeft(let days): return "\(days)"
        case .today: return "Today!"
        case .past: return "Past"
        }
    }

    /// Caption under the big counter; empty when the value says it all.
    var caption: String {
        switch self {
        case .daysLeft(let days): return days == 1 ? "day left" : "days left"
        case .today, .past: return ""
        }
    }

    /// One-line wording outside the card, e.g. under the Create due-date row: "24 days left".
    var relativeText: String {
        caption.isEmpty ? value : "\(value) \(caption)"
    }

    /// Trailing label on a compact card.
    var short: String {
        switch self {
        case .daysLeft(let days): return "\(days)d"
        case .today: return "Today"
        case .past: return "Past"
        }
    }
}

/// Pure wishlist rules used by both the app and the widget extension.
enum WishlistRules {
    static func countdown(to dueDate: Date, today: Date, calendar: Calendar) -> WishCountdown {
        let days = daysBetween(today, dueDate, calendar: calendar)
        if days > 0 { return .daysLeft(days) }
        return days == 0 ? .today : .past
    }

    /// Whole calendar days from `from` to `to`, ignoring the time of day.
    static func daysBetween(_ from: Date, _ to: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    /// The nearest list due today or later; with nothing upcoming, the first one. `nil` when empty.
    static func featuredIndex(dueDates: [Date], today: Date, calendar: Calendar) -> Int? {
        let upcoming = dueDates.indices
            .filter { daysBetween(today, dueDates[$0], calendar: calendar) >= 0 }
            .min { dueDates[$0] < dueDates[$1] }
        return upcoming ?? dueDates.indices.first
    }

    static func statusText(isOwn: Bool, itemCount: Int, pickedCount: Int) -> String {
        guard itemCount > 0 else { return "No gifts yet" }
        return isOwn ? "\(pickedCount) of \(itemCount) picked" : "\(itemCount - pickedCount) of \(itemCount) still free"
    }
}
