//
//  ShareDrainPresenterTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

@MainActor
struct ShareDrainPresenterTests {
    private final class Counter {
        private(set) var count = 0
        func bump() { count += 1 }
    }

    private final class MemoryStash: ShareReportStashing, @unchecked Sendable {
        private let lock = NSLock()
        private var stored: (userId: String, report: ShareDrainReport)?
        func merge(_ report: ShareDrainReport, userId: String) {
            lock.lock(); defer { lock.unlock() }
            stored = (userId, report)
        }
        func take(userId: String) -> ShareDrainReport? {
            lock.lock(); defer { lock.unlock() }
            defer { stored = nil }
            return stored?.userId == userId ? stored?.report : nil
        }
    }

    private func makePresenter(
        report: ShareDrainReport,
        refreshes: Counter,
        stash: any ShareReportStashing = MemoryStash()
    ) -> ShareDrainPresenter {
        ShareDrainPresenter(
            drain: { report },
            refreshWidget: { refreshes.bump() },
            stash: stash,
            currentUserId: { "u1" }
        )
    }

    private let backgroundReport = ShareDrainReport(
        added: [AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: false)]
    )

    @Test func stashedBackgroundReportIsShownWhenFreshDrainIsEmpty() async {
        let stash = MemoryStash()
        stash.merge(backgroundReport, userId: "u1")
        let presenter = makePresenter(report: ShareDrainReport(), refreshes: Counter(), stash: stash)

        await presenter.drainAndPresent()

        #expect(presenter.toast?.text == "Added 1 item to Birthday")
        #expect(presenter.itemsAddedCount == 1)
        #expect(stash.take(userId: "u1") == nil)
    }

    @Test func stashOfAnotherUserIsDiscardedAndNotShown() async {
        let stash = MemoryStash()
        stash.merge(backgroundReport, userId: "u2")
        let presenter = makePresenter(report: ShareDrainReport(), refreshes: Counter(), stash: stash)

        await presenter.drainAndPresent()

        #expect(presenter.toast == nil)
        #expect(stash.take(userId: "u2") == nil)
    }

    @Test func overlappingCallsPresentOnce() async {
        let gate = AsyncGate()
        let refreshes = Counter()
        let report = backgroundReport
        let presenter = ShareDrainPresenter(
            drain: { try? await gate.wait(); return report },
            refreshWidget: { refreshes.bump() },
            stash: MemoryStash(),
            currentUserId: { "u1" }
        )

        let first = Task { await presenter.drainAndPresent() }
        await gate.waitUntilEntered()
        await presenter.drainAndPresent()
        gate.open()
        await first.value

        #expect(presenter.itemsAddedCount == 1)
        #expect(refreshes.count == 1)
        #expect(presenter.toast?.text == "Added 1 item to Birthday")
    }

    @Test func addedItemsSetToastBumpCountAndRefreshWidget() async {
        let refreshes = Counter()
        let report = ShareDrainReport(added: [AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: false)])
        let presenter = makePresenter(report: report, refreshes: refreshes)

        await presenter.drainAndPresent()

        #expect(presenter.toast?.text == "Added 1 item to Birthday")
        #expect(presenter.failureText == nil)
        #expect(presenter.itemsAddedCount == 1)
        #expect(refreshes.count == 1)
    }

    @Test func failuresOnlySetFailureTextWithoutBumpOrRefresh() async {
        let refreshes = Counter()
        let report = ShareDrainReport(failed: [FailedItem(name: "Lamp", wishlistName: "Birthday", reason: "Gone")])
        let presenter = makePresenter(report: report, refreshes: refreshes)

        await presenter.drainAndPresent()

        #expect(presenter.toast == nil)
        #expect(presenter.failureText?.contains("Lamp") == true)
        #expect(presenter.itemsAddedCount == 0)
        #expect(refreshes.count == 0)
    }

    @Test func emptyReportChangesNothing() async {
        let refreshes = Counter()
        let presenter = makePresenter(report: ShareDrainReport(), refreshes: refreshes)

        await presenter.drainAndPresent()

        #expect(presenter.toast == nil)
        #expect(presenter.failureText == nil)
        #expect(presenter.itemsAddedCount == 0)
        #expect(refreshes.count == 0)
    }
}
