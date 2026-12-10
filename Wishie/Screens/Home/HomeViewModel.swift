//
//  HomeViewModel.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 9/2/26.
//

import Foundation

/// What Home's content area shows for the selected tab.
enum HomeListContent: Equatable, Sendable {
    case loading
    case failed
    case empty
    case list
}

/// Progress of Home's wishlist load. Only `.loaded` means "we know the real lists", so the empty
/// state is never shown for a list that simply hasn't arrived yet.
enum HomeListLoadState: Equatable, Sendable {
    /// Nothing requested yet (the first frame of Home).
    case idle
    /// The first load is in flight. Later reloads keep `.loaded` so the list doesn't blink away.
    case loading
    /// At least one load has finished; the lists reflect the server.
    case loaded
    /// Nothing has ever loaded and the last attempt failed.
    case failed

    func content(isListEmpty: Bool) -> HomeListContent {
        switch self {
        case .idle, .loading:
            return .loading
        case .failed:
            return .failed
        case .loaded:
            return isListEmpty ? .empty : .list
        }
    }
}

@MainActor
final class HomeViewModel: ObservableObject {
    @Published var myWishlists: [(WishlistModel, UserModel)] = []
    @Published var myFriendWishlists: [(WishlistModel, UserModel)] = []
    /// Drives the full-screen loading overlay. Separate from `loadState` because pull-to-refresh
    /// reloads without the overlay.
    @Published var isGettingList: Bool = false
    @Published private(set) var loadState: HomeListLoadState = .idle
    @Published var errorMessage: String = "" {
        didSet { isShowError = !errorMessage.isEmpty }
    }
    @Published var isShowError: Bool = false
    /// Set when a load found the session expired. Home hands this to `AuthViewModel` to log out:
    /// retrying can't fix it, so it is never shown as a load failure.
    @Published private(set) var isSessionExpired = false
    private var service: WishlistServiceProtocol
    private let snapshotWriter: any WidgetSnapshotWriting

    init(
        service: WishlistServiceProtocol = WishlistService(),
        snapshotWriter: any WidgetSnapshotWriting = WidgetSnapshotStore.shared
    ) {
        self.service = service
        self.snapshotWriter = snapshotWriter
    }

    /// Pass `showLoading: false` from pull-to-refresh: Home shows its own inline refresh indicator,
    /// and toggling the full-screen overlay re-renders Home mid-refresh, which makes SwiftUI cancel the
    /// `.refreshable` task (and Alamofire then cancels the request -> "Request explicitly cancelled").
    func getListWishlist(showLoading: Bool = true) async {
        guard let userId = UserDefaults.standard.string(forKey: WishieConstants.userIdKey) else {
            // Home is only reachable with a user id, but if it's missing there is nothing to load:
            // fail instead of leaving the first-load placeholder up forever.
            if loadState != .loaded { loadState = .failed }
            return
        }
        let stateBeforeLoad = loadState
        if showLoading {
            isGettingList = true
            if loadState != .loaded { loadState = .loading }
        }
        defer { if showLoading { isGettingList = false } }
        do {
            let wishlists = try await service.getUserWishlists().filter { !$0.isArchived }
            let owned = wishlists.filter { $0.members[userId] == .owner }
            let joined = wishlists.filter { $0.members[userId] == .member }
            async let ownedPairs = service.pairWithOwnerProfiles(owned)
            async let joinedPairs = service.pairWithOwnerProfiles(joined)
            let pairs = await (ownedPairs, joinedPairs)
            guard !Task.isCancelled else {
                restoreStateAfterCancellation(stateBeforeLoad)
                return
            }
            (myWishlists, myFriendWishlists) = pairs
            loadState = .loaded
            publishWidgetSnapshot(userId: userId, owned: pairs.0, joined: pairs.1)
        } catch {
            guard !Task.isCancelled else {
                restoreStateAfterCancellation(stateBeforeLoad)
                return
            }
            if let wishieError = error as? WishieError, wishieError == .sessionExpired {
                restoreStateAfterCancellation(stateBeforeLoad)
                isSessionExpired = true
                return
            }
            errorMessage = (error as? WishieError)?.errorDescription ?? error.localizedDescription
            // Lists that loaded before stay on screen; only a never-loaded Home switches to failed.
            if loadState != .loaded { loadState = .failed }
        }
    }

    /// Fire-and-forget: the store downloads images, which must not hold up Home's refresh indicator.
    private func publishWidgetSnapshot(userId: String, owned: [(WishlistModel, UserModel)], joined: [(WishlistModel, UserModel)]) {
        let snapshot = WidgetSnapshotBuilder.build(userId: userId, owned: owned, joined: joined, now: Date())
        let writer = snapshotWriter
        Task { await writer.write(snapshot) }
    }

    /// A cancelled (or session-expired) load says nothing about the lists, so undo our own
    /// `.loading` without overwriting a state another load already settled.
    private func restoreStateAfterCancellation(_ previous: HomeListLoadState) {
        guard loadState == .loading else { return }
        loadState = previous
    }

    func deleteWishlist(wishlistId: String) async {
        do {
            let result = try await service.deleteWishlist(wishlistId: wishlistId)
            switch result {
            case .success:
                await getListWishlist()
            case .failure(let failure):
                self.errorMessage = failure.localizedDescription
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func leaveWishlist(wishlistId: String) async {
        do {
            let result = try await service.leaveWishlist(wishListId: wishlistId)
            switch result {
            case .success:
                await getListWishlist()
            case .failure(let failure):
                self.errorMessage = failure.localizedDescription
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }

    func archiveWishlist(wishlistId: String) async {
        do {
            let result = try await service.setArchived(wishlistId: wishlistId, isArchived: true)
            switch result {
            case .success:
                await getListWishlist()
            case .failure(let failure):
                self.errorMessage = failure.localizedDescription
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}
