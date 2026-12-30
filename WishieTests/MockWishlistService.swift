//
//  MockWishlistService.swift
//  WishieTests
//

import Foundation
import UIKit
import os
import FirebaseFirestore
@testable import Wishie

/// Minimal `ListenerRegistration` stand-in so `MockWishlistService` can satisfy
/// the protocol without touching real Firestore.
final class FakeListenerRegistration: NSObject, ListenerRegistration {
    func remove() {}
}

// @unchecked: test double with mutable recording state. Most methods are called one at a time
// and each test reads the state only after awaiting the call under test. `getProfile` is the
// exception: `pairWithOwnerProfiles` fans it out in a task group, and `HomeViewModel` runs two
// of those concurrently with `async let`, so its state lives behind `profileState`'s lock.
final class MockWishlistService: WishlistServiceProtocol, @unchecked Sendable {
    // MARK: - upload
    var uploadResult: Result<String, WishieError> = .success("https://uploaded.example.com/img.jpg")
    private(set) var uploadCallCount = 0
    private(set) var lastUploadedImage: UIImage?
    private(set) var lastUploadWishlistId: String?

    func upload(wishlistId: String, image: UIImage) async throws -> String {
        uploadCallCount += 1
        lastUploadedImage = image
        lastUploadWishlistId = wishlistId
        return try uploadResult.get()
    }

    // MARK: - addWishlistItem
    /// When set, returned instead of the default success echoing the item back.
    var addWishlistItemResult: Result<WishlistItemResponse, WishieError>?
    private(set) var addedItems: [WishlistItem] = []
    /// Holds `addWishlistItem` in flight (after recording the item) until the test opens it.
    var addWishlistItemGate: AsyncGate?
    /// Thrown instead of returning a result, for errors the real service lets escape unwrapped.
    var addWishlistItemError: (any Error)?
    /// Per item id, checked before `addWishlistItemResult`, for drains where only one item fails.
    var addWishlistItemResultsById: [String: Result<WishlistItemResponse, WishieError>] = [:]

    func addWishlistItem(wishlistId: String, item: WishlistItem) async throws -> Result<WishlistItemResponse, WishieError> {
        addedItems.append(item)
        if let addWishlistItemGate { try await addWishlistItemGate.wait() }
        if let addWishlistItemError { throw addWishlistItemError }
        if let result = addWishlistItemResultsById[item.id] { return result }
        if let addWishlistItemResult { return addWishlistItemResult }
        return .success(WishlistItemResponse(
            id: item.id, wishlistId: wishlistId, name: item.name, description: item.description,
            imageUrl: item.image, isPicked: false, pickedBy: nil, itemLink: item.itemLink,
            price: item.price, isMostDesired: false
        ))
    }

    // MARK: - createWishlist
    var createWishlistResult: Result<WishlistModel, WishieError>?
    private(set) var lastCreatedWishlist: WishlistModel?

    func createWishlist(wishList: WishlistModel) async throws -> WishlistModel {
        lastCreatedWishlist = wishList
        if let createWishlistResult {
            return try createWishlistResult.get()
        }
        return wishList
    }

    // MARK: - Unused by these tests; minimal stub bodies.

    var getWishlistResult: Result<WishlistModel, WishieError> = .success(WishlistModel(name: "", userCreateId: ""))
    private(set) var getWishlistCallCount = 0
    /// Runs while `getWishlist` is in flight, so a test can look at the caller's state mid-reload.
    var onGetWishlist: (@MainActor () -> Void)?
    func getWishlist(by id: String) async throws -> Result<WishlistModel, WishieError> {
        getWishlistCallCount += 1
        await onGetWishlist?()
        return getWishlistResult
    }

    var joinWishlistResult: Result<String, WishieError> = .success("w1")
    private(set) var joinedCodes: [String] = []
    func joinWishlist(code: String) async -> Result<String, WishieError> {
        joinedCodes.append(code)
        return joinWishlistResult
    }

