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

    private let drain: @MainActor () async -> ShareDrainReport
    private let refreshWidget: @MainActor () async -> Void

    init(
        drain: @escaping @MainActor () async -> ShareDrainReport = { await ShareInboxProcessor.shared.drain() },
        refreshWidget: @escaping @MainActor () async -> Void = { _ = await WidgetRefresher.shared.refresh() }
    ) {
        self.drain = drain
        self.refreshWidget = refreshWidget
    }

    func drainAndPresent() async {
        let report = await drain()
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
