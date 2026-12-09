//
//  WishlistPresentation.swift
//  WishieWidget
//

import Foundation

/// Every string and number a layout shows for one list, computed against the entry's date so midnight entries roll over.
struct WishlistPresentation {
    let list: WidgetWishlist
    let countdown: WishCountdown
    let palette: WidgetPalette
    private let dueDate: Date

    init(list: WidgetWishlist, now: Date, calendar: Calendar = .current) {
        self.list = list
        self.countdown = WishlistRules.countdown(to: list.dueDate, today: now, calendar: calendar)
        self.palette = WidgetPalette(themeRawValue: list.theme)
        self.dueDate = list.dueDate
    }

    var statusText: String {
        WishlistRules.statusText(isOwn: list.isOwn, itemCount: list.itemCount, pickedCount: list.pickedCount)
    }

    /// Friends' lists only: "Minh's list".
    var ownerLine: String? {
        list.isOwn ? nil : WidgetEntryResolver.ownerLabel(for: list)
    }

    /// "Fri, 25 Dec" in the user's locale.
    var weekdayDateText: String {
        dueDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// "6 Feb" in the user's locale.
    var shortDateText: String {
        dueDate.formatted(.dateTime.day().month(.abbreviated))
    }

    /// Picked progress for the Lock Screen bar, 0...1.
    var pickedFraction: Double {
        guard list.itemCount > 0 else { return 0 }
        return min(max(Double(list.pickedCount) / Double(list.itemCount), 0), 1)
    }

    /// One combined VoiceOver label. While the device is locked it reveals nothing but the countdown.
    func accessibilityLabel(isRedacted: Bool) -> String {
        guard !isRedacted else { return "Wishie, \(countdown.relativeText)" }
        return [ownerLine, list.name, countdown.relativeText, statusText]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}
