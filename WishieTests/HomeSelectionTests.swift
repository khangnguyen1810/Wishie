//
//  HomeSelectionTests.swift
//  WishieTests
//

import Testing
import Foundation
@testable import Wishie

struct HomeSelectionTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12))!

    private func detail(_ id: String, fromInfo: Bool = false) -> Route {
        .wishListDetailScreen(wishlistId: id, isFromInfo: fromInfo)
    }

    private func editInfo(_ id: String = "a") -> Route {
        .editWishlistInfo(wishlistId: id, user: UserModel())
    }

    private func info() -> Route {
        .wishListInfoScreen(preview: WishlistJoinPreview(
            code: "abc123", id: "j", name: "Joined", description: "", dueDate: today,
            themeColor: nil, itemCount: 0, ownerName: nil
        ))
    }

    private func list(_ id: String, dueInDays days: Int) -> WishlistModel {
        let due = calendar.date(byAdding: .day, value: days, to: today)!
        return WishlistModel(id: id, name: id, dueDate: due, userCreateId: "owner", members: ["owner": .owner])
    }

    private func input(
        mode: WindowLayoutMode = .split,
        path: [Route] = [],
        isListReady: Bool = true,
        isTutorialActive: Bool = false,
        tabWishlists: [WishlistModel]? = nil,
        createdWishlistId: String? = nil,
        excludedWishlistId: String? = nil
    ) -> HomeAutoSelectionInput {
        HomeAutoSelectionInput(
            mode: mode, path: path, isListReady: isListReady, isTutorialActive: isTutorialActive,
            tabWishlists: tabWishlists ?? [list("a", dueInDays: 5)], createdWishlistId: createdWishlistId,
            excludedWishlistId: excludedWishlistId
        )
    }

    // MARK: - Open wishlist

    @Test func openIdIsNilForEmptyPath() {
        #expect(HomeSelection.openWishlistId(in: []) == nil)
    }

    @Test func openIdForDetailAlone() {
        #expect(HomeSelection.openWishlistId(in: [detail("a")]) == "a")
    }

    @Test func openIdForDetailUnderEditInfo() {
        #expect(HomeSelection.openWishlistId(in: [detail("a"), editInfo()]) == "a")
    }

    @Test func openIdUsesTheTopmostDetail() {
        let path: [Route] = [.scanQRCode, info(), detail("j", fromInfo: true)]
        #expect(HomeSelection.openWishlistId(in: path) == "j")
    }

    // MARK: - Sidebar

    @Test(arguments: [[], [Route.wishListDetailScreen(wishlistId: "a", isFromInfo: false)]])
    func sidebarShowsInSplit(path: [Route]) {
        #expect(HomeSelection.showsSidebar(mode: .split, path: path))
    }

    @Test(arguments: [WindowLayoutMode.phone, .column])
    func sidebarNeverShowsOutsideSplit(mode: WindowLayoutMode) {
        #expect(!HomeSelection.showsSidebar(mode: mode, path: []))
        #expect(!HomeSelection.showsSidebar(mode: mode, path: [detail("a")]))
    }

    @Test func sidebarHidesUnderFullWindowScreens() {
        let paths: [[Route]] = [
            [.createNew], [detail("a"), editInfo()], [.archivedWishlists], [.scanQRCode],
        ]
        for path in paths {
            #expect(!HomeSelection.showsSidebar(mode: .split, path: path))
        }
    }

    // MARK: - Display order

    @Test func displayOrderPutsTheFeaturedFirst() {
        let lists = [list("past", dueInDays: -3), list("far", dueInDays: 10), list("near", dueInDays: 2)]
        let ordered = HomeSelection.displayOrder(lists, today: today, calendar: calendar) { $0 }
        #expect(ordered.map(\.id) == ["near", "past", "far"])
    }

    @Test func displayOrderOfNothingIsEmpty() {
        let ordered = HomeSelection.displayOrder([WishlistModel](), today: today, calendar: calendar) { $0 }
        #expect(ordered.isEmpty)
    }

    // MARK: - Automatic selection

    @Test func automaticSelectionPicksTheNearestUpcoming() {
        let lists = [list("past", dueInDays: -3), list("far", dueInDays: 10), list("near", dueInDays: 2)]
        #expect(HomeSelection.automaticSelection(input(tabWishlists: lists), today: today) == "near")
    }

    @Test func noSelectionWhileListIsNotReady() {
        #expect(HomeSelection.automaticSelection(input(isListReady: false), today: today) == nil)
    }

    @Test func noSelectionDuringTutorial() {
        #expect(HomeSelection.automaticSelection(input(isTutorialActive: true), today: today) == nil)
    }

    @Test func noSelectionWithEmptyTab() {
        #expect(HomeSelection.automaticSelection(input(tabWishlists: []), today: today) == nil)
    }

    @Test func noSelectionWithAWishlistOpen() {
        #expect(HomeSelection.automaticSelection(input(path: [detail("a")]), today: today) == nil)
    }

    @Test(arguments: [WindowLayoutMode.phone, .column])
    func noSelectionOutsideSplit(mode: WindowLayoutMode) {
        #expect(HomeSelection.automaticSelection(input(mode: mode), today: today) == nil)
    }

    @Test func createdListWinsOverTheNearest() {
        let selection = HomeSelection.automaticSelection(input(createdWishlistId: "new"), today: today)
        #expect(selection == "new")
    }

    @Test func createdListWaitsForTutorialButNotForTheList() {
        #expect(HomeSelection.automaticSelection(input(isListReady: false, createdWishlistId: "new"), today: today) == "new")
        #expect(HomeSelection.automaticSelection(input(isTutorialActive: true, createdWishlistId: "new"), today: today) == nil)
    }

    @Test func excludedNearestFallsBackToTheNextNearest() {
        let lists = [list("far", dueInDays: 10), list("near", dueInDays: 2), list("mid", dueInDays: 5)]
        let selection = HomeSelection.automaticSelection(input(tabWishlists: lists, excludedWishlistId: "near"), today: today)
        #expect(selection == "mid")
    }

    @Test func excludedOnlyListSelectsNothing() {
        let lists = [list("only", dueInDays: 2)]
        #expect(HomeSelection.automaticSelection(input(tabWishlists: lists, excludedWishlistId: "only"), today: today) == nil)
    }

    @Test func createdListIsHonouredEvenWhenExcluded() {
        let selection = HomeSelection.automaticSelection(
            input(createdWishlistId: "new", excludedWishlistId: "new"), today: today
        )
        #expect(selection == "new")
    }

    // MARK: - Closing detail

    @Test func closingDetailPopsItAndAnythingAbove() {
        let path: [Route] = [.createNew, detail("a"), editInfo()]
        #expect(HomeSelection.pathAfterClosingDetail(path) == [.createNew])
    }

    @Test func closingDetailReachedFromJoinEmptiesThePath() {
        let path: [Route] = [.scanQRCode, info(), detail("j", fromInfo: true)]
        #expect(HomeSelection.pathAfterClosingDetail(path).isEmpty)
    }

    @Test func closingWithoutDetailChangesNothing() {
        #expect(HomeSelection.pathAfterClosingDetail([.createNew]) == [.createNew])
    }
}
