import Testing
import Foundation
@testable import Wishie

struct WishlistDetailSummaryTests {
    private let calendar = Calendar(identifier: .gregorian)
    private var today: Date { date(2026, 12, 18) }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func items(_ count: Int, picked: Int = 0) -> [WishlistItem] {
        (0..<count).map { WishlistItem(id: "\($0)", isPicked: $0 < picked) }
    }

    private func summary(
        items: [WishlistItem] = [],
        due: Date? = nil,
        description: String = "",
        members: [String: WishlistRole] = ["owner": .owner],
        profiles: [String: UserModel] = [:],
        viewer: String? = "owner",
        ownerName: String = "Khang"
    ) -> WishlistDetailSummary {
        let wishlist = WishlistModel(
            id: "w", name: "w", description: description, dueDate: due ?? date(2026, 12, 25), items: items,
            userCreateId: "owner", members: members, memberProfiles: profiles
        )
        return WishlistDetailSummary(wishlist: wishlist, ownerName: ownerName, currentUserId: viewer, now: today, calendar: calendar)
    }

    private func user(_ name: String) -> UserModel {
        var user = UserModel()
        user.firstName = name
        return user
    }

    private let trio: [String: WishlistRole] = ["owner": .owner, "me": .member, "t": .member]
    private var trioProfiles: [String: UserModel] { ["owner": user("Khang"), "me": user("Me"), "t": user("T")] }

    @Test func countsAndPickedText() {
        let result = summary(items: items(3, picked: 1))
        #expect(result.itemCount == 3)
        #expect(result.pickedCount == 1)
        #expect(result.pickedText == "1/3")
        #expect(result.itemsLabel == "items")
    }

    @Test func singleItemLabel() {
        #expect(summary(items: items(1)).itemsLabel == "item")
    }

    @Test func emptyListPickedText() {
        #expect(summary().pickedText == "0/0")
    }

    @Test func dueThisYearOmitsYear() {
        #expect(summary(due: date(2026, 12, 25)).dueText == "25 Dec")
    }

    @Test func dueNextYearShowsYear() {
        #expect(summary(due: date(2027, 1, 13)).dueText == "13 Jan 2027")
    }

    @Test func duePastYearShowsYear() {
        #expect(summary(due: date(2025, 12, 25)).dueText == "25 Dec 2025")
    }

    @Test func ownerWithNoFriends() {
        let result = summary()
        #expect(result.friendCount == 0)
        #expect(result.friendsTitle == "No friends yet")
        #expect(result.friendsSubtitle == "Share the QR to invite them")
    }

    @Test func loneMemberSeesOnlyYou() {
        let result = summary(members: ["owner": .owner, "me": .member], viewer: "me")
        #expect(result.friendCount == 0)
        #expect(result.friendsTitle == "Only you so far")
        #expect(result.friendsSubtitle == "Nobody has picked a gift yet")
    }

    @Test func viewerIsNotAFriend() {
        let result = summary(members: trio, profiles: trioProfiles, viewer: "me")
        #expect(result.friends.map(\.firstName) == ["T"])
        #expect(result.friendCount == 1)
        #expect(result.friendsTitle == "1 friend joined")
    }

    @Test func ownerIsNeverAFriend() {
        let result = summary(members: trio, profiles: trioProfiles, viewer: "owner")
        #expect(result.friendCount == 2)
        #expect(result.friends.map(\.firstName) == ["Me", "T"])
        #expect(result.friendsTitle == "2 friends joined")
    }

    @Test func memberWithoutProfileCountsButHasNoCircle() {
        let result = summary(members: trio, profiles: ["t": user("T")], viewer: "owner")
        #expect(result.friendCount == 2)
        #expect(result.friends.map(\.firstName) == ["T"])
    }

    @Test func pickedSubtitle() {
        func subtitle(_ picked: Int) -> String {
            summary(items: items(3, picked: picked), members: trio, profiles: trioProfiles, viewer: "owner").friendsSubtitle
        }
        #expect(subtitle(0) == "Nobody has picked a gift yet")
        #expect(subtitle(1) == "1 gift picked")
        #expect(subtitle(2) == "2 gifts picked")
    }

    @Test func bylineWithDescription() {
        #expect(summary(description: "Noel celebration").bylineText == "by Khang · Noel celebration")
    }

    @Test func bylineWithoutDescription() {
        #expect(summary(description: "").bylineText == "by Khang")
        #expect(summary(description: "  \n ").bylineText == "by Khang")
    }

    @Test func bylineWithEmptyOwnerShowsOnlyDescription() {
        #expect(summary(description: "Noel celebration", ownerName: "  ").bylineText == "Noel celebration")
    }

    @Test func bylineWithEmptyOwnerAndNoDescriptionIsEmpty() {
        #expect(summary(description: "", ownerName: "").bylineText == "")
    }

    @Test func memberSeesOtherFriendsAndPickedGift() {
        let members: [String: WishlistRole] = ["owner": .owner, "me": .member, "a": .member, "b": .member]
        let result = summary(items: items(3, picked: 1), members: members, viewer: "me")
        #expect(result.friendsTitle == "2 friends joined")
        #expect(result.friendsSubtitle == "1 gift picked")
    }

    @Test func accessibilitySummary() {
        #expect(summary(items: items(10)).accessibilitySummary == "10 items, 0 of 10 picked, due 25 December")
    }

    @Test func accessibilitySummaryAddsYearInAnotherYear() {
        #expect(summary(due: date(2027, 1, 13)).accessibilitySummary == "0 items, 0 of 0 picked, due 13 January 2027")
    }
}
