//
//  ShareDrainPresenter.swift
//  Wishie
//

import Foundation

struct ShareDrainToast: Equatable, Identifiable {
    let id = UUID()
    let text: String
    let wishlistId: String?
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

    init(
        drain: @escaping @MainActor () async -> ShareDrainReport = { await ShareInboxProcessor.shared.drain() },
        refreshWidget: @escaping @MainActor () async -> Void = { _ = await WidgetRefresher.shared.refresh() },
        stash: any ShareReportStashing = FileShareReportStash.shared,
        currentUserId: @escaping @MainActor () async -> String? = { await SessionStore.shared.current()?.userId }
    ) {
        self.stash = stash
        self.currentUserId = currentUserId
        self.drain = drain
        self.refreshWidget = refreshWidget
    }

    func drainAndPresent() async {
        // Launch and sign-in triggers can overlap; they would share one drain and present it twice.
        guard !isDraining else { return }
        isDraining = true
        defer { isDraining = false }
        // The drain records its own report (and any background run's) in the stash; the returned copy is
        // also handed to every caller that joined the run, so presenting it as well would show it twice.
        _ = await drain()
        guard let userId = await currentUserId(), let report = stash.take(userId: userId) else { return }
        if !report.added.isEmpty {
            await refreshWidget()
            itemsAddedCount += 1
        }
        if let message = ShareDrainMessage.toast(for: report) {
            toast = ShareDrainToast(text: message.text, wishlistId: message.wishlistId)
        }
        if let text = ShareDrainMessage.failureText(for: report) {
            failureText = text
        }
    }
}
