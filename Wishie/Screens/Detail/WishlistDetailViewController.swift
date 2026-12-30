//
//  WishlistDetailViewController.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 26/3/26.
//

import Foundation
import UIKit
import FirebaseFirestore

@MainActor
class WishlistDetailViewController: ObservableObject {
    @Published var itemSelected: WishlistItem = WishlistItem()
    @Published var isChoosed: Bool = false
    @Published var errorMessage: String = ""
    @Published var isShowError: Bool = false
    @Published var isShowLoading: Bool = false
    @Published var editedName: String = ""
    @Published var editedDescription: String = ""
    @Published var selectedImage: UIImage? = nil
    @Published var wishlistInfo: WishlistModel = WishlistModel(
        name: "",
        userCreateId: "",
        ownerName: ""
    )
    @Published var showBottomSheet = false
    @Published var showReserveConfirmation: Bool = false
    /// A friend picked the item between this screen loading and the user tapping Reserve (409).
    @Published var showAlreadyPickedNotice: Bool = false
    @Published var showUnpickConfirmation: Bool = false
    /// The server rejected a pick action and the list itself is no longer readable (403/404):
    /// the user left it, possibly on another device. The view closes the screen on OK.
    @Published var showNoLongerMemberNotice: Bool = false
    @Published var showDeleteConfirmation: Bool = false
    @Published var showReplaceMostDesiredConfirmation: Bool = false
    @Published var memberUsers: [UserModel] = []
    @Published var showAddItemOptionSheet: Bool = false
    @Published var showAddItemManualSheet: Bool = false
    @Published var showAddItemPasteLinkSheet: Bool = false
    @Published var showEditItemSheet: Bool = false
    @Published var newItemName: String = ""
    @Published var newItemDescription: String = ""
    @Published var newItemImage: UIImage? = nil
    @Published var newItemLink: String = ""
    @Published var isFetchingMetadata: Bool = false
    @Published var metadataFetchError: String? = nil
    @Published var newItemRemoteImageUrl: String? = nil
    @Published var newItemPrice: String = ""
    @Published var showDuplicateItemDialog: Bool = false
    @Published var isSharing: Bool = false
    /// A member tapped Share: explained here instead of opening a QR screen that can only fail.
    @Published var showOwnerOnlyShareNotice: Bool = false
    private var wishlistService: WishlistServiceProtocol
    private var authService: AuthenticateServiceProtocol
    private var productMetadataService: ProductMetadataServiceProtocol
    private var wishlistListener: ListenerRegistration?
    init(wishlistService: WishlistServiceProtocol = WishlistService(), authService: AuthenticateServiceProtocol = AuthenticateService(), productMetadataService: ProductMetadataServiceProtocol = ProductMetadataService()) {
        self.wishlistService = wishlistService
        self.authService = authService
        self.productMetadataService = productMetadataService
    }
    
    deinit {
        wishlistListener?.remove()
    }
    
    /// Only touches the loading overlay when it raised it (`showInitialLoading`), so a caller that
    /// already shows the overlay, like `pickItem`, keeps it up until its whole flow is done.
    /// `reportsErrors: false` is for a reload that follows a write that already succeeded: the
    /// stale list stays and the failure must not read as the write having failed.
    func getDetailWishlist(wishlistId: String, showInitialLoading: Bool = false, reportsErrors: Bool = true) async {
        do {
            if showInitialLoading { isShowLoading = true }
            let result = try await wishlistService.getWishlist(by: wishlistId)
            if showInitialLoading { isShowLoading = false }
            switch result {
            case .success(let wishlist):
                wishlistInfo = wishlist
                await self.fetchMemberUsers()
            case .failure(let failure):
                guard reportsErrors else { return }
                errorMessage = failure.localizedDescription
                isShowError = true
            }
        } catch {
            if showInitialLoading { isShowLoading = false }
            guard reportsErrors else { return }
            errorMessage = error.localizedDescription
            isShowError = true
        }
    }
    
    /// Pick and unpick control for the item sheet. The owner check comes from the loaded list's
    /// members, so it also works when the screen was reached by route without a `WishlistModel`.
    func pickAction(for item: WishlistItem) -> ItemPickAction {
        ItemPickAction.resolve(
            item: item,
            isOwner: wishlistInfo.isOwner(),
            currentUserId: UserDefaults.standard.string(forKey: WishieConstants.userIdKey)
        )
    }