    var getWishlistInfoByCodeResult: Result<WishlistInfoResponse, WishieError> = .success(
        WishlistInfoResponse(id: "", name: "", description: "", dueDate: "", colorTheme: nil, itemCount: 0, ownerName: nil)
    )
    /// Recorded so tests can prove the *scanned* code is what reaches the preview call.
    private(set) var previewedCodes: [String] = []
    func getWishlistInfoByCode(by code: String) async -> Result<WishlistInfoResponse, WishieError> {
        previewedCodes.append(code)
        return getWishlistInfoByCodeResult
    }

    var inviteCodeResult: Result<String, WishieError> = .success("K7XQPM2Z")
    private(set) var inviteCodeRequestedWishlistIds: [String] = []
    /// Holds `getInviteCode` in flight until the test opens it.
    var inviteCodeGate: AsyncGate?
    func getInviteCode(wishlistId: String) async -> Result<String, WishieError> {
        inviteCodeRequestedWishlistIds.append(wishlistId)
        if let inviteCodeGate { try? await inviteCodeGate.wait() }
        return inviteCodeResult
    }

    var wishlistsResult: Result<[WishlistModel], WishieError> = .success([])
    /// Holds `GET /wishlists` in flight until the test opens it. A cancelled caller gets
    /// `CancellationError`, the same way Alamofire fails a cancelled request.
    var getUserWishlistsGate: AsyncGate?
    func getUserWishlists() async throws -> [WishlistModel] {
        if let getUserWishlistsGate { try await getUserWishlistsGate.wait() }
        return try wishlistsResult.get()
    }

    private struct ProfileState {
        var profilesById: [String: UserModel] = [:]
        var getProfileError: Error?
        var getProfileErrorsById: [String: Error] = [:]
        var requestedProfileIds: [String] = []
        var getProfileGate: AsyncGate?
    }
    // `getProfile` runs concurrently (see the class comment), so all of its state is locked.
    // @unchecked: `ProfileState` holds `Error` and `UserModel`, which aren't `Sendable`, but they are
    // only ever touched while holding this lock.
    private let profileState = OSAllocatedUnfairLock(uncheckedState: ProfileState())

    var profilesById: [String: UserModel] {
        get { profileState.withLockUnchecked { $0.profilesById } }
        set { profileState.withLockUnchecked { $0.profilesById = newValue } }
    }
    /// Fails every `getProfile` call, regardless of id. For failing only a specific owner's
    /// fetch (e.g. to simulate one friend's profile 404ing) use `getProfileErrorsById` instead.
    var getProfileError: Error? {
        get { profileState.withLockUnchecked { $0.getProfileError } }
        set { profileState.withLockUnchecked { $0.getProfileError = newValue } }
    }
    /// Per-id error injection: only `getProfile(id:)` calls for a key present here throw.
    var getProfileErrorsById: [String: Error] {
        get { profileState.withLockUnchecked { $0.getProfileErrorsById } }
        set { profileState.withLockUnchecked { $0.getProfileErrorsById = newValue } }
    }
    var requestedProfileIds: [String] {
        profileState.withLockUnchecked { $0.requestedProfileIds }
    }
    /// Holds every `getProfile` call in flight until the test opens it.
    var getProfileGate: AsyncGate? {
        get { profileState.withLockUnchecked { $0.getProfileGate } }
        set { profileState.withLockUnchecked { $0.getProfileGate = newValue } }
    }
    func getProfile(id: String) async throws -> UserModel {
        if let gate = getProfileGate { try await gate.wait() }
        let outcome: Result<UserModel, Error> = profileState.withLockUnchecked { state in
            state.requestedProfileIds.append(id)
            if let error = state.getProfileError { return .failure(error) }
            if let idError = state.getProfileErrorsById[id] { return .failure(idError) }
            return .success(state.profilesById[id] ?? UserModel())
        }
        return try outcome.get()
    }

