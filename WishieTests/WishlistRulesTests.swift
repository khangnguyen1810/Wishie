//
//  WishlistRulesTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

struct WishlistRulesTests {
    private func calendar(offsetHours: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: offsetHours * 3600) ?? .gmt
        return calendar
    }

    private let utc = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private var today: Date { Date(timeIntervalSince1970: 1_800_000_000) }

    private func days(_ count: Int, from date: Date) -> Date {
        utc.date(byAdding: .day, value: count, to: date) ?? date
    }

    @Test func countdown_futureDay_isDaysLeft() {
        let countdown = WishlistRules.countdown(to: days(12, from: today), today: today, calendar: utc)
        #expect(countdown == .daysLeft(12))
        #expect(countdown.short == "12d")
        #expect(countdown.caption == "days left")
    }

    @Test func countdown_oneDay_singularCaption() {
        #expect(WishCountdown.daysLeft(1).caption == "day left")
    }

    @Test func countdown_sameDay_isToday() {
        let countdown = WishlistRules.countdown(to: today, today: today, calendar: utc)
        #expect(countdown == .today)
        #expect(countdown.value == "Today!")
        #expect(countdown.short == "Today")
    }

    @Test func countdown_yesterday_isPast() {
        let countdown = WishlistRules.countdown(to: days(-1, from: today), today: today, calendar: utc)
        #expect(countdown == .past)
        #expect(countdown.value == "Past")
    }

    @Test(arguments: [7, -8])
    func countdown_matchesInUTCPlus7AndUTCMinus8(offsetHours: Int) throws {
        let calendar = calendar(offsetHours: offsetHours)
        let startOfDueDay = calendar.startOfDay(for: today)
        let due = try #require(calendar.date(byAdding: .day, value: 1, to: startOfDueDay))
        // 23:30 local on the day before the due date.
        let localNow = try #require(calendar.date(bySettingHour: 23, minute: 30, second: 0, of: startOfDueDay))
        #expect(WishlistRules.countdown(to: due, today: localNow, calendar: calendar) == .daysLeft(1))
    }

    @Test func featuredIndex_picksNearestUpcoming() {
        let dates = [days(-3, from: today), days(20, from: today), days(5, from: today)]
        #expect(WishlistRules.featuredIndex(dueDates: dates, today: today, calendar: utc) == 2)
    }

    @Test func featuredIndex_allPast_returnsZero() {
        let dates = [days(-3, from: today), days(-9, from: today)]
        #expect(WishlistRules.featuredIndex(dueDates: dates, today: today, calendar: utc) == 0)
    }

    @Test func featuredIndex_empty_returnsNil() {
        #expect(WishlistRules.featuredIndex(dueDates: [], today: today, calendar: utc) == nil)
    }

    @Test(arguments: [
        (true, 9, 2, "2 of 9 picked"),
        (false, 10, 6, "4 of 10 still free"),
        (true, 0, 0, "No gifts yet"),
    ])
    func statusText(isOwn: Bool, itemCount: Int, pickedCount: Int, expected: String) {
        #expect(WishlistRules.statusText(isOwn: isOwn, itemCount: itemCount, pickedCount: pickedCount) == expected)
    }
}
