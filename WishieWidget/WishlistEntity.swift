//
//  WishlistEntity.swift
//  WishieWidget
//

import AppIntents
import Foundation

/// A wishlist the user can pin to the widget, built from the snapshot the app wrote to the App Group.
struct WishlistEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Wishlist"
    static let defaultQuery = WishlistEntityQuery()

    /// Not a real list: the edit sheet's default choice, which follows the nearest due date.
    static let nextUp = WishlistEntity(id: "wishie.next-up", name: "Next up", subtitle: "Nearest due date")

    let id: String
    let name: String
    let subtitle: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(subtitle)")
    }

    /// The list id to show, or `nil` for Next up.
    var selectedWishlistId: String? {
        id == Self.nextUp.id ? nil : id
    }
}

extension WishlistEntity {
    init(_ list: WidgetWishlist) {
        self.init(id: list.id, name: list.name, subtitle: WidgetEntryResolver.ownerLabel(for: list))
    }
}

struct WishlistEntityQuery: EntityQuery {
    func entities(for identifiers: [WishlistEntity.ID]) async throws -> [WishlistEntity] {
        let all = [WishlistEntity.nextUp] + configurableEntities()
        return all.filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WishlistEntity] {
        [WishlistEntity.nextUp] + configurableEntities()
    }

    func defaultResult() async -> WishlistEntity? {
        WishlistEntity.nextUp
    }

    private func configurableEntities() -> [WishlistEntity] {
        guard let root = WidgetStorage.rootDirectory() else { return [] }
        let reader = WidgetSnapshotReader(root: root)
        return WidgetEntryResolver.configurableLists(
            snapshot: reader.snapshot(),
            accountUserId: reader.accountUserId(),
            now: Date(),
            calendar: .current
        )
        .map(WishlistEntity.init)
    }
}
