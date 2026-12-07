// WishieTests/WishlistDetailViewControllerPickTests.swift
import Testing
import Foundation
@testable import Wishie

@MainActor
struct WishlistDetailViewControllerPickTests {
    private func makeController(_ service: MockWishlistService) -> WishlistDetailViewController {
        WishlistDetailViewController(
            wishlistService: service,
            authService: MockAuthenticateService(),
            productMetadataService: MockProductMetadataService()
        )
    }

    private func wishlist(items: [WishlistItem]) -> WishlistModel {
        WishlistModel(id: "w1", name: "Birthday", items: items, userCreateId: "owner", members: ["owner": .owner, "me": .member])
    }

    @Test func pickingUpdatesTheItemInTheListAndTheSheet() async {
        let service = MockWishlistService()
        service.pickItemResult = .success(WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true))
        service.getWishlistResult = .success(wishlist(items: [WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true)]))
        let controller = makeController(service)
        controller.setInitialWishlist(wishlist(items: [WishlistItem(id: "i1", name: "Lego")]))
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")

        await controller.pickItem(wishlistId: "w1")

        #expect(service.pickedItemIds == ["i1"])
        #expect(controller.itemSelected.isPicked)
        #expect(controller.wishlistInfo.items.first?.isPicked == true)
        #expect(controller.wishlistInfo.items.first?.pickedUserId == "me")
        #expect(controller.isShowError == false)
        #expect(controller.isShowLoading == false)
    }

    @Test func aConflictReloadsTheListAndShowsAGentleNoticeInsteadOfAnError() async {
        let service = MockWishlistService()
        service.pickItemResult = .failure(.server(statusCode: 409, message: "Item already picked", error: "Conflict"))
        // Someone else got there first; the reload brings back their pick.
        service.getWishlistResult = .success(wishlist(items: [WishlistItem(id: "i1", name: "Lego", pickedUserId: "friend", isPicked: true)]))
        let controller = makeController(service)
        controller.setInitialWishlist(wishlist(items: [WishlistItem(id: "i1", name: "Lego")]))
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")

        await controller.pickItem(wishlistId: "w1")

        #expect(controller.showAlreadyPickedNotice)
        #expect(controller.isShowError == false)
        #expect(controller.isShowLoading == false)
        #expect(service.getWishlistCallCount == 1)
        #expect(controller.wishlistInfo.items.first?.pickedUserId == "friend")
        #expect(controller.itemSelected.pickedUserId == "friend")
    }

    @Test func pickingAnItemYouAlreadyHoldIsASuccess() async {
        // The server answers 201 when the caller already holds the pick (idempotent retry).
        let service = MockWishlistService()
        let myPick = WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true)
        service.pickItemResult = .success(myPick)
        service.getWishlistResult = .success(wishlist(items: [myPick]))
        let controller = makeController(service)
        controller.setInitialWishlist(wishlist(items: [WishlistItem(id: "i1", name: "Lego")]))
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")

        await controller.pickItem(wishlistId: "w1")

        #expect(controller.itemSelected.pickedUserId == "me")
        #expect(controller.showAlreadyPickedNotice == false)
        #expect(controller.isShowError == false)
        #expect(controller.showNoLongerMemberNotice == false)
    }

    @Test func aForbiddenPickFromSomeoneWhoLeftClosesTheScreen() async {
        let service = MockWishlistService()
        service.pickItemResult = .failure(.server(statusCode: 403, message: "Not a member of this wishlist", error: "Forbidden"))
        // The reload is rejected too: the user is no longer a member of this list.
        service.getWishlistResult = .failure(.server(statusCode: 403, message: "Not a member of this wishlist", error: "Forbidden"))
        let controller = makeController(service)
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")

        await controller.pickItem(wishlistId: "w1")

        #expect(service.getWishlistCallCount == 1)
        #expect(controller.showNoLongerMemberNotice)
        #expect(controller.isShowError == false)
        #expect(controller.showAlreadyPickedNotice == false)
        #expect(controller.isShowLoading == false)
    }

    @Test func aForbiddenPickFromAMemberReloadsAndExplains() async {
        let service = MockWishlistService()
        service.pickItemResult = .failure(.server(statusCode: 403, message: "The owner cannot pick items in their own wishlist", error: "Forbidden"))
        service.getWishlistResult = .success(wishlist(items: [WishlistItem(id: "i1", name: "Lego")]))
        let controller = makeController(service)
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")

        await controller.pickItem(wishlistId: "w1")

        #expect(service.getWishlistCallCount == 1)
        #expect(controller.isShowError)
        #expect(controller.errorMessage == WishlistDetailViewController.cannotPickMessage)
        #expect(controller.showNoLongerMemberNotice == false)
        #expect(controller.wishlistInfo.id == "w1")
    }

    @Test func otherPickFailuresShowTheErrorDialog() async {
        let service = MockWishlistService()
        service.pickItemResult = .failure(.server(statusCode: 500, message: "Internal server error"))
        let controller = makeController(service)
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")

        await controller.pickItem(wishlistId: "w1")

        #expect(controller.isShowError)
        #expect(controller.errorMessage == "Internal server error")
        #expect(controller.showAlreadyPickedNotice == false)
        #expect(controller.showNoLongerMemberNotice == false)
        #expect(service.getWishlistCallCount == 0)
        #expect(controller.isShowLoading == false)
    }

    @Test func unpickingReleasesTheItemInTheListAndTheSheet() async {
        let service = MockWishlistService()
        let controller = makeController(service)
        let myPick = WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true)
        controller.setInitialWishlist(wishlist(items: [myPick, WishlistItem(id: "i2", name: "Book")]))
        controller.itemSelected = myPick

        await controller.unpickItem(wishlistId: "w1")

        #expect(service.unpickedItemIds == ["i1"])
        #expect(controller.itemSelected.isPicked == false)
        #expect(controller.itemSelected.pickedUserId == nil)
        #expect(controller.wishlistInfo.items.map(\.isPicked) == [false, false])
        #expect(controller.isShowError == false)
        #expect(controller.isShowLoading == false)
    }

    @Test func aForbiddenUnpickReloadsTheListAndExplains() async {
        let service = MockWishlistService()
        service.unpickItemResult = .failure(.server(statusCode: 403, message: "Item is picked by another user", error: "Forbidden"))
        service.getWishlistResult = .success(wishlist(items: [WishlistItem(id: "i1", name: "Lego", pickedUserId: "friend", isPicked: true)]))
        let controller = makeController(service)
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true)

        await controller.unpickItem(wishlistId: "w1")

        #expect(controller.isShowError)
        #expect(controller.errorMessage == WishlistDetailViewController.cannotUnpickMessage)
        #expect(service.getWishlistCallCount == 1)
        #expect(controller.wishlistInfo.items.first?.pickedUserId == "friend")
        #expect(controller.isShowLoading == false)
    }

    @Test func aForbiddenUnpickFromSomeoneWhoLeftClosesTheScreen() async {
        let service = MockWishlistService()
        service.unpickItemResult = .failure(.server(statusCode: 403, message: "Not a member of this wishlist", error: "Forbidden"))
        service.getWishlistResult = .failure(.server(statusCode: 403, message: "Not a member of this wishlist", error: "Forbidden"))
        let controller = makeController(service)
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true)

        await controller.unpickItem(wishlistId: "w1")

        #expect(controller.showNoLongerMemberNotice)
        #expect(controller.isShowError == false)
        #expect(controller.isShowLoading == false)
    }

    @Test func theLoadingOverlayStaysUpUntilThePickReloadHasFinished() async {
        let service = MockWishlistService()
        let myPick = WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true)
        service.pickItemResult = .success(myPick)
        service.getWishlistResult = .success(wishlist(items: [myPick]))
        let controller = makeController(service)
        controller.setInitialWishlist(wishlist(items: [WishlistItem(id: "i1", name: "Lego")]))
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")
        var loadingDuringReload: Bool?
        service.onGetWishlist = { loadingDuringReload = controller.isShowLoading }

        await controller.pickItem(wishlistId: "w1")

        #expect(loadingDuringReload == true)
        #expect(controller.isShowLoading == false)
    }

    @Test func settingMostDesiredStillClearsTheOverlayAfterItsReload() async {
        // `getDetailWishlist` no longer clears an overlay it didn't raise, so callers clear their own.
        let service = MockWishlistService()
        service.getWishlistResult = .success(wishlist(items: [WishlistItem(id: "i1", name: "Lego")]))
        let controller = makeController(service)
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")

        await controller.setDesired(wishlistId: "w1", isDesired: true)

        #expect(controller.isShowLoading == false)
    }

    @Test func aConflictWhoseReloadFailsOfflineShowsTheNetworkErrorNotAlreadyPicked() async {
        let service = MockWishlistService()
        service.pickItemResult = .failure(.server(statusCode: 409, message: "Item already picked", error: "Conflict"))
        service.getWishlistResult = .failure(.transport("The Internet connection appears to be offline."))
        let controller = makeController(service)
        controller.setInitialWishlist(wishlist(items: [WishlistItem(id: "i1", name: "Lego")]))
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego")

        await controller.pickItem(wishlistId: "w1")

        #expect(controller.showAlreadyPickedNotice == false)
        #expect(controller.isShowError)
        #expect(controller.errorMessage == "The Internet connection appears to be offline.")
        #expect(controller.showNoLongerMemberNotice == false)
        #expect(controller.isShowLoading == false)
    }

    @Test func aForbiddenUnpickWhoseReloadFailsOfflineShowsTheNetworkError() async {
        let service = MockWishlistService()
        service.unpickItemResult = .failure(.server(statusCode: 403, message: "Item is picked by another user", error: "Forbidden"))
        service.getWishlistResult = .failure(.transport("The Internet connection appears to be offline."))
        let controller = makeController(service)
        controller.itemSelected = WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true)

        await controller.unpickItem(wishlistId: "w1")

        #expect(controller.isShowError)
        #expect(controller.errorMessage == "The Internet connection appears to be offline.")
        #expect(controller.showNoLongerMemberNotice == false)
        #expect(controller.isShowLoading == false)
    }

    @Test func unpickingAnItemTheOwnerDeletedReloadsAndSaysItIsGone() async {
        let service = MockWishlistService()
        service.unpickItemResult = .failure(.server(statusCode: 404, message: "Item not found", error: "Not Found"))
        // The owner removed the gift: the reloaded list no longer has it.
        service.getWishlistResult = .success(wishlist(items: [WishlistItem(id: "i2", name: "Book")]))
        let controller = makeController(service)
        let myPick = WishlistItem(id: "i1", name: "Lego", pickedUserId: "me", isPicked: true)
        controller.setInitialWishlist(wishlist(items: [myPick, WishlistItem(id: "i2", name: "Book")]))
        controller.itemSelected = myPick

        await controller.unpickItem(wishlistId: "w1")

        #expect(service.getWishlistCallCount == 1)
        #expect(controller.isShowError)
        #expect(controller.errorMessage == WishlistDetailViewController.itemGoneMessage)
        #expect(controller.wishlistInfo.items.map(\.id) == ["i2"])
        // The stale selection is left alone rather than swapped for another item.
        #expect(controller.itemSelected.id == "i1")
        #expect(controller.itemSelected.name == "Lego")
        #expect(controller.showNoLongerMemberNotice == false)
        #expect(controller.isShowLoading == false)
    }
}

