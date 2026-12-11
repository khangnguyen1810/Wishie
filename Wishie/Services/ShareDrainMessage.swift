//
//  ShareDrainMessage.swift
//  Wishie
//

import Foundation

/// Turns a `ShareDrainReport` into the copy shown to the user.
enum ShareDrainMessage {
    /// Duplicates count as added: from the user's side the item is on the list.
    static func toast(for report: ShareDrainReport) -> (text: String, wishlistId: String?)? {
        guard !report.added.isEmpty else { return nil }
        let count = report.added.count
        let noun = count == 1 ? "item" : "items"
        let listIds = Set(report.added.map(\.wishlistId))
        if listIds.count == 1, let first = report.added.first {
            return ("Added \(count) \(noun) to \(first.wishlistName)", first.wishlistId)
        }
        return ("Added \(count) \(noun) to \(listIds.count) lists", nil)
    }

    /// Shown while the drain runs, so returning to Wishie gives feedback before the network answers.
    static func progress(for items: [PendingShareItem]) -> String? {
        guard let first = items.first else { return nil }
        let count = items.count
        let noun = count == 1 ? "item" : "items"
        let listCount = Set(items.map(\.wishlistId)).count
        let target = listCount == 1 ? first.wishlistName : "\(listCount) lists"
        return "Adding \(count) \(noun) to \(target)…"
    }

    static func failureText(for report: ShareDrainReport) -> String? {
        guard !report.failed.isEmpty else { return nil }
        return report.failed.map { "\($0.name): \($0.reason)" }.joined(separator: "\n")
    }
}
