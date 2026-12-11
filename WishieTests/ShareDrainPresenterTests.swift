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

    /// Stands in for `ShareInboxProcessor.drain()`, which records a non-empty run in the stash before returning it.
    private func makePresenter(
        report: ShareDrainReport,
        refreshes: Counter,
        stash: InMemoryShareReportStash = InMemoryShareReportStash()
    ) -> ShareDrainPresenter {
        ShareDrainPresenter(
            drain: {
                if !report.isEmpty { stash.merge(report, userId: "u1") }
                return report
            },
            refreshWidget: { refreshes.bump() },
            stash: stash,
            currentUserId: { "u1" }
        )
    }

    private let backgroundReport = ShareDrainReport(
        added: [AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: false)]
    )

    @Test func stashedBackgroundReportIsShownWhenFreshDrainIsEmpty() async {
        let stash = InMemoryShareReportStash()
        stash.merge(backgroundReport, userId: "u1")
        let presenter = makePresenter(report: ShareDrainReport(), refreshes: Counter(), stash: stash)

        await presenter.drainAndPresent()

        #expect(presenter.toast?.text == "Added 1 item to Birthday")
        #expect(presenter.itemsAddedCount == 1)
        #expect(stash.take(userId: "u1") == nil)
    }

    @Test func stashOfAnotherUserIsDiscardedAndNotShown() async {
        let stash = InMemoryShareReportStash()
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
        let stash = InMemoryShareReportStash()
        let presenter = ShareDrainPresenter(
            drain: {
                try? await gate.wait()
                stash.merge(report, userId: "u1")
                return report
            },
            refreshWidget: { refreshes.bump() },
            stash: stash,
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

    /// The drain both records and returns its report; presenting both would double the counts.
    @Test func reportRecordedByTheDrainIsPresentedOnce() async {
        let stash = InMemoryShareReportStash()
        let presenter = makePresenter(report: backgroundReport, refreshes: Counter(), stash: stash)

        await presenter.drainAndPresent()

        #expect(presenter.toast?.text == "Added 1 item to Birthday")
        #expect(stash.take(userId: "u1") == nil)
    }

    @Test func foregroundDrainJoiningBackgroundRunPresentsItemsOnce() async throws {
        let item = PendingShareItem(
            version: PendingShareItem.currentVersion, id: UUID().uuidString, userId: "u1",
            wishlistId: "w1", wishlistName: "Birthday", url: "https://shopee.vn/p/1", name: "Lamp",
            imageFile: nil, createdAt: Date(timeIntervalSince1970: 1_000), attemptCount: 0
        )
        let service = MockWishlistService()
        let gate = AsyncGate()
        service.addWishlistItemGate = gate
        let stash = InMemoryShareReportStash()
        let processor = ShareInboxProcessor(
            inbox: MockShareInboxStore(items: [item]), service: service,
            metadata: MockProductMetadataService(), stash: stash, currentUserId: { "u1" }
        )
        let refreshes = Counter()
        let presenter = ShareDrainPresenter(
            drain: { await processor.drain() },
            refreshWidget: { refreshes.bump() },
            stash: stash,
            currentUserId: { "u1" }
        )

        // Like the BGAppRefreshTask handler: drains and only uses the report to decide on a widget refresh.
        let background = Task { await processor.drain() }
        await gate.waitUntilEntered()
        let foreground = Task { await presenter.drainAndPresent() }
        for _ in 0..<20 { await Task.yield() }
        gate.open()
        _ = await background.value
        await foreground.value

        #expect(service.addedItems.count == 1)
        #expect(presenter.toast?.text == "Added 1 item to Birthday")
        #expect(presenter.itemsAddedCount == 1)

        // Nothing left over to show again on the next launch.
        presenter.toast = nil
        await presenter.drainAndPresent()
        #expect(presenter.toast == nil)
        #expect(presenter.itemsAddedCount == 1)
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