/// `pickAction(for:)` reads the user id from `UserDefaults.standard`, so it runs serialized with
/// the other suites that touch that key.
extension UserDefaultsSharingTests {
    @MainActor
    @Suite
    struct WishlistDetailPickActionTests {
        private func controller(members: [String: WishlistRole]) -> WishlistDetailViewController {
            let controller = WishlistDetailViewController(
                wishlistService: MockWishlistService(),
                authService: MockAuthenticateService(),
                productMetadataService: MockProductMetadataService()
            )
            controller.wishlistInfo = WishlistModel(id: "w1", name: "Birthday", userCreateId: "owner", members: members)
            return controller
        }

        @Test func theOwnerPerTheListMembersGetsNoPickControl() {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let controller = controller(members: ["me": .owner, "friend": .member])

            #expect(controller.pickAction(for: WishlistItem(id: "i1")) == .hidden)
            #expect(controller.pickAction(for: WishlistItem(id: "i2", pickedUserId: "friend", isPicked: true)) == .hidden)
        }

        @Test func aMemberPerTheListMembersCanPickAndUnpick() {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let controller = controller(members: ["owner": .owner, "me": .member])

            #expect(controller.pickAction(for: WishlistItem(id: "i1")) == .pick)
            #expect(controller.pickAction(for: WishlistItem(id: "i2", pickedUserId: "me", isPicked: true)) == .unpick)
        }
    }
}
