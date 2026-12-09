//
//  WidgetSampleData.swift
//  WishieWidget
//

import Foundation

/// Built-in lists for the widget gallery, placeholder and previews. Never the user's data.
enum WidgetSampleData {
    private static let itemNames = ["Film camera", "Silk scarf", "Vinyl record", "Plant pot", "Candle"]

    static func list(
        id: String = "sample",
        name: String = "Birthday Bash",
        theme: GradientTheme = .coral,
        daysAhead: Int = 12,
        isOwn: Bool = true,
        ownerFirstName: String? = nil,
        itemCount: Int = 9,
        pickedCount: Int = 2,
        now: Date
    ) -> WidgetWishlist {
        let dueDate = Calendar.current.date(byAdding: .day, value: daysAhead, to: now) ?? now
        let items = itemNames.prefix(itemCount).enumerated().map { index, name in
            WidgetItem(id: "\(id)-\(index)", name: name, isMostDesired: index == 0, imageURL: nil, imageFile: nil)
        }
        return WidgetWishlist(
            id: id,
            name: name,
            dueDate: dueDate,
            theme: theme.rawValue,
            isOwn: isOwn,
            ownerFirstName: ownerFirstName,
            itemCount: itemCount,
            pickedCount: pickedCount,
            items: items
        )
    }

    /// Two more lists for the Large layout's rows.
    static func upNext(now: Date) -> [WidgetWishlist] {
        [
            list(id: "sample-2", name: "Tết 2027", theme: .grape, daysAhead: 54, itemCount: 5, pickedCount: 0, now: now),
            list(id: "sample-3", name: "Housewarming", theme: .gold, daysAhead: 81, itemCount: 7, pickedCount: 3, now: now),
        ]
    }
}

extension WishMoodboardEntry {
    /// Gallery and placeholder content: coral "Birthday Bash", 12 days, 2 of 9 picked.
    static func sample(now: Date) -> WishMoodboardEntry {
        WishMoodboardEntry(
            date: now,
            content: .wishlist(WidgetSampleData.list(now: now), upNext: WidgetSampleData.upNext(now: now))
        )
    }
}
