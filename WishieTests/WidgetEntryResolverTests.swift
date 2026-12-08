//
//  WidgetEntryResolverTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

struct WidgetEntryResolverTests {
    private let utc = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func days(_ count: Int) -> Date {
        utc.date(byAdding: .day, value: count, to: now) ?? now
    }

    private func list(_ id: String, dueInDays: Int, isOwn: Bool = true) -> WidgetWishlist {
        WidgetWishlist(
            id: id, name: "List \(id)", dueDate: days(dueInDays), theme: "coral",
            isOwn: isOwn, ownerFirstName: isOwn ? nil : "Minh", itemCount: 0, pickedCount: 0, items: []
        )
    }

    private func snapshot(_ lists: [WidgetWishlist], userId: String = "u1") -> WidgetSnapshot {
        WidgetSnapshot(version: WidgetSnapshot.currentVersion, userId: userId, generatedAt: now, wishlists: lists)
    }

    private func resolve(
        _ snapshot: WidgetSnapshot?, account: String? = "u1", selectedId: String? = nil
    ) -> WidgetContent {
        WidgetEntryResolver.resolve(
            snapshot: snapshot, accountUserId: account, selectedId: selectedId, now: now, calendar: utc
        )
    }

    // MARK: - Signed out

    @Test func nilSnapshot_isSignedOut() {
        #expect(resolve(nil) == .signedOut)
    }

    @Test func accountMismatch_isSignedOut() {
        #expect(resolve(snapshot([list("a", dueInDays: 3)], userId: "u1"), account: "u2") == .signedOut)
    }

    @Test func nilAccount_isSignedOut() {
        #expect(resolve(snapshot([list("a", dueInDays: 3)]), account: nil) == .signedOut)
    }

    // MARK: - No lists

    @Test func emptyLists_isNoLists() {
        #expect(resolve(snapshot([])) == .noLists)
    }

    // MARK: - Next up

    @Test func nilSelection_isNextUp() {
        let past = list("past", dueInDays: -2)
        let far = list("far", dueInDays: 20)
        let nearJoined = list("near", dueInDays: 4, isOwn: false)
        let content = resolve(snapshot([past, far, nearJoined]))
        #expect(content == .wishlist(nearJoined, upNext: [far]))
    }

    @Test func allPast_nextUpIsFirst() {
        let first = list("first", dueInDays: -10)
        let second = list("second", dueInDays: -1)
        #expect(resolve(snapshot([first, second])) == .wishlist(first, upNext: []))
    }

    // MARK: - Selection

    @Test func selectedPresent_showsIt() {
        let near = list("near", dueInDays: 2)
        let chosen = list("chosen", dueInDays: 30)
        let content = resolve(snapshot([near, chosen]), selectedId: "chosen")
        #expect(content == .wishlist(chosen, upNext: [near]))
    }

    @Test func selectedMissing_fallsBackToNextUp() {
        let near = list("near", dueInDays: 2)
        let far = list("far", dueInDays: 30)
        let content = resolve(snapshot([far, near]), selectedId: "deleted")
        #expect(content == .wishlist(near, upNext: [far]))
    }

    // MARK: - Up next

    @Test func upNext_excludesShownAndPast_maxTwo_sortedByDueDate() {
        let shown = list("shown", dueInDays: 50)
        let past = list("past", dueInDays: -1)
        let today = list("today", dueInDays: 0)
        let late = list("late", dueInDays: 40)
        let mid = list("mid", dueInDays: 9)
        let content = resolve(snapshot([late, shown, past, mid, today]), selectedId: "shown")
        #expect(content == .wishlist(shown, upNext: [today, mid]))
    }

    // MARK: - Configuration choices

    @Test func configurableLists_upcomingByDueDateThenPastMostRecentFirst() {
        let oldPast = list("oldPast", dueInDays: -30)
        let late = list("late", dueInDays: 40)
        let recentPast = list("recentPast", dueInDays: -1)
        let today = list("today", dueInDays: 0)
        let lists = WidgetEntryResolver.configurableLists(
            snapshot: snapshot([oldPast, late, recentPast, today]), accountUserId: "u1", now: now, calendar: utc
        )
        #expect(lists.map(\.id) == ["today", "late", "recentPast", "oldPast"])
    }

    @Test func configurableLists_accountMismatch_isEmpty() {
        let lists = WidgetEntryResolver.configurableLists(
            snapshot: snapshot([list("a", dueInDays: 1)], userId: "u1"), accountUserId: "u2", now: now, calendar: utc
        )
        #expect(lists.isEmpty)
    }

    @Test func ownerLabel_ownAndFriendLists() {
        #expect(WidgetEntryResolver.ownerLabel(for: list("a", dueInDays: 1)) == "Your list")
        #expect(WidgetEntryResolver.ownerLabel(for: list("b", dueInDays: 1, isOwn: false)) == "Minh's list")
    }

    @Test func ownerLabel_friendListWithoutName_isFriendsList() {
        let unnamed = WidgetWishlist(
            id: "c", name: "C", dueDate: now, theme: "coral", isOwn: false, ownerFirstName: nil,
            itemCount: 0, pickedCount: 0, items: []
        )
        #expect(WidgetEntryResolver.ownerLabel(for: unnamed) == "A friend's list")
    }

    // MARK: - Timeline

    @Test(arguments: [7, -8])
    func timelineDates_nowPlusSevenMidnights(offsetHours: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: offsetHours * 3600))
        let startOfToday = calendar.startOfDay(for: now)
        let localNow = try #require(calendar.date(bySettingHour: 21, minute: 15, second: 0, of: startOfToday))

        let dates = WidgetEntryResolver.timelineDates(now: localNow, calendar: calendar)

        #expect(dates.count == 8)
        #expect(dates.first == localNow)
        for offset in 1...7 {
            let expected = try #require(calendar.date(byAdding: .day, value: offset, to: startOfToday))
            #expect(dates[offset] == expected)
            #expect(calendar.startOfDay(for: dates[offset]) == dates[offset])
        }
    }
}
