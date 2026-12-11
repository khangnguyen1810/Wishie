//
//  MockShareInboxStore.swift
//  WishieTests
//

import Foundation
@testable import Wishie

/// In-memory `ShareInboxStoring` that records what the code under test removed and updated.
actor MockShareInboxStore: ShareInboxStoring {
    private var items: [String: PendingShareItem] = [:]
    private(set) var images: [String: Data] = [:]
    private(set) var removedIds: [String] = []
    private(set) var updated: [PendingShareItem] = []
    private(set) var removeItemsCalls: [String] = []

    init(items: [PendingShareItem] = [], images: [String: Data] = [:]) {
        self.items = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        self.images = images
    }

    func pendingItems() -> [PendingShareItem] {
        items.values.sorted { $0.createdAt < $1.createdAt }
    }

    func add(_ item: PendingShareItem, imageJPEG: Data?) throws(ShareInboxError) {
        items[item.id] = item
        if let imageJPEG { images[item.id] = imageJPEG }
    }

    func update(_ item: PendingShareItem) {
        items[item.id] = item
        updated.append(item)
    }

    func remove(id: String) {
        items[id] = nil
        images[id] = nil
        removedIds.append(id)
    }

    func imageData(for item: PendingShareItem) -> Data? {
        images[item.id]
    }

    func removeAll() {
        items.removeAll()
        images.removeAll()
    }

    func removeItems(notOwnedBy userId: String) {
        removeItemsCalls.append(userId)
        for item in items.values where item.userId != userId {
            remove(id: item.id)
        }
    }

    /// The store is cleared from a queued task; poll briefly instead of sleeping a fixed time.
    func waitUntilEmpty(timeout: Duration = .seconds(2)) async {
        let deadline = ContinuousClock.now + timeout
        while !items.isEmpty && ContinuousClock.now < deadline {
            await Task.yield()
        }
    }
}