    /// Every loaded list has at least its owner in `members`, so none means the load failed and
    /// `wishlistInfo` is still the placeholder. Its made-up id would get a 403 even for the owner,
    /// so load the real list before deciding. `getDetailWishlist` reports a failed reload.
    func shareWishlist(
        wishlistId: String,
        currentUserId: String? = UserDefaults.standard.string(forKey: WishieConstants.userIdKey)
    ) async {
        if wishlistInfo.members.isEmpty {
            await getDetailWishlist(wishlistId: wishlistId, showInitialLoading: true)
            guard !wishlistInfo.members.isEmpty else { return }
        }
        if let currentUserId, wishlistInfo.members[currentUserId] == .member {
            showOwnerOnlyShareNotice = true
        } else {
            isSharing = true
        }
    }

    static let cannotPickMessage = "You can't pick gifts in this list."
    static let cannotUnpickMessage = "Someone else has picked this gift now, so you can't unpick it."
    static let itemGoneMessage = "This gift has been removed from the list."

    func pickItem(wishlistId: String) async {
        isShowLoading = true
        defer { isShowLoading = false }
        let result: Result<WishlistItem, WishieError>
        do {
            result = try await wishlistService.pickItem(wishlistId: wishlistId, itemId: itemSelected.id)
        } catch {
            result = .failure(WishieError(error))
        }
        switch result {
        case .success(let pickedItem):
            // Also the answer when the user already held this pick (the server is idempotent).
            isChoosed = true
            replaceItem(with: pickedItem)
            await getDetailWishlist(wishlistId: wishlistId)
        case .failure(let failure) where failure.statusCode == 409:
            // Not an error from the user's point of view: someone else simply got there first.
            // Reload so the item shows as taken, then explain gently.
            guard await reloadAfterRejection(wishlistId: wishlistId) == .reloaded else { return }
            showAlreadyPickedNotice = true
        case .failure(let failure) where failure.statusCode == 403:
            // Owner, or no longer a member. The reload tells the two apart.
            guard await reloadAfterRejection(wishlistId: wishlistId) == .reloaded else { return }
            showError(message: Self.cannotPickMessage)
        case .failure(let failure):
            showError(message: failure.localizedDescription)
        }
    }

    func unpickItem(wishlistId: String) async {
        isShowLoading = true
        defer { isShowLoading = false }
        let result: Result<WishlistItem, WishieError>
        do {
            result = try await wishlistService.unpickItem(wishlistId: wishlistId, itemId: itemSelected.id)
        } catch {
            result = .failure(WishieError(error))
        }
        switch result {
        case .success(let releasedItem):
            replaceItem(with: releasedItem)
        case .failure(let failure) where failure.statusCode == 403 || failure.statusCode == 404:
            // What's on screen is stale: someone else holds the pick, the item is gone, or the
            // user is no longer a member.
            guard await reloadAfterRejection(wishlistId: wishlistId) == .reloaded else { return }
            showError(message: unpickRejectionMessage(for: failure))
        case .failure(let failure):
            showError(message: failure.localizedDescription)
        }
    }

    private func unpickRejectionMessage(for failure: WishieError) -> String {
        if failure.statusCode == 403 { return Self.cannotUnpickMessage }
        // 404 with the item missing from the fresh list: the owner deleted the gift.
        let isItemGone = !wishlistInfo.items.contains { $0.id == itemSelected.id }
        return isItemGone ? Self.itemGoneMessage : failure.localizedDescription
    }

    private enum RejectionReload: Equatable {
        /// The fresh list is on screen; the caller explains the rejection.
        case reloaded
        /// The user has been told (no longer a member, or a network error); the caller adds nothing.
        case handled
    }

