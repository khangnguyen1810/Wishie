//
//  InMemoryShareReportStash.swift
//  WishieTests
//

import Foundation
import os
@testable import Wishie

/// `ShareReportStashing` with the file stash's merge/take rules, kept in memory and counting merges.
final class InMemoryShareReportStash: ShareReportStashing {
    private struct State {
        var userId: String?
        var report = ShareDrainReport()
        var mergeCount = 0
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    var mergeCount: Int { state.withLock { $0.mergeCount } }

    func merge(_ report: ShareDrainReport, userId: String) {
        state.withLock { state in
            state.mergeCount += 1
            state.report = state.userId == userId ? state.report.merged(with: report) : report
            state.userId = userId
        }
    }

    func take(userId: String) -> ShareDrainReport? {
        state.withLock { state in
            defer {
                state.userId = nil
                state.report = ShareDrainReport()
            }
            return state.userId == userId ? state.report : nil
        }
    }
}
