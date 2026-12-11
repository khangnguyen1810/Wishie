//
//  ShareSheetRules.swift
//  Wishie
//

import Foundation

/// User-facing copy of the share extension sheet. Foundation-only: compiled into the share extension.
enum ShareSheetCopy {
    static let title = "Add to Wishie"
    static let noLink = "Wishie couldn't find a link to save."
    static let signedOut = "Open Wishie and sign in first."
    static let noLists = "Create a list in Wishie first."
    static let inboxFull = "Open Wishie to finish adding your saved items first."
    static let saveFailed = "Wishie couldn't save this link. Please try again."
    static let namePlaceholder = "Wishie will fill this in"

    static func saved(listName: String) -> String {
        "Saved! It'll appear in \(listName) when you open Wishie."
    }
}

/// Pure decisions behind the share sheet, kept out of the extension so WishieTests can cover them.
enum ShareSheetRules {
    /// A web URL attachment wins; otherwise the first link inside any shared text (shop apps share
    /// text). A non-web "URL" attachment counts as text: some apps (Shopee) pass the whole message
    /// as a URL, so the link is only found inside its decoded string.
    static func link(attachedURLs: [URL], sharedTexts: [String]) -> URL? {
        if let web = attachedURLs.lazy.compactMap(ShareURLNormalizer.normalize).first {
            return web
        }
        let urlTexts = attachedURLs.map { $0.absoluteString.removingPercentEncoding ?? $0.absoluteString }
        return (sharedTexts + urlTexts).lazy.compactMap(ShareURLNormalizer.firstURL(in:)).first
    }

    /// Copy that replaces the whole sheet, or `nil` when the user can pick a list.
    static func blockingMessage(for state: ShareListState) -> String? {
        switch state {
        case .signedOut: ShareSheetCopy.signedOut
        case .noLists: ShareSheetCopy.noLists
        case .ready: nil
        }
    }

    static func message(for error: ShareInboxError) -> String {
        switch error {
        case .full: ShareSheetCopy.inboxFull
        case .unavailable, .writeFailed: ShareSheetCopy.saveFailed
        }
    }

    /// The preview only fills a name the user hasn't touched, even if they typed and cleared it.
    static func nameAfterPreview(current: String, isEdited: Bool, previewTitle: String) -> String {
        isEdited ? current : previewTitle
    }

    /// `id` is a fresh UUID: the server validates item ids as UUIDs and uses them for idempotency.
    /// `imageFile` stays nil: `ShareInboxStore.add` sets it when image data is written.
    static func pendingItem(
        id: UUID,
        userId: String,
        list: ShareListOption,
        url: URL,
        name: String,
        createdAt: Date
    ) -> PendingShareItem {
        PendingShareItem(
            version: PendingShareItem.currentVersion,
            id: id.uuidString,
            userId: userId,
            wishlistId: list.id,
            wishlistName: list.name,
            url: url.absoluteString,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            imageFile: nil,
            createdAt: createdAt,
            attemptCount: 0
        )
    }

    static func hostLabel(for url: URL) -> String {
        let host = url.host() ?? url.absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Spoken form of a list row, e.g. "Birthday Bash, 12 days left, selected".
    static func accessibilityLabel(for option: ShareListOption, isSelected: Bool) -> String {
        let parts = [option.name, spokenCountdown(option.daysLeftText)] + (isSelected ? ["selected"] : [])
        return parts.joined(separator: ", ")
    }

    /// Turns the compact "12d" / "Today" / "Past" from `WishCountdown.short` into words.
    private static func spokenCountdown(_ short: String) -> String {
        guard short.hasSuffix("d"), let days = Int(short.dropLast()) else { return short.lowercased() }
        return days == 1 ? "1 day left" : "\(days) days left"
    }
}
