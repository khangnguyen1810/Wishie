//
//  ShareDrainPresenter.swift
//  Wishie
//

import Foundation

struct ShareDrainToast: Equatable, Identifiable {
    let id: UUID
    let text: String
    let wishlistId: String?
    /// Upload still running: the toast shows a spinner, stays up and ignores taps.
    let isInProgress: Bool

    init(id: UUID = UUID(), text: String, wishlistId: String?, isInProgress: Bool = false) {
        self.id = id
        self.text = text
        self.wishlistId = wishlistId
        self.isInProgress = isInProgress
    }
}

/// Runs the share-inbox drain while the app is in the foreground and publishes what happened.
@MainActor
final class ShareDrainPresenter: ObservableObject {
    @Published var toast: ShareDrainToast?
    @Published var failureText: String?
    /// Bumped after a drain that added items, so screens showing wishlists can reload.
    @Published private(set) var itemsAddedCount = 0

    private var isDraining = false
    private let stash: any ShareReportStashing
    private let currentUserId: @MainActor () async -> String?
    private let drain: @MainActor () async -> ShareDrainReport
    private let refreshWidget: @MainActor () async -> Void
    private let pendingItems: @MainActor () async -> [PendingShareItem]

    init(
        drain: @escaping @MainActor () async -> ShareDrainReport = { await ShareInboxProcessor.shared.drain() },
        refreshWidget: @escaping @MainActor () async -> Void = { _ = await WidgetRefresher.shared.refresh() },
        stash: any ShareReportStashing = FileShareReportStash.shared,
        pendingItems: @escaping @MainActor () async -> [PendingShareItem] = { await ShareInboxProcessor.shared.pendingItems() },
        currentUserId: @escaping @MainActor () async -> String? = { await SessionStore.shared.current()?.userId }
    ) {
        self.stash = stash
        self.currentUserId = currentUserId
        self.drain = drain
        self.refreshWidget = refreshWidget
        self.pendingItems = pendingItems
    }

    func drainAndPresent() async {
        // Launch and sign-in triggers can overlap; they would share one drain and present it twice.
        guard !isDraining else { return }
        isDraining = true
        defer { isDraining = false }
        let progress = ShareDrainMessage.progress(for: await pendingItems()).map {
            ShareDrainToast(text: $0, wishlistId: nil, isInProgress: true)
        }
        if let progress { toast = progress }
        // The drain records its own report (and any background run's) in the stash; the returned copy is
        // also handed to every caller that joined the run, so presenting it as well would show it twice.
        _ = await drain()
        let report: ShareDrainReport? = if let userId = await currentUserId() { stash.take(userId: userId) } else { nil }

        if let report, let message = ShareDrainMessage.toast(for: report) {
            // Reuse the progress toast's id so the banner updates in place instead of sliding in again.
            toast = ShareDrainToast(id: progress?.id ?? UUID(), text: message.text, wishlistId: message.wishlistId)
        } else if toast?.isInProgress == true {
            toast = nil
        }
        guard let report else { return }
        if let text = ShareDrainMessage.failureText(for: report) {
            failureText = text
        }
        if !report.added.isEmpty {
            itemsAddedCount += 1
            // Last: it reloads every list, and the toast above shouldn't wait for it.
            await refreshWidget()
        }
    }
}
