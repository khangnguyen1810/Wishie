//
//  ShareDrainMessageTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

struct ShareDrainMessageTests {
    private func added(_ listId: String = "w1", _ name: String = "Birthday", duplicate: Bool = false) -> AddedItem {
        AddedItem(wishlistId: listId, wishlistName: name, wasDuplicate: duplicate)
    }

    @Test func oneItemOneList() {
        let toast = ShareDrainMessage.toast(for: ShareDrainReport(added: [added()]))
        #expect(toast?.text == "Added 1 item to Birthday")
        #expect(toast?.wishlistId == "w1")
    }

    @Test func threeItemsOneList() {
        let report = ShareDrainReport(added: [added(), added(), added()])
        let toast = ShareDrainMessage.toast(for: report)
        #expect(toast?.text == "Added 3 items to Birthday")
        #expect(toast?.wishlistId == "w1")
    }

    @Test func threeItemsTwoLists() {
        let report = ShareDrainReport(added: [added(), added(), added("w2", "Xmas")])
        let toast = ShareDrainMessage.toast(for: report)
        #expect(toast?.text == "Added 3 items to 2 lists")
        #expect(toast?.wishlistId == nil)
    }

    @Test func duplicatesCountAsAdded() {
        let report = ShareDrainReport(added: [added(), added(duplicate: true)])
        #expect(ShareDrainMessage.toast(for: report)?.text == "Added 2 items to Birthday")
    }

    @Test func noToastWhenNothingAdded() {
        #expect(ShareDrainMessage.toast(for: ShareDrainReport()) == nil)
    }

    @Test func noFailureTextWhenNothingFailed() {
        #expect(ShareDrainMessage.failureText(for: ShareDrainReport(added: [added()])) == nil)
    }

    @Test func failureTextListsEachFailureOnItsOwnLine() throws {
        let report = ShareDrainReport(failed: [
            FailedItem(name: "Lamp", wishlistName: "Birthday", reason: "The list no longer exists"),
            FailedItem(name: "Mug", wishlistName: "Xmas", reason: "You can't add to this list")
        ])
        let text = try #require(ShareDrainMessage.failureText(for: report))
        let lines = text.split(separator: "\n").map(String.init)
        #expect(lines.count == 2)
        #expect(lines[0].hasPrefix("Lamp") && lines[0].contains("The list no longer exists"))
        #expect(lines[1].hasPrefix("Mug") && lines[1].contains("You can't add to this list"))
    }

    // MARK: - Progress

    private func pending(_ listId: String = "w1", _ name: String = "Birthday") -> PendingShareItem {
        PendingShareItem(
            version: PendingShareItem.currentVersion, id: UUID().uuidString, userId: "u1",
            wishlistId: listId, wishlistName: name, url: "https://shopee.vn/p/1", name: "",
            imageFile: nil, createdAt: Date(timeIntervalSince1970: 0), attemptCount: 0
        )
    }

    @Test func progressOneItemOneList() {
        #expect(ShareDrainMessage.progress(for: [pending()]) == "Adding 1 item to Birthday…")
    }

    @Test func progressManyItemsOneList() {
        #expect(ShareDrainMessage.progress(for: [pending(), pending()]) == "Adding 2 items to Birthday…")
    }

    @Test func progressManyLists() {
        #expect(ShareDrainMessage.progress(for: [pending(), pending("w2", "Xmas")]) == "Adding 2 items to 2 lists…")
    }

    @Test func noProgressWithoutPendingItems() {
        #expect(ShareDrainMessage.progress(for: []) == nil)
    }
}
