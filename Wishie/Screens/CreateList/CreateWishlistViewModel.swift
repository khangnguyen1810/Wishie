//
//  CreateWishlistViewModel.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 15/12/25.
//

import Foundation
import OSLog
import UIKit

/// The three steps of Create: Basics → Gifts → Vibe.
enum CreateWishlistStep: Int, CaseIterable, Comparable {
    case basics
    case gifts
    case vibe

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var number: Int { rawValue + 1 }

    var title: String {
        switch self {
        case .basics: "Basics"
        case .gifts: "Gifts"
        case .vibe: "Vibe"
        }
    }

    var progressLabel: String { "Step \(number) of \(Self.allCases.count)" }

    var accessibilityProgress: String { "\(progressLabel), \(title)" }

    var headline: String {
        switch self {
        case .basics: "What's the occasion?"
        case .gifts: "Add gift ideas"
        case .vibe: "Pick a vibe"
        }
    }

    func subtitle(hasItems: Bool) -> String {
        switch self {
        case .basics: "Give your wishlist a name and a date."
        case .gifts: hasItems ? "Photos and prices help friends pick." : "Start with the one you want most."
        case .vibe: "This is how it shows on your Home."
        }
    }

    var primaryActionTitle: String {
        switch self {
        case .basics: "Next: add gifts"
        case .gifts: "Next: pick a vibe"
        case .vibe: "Create wishlist"
        }
    }

    var next: Self? { Self(rawValue: rawValue + 1) }
    var previous: Self? { Self(rawValue: rawValue - 1) }
}

/// Which way the flow last moved, so the step pager slides the matching way.
enum CreateWishlistStepDirection: Equatable {
    case forward
    case backward
}

/// Quick due-date chips under the date row.
enum DueDateQuickPick: CaseIterable {
    case oneWeek
    case oneMonth
    /// "Pick a date": opens the calendar sheet.
    case custom

    var title: String {
        switch self {
        case .oneWeek: "In 1 week"
        case .oneMonth: "In 1 month"
        case .custom: "Pick a date"
        }
    }

    /// The date the chip stands for, counted from the start of `today`. `nil` for `.custom`.
    func date(from today: Date, calendar: Calendar) -> Date? {
        let start = calendar.startOfDay(for: today)
        switch self {
        case .oneWeek: return calendar.date(byAdding: .day, value: 7, to: start)
        case .oneMonth: return calendar.date(byAdding: .month, value: 1, to: start)
        case .custom: return nil
        }
    }
}

/// What the due-date row shows: "DEC" / "25" in the calendar tile, "Fri, 25 Dec 2026", "24 days left".
struct DueDateText: Equatable {
    let month: String
    let day: String
    let title: String
    let countdown: String
}

/// Second line of a gift row: "đ1,390,000 · herogame.vn", or "No price yet".
enum GiftCaption {
    static func text(price: String?, link: String) -> String {
        let trimmedPrice = price?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let priceText = trimmedPrice.isEmpty ? "No price yet" : trimmedPrice
        guard let host = shopHost(from: link) else { return priceText }
        return "\(priceText) · \(host)"
    }

    private static func shopHost(from link: String) -> String? {
        guard let host = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines))?.host(),
              !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

@MainActor
final class CreateWishlistViewModel: ObservableObject {
    static let descriptionLimit = 200

    /// Moves only through `goToNextStep()` / `goToPreviousStep()`, which keep `stepDirection` in sync.
    @Published private(set) var step: CreateWishlistStep = .basics
    /// Set together with `step`; the screen picks the slide edges from it.
    @Published private(set) var stepDirection: CreateWishlistStepDirection = .forward
    @Published var name: String = ""
    @Published var description: String = "" {
        didSet {
            // Assigning inside didSet does not re-trigger the observer.
            if description.count > Self.descriptionLimit {
                description = WishieCharacterCounter.clamp(description, to: Self.descriptionLimit)
            }
        }
    }
    @Published var dueDate: Date
    @Published var items: [WishlistItem] = []
    /// Preselected so `themeColor` is never nil and Create is never blocked.
    @Published var selectedTheme: GradientTheme = .coral
    @Published var isFetchingMetadata: Bool = false
    @Published var metadataFetchError: String? = nil