    /// Reloads the list after the server rejected a pick action. When the list itself is now off
    /// limits (403/404) the user is told and the screen closes. When the reload fails for another
    /// reason (offline, 5xx) the app doesn't know the new state, so it shows that error rather than
    /// a rejection reason it can't confirm.
    private func reloadAfterRejection(wishlistId: String) async -> RejectionReload {
        let result: Result<WishlistModel, WishieError>
        do {
            result = try await wishlistService.getWishlist(by: wishlistId)
        } catch {
            result = .failure(WishieError(error))
        }
        switch result {
        case .success(let wishlist):
            wishlistInfo = wishlist
            syncSelectedItemWithList()
            await fetchMemberUsers()
            return .reloaded
        case .failure(let failure) where failure.statusCode == 403 || failure.statusCode == 404:
            showNoLongerMemberNotice = true
            return .handled
        case .failure(let failure):
            showError(message: failure.localizedDescription)
            return .handled
        }
    }

    /// Swaps the server's copy of an item into both the grid and the open sheet. Keeps the local
    /// fields the pick endpoints don't change if the response is missing them.
    private func replaceItem(with updated: WishlistItem) {
        if let index = wishlistInfo.items.firstIndex(where: { $0.id == updated.id }) {
            var merged = wishlistInfo.items[index]
            merged.isPicked = updated.isPicked
            merged.pickedUserId = updated.pickedUserId
            wishlistInfo.items[index] = merged
        }
        if itemSelected.id == updated.id {
            itemSelected.isPicked = updated.isPicked
            itemSelected.pickedUserId = updated.pickedUserId
        }
    }

    private func syncSelectedItemWithList() {
        guard let fresh = wishlistInfo.items.first(where: { $0.id == itemSelected.id }) else { return }
        itemSelected = fresh
    }

    private func showError(message: String) {
        errorMessage = message
        isShowError = true
    }

    func fetchMemberUsers() async {
        if !wishlistInfo.memberProfiles.isEmpty {
            memberUsers = Array(wishlistInfo.memberProfiles.values)
            return
        }
        let memberIds = Array(wishlistInfo.members.keys)
        var users: [UserModel] = []
        for userId in memberIds {
            if let user = try? await authService.getUserInfo(by: userId) {
                users.append(user)
            }
        }
        memberUsers = users
    }
    
    func setInitialWishlist(_ wishlist: WishlistModel) {
        self.wishlistInfo = wishlist
        Task {
            await fetchMemberUsers()
        }
    }
    