    /// When set, returned instead of the default success echoing the item back as picked.
    var pickItemResult: Result<WishlistItem, WishieError>?
    private(set) var pickedItemIds: [String] = []
    func pickItem(wishlistId: String, itemId: String) async throws -> Result<WishlistItem, WishieError> {
        pickedItemIds.append(itemId)
        if let pickItemResult { return pickItemResult }
        return .success(WishlistItem(id: itemId, name: "", isPicked: true))
    }

    /// When set, returned instead of the default success echoing the item back as released.
    var unpickItemResult: Result<WishlistItem, WishieError>?
    private(set) var unpickedItemIds: [String] = []
    func unpickItem(wishlistId: String, itemId: String) async throws -> Result<WishlistItem, WishieError> {
        unpickedItemIds.append(itemId)
        if let unpickItemResult { return unpickItemResult }
        return .success(WishlistItem(id: itemId, name: "", pickedUserId: nil, isPicked: false))
    }

    func updateWishlistItem(wishlistId: String, itemId: String, newName: String?, newDescription: String?, newImage: UIImage?, newImageLink: String?, newPrice: String?, newLink: String?) async throws -> Result<WishlistItem, WishieError> {
        .success(WishlistItem(id: itemId, name: newName ?? "", image: newImageLink))
    }

    func deleteWishlist(wishlistId: String) async throws -> Result<Bool, WishieError> {
        .success(true)
    }

    /// When set, returned instead of the default success echoing the arguments back.
    var updateWishlistInfoResult: Result<WishlistResponse, WishieError>?
    private(set) var updatedWishlistIds: [String] = []
    func updateWishlistInfo(wishlistId: String, name: String, description: String, dueDate: Date, themeColor: String?) async throws -> Result<WishlistResponse, WishieError> {
        updatedWishlistIds.append(wishlistId)
        if let updateWishlistInfoResult { return updateWishlistInfoResult }
        return .success(WishlistResponse(
            id: wishlistId, name: name, description: description, ownerId: "",
            dueDate: WishieDateFormatting.dayString(from: dueDate), colorTheme: themeColor,
            isArchived: false, createdAt: "", members: nil, items: nil, ownerName: nil
        ))
    }

    func setArchived(wishlistId: String, isArchived: Bool) async throws -> Result<WishlistModel, WishieError> {
        .success(WishlistModel(id: wishlistId, name: "", userCreateId: "", isArchived: isArchived))
    }

    var leaveWishlistResult: Result<Bool, WishieError> = .success(true)
    private(set) var leftWishlistIds: [String] = []
    func leaveWishlist(wishListId: String) async throws -> Result<Bool, WishieError> {
        leftWishlistIds.append(wishListId)
        return leaveWishlistResult
    }

    func deleteWishlistItem(wishlistId: String, itemId: String) async throws -> Result<Bool, WishieError> {
        .success(true)
    }

    // MARK: - setMostDesired
    var setMostDesiredFailure: WishieError?
    private(set) var setMostDesiredCalls: [(wishlistId: String, itemId: String, isMostDesired: Bool)] = []

    func setMostDesired(wishlistId: String, itemId: String, isMostDesired: Bool) async throws -> Result<WishlistItemResponse, WishieError> {
        setMostDesiredCalls.append((wishlistId, itemId, isMostDesired))
        if let setMostDesiredFailure { return .failure(setMostDesiredFailure) }
        return .success(
            WishlistItemResponse(
                id: itemId,
                wishlistId: wishlistId,
                name: "",
                description: "",
                imageUrl: nil,
                isPicked: false,
                pickedBy: nil,
                itemLink: "",
                price: nil,
                isMostDesired: isMostDesired
            )
        )
    }

    func observeUserWishlistIds(onChange: @escaping ([String]) -> Void) -> ListenerRegistration? {
        nil
    }
}
