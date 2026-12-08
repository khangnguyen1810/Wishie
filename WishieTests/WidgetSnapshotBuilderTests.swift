//
//  WidgetSnapshotBuilderTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

struct WidgetSnapshotBuilderTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func profile(_ firstName: String = "") -> UserModel {
        var user = UserModel()
        user.firstName = firstName
        return user
    }

    private func items(_ count: Int, mostDesired: Int? = nil, picked: Int = 0) -> [WishlistItem] {
        (1...count).map { index in
            WishlistItem(
                id: "\(index)",
                name: "Item \(index)",
                image: "https://example.com/\(index).jpg",
                isPicked: index <= picked,
                isMostDesired: index == mostDesired
            )
        }
    }

    private func build(
        owned: [(WishlistModel, UserModel)] = [],
        joined: [(WishlistModel, UserModel)] = []
    ) -> WidgetSnapshot {
        WidgetSnapshotBuilder.build(userId: "u1", owned: owned, joined: joined, now: now)
    }

    @Test func build_ownList_isOwnWithoutOwnerName() throws {
        let list = WishlistModel(id: "a", name: "Mine", userCreateId: "u1")
        let result = try #require(build(owned: [(list, profile("Me"))]).wishlists.first)
        #expect(result.isOwn)
        #expect(result.ownerFirstName == nil)
    }

    @Test func build_joinedList_carriesOwnerFirstName() throws {
        let list = WishlistModel(id: "b", name: "Friend", userCreateId: "u2")
        let result = try #require(build(joined: [(list, profile("Minh"))]).wishlists.first)
        #expect(result.ownerFirstName == "Minh")
        #expect(!result.isOwn)
    }

    @Test func build_joinedList_fallsBackToWishlistOwnerName() throws {
        let list = WishlistModel(id: "b", name: "Friend", userCreateId: "u2", ownerName: "Lan")
        let result = try #require(build(joined: [(list, profile())]).wishlists.first)
        #expect(result.ownerFirstName == "Lan")
    }

    @Test func build_excludesArchived() {
        let archived = WishlistModel(id: "x", name: "Old", userCreateId: "u1", isArchived: true)
        let active = WishlistModel(id: "y", name: "New", userCreateId: "u1")
        let result = build(owned: [(archived, profile()), (active, profile())], joined: [(archived, profile())])
        #expect(result.wishlists.map(\.id) == ["y"])
    }

    @Test func build_topWishFirst_thenListOrder_maxFive() throws {
        let list = WishlistModel(id: "a", name: "L", items: items(7, mostDesired: 4), userCreateId: "u1")
        let result = try #require(build(owned: [(list, profile())]).wishlists.first)
        #expect(result.items.map(\.id) == ["4", "1", "2", "3", "5"])
        #expect(result.itemCount == 7)
    }

    @Test func build_countsPicked() throws {
        let list = WishlistModel(id: "a", name: "L", items: items(9, picked: 2), userCreateId: "u1")
        let result = try #require(build(owned: [(list, profile())]).wishlists.first)
        #expect(result.pickedCount == 2)
        #expect(result.itemCount == 9)
    }

    @Test func build_carriesImageURLAndNoImageFile() throws {
        let list = WishlistModel(id: "a", name: "L", items: items(1), userCreateId: "u1")
        let item = try #require(build(owned: [(list, profile())]).wishlists.first?.items.first)
        #expect(item.imageURL == "https://example.com/1.jpg")
        #expect(item.imageFile == nil)
    }

    @Test func build_setsVersionUserAndTheme() throws {
        let mint = WishlistModel(id: "a", name: "L", themeColor: "mint", userCreateId: "u1")
        let unknown = WishlistModel(id: "b", name: "M", themeColor: "nonsense", userCreateId: "u1")
        let result = build(owned: [(mint, profile()), (unknown, profile())])
        #expect(result.version == 1)
        #expect(result.userId == "u1")
        #expect(result.generatedAt == now)
        #expect(result.wishlists.map(\.theme) == ["mint", "coral"])
    }

    @Test func snapshot_roundTripsThroughJSON() throws {
        let list = WishlistModel(id: "a", name: "L", items: items(2), userCreateId: "u1")
        let snapshot = build(owned: [(list, profile())])
        let data = try JSONEncoder().encode(snapshot)
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: data) == snapshot)
    }
}
