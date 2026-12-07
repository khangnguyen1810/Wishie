// WishieTests/WishListInformationViewModelTests.swift
import Testing
import Foundation
import Combine
@testable import Wishie

@MainActor
@Suite
struct WishListInformationViewModelTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return calendar
    }()
    private static let today = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 15))!

    private static func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: today)!
    }

    private func makePreview(
        description: String = "A few things I'd love this year.",
        dueDate: Date? = nil,
        itemCount: Int = 5,
        ownerName: String? = "Khang Nguyễn"
    ) -> WishlistJoinPreview {
        WishlistJoinPreview(
            code: "abc123",
            id: "w1",
            name: "Test new home screen",
            description: description,
            dueDate: dueDate ?? Self.day(52),
            themeColor: "mint",
            itemCount: itemCount,
            ownerName: ownerName
        )
    }

    private func makeViewModel(
        preview: WishlistJoinPreview? = nil,
        service: MockWishlistService = MockWishlistService()
    ) -> WishListInformationViewModel {
        WishListInformationViewModel(
            preview: preview ?? makePreview(),
            service: service,
            now: { Self.today },
            calendar: Self.calendar
        )
    }

    // MARK: - Invite hero

    /// The owner chose to show the creator's full name, not a derived first name.
    @Test func headlineUsesTheFullOwnerName() {
        let viewModel = makeViewModel(preview: makePreview(ownerName: "Khang Nguyễn"))

        #expect(viewModel.ownerName == "Khang Nguyễn")
        #expect(viewModel.inviteHeadline == "Khang Nguyễn invited you")
        #expect(viewModel.inviteSubtitle == "to help pick a gift")
        #expect(viewModel.ownerInitial == "K")
        #expect(viewModel.ownerLine == "Khang Nguyễn's wishlist")
        #expect(viewModel.heroAccessibilityLabel == "Khang Nguyễn invited you to help pick a gift")
        #expect(viewModel.cardAccessibilityLabel == "Test new home screen, Khang Nguyễn's wishlist")
    }

    @Test func longOwnerNamesAreNotShortened() {
        let viewModel = makeViewModel(preview: makePreview(ownerName: "Nguyễn Hữu Khang"))

        #expect(viewModel.inviteHeadline == "Nguyễn Hữu Khang invited you")
        #expect(viewModel.ownerInitial == "N")
    }

    @Test func ownerNameIsTrimmed() {
        let viewModel = makeViewModel(preview: makePreview(ownerName: "  Ann Lee \n"))

        #expect(viewModel.ownerName == "Ann Lee")
        #expect(viewModel.inviteHeadline == "Ann Lee invited you")
    }

    @Test(arguments: [nil, "", "   "] as [String?])
    func missingOwnerFallsBackToAGenericInvite(ownerName: String?) {
        let viewModel = makeViewModel(preview: makePreview(ownerName: ownerName))

        #expect(viewModel.ownerName == nil)
        #expect(viewModel.inviteHeadline == "You're invited")
        #expect(viewModel.inviteSubtitle == "to help pick a gift for this wishlist")
        #expect(viewModel.ownerInitial == nil)
        #expect(viewModel.ownerLine == nil)
        #expect(viewModel.heroAccessibilityLabel == "You're invited to help pick a gift")
        #expect(viewModel.cardAccessibilityLabel == "Test new home screen")
    }

    // MARK: - Mosaic

    @Test(arguments: [(0, 0), (1, 1), (3, 3), (4, 4), (12, 4)])
    func mosaicFillsOneWhiteTilePerGiftUpToFour(itemCount: Int, filled: Int) {
        let viewModel = makeViewModel(preview: makePreview(itemCount: itemCount))
        #expect(viewModel.filledMosaicTileCount == filled)
    }

    // MARK: - Stat tiles

    @Test func giftTileCountsGiftIdeas() {
        let stat = makeViewModel(preview: makePreview(itemCount: 5)).giftStat
        #expect(stat == JoinStat(value: "5", caption: "gift ideas", accessibilityLabel: "5 gift ideas"))
    }

    @Test func giftTileIsSingularForOneGift() {
        let stat = makeViewModel(preview: makePreview(itemCount: 1)).giftStat
        #expect(stat == JoinStat(value: "1", caption: "gift idea", accessibilityLabel: "1 gift idea"))
    }

    @Test func giftTileSaysNoGiftsYetWhenEmpty() {
        let stat = makeViewModel(preview: makePreview(itemCount: 0)).giftStat
        #expect(stat == JoinStat(value: "0", caption: "no gifts yet", accessibilityLabel: "No gifts yet"))
    }

    @Test func countdownTileCountsDaysLeft() {
        #expect(makeViewModel(preview: makePreview(dueDate: Self.day(52))).countdownStat
            == JoinStat(value: "52", caption: "days left", accessibilityLabel: "52 days left"))
        #expect(makeViewModel(preview: makePreview(dueDate: Self.day(1))).countdownStat
            == JoinStat(value: "1", caption: "day left", accessibilityLabel: "1 day left"))
    }

    @Test func countdownTileOnTheEventDay() {
        let stat = makeViewModel(preview: makePreview(dueDate: Self.day(0))).countdownStat
        #expect(stat == JoinStat(value: "Today!", caption: "event day", accessibilityLabel: "The event is today"))
    }

    /// A past due date only changes the wording; Join stays available and the backend decides.
    @Test func countdownTileForAPastDate() {
        let stat = makeViewModel(preview: makePreview(dueDate: Self.day(-3))).countdownStat
        #expect(stat == JoinStat(value: "Past", caption: "already passed", accessibilityLabel: "The event already passed"))
    }

    @Test func dueDateTileShowsDayMonthThenWeekdayAndYear() {
        let dueDate = Self.calendar.date(from: DateComponents(year: 2027, month: 1, day: 25, hour: 9))!
        let stat = makeViewModel(preview: makePreview(dueDate: dueDate)).dueDateStat
        #expect(stat == JoinStat(value: "25 Jan", caption: "Mon · 2027", accessibilityLabel: "Due Monday, 25 January 2027"))
    }

    // MARK: - Midnight and time zones

    private static let losAngeles: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()

    private static func laDate(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        losAngeles.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    /// 23:30 on 5 Dec in Los Angeles is already 6 Dec in UTC; the tile must follow the calendar's
    /// zone, not UTC, or the date disagrees with the countdown.
    @Test func countdownAndDateUseTheCalendarsTimeZoneJustBeforeMidnight() {
        let viewModel = WishListInformationViewModel(
            preview: makePreview(dueDate: Self.laDate(5, 23, 30)),
            service: MockWishlistService(),
            now: { Self.laDate(4, 23, 59) },
            calendar: Self.losAngeles
        )

        #expect(viewModel.countdownStat == JoinStat(value: "1", caption: "day left", accessibilityLabel: "1 day left"))
        #expect(viewModel.dueDateStat == JoinStat(value: "5 Dec", caption: "Sat · 2026", accessibilityLabel: "Due Saturday, 5 December 2026"))
    }

    /// The screen can stay open (or sit in the background) across midnight; refreshing must
    /// re-read the clock instead of keeping the countdown computed at init.
    @Test func refreshDatesRecomputesTheCountdownAfterMidnight() {
        var now = Self.laDate(4, 23, 59)
        let viewModel = WishListInformationViewModel(
            preview: makePreview(dueDate: Self.laDate(5, 23, 30)),
            service: MockWishlistService(),
            now: { now },
            calendar: Self.losAngeles
        )
        #expect(viewModel.countdownStat.value == "1")

        now = Self.laDate(5, 0, 1)
        viewModel.refreshDates()

        #expect(viewModel.countdownStat == JoinStat(value: "Today!", caption: "event day", accessibilityLabel: "The event is today"))
        #expect(viewModel.dueDateStat.value == "5 Dec")
    }

    // MARK: - Description

    @Test func descriptionIsTrimmed() {
        let viewModel = makeViewModel(preview: makePreview(description: "  Lego please \n"))
        #expect(viewModel.descriptionText == "Lego please")
    }

    @Test func blankDescriptionIsHidden() {
        let viewModel = makeViewModel(preview: makePreview(description: " \n "))
        #expect(viewModel.descriptionText == nil)
    }

    // MARK: - Join
    @Test func joinPostsScannedCodeAndExposesJoinedWishlistId() async throws {
        let mockService = MockWishlistService()
        mockService.joinWishlistResult = .success("w1")
        let viewModel = makeViewModel(service: mockService)

        await viewModel.join()

        #expect(mockService.joinedCodes == ["abc123"])
        #expect(viewModel.joinedWishlistId == "w1")
        #expect(viewModel.joinFailed == false)
        #expect(viewModel.isLoading == false)
    }

    @Test func joinFailureSurfacesErrorAndDoesNotNavigate() async throws {
        let mockService = MockWishlistService()
        mockService.joinWishlistResult = .failure(WishieError.transport("no network"))
        let viewModel = makeViewModel(service: mockService)

        await viewModel.join()

        #expect(viewModel.joinedWishlistId == nil)
        #expect(viewModel.joinFailed == true)
        #expect(viewModel.joinErrorMessage.isEmpty == false)
        #expect(viewModel.isLoading == false)
    }

    @Test func joinReportsARevokedInviteAsUnrecoverable() async throws {
        let mockService = MockWishlistService()
        mockService.joinWishlistResult = .failure(
            WishieError.server(statusCode: 404, message: "Not found", code: nil)
        )
        let viewModel = makeViewModel(service: mockService)

        await viewModel.join()

        // Retrying a revoked code can never succeed, so the copy must not invite a retry.
        #expect(viewModel.joinFailed == true)
        #expect(viewModel.joinErrorMessage.contains("no longer valid"))
    }

    /// A `200 { "success": false }` must not be reported as a join, or the user is navigated into
    /// a wishlist they aren't a member of and the detail fetch then 403s.
    @Test func joinTreatsAnUnsuccessfulBodyAsFailure() async throws {
        let mockService = MockWishlistService()
        mockService.joinWishlistResult = .failure(WishieError.invalidResponse)
        let viewModel = makeViewModel(service: mockService)

        await viewModel.join()

        #expect(viewModel.joinedWishlistId == nil)
        #expect(viewModel.joinFailed == true)
    }

    /// `joinedWishlistId` drives navigation via `onChange`. If a second join resolves to the same
    /// id without the value first going back to `nil`, no change is published and the Join button
    /// becomes permanently inert.
    @Test func joinClearsPreviousNavigationStateSoARepeatJoinStillFires() async throws {
        let mockService = MockWishlistService()
        mockService.joinWishlistResult = .success("w1")
        let viewModel = makeViewModel(service: mockService)

        await viewModel.join()
        #expect(viewModel.joinedWishlistId == "w1")

        var observedTransitionThroughNil = false
        mockService.joinWishlistResult = .success("w1")
        let cancellable = viewModel.$joinedWishlistId.sink { value in
            if value == nil { observedTransitionThroughNil = true }
        }
        await viewModel.join()
        cancellable.cancel()

        #expect(observedTransitionThroughNil)
        #expect(viewModel.joinedWishlistId == "w1")
    }

    @Test func joinTreatsAlreadyAMemberAsSuccess() async throws {
        let mockService = MockWishlistService()
        mockService.joinWishlistResult = .failure(
            WishieError.server(statusCode: 409, message: "Already a member", code: nil)
        )
        let viewModel = makeViewModel(service: mockService)

        await viewModel.join()

        #expect(viewModel.joinedWishlistId == "w1")
        #expect(viewModel.joinFailed == false)
    }

    @Test func joinTransportFailureAsksToCheckTheConnection() async {
        let mockService = MockWishlistService()
        mockService.joinWishlistResult = .failure(WishieError.transport("offline"))
        let viewModel = makeViewModel(service: mockService)

        await viewModel.join()

        #expect(viewModel.joinFailed == true)
        #expect(viewModel.joinErrorMessage == "Can't reach Wishie right now. Check your connection and try again.")
    }

    @Test(arguments: [
        WishieError.server(statusCode: 500, message: "Boom"),
        WishieError.invalidResponse,
        WishieError.unknown("?"),
    ])
    func joinOtherFailuresShowTheGenericRetryMessage(error: WishieError) async {
        let mockService = MockWishlistService()
        mockService.joinWishlistResult = .failure(error)
        let viewModel = makeViewModel(service: mockService)

        await viewModel.join()

        #expect(viewModel.joinFailed == true)
        #expect(viewModel.joinErrorMessage == "You currently can't join this wishlist. Please try again.")
    }
}