    func editWishlistItem(wishListId: String) async {
        do {
            isShowLoading = true
            let result =
            try await wishlistService
                .updateWishlistItem(
                    wishlistId: wishListId,
                    itemId: itemSelected.id,
                    newName: newItemName,
                    newDescription: newItemDescription,
                    newImage: newItemImage,
                    newImageLink: newItemRemoteImageUrl,
                    newPrice: newItemPrice, newLink: newItemLink
                )
            switch result {
            case .success(let modifiedItem):
                itemSelected = modifiedItem
                // The sheet sits on top of the item list, so the edited row keeps rendering the
                // pre-edit name/image until the list's own copy is replaced too.
                if let index = wishlistInfo.items.firstIndex(where: { $0.id == modifiedItem.id }) {
                    wishlistInfo.items[index] = modifiedItem
                }
                isShowLoading = false
                
            case .failure(let failure):
                isShowLoading = false
                errorMessage = failure.localizedDescription
                isShowError = true
            }
        } catch {
            isShowLoading = false
            errorMessage = error.localizedDescription
            isShowError = true
        }
    }
    func openProductLink() {
        guard let url = URL(string: itemSelected.itemLink) else {
            showBottomSheet = false
            isShowError = true
            errorMessage = "Product link is not valid, you can tell with owner"
            return
        }
        if UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            if let webURL = URL(string: itemSelected.itemLink) {
                UIApplication.shared.open(webURL)
            }
        }
    }
    func deleteWishlistItem(wishlistId: String) async {
        do {
            isShowLoading = true
            let result = try await wishlistService.deleteWishlistItem(wishlistId: wishlistId, itemId: itemSelected.id)
            switch result {
            case .success(_):
                showBottomSheet = false
                await getDetailWishlist(wishlistId: wishlistId)
                isShowLoading = false
            case .failure(let error):
                isShowLoading = false
                errorMessage = error.localizedDescription
                isShowError = true
            }
        } catch {
            isShowLoading = false
            errorMessage = error.localizedDescription
            isShowError = true
        }
    }
    
    /// The item currently holding the most-desired flag, if any.
    var currentMostDesiredItem: WishlistItem? {
        wishlistInfo.items.first(where: { $0.isMostDesired })
    }
    
    /// True when marking `itemSelected` would displace a different item that already holds the flag.
    var wouldReplaceMostDesired: Bool {
        guard !itemSelected.isMostDesired, let current = currentMostDesiredItem else { return false }
        return current.id != itemSelected.id
    }
    
    func setDesired(wishlistId: String, isDesired: Bool) async {
        do {
            isShowLoading = true
            let result = try await wishlistService.setMostDesired(wishlistId: wishlistId, itemId: itemSelected.id, isMostDesired: isDesired)
            switch result {
            case .success(_):
                showBottomSheet = false
                await getDetailWishlist(wishlistId: wishlistId)
                isShowLoading = false
            case .failure(let error):
                isShowLoading = false
                errorMessage = error.localizedDescription
                isShowError = true
            }
        } catch {
            isShowLoading = false
            errorMessage = error.localizedDescription
            isShowError = true
        }
    }
    
    func addNewWishlistItem(wishlistId: String) async {
        if !newItemLink.isEmpty && checkIfItemExists(withLink: newItemLink) {
            showDuplicateItemDialog = true
            isShowLoading = false
            return
        }
        
        isShowLoading = true
        do {
            var imageUrl: String? = nil
            if let localImage = newItemImage {
                imageUrl = try await wishlistService.upload(wishlistId: wishlistId, image: localImage)
            } else if let remoteUrl = newItemRemoteImageUrl {
                imageUrl = remoteUrl
            }
            let item = WishlistItem(
                name: newItemName,
                description: newItemDescription,
                image: imageUrl,
                itemLink: newItemLink,
                price: newItemPrice
            )
            let result = try await wishlistService.addWishlistItem(wishlistId: wishlistId, item: item)
            switch result {
            case .success(_):
                newItemName = ""
                newItemDescription = ""
                newItemImage = nil
                newItemLink = ""
                newItemRemoteImageUrl = nil
                newItemPrice = ""
                metadataFetchError = nil
                // Stay loading through the reload so the sheet shows progress, not an emptied form.
                await getDetailWishlist(wishlistId: wishlistId, reportsErrors: false)
                isShowLoading = false
            case .failure(let error):
                isShowLoading = false
                errorMessage = error.localizedDescription
                isShowError = true
            }
        } catch {
            isShowLoading = false
            errorMessage = error.localizedDescription
            isShowError = true
        }
    }

    func addSuggestedItem(_ item: WishlistItem, wishlistId: String) async throws {
        if checkIfItemExists(withLink: item.itemLink) { return }
        var item = item
        if let localImage = item.localImage {
            item.image = try await wishlistService.upload(wishlistId: wishlistId, image: localImage)
            item.localImage = nil
        }
        let result = try await wishlistService.addWishlistItem(wishlistId: wishlistId, item: item)
        switch result {
        case .success(_):
            await getDetailWishlist(wishlistId: wishlistId)
        case .failure(let error):
            isShowLoading = false
            errorMessage = error.localizedDescription
            isShowError = true
        }
    }
    
    func fetchProductMetadataForNewItem(from urlString: String) async {
        isFetchingMetadata = true
        metadataFetchError = nil
        do {
            let metadata = try await productMetadataService.fetchMetadata(from: urlString)
            setNewItemFromMetadata(metadata)
        } catch {
            metadataFetchError = error.localizedDescription
            newItemName = ""
            newItemDescription = ""
            newItemRemoteImageUrl = nil
            newItemImage = nil
            newItemPrice = ""
        }
        isFetchingMetadata = false
    }
    
    func checkIfItemExists(withLink link: String) -> Bool {
        let normalizedLink = link.trimmingCharacters(in: .whitespaces).lowercased()
        return wishlistInfo.items.contains { item in
            let itemLink = item.itemLink.trimmingCharacters(in: .whitespaces).lowercased()
            return !itemLink.isEmpty && itemLink == normalizedLink
        }
    }
    
    func setNewItemFromMetadata(_ metadata: ProductMetadata) {
        newItemName = metadata.title
        newItemDescription = metadata.productDescription
        newItemLink = metadata.productUrl
        newItemRemoteImageUrl = metadata.imageUrl
        newItemImage = metadata.localImage
        newItemPrice = metadata.price ?? ""
    }
}