    /// The gift whose star `setMostDesired` actually saved, so the success card shows only that.
    private var savedTopWishId: String?
    private let createWishListService: WishlistServiceProtocol
    private let productMetadataService: ProductMetadataServiceProtocol
    let calendar: Calendar
    private let now: () -> Date

    init(
        createWishListService: WishlistServiceProtocol = WishlistService(),
        productMetadataService: ProductMetadataServiceProtocol = ProductMetadataService(),
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init
    ) {
        self.createWishListService = createWishListService
        self.productMetadataService = productMetadataService
        self.calendar = calendar
        self.now = now
        // A week out by default: defaulting to today made accidental "Today!" lists.
        let today = calendar.startOfDay(for: now())
        self.dueDate = DueDateQuickPick.oneWeek.date(from: today, calendar: calendar) ?? today
        self.titleFormatter = Self.formatter("EEE, d MMM yyyy", calendar: calendar)
        self.monthFormatter = Self.formatter("MMM", calendar: calendar)
        self.dayFormatter = Self.formatter("d", calendar: calendar)
        self.spokenDateFormatter = Self.formatter("d MMMM", calendar: calendar)
    }

    // MARK: - Due date

    private let titleFormatter: DateFormatter
    private let monthFormatter: DateFormatter
    private let dayFormatter: DateFormatter
    private let spokenDateFormatter: DateFormatter

    /// VoiceOver label of the step-3 card: "Preview: Khang's farewell, Mint, 25 December".
    var previewAccessibilityLabel: String {
        "Preview: \(trimmedName), \(selectedTheme.displayName), \(spokenDateFormatter.string(from: dueDate))"
    }

    private static func formatter(_ format: String, calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter
    }

    /// Earliest date the calendar sheet allows.
    var today: Date { calendar.startOfDay(for: now()) }

    var selectedQuickPick: DueDateQuickPick {
        let match = DueDateQuickPick.allCases.first { pick in
            guard let date = pick.date(from: now(), calendar: calendar) else { return false }
            return calendar.isDate(date, inSameDayAs: dueDate)
        }
        return match ?? .custom
    }

    /// Sets the date for the week/month chips; `.custom` leaves it for the calendar sheet.
    func applyQuickPick(_ pick: DueDateQuickPick) {
        guard let date = pick.date(from: now(), calendar: calendar) else { return }
        dueDate = date
    }

    var dueDateText: DueDateText {
        let countdown = HomeCardSummary(wishlist: draftWishlist(userId: ""), currentUserId: nil)
            .countdown(today: now(), calendar: calendar)
        return DueDateText(
            month: monthFormatter.string(from: dueDate).uppercased(),
            day: dayFormatter.string(from: dueDate),
            title: titleFormatter.string(from: dueDate),
            countdown: countdown.relativeText
        )
    }

    // MARK: - Steps

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var isPrimaryActionEnabled: Bool {
        step == .basics ? !trimmedName.isEmpty : true
    }

    /// Moves to the next step. Returns `false` when the current step blocks it or there is none
    /// (the last step creates the wishlist instead).
    @discardableResult
    func goToNextStep() -> Bool {
        guard isPrimaryActionEnabled, let next = step.next else { return false }
        stepDirection = .forward
        step = next
        return true
    }

    /// Moves back one step. Returns `false` on the first step, where the screen dismisses instead.
    @discardableResult
    func goToPreviousStep() -> Bool {
        guard let previous = step.previous else { return false }
        stepDirection = .backward
        step = previous
        return true
    }

    /// What the header's back/close button should do.
    enum BackAction: Equatable {
        case movedBack
        case dismiss
        /// Closing from the first step would throw away gifts the user added, so ask first.
        case confirmDiscard
    }

    /// Moves back a step, or on the first step says whether the screen can close right away.
    func goBack() -> BackAction {
        if goToPreviousStep() { return .movedBack }
        return items.isEmpty ? .dismiss : .confirmDiscard
    }

    // MARK: - Gifts

    /// Stars or un-stars a gift as the top wish; at most one gift holds it (`MostDesiredRule`).
    func toggleTopWish(itemId: String) {
        guard let item = items.first(where: { $0.id == itemId }) else { return }
        items = MostDesiredRule.apply(items: items, itemId: itemId, isMostDesired: !item.isMostDesired)
    }

