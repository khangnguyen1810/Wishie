//
//  WidgetRefresher.swift
//  Wishie
//

import Foundation
import OSLog

/// Rebuilds the widget snapshot from the API without Home on screen (app backgrounding, background refresh).
final class WidgetRefresher: Sendable {
    static let shared = WidgetRefresher(
        service: WishlistService(),
        session: SessionStore.shared,
        writer: WidgetSnapshotStore.shared
    )

    private static let logger = Logger(subsystem: "com.khangnguyen.Wishie", category: "WidgetRefresher")

    private let service: any WishlistServiceProtocol
    private let session: SessionStore
    private let writer: any WidgetSnapshotWriting

    init(service: any WishlistServiceProtocol, session: SessionStore, writer: any WidgetSnapshotWriting) {
        self.service = service
        self.session = session
        self.writer = writer
    }

    /// Returns `false` without writing when signed out or when the fetch fails, so the previous snapshot stays.
    @discardableResult
    func refresh() async -> Bool {
        guard let userId = session.storedSession()?.userId else { return false }
        do {
            let wishlists = try await service.getUserWishlists().filter { !$0.isArchived }
            let owned = wishlists.filter { $0.members[userId] == .owner }
            let joined = wishlists.filter { $0.members[userId] == .member }
            async let ownedPairs = service.pairWithOwnerProfiles(owned)
            async let joinedPairs = service.pairWithOwnerProfiles(joined)
            let pairs = await (ownedPairs, joinedPairs)
            try Task.checkCancellation()
            let snapshot = WidgetSnapshotBuilder.build(userId: userId, owned: pairs.0, joined: pairs.1, now: Date())
            await writer.write(snapshot)
            return true
        } catch {
            Self.logger.error("Widget refresh failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
