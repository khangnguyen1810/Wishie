//
//  ShareReportStashTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

struct ShareReportStashTests {
    private func makeStash() -> FileShareReportStash {
        FileShareReportStash(url: FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString).appending(path: "report.json"))
    }

    private let added = AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: false)
    private let failed = FailedItem(name: "Lamp", wishlistName: "Birthday", reason: "Gone")

    @Test func roundTripAndClearsAfterTake() {
        let stash = makeStash()
        stash.merge(ShareDrainReport(added: [added], failed: [failed]), userId: "u1")

        #expect(stash.take(userId: "u1") == ShareDrainReport(added: [added], failed: [failed]))
        #expect(stash.take(userId: "u1") == nil)
    }

    @Test func mergeAppendsForSameUser() {
        let stash = makeStash()
        stash.merge(ShareDrainReport(added: [added]), userId: "u1")
        stash.merge(ShareDrainReport(failed: [failed]), userId: "u1")

        #expect(stash.take(userId: "u1") == ShareDrainReport(added: [added], failed: [failed]))
    }

    @Test func mergeReplacesStashOfAnotherUser() {
        let stash = makeStash()
        stash.merge(ShareDrainReport(added: [added]), userId: "u1")
        stash.merge(ShareDrainReport(failed: [failed]), userId: "u2")

        #expect(stash.take(userId: "u2") == ShareDrainReport(failed: [failed]))
    }

    @Test func takeForAnotherUserDiscardsAndReturnsNil() {
        let stash = makeStash()
        stash.merge(ShareDrainReport(added: [added]), userId: "u1")

        #expect(stash.take(userId: "u2") == nil)
        #expect(stash.take(userId: "u1") == nil)
    }
}
