//
//  ShareDrainPresenterTests.swift
//  WishieTests
//

import Testing
@testable import Wishie

@MainActor
struct ShareDrainPresenterTests {
    private final class Counter {
        private(set) var count = 0
        func bump() { count += 1 }
    }

    private func makePresenter(report: ShareDrainReport, refreshes: Counter) -> ShareDrainPresenter {
        ShareDrainPresenter(
            drain: { report },
            refreshWidget: { refreshes.bump() }
        )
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
