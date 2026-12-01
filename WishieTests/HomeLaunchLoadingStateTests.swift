// WishieTests/HomeLaunchLoadingStateTests.swift
import Testing
import Foundation
@testable import Wishie

extension UserDefaultsSharingTests {
    /// Reproduces "Home shows the empty state on launch, then loading, then the list".
    /// HomeView picks its content from `loadState.content(isListEmpty:)`, so `.empty` before the
    /// first fetch has finished is exactly the flash the user saw.
    @MainActor
    @Suite
    struct HomeLaunchLoadingStateTests {
        private func showsEmptyState(_ viewModel: HomeViewModel) -> Bool {
            viewModel.loadState.content(isListEmpty: viewModel.myWishlists.isEmpty) == .empty
        }

        private func signIn() {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
        }

        private func signOut() {
            UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey)
        }

        private let ownedWishlist = WishlistModel(id: "owned", name: "Mine", userCreateId: "me", members: ["me": .owner])

        // MARK: - Not loaded yet

        /// The first frame of Home must not look like "loaded, no wishlists".
        @Test func freshViewModelDoesNotPresentAsLoadedAndEmpty() {
            let viewModel = HomeViewModel(service: MockWishlistService())

            #expect(viewModel.loadState == .idle)
            #expect(viewModel.loadState.content(isListEmpty: true) == .loading)
            #expect(!showsEmptyState(viewModel))
        }

        @Test func firstLoadInFlightShowsLoadingNotEmpty() async throws {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.getUserWishlistsDelay = .milliseconds(300)
            let viewModel = HomeViewModel(service: service)

            let load = Task { await viewModel.getListWishlist() }
            try await Task.sleep(for: .milliseconds(100))
            let stateMidway = viewModel.loadState
            let isGettingListMidway = viewModel.isGettingList
            let showedEmptyMidway = showsEmptyState(viewModel)
            await load.value

            #expect(stateMidway == .loading)
            #expect(isGettingListMidway)
            #expect(!showedEmptyMidway)
            #expect(viewModel.loadState == .loaded)
        }

        /// At launch `checkToken()` refreshes `/profiles/me` while Home loads its list. The list must
        /// not wait for the profile, and Home must never show the empty state in between.
        @Test func listLoadsWhileProfileRequestIsStillInFlight() async throws {
            signIn()
            defer { signOut() }

            let authService = MockAuthenticateService()
            authService.userToReturn = UserModel(dictionary: ["firstName": "Me"])
            authService.getUserInfoDelay = .milliseconds(400)
            let authViewModel = AuthViewModel(
                authService: authService,
                sessionStore: SessionStore(keychain: InMemoryKeychain()),
                profileCache: UserProfileCache(defaults: try #require(UserDefaults(suiteName: "HomeLaunchLoadingStateTests.\(UUID().uuidString)")))
            )
            let wishlistService = MockWishlistService()
            wishlistService.wishlistsResult = .success([ownedWishlist])
            wishlistService.getUserWishlistsDelay = .milliseconds(100)
            wishlistService.profilesById = ["me": UserModel(dictionary: ["firstName": "Me"])]
            let homeViewModel = HomeViewModel(service: wishlistService)

            let profileLoad = Task { @MainActor in await authViewModel.getUserInfo() }
            let showedEmptyBeforeListLoad = showsEmptyState(homeViewModel)
            await homeViewModel.getListWishlist()
            let profileStillLoading = authViewModel.userInfo.firstName != "Me"
            await profileLoad.value

            #expect(!showedEmptyBeforeListLoad)
            #expect(profileStillLoading)
            #expect(homeViewModel.loadState == .loaded)
            #expect(homeViewModel.myWishlists.map(\.0.id) == ["owned"])
            #expect(authViewModel.userInfo.firstName == "Me")
        }

        // MARK: - Loaded

        @Test func loadedAndEmptyShowsEmptyState() async {
            signIn()
            defer { signOut() }
            let viewModel = HomeViewModel(service: MockWishlistService())

            await viewModel.getListWishlist()

            #expect(viewModel.loadState == .loaded)
            #expect(showsEmptyState(viewModel))
        }

        @Test func loadedWithWishlistsShowsList() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .success([ownedWishlist])
            let viewModel = HomeViewModel(service: service)

            await viewModel.getListWishlist()

            #expect(viewModel.loadState.content(isListEmpty: viewModel.myWishlists.isEmpty) == .list)
        }

        // MARK: - Failure paths

        @Test func firstLoadErrorFailsInsteadOfShowingEmpty() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Server exploded", code: nil))
            let viewModel = HomeViewModel(service: service)

            await viewModel.getListWishlist()

            #expect(viewModel.loadState == .failed)
            #expect(viewModel.loadState.content(isListEmpty: true) == .failed)
            #expect(viewModel.errorMessage == "Server exploded")
            #expect(viewModel.isGettingList == false)
        }

        @Test func errorAfterSuccessfulLoadKeepsLoadedState() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .success([ownedWishlist])
            let viewModel = HomeViewModel(service: service)
            await viewModel.getListWishlist()

            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Server exploded", code: nil))
            await viewModel.getListWishlist()

            #expect(viewModel.loadState == .loaded)
            #expect(viewModel.myWishlists.map(\.0.id) == ["owned"])
            #expect(viewModel.errorMessage == "Server exploded")
        }

        @Test func missingUserIdDoesNotGetStuckLoading() async {
            signOut()
            let viewModel = HomeViewModel(service: MockWishlistService())

            await viewModel.getListWishlist()

            #expect(viewModel.loadState == .failed)
            #expect(viewModel.isGettingList == false)
            #expect(!showsEmptyState(viewModel))
        }

        @Test func cancelledFirstLoadDoesNotSwitchToLoaded() async throws {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.getUserWishlistsDelay = .milliseconds(300)
            let viewModel = HomeViewModel(service: service)

            let load = Task { await viewModel.getListWishlist() }
            try await Task.sleep(for: .milliseconds(50))
            load.cancel()
            await load.value

            #expect(viewModel.loadState == .idle)
            #expect(viewModel.isGettingList == false)
            #expect(viewModel.errorMessage.isEmpty)
            #expect(!showsEmptyState(viewModel))
        }

        // MARK: - Pull-to-refresh

        @Test func silentRefreshAfterLoadKeepsLoadedStateAndNeverShowsOverlay() async throws {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .success([ownedWishlist])
            let viewModel = HomeViewModel(service: service)
            await viewModel.getListWishlist()

            service.getUserWishlistsDelay = .milliseconds(200)
            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Offline", code: nil))
            let refresh = Task { await viewModel.getListWishlist(showLoading: false) }
            try await Task.sleep(for: .milliseconds(80))
            let stateMidway = viewModel.loadState
            let isGettingListMidway = viewModel.isGettingList
            await refresh.value

            #expect(stateMidway == .loaded)
            #expect(isGettingListMidway == false)
            #expect(viewModel.loadState == .loaded)
            #expect(viewModel.myWishlists.map(\.0.id) == ["owned"])
        }

        @Test func silentRefreshAfterFailedFirstLoadCanRecover() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Offline", code: nil))
            let viewModel = HomeViewModel(service: service)
            await viewModel.getListWishlist()

            service.wishlistsResult = .success([])
            await viewModel.getListWishlist(showLoading: false)

            #expect(viewModel.loadState == .loaded)
            #expect(viewModel.isGettingList == false)
            #expect(showsEmptyState(viewModel))
        }
    }
}