    /// Adds a gift from the item editor, or replaces the one with the same id.
    /// Returns `false` (and changes nothing) when the name is blank.
    @discardableResult
    func saveGift(_ gift: WishlistItem) -> Bool {
        var gift = gift
        gift.name = gift.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !gift.name.isEmpty else { return false }
        if let index = items.firstIndex(where: { $0.id == gift.id }) {
            items[index] = gift
        } else {
            items.append(gift)
        }
        items = MostDesiredRule.apply(items: items, itemId: gift.id, isMostDesired: gift.isMostDesired)
        return true
    }

    func deleteGift(itemId: String) {
        items.removeAll { $0.id == itemId }
    }

    // MARK: - Draft and save

    /// The wishlist as it will be created; also feeds the step-3 Home card preview.
    func draftWishlist(userId: String) -> WishlistModel {
        WishlistModel(
            name: trimmedName,
            description: description,
            dueDate: dueDate,
            items: items,
            themeColor: selectedTheme.rawValue,
            userCreateId: userId,
            members: [userId: .owner],
            ownerName: ""
        )
    }

    func saveItem() async throws -> WishlistModel {
        guard let userId = UserDefaults.standard.string(forKey: WishieConstants.userIdKey) else {
            throw NSError(
                domain: "UserError",
                code: 0,
                userInfo: [NSLocalizedDescriptionKey: "User not logged in"]
            )
        }
        let created = try await createWishListService.createWishlist(wishList: draftWishlist(userId: userId))
        let topWish = items.first(where: \.isMostDesired)
        if let topWish, await markTopWish(topWish, on: created) {
            savedTopWishId = topWish.id
        } else {
            savedTopWishId = nil
        }
        return created
    }

    /// The card on the success screen. The create response has no top-wish flag (it is set right
    /// after, and only a star that saved is shown) and no photo URLs for gifts whose photos were
    /// uploaded separately, so those come from the draft. If the response omits gifts entirely,
    /// the draft gifts stand in.
    func successWishlist(from saved: WishlistModel) -> WishlistModel {
        var card = saved
        if card.themeColor == nil {
            card.themeColor = selectedTheme.rawValue
        }
        guard !saved.items.isEmpty else {
            card.items = items.map { item in
                var item = item
                item.isMostDesired = item.id == savedTopWishId
                return item
            }
            return card
        }
        let draftById = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        card.items = saved.items.map { item in
            guard let draft = draftById[item.id] else { return item }
            var item = item
            if item.localImage == nil && (item.image ?? "").isEmpty {
                item.localImage = draft.localImage
            }
            item.isMostDesired = item.isMostDesired || item.id == savedTopWishId
            return item
        }
        return card
    }

    private static let logger = Logger(subsystem: "Wishie", category: "CreateWishlist")

    /// `POST /wishlists` has no top-wish field, so the star is set with the existing endpoint once
    /// the list exists. A failure here doesn't undo the created list: the owner can star it again
    /// from Detail, so it is logged rather than reported as "Couldn't create wishlist".
    /// Returns whether the star was saved.
    private func markTopWish(_ topWish: WishlistItem, on created: WishlistModel) async -> Bool {
        do {
            let result = try await createWishListService.setMostDesired(
                wishlistId: created.id,
                itemId: topWish.id,
                isMostDesired: true
            )
            switch result {
            case .success:
                return true
            case .failure(let error):
                Self.logger.error("Top wish not saved for \(created.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return false
            }
        } catch {
            Self.logger.error("Top wish not saved for \(created.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    // MARK: - Product links

    func fetchProductMetadata(from urlString: String) async -> Result<ProductMetadata, Error> {
        isFetchingMetadata = true
        metadataFetchError = nil
        do {
            let metadata = try await productMetadataService.fetchMetadata(from: urlString)
            isFetchingMetadata = false
            return .success(metadata)
        } catch {
            isFetchingMetadata = false
            metadataFetchError = error.localizedDescription
            return .failure(error)
        }
    }

    func addItemFromMetadata(_ metadata: ProductMetadata) {
        let item = WishlistItem(
            name: metadata.title,
            description: metadata.productDescription,
            image: metadata.imageUrl,
            localImage: metadata.localImage,
            itemLink: metadata.productUrl,
            price: metadata.price
        )
        items.append(item)
    }
}
