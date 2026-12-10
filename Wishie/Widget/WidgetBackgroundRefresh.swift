//
//  WidgetBackgroundRefresh.swift
//  Wishie
//

import BackgroundTasks
import Foundation
import OSLog
import os

/// Keeps the widget snapshot fresh while the app isn't running, via `BGAppRefreshTask`.
enum WidgetBackgroundRefresh {
    static let taskId = "com.khangnguyen.Wishie.widget-refresh"
    private static let refreshInterval: TimeInterval = 4 * 3600
    private static let logger = Logger(subsystem: "com.khangnguyen.Wishie", category: "WidgetBackgroundRefresh")

    /// Must be called before the app finishes launching.
    static func register() {
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(task)
        }
        if !registered {
            logger.error("Widget refresh task registration failed")
        }
    }

    static func makeRequest(now: Date) -> BGAppRefreshTaskRequest {
        let request = BGAppRefreshTaskRequest(identifier: taskId)
        request.earliestBeginDate = now.addingTimeInterval(refreshInterval)
        return request
    }

    /// Signed-out users have nothing to show, so nothing is scheduled for them.
    static func schedule(
        now: Date = .now,
        hasSession: Bool = SessionStore.shared.storedSession() != nil,
        submit: (BGAppRefreshTaskRequest) throws -> Void = { try BGTaskScheduler.shared.submit($0) }
    ) {
        guard hasSession else { return }
        do {
            try submit(makeRequest(now: now))
        } catch {
            logger.error("Cannot schedule widget refresh: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Accounts that signed in before the widget shipped have no marker, which would leave their widget signed-out.
    static func syncAccountMarker(session: AuthSession?, writer: any WidgetSnapshotWriting) async {
        guard let session else { return }
        await writer.setAccount(userId: session.userId)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let box = TaskBox(task)
        let work = Task {
            var success = await WidgetRefresher.shared.refresh()
            let report = await ShareInboxProcessor.shared.drain()
            if !report.isEmpty, let userId = await SessionStore.shared.current()?.userId {
                // Background drains are silent; the next foreground drain shows what happened.
                FileShareReportStash.shared.merge(report, userId: userId)
            }
            if !report.added.isEmpty {
                success = await WidgetRefresher.shared.refresh() && success
            }
            box.complete(success: success)
        }
        task.expirationHandler = {
            // The shared drain is single-flight with foreground callers and idempotent per item, so it is
            // left running; only the completion report must not wait for it.
            work.cancel()
            box.complete(success: false)
        }
    }

    /// Safe: BGTask is documented as callable from any thread, and it is only used to report completion.
    /// The lock makes sure completion is reported exactly once, whichever of the work or the expiration comes first.
    private final class TaskBox: @unchecked Sendable {
        private let task: BGAppRefreshTask
        private let isCompleted = OSAllocatedUnfairLock(initialState: false)

        init(_ task: BGAppRefreshTask) { self.task = task }

        func complete(success: Bool) {
            let isFirst = isCompleted.withLock { done -> Bool in
                if done { return false }
                done = true
                return true
            }
            if isFirst { task.setTaskCompleted(success: success) }
        }
    }
}
