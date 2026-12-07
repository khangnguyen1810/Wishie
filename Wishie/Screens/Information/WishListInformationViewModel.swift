//
//  WishListInformationViewModel.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 28/1/26.
//

import Foundation

/// One stat tile on the join preview: big value, small caption, and what VoiceOver reads instead.
struct JoinStat: Equatable, Sendable {
    let value: String
    let caption: String
    let accessibilityLabel: String
}

/// Drives the "Friendly Invite" join preview. Everything it shows comes from the scanned code's
/// `WishlistJoinPreview`; the screen deliberately does not re-fetch, because the caller is not a
/// member yet and the full wishlist endpoint would reject them.
@MainActor
final class WishListInformationViewModel: ObservableObject {
    @Published var isLoading: Bool = false
    @Published var joinFailed: Bool = false
    @Published var joinErrorMessage: String = ""
    /// Set to the joined wishlist's id once `POST /wishlists/join/:code` succeeds; the view
    /// observes it to navigate straight into the detail screen as a member. `join()` clears it
    /// first, so returning to this screen and tapping Join again still fires `onChange` even
    /// when the resulting id is unchanged.
    @Published var joinedWishlistId: String?

    let preview: WishlistJoinPreview

    // MARK: Hero and card

    /// The creator's full name, trimmed; `nil` when the preview has no usable name. The owner chose
    /// the full name over a derived first name (2026-12-04), so "Khang Nguyễn" stays whole.
    let ownerName: String?
    let inviteHeadline: String
    let inviteSubtitle: String
    let heroAccessibilityLabel: String
    let ownerInitial: String?
    /// "Khang Nguyễn's wishlist" above the list name on the card; hidden with the owner.
    let ownerLine: String?
    let cardAccessibilityLabel: String
    /// White "gift" tiles in the card's 2×2 mosaic; the rest use the theme's pale tile colour.
    let filledMosaicTileCount: Int

    // MARK: Stat tiles and description

    let giftStat: JoinStat
    /// Depends on "today", so it is recomputed by `refreshDates()` rather than fixed at init:
    /// the screen can stay open, or sit in the background, across midnight.
    @Published private(set) var countdownStat: JoinStat
    @Published private(set) var dueDateStat: JoinStat
    let descriptionText: String?

    private let service: WishlistServiceProtocol
    private let now: () -> Date
    private let calendar: Calendar

    init(
        preview: WishlistJoinPreview,
        service: WishlistServiceProtocol = WishlistService(),
        now: @escaping () -> Date = Date.init,
        // Autoupdating so a time zone change while the app runs is picked up on the next refresh.
        calendar: Calendar = .autoupdatingCurrent
    ) {
        self.preview = preview
        self.service = service
        self.now = now
        self.calendar = calendar

        let trimmedOwner = preview.ownerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let owner = trimmedOwner.isEmpty ? nil : trimmedOwner
        ownerName = owner
        ownerInitial = owner?.first.map { String($0).uppercased() }
        ownerLine = owner.map { "\($0)'s wishlist" }
        if let owner {
            inviteHeadline = "\(owner) invited you"
            inviteSubtitle = "to help pick a gift"
            heroAccessibilityLabel = "\(owner) invited you to help pick a gift"
        } else {
            inviteHeadline = "You're invited"
            inviteSubtitle = "to help pick a gift for this wishlist"
            heroAccessibilityLabel = "You're invited to help pick a gift"
        }
        cardAccessibilityLabel = [preview.name, ownerLine].compactMap { $0 }.joined(separator: ", ")
        filledMosaicTileCount = min(max(preview.itemCount, 0), 4)

        giftStat = Self.giftStat(itemCount: preview.itemCount)
        (countdownStat, dueDateStat) = Self.dateStats(dueDate: preview.dueDate, today: now(), calendar: calendar)

        let trimmedDescription = preview.description.trimmingCharacters(in: .whitespacesAndNewlines)
        descriptionText = trimmedDescription.isEmpty ? nil : trimmedDescription
    }

    /// Re-reads the clock; the view calls it on appear, on return to the foreground and when
    /// the calendar day changes.
    func refreshDates() {
        let (countdown, dueDate) = Self.dateStats(dueDate: preview.dueDate, today: now(), calendar: calendar)
        if countdown != countdownStat { countdownStat = countdown }
        if dueDate != dueDateStat { dueDateStat = dueDate }
    }

    func join() async {
        guard !isLoading else { return }
        isLoading = true
        joinedWishlistId = nil
        defer { isLoading = false }

        switch await service.joinWishlist(code: preview.code) {
        case .success(let joinedId):
            joinedWishlistId = joinedId
        case .failure(let error):
            handleJoinFailure(error)
        }
    }

    private func handleJoinFailure(_ error: WishieError) {
        switch error {
        // 409 means the caller already joined. That's not a failure from the user's point of
        // view — re-scanning a code should just open the wishlist rather than dead-end on an
        // error dialog.
        case .server(409, _, _, _):
            joinedWishlistId = preview.id
        // 404 means the invite code is invalid, revoked, or unknown. Retrying will never work,
        // so don't tell the user to try again.
        case .server(404, _, _, _):
            showJoinError("This invite link is no longer valid. Ask for a new one.")
        case .transport:
            showJoinError("Can't reach Wishie right now. Check your connection and try again.")
        default:
            showJoinError("You currently can't join this wishlist. Please try again.")
        }
    }

    private func showJoinError(_ message: String) {
        joinErrorMessage = message
        joinFailed = true
    }

    // MARK: - Stat wording

    private static func giftStat(itemCount: Int) -> JoinStat {
        switch itemCount {
        case ..<1:
            return JoinStat(value: "0", caption: "no gifts yet", accessibilityLabel: "No gifts yet")
        case 1:
            return JoinStat(value: "1", caption: "gift idea", accessibilityLabel: "1 gift idea")
        default:
            return JoinStat(value: "\(itemCount)", caption: "gift ideas", accessibilityLabel: "\(itemCount) gift ideas")
        }
    }

    private static func dateStats(dueDate: Date, today: Date, calendar: Calendar) -> (countdown: JoinStat, dueDate: JoinStat) {
        (
            countdownStat(HomeCardSummary.countdown(to: dueDate, today: today, calendar: calendar)),
            dueDateStat(dueDate, calendar: calendar)
        )
    }

    private static func countdownStat(_ countdown: HomeCardSummary.Countdown) -> JoinStat {
        switch countdown {
        case .daysLeft:
            return JoinStat(value: countdown.value, caption: countdown.caption, accessibilityLabel: countdown.relativeText)
        case .today:
            return JoinStat(value: countdown.value, caption: "event day", accessibilityLabel: "The event is today")
        case .past:
            return JoinStat(value: countdown.value, caption: "already passed", accessibilityLabel: "The event already passed")
        }
    }

    private static func dueDateStat(_ date: Date, calendar: Calendar) -> JoinStat {
        func format(_ pattern: String) -> String {
            let formatter = DateFormatter()
            // Fixed English wording to match the rest of the app's copy, in the calendar's zone
            // so the shown day agrees with the countdown.
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateFormat = pattern
            return formatter.string(from: date)
        }
        return JoinStat(
            value: format("d MMM"),
            caption: format("EEE · yyyy"),
            accessibilityLabel: "Due \(format("EEEE, d MMMM yyyy"))"
        )
    }
}
