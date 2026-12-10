//
//  ShareListOptionsTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

struct ShareListOptionsTests {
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

    private func make(
        _ snapshot: WidgetSnapshot?, account: String? = "u1", lastUsedId: String? = nil
    ) -> ShareListState {
        ShareListState.make(snapshot: snapshot, accountUserId: account, lastUsedId: lastUsedId, now: now, calendar: utc)
    }

    private func readyIds(_ state: ShareListState) -> (ids: [String], preselectedId: String)? {
        guard case let .ready(options, preselectedId) = state else { return nil }
        return (options.map(\.id), preselectedId)
    }

    // MARK: - Signed out

    @Test func nilSnapshot_isSignedOut() {
        #expect(make(nil) == .signedOut)
    }

    @Test func nilAccount_isSignedOut() {
        #expect(make(snapshot([list("a", dueInDays: 3)]), account: nil) == .signedOut)
    }

    @Test func accountMismatch_isSignedOut() {
        #expect(make(snapshot([list("a", dueInDays: 3)], userId: "u1"), account: "u2") == .signedOut)
    }

    // MARK: - No lists

    @Test func onlyFriendsLists_isNoLists() {
        let lists = [list("f1", dueInDays: 3, isOwn: false), list("f2", dueInDays: 9, isOwn: false)]
        #expect(make(snapshot(lists)) == .noLists)
    }

    @Test func emptyLists_isNoLists() {
        #expect(make(snapshot([])) == .noLists)
    }

    // MARK: - Ordering and countdown text

    @Test func upcomingAscendingThenPast_preselectsNearest() throws {
        let lists = [
            list("far", dueInDays: 53),
            list("friend", dueInDays: 1, isOwn: false),
            list("near", dueInDays: 12),
            list("past", dueInDays: -3),
        ]
        let state = make(snapshot(lists))

        let ready = try #require(readyIds(state))
        #expect(ready.ids == ["near", "far", "past"])
        #expect(ready.preselectedId == "near")

        guard case let .ready(options, _) = state else { return }
        #expect(options.map(\.daysLeftText) == ["12d", "53d", "Past"])
        let expected = [days(12), days(53), days(-3)].map {
            WishlistRules.countdown(to: $0, today: now, calendar: utc).short
        }
        #expect(options.map(\.daysLeftText) == expected)
        #expect(options.first == ShareListOption(id: "near", name: "List near", theme: "coral", daysLeftText: "12d"))
    }

    @Test func dueToday_comesBeforeFutureLists() throws {
        let lists = [list("later", dueInDays: 2), list("today", dueInDays: 0)]
        let ready = try #require(readyIds(make(snapshot(lists))))
        #expect(ready.ids == ["today", "later"])
    }

    @Test func pastLists_mostRecentFirst() throws {
        let lists = [list("long-ago", dueInDays: -30), list("recent", dueInDays: -1), list("mid", dueInDays: -7)]
        let ready = try #require(readyIds(make(snapshot(lists))))
        #expect(ready.ids == ["recent", "mid", "long-ago"])
        #expect(ready.preselectedId == "recent")
    }

    // MARK: - Preselection

    @Test func lastUsedAmongOptions_isPreselected() throws {
        let lists = [list("near", dueInDays: 12), list("far", dueInDays: 53)]
        let ready = try #require(readyIds(make(snapshot(lists), lastUsedId: "far")))
        #expect(ready.preselectedId == "far")
        #expect(ready.ids == ["near", "far"])
    }

    @Test(arguments: ["gone", "friend"])
    func lastUsedNotAmongOptions_fallsBackToFirst(lastUsedId: String) throws {
        let lists = [list("far", dueInDays: 53), list("near", dueInDays: 12), list("friend", dueInDays: 1, isOwn: false)]
        let ready = try #require(readyIds(make(snapshot(lists), lastUsedId: lastUsedId)))
        #expect(ready.preselectedId == "near")
    }
}
