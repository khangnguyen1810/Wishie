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
            let viewModel = HomeViewModel(service: MockWishlistService(), snapshotWriter: MockWidgetSnapshotWriter())

            #expect(viewModel.loadState == .idle)
            #expect(viewModel.loadState.content(isListEmpty: true) == .loading)
            #expect(!showsEmptyState(viewModel))
        }

        @Test func firstLoadInFlightShowsLoadingNotEmpty() async throws {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            let gate = AsyncGate()
            service.getUserWishlistsGate = gate
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())

            let load = Task { await viewModel.getListWishlist() }
            await gate.waitUntilEntered()
            let stateMidway = viewModel.loadState
            let isGettingListMidway = viewModel.isGettingList
            let showedEmptyMidway = showsEmptyState(viewModel)
            gate.open()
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
            let profileGate = AsyncGate()
            authService.getUserInfoGate = profileGate
            let authViewModel = AuthViewModel(
                authService: authService,
                sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil),
                profileCache: UserProfileCache(defaults: try #require(UserDefaults(suiteName: "HomeLaunchLoadingStateTests.\(UUID().uuidString)")))
            )
            let wishlistService = MockWishlistService()
            wishlistService.wishlistsResult = .success([ownedWishlist])
            wishlistService.profilesById = ["me": UserModel(dictionary: ["firstName": "Me"])]
            let homeViewModel = HomeViewModel(service: wishlistService, snapshotWriter: MockWidgetSnapshotWriter())

            let profileLoad = Task { @MainActor in await authViewModel.getUserInfo() }
            await profileGate.waitUntilEntered()
            let showedEmptyBeforeListLoad = showsEmptyState(homeViewModel)
            // The profile request stays in flight until the list has loaded.
            await homeViewModel.getListWishlist()
            let profileStillLoading = authViewModel.userInfo.firstName != "Me"
            profileGate.open()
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
            let viewModel = HomeViewModel(service: MockWishlistService(), snapshotWriter: MockWidgetSnapshotWriter())

            await viewModel.getListWishlist()

            #expect(viewModel.loadState == .loaded)
            #expect(showsEmptyState(viewModel))
        }

        @Test func loadedWithWishlistsShowsList() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .success([ownedWishlist])
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())

            await viewModel.getListWishlist()

            #expect(viewModel.loadState.content(isListEmpty: viewModel.myWishlists.isEmpty) == .list)
        }

        // MARK: - Failure paths

        @Test func firstLoadErrorFailsInsteadOfShowingEmpty() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Server exploded", code: nil))
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())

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
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())
            await viewModel.getListWishlist()

            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Server exploded", code: nil))
            await viewModel.getListWishlist()

            #expect(viewModel.loadState == .loaded)
            #expect(viewModel.myWishlists.map(\.0.id) == ["owned"])
            #expect(viewModel.errorMessage == "Server exploded")
        }

        @Test func missingUserIdDoesNotGetStuckLoading() async {
            signOut()
            let viewModel = HomeViewModel(service: MockWishlistService(), snapshotWriter: MockWidgetSnapshotWriter())

            await viewModel.getListWishlist()

            #expect(viewModel.loadState == .failed)
            #expect(viewModel.isGettingList == false)
            #expect(!showsEmptyState(viewModel))
        }

        @Test func cancelledFirstLoadDoesNotSwitchToLoaded() async throws {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            let gate = AsyncGate()
            service.getUserWishlistsGate = gate
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())

            let load = Task { await viewModel.getListWishlist() }
            await gate.waitUntilEntered()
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
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())
            await viewModel.getListWishlist()

            let gate = AsyncGate()
            service.getUserWishlistsGate = gate
            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Offline", code: nil))
            let refresh = Task { await viewModel.getListWishlist(showLoading: false) }
            await gate.waitUntilEntered()
            let stateMidway = viewModel.loadState
            let isGettingListMidway = viewModel.isGettingList
            gate.open()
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
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())
            await viewModel.getListWishlist()

            service.wishlistsResult = .success([])
            await viewModel.getListWishlist(showLoading: false)

            #expect(viewModel.loadState == .loaded)
            #expect(viewModel.isGettingList == false)
            #expect(showsEmptyState(viewModel))
        }

        @Test func silentRefreshWhileFailedThatErrorsAgainKeepsFailedAndShowsError() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Offline", code: nil))
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())
            await viewModel.getListWishlist()
            viewModel.isShowError = false // the user dismissed the first error dialog

            service.wishlistsResult = .failure(WishieError.server(statusCode: 503, message: "Still offline", code: nil))
            await viewModel.getListWishlist(showLoading: false)

            #expect(viewModel.loadState == .failed)
            #expect(viewModel.errorMessage == "Still offline")
            #expect(viewModel.isShowError)
            #expect(viewModel.isGettingList == false)
        }

        // MARK: - Try again from failed

        private func failedViewModel(_ service: MockWishlistService) async -> HomeViewModel {
            service.wishlistsResult = .failure(WishieError.server(statusCode: 500, message: "Offline", code: nil))
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())
            await viewModel.getListWishlist()
            return viewModel
        }

        @Test func tryAgainFromFailedShowsLoadingThenLoaded() async throws {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            let viewModel = await failedViewModel(service)
            try #require(viewModel.loadState == .failed)

            let gate = AsyncGate()
            service.getUserWishlistsGate = gate
            service.wishlistsResult = .success([ownedWishlist])
            let retry = Task { await viewModel.getListWishlist() }
            await gate.waitUntilEntered()
            let stateMidway = viewModel.loadState
            let isGettingListMidway = viewModel.isGettingList
            gate.open()
            await retry.value

            #expect(stateMidway == .loading)
            #expect(isGettingListMidway)
            #expect(viewModel.loadState == .loaded)
            #expect(viewModel.myWishlists.map(\.0.id) == ["owned"])
            #expect(viewModel.isGettingList == false)
        }

        @Test func tryAgainFromFailedThatFailsAgainShowsLoadingThenFailed() async throws {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            let viewModel = await failedViewModel(service)
            try #require(viewModel.loadState == .failed)

            let gate = AsyncGate()
            service.getUserWishlistsGate = gate
            service.wishlistsResult = .failure(WishieError.server(statusCode: 503, message: "Still offline", code: nil))
            let retry = Task { await viewModel.getListWishlist() }
            await gate.waitUntilEntered()
            let stateMidway = viewModel.loadState
            gate.open()
            await retry.value

            #expect(stateMidway == .loading)
            #expect(viewModel.loadState == .failed)
            #expect(viewModel.errorMessage == "Still offline")
            #expect(viewModel.isGettingList == false)
        }

        @Test func cancelledTryAgainFromFailedReturnsToFailed() async throws {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            let viewModel = await failedViewModel(service)
            try #require(viewModel.loadState == .failed)

            let gate = AsyncGate()
            service.getUserWishlistsGate = gate
            let retry = Task { await viewModel.getListWishlist() }
            await gate.waitUntilEntered()
            retry.cancel()
            await retry.value

            #expect(viewModel.loadState == .failed)
            #expect(viewModel.isGettingList == false)
        }

        // MARK: - Cancellation

        @Test func cancelledReloadWhileLoadedKeepsLoaded() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .success([ownedWishlist])
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())
            await viewModel.getListWishlist()

            let gate = AsyncGate()
            service.getUserWishlistsGate = gate
            service.wishlistsResult = .success([])
            let reload = Task { await viewModel.getListWishlist() }
            await gate.waitUntilEntered()
            reload.cancel()
            await reload.value

            #expect(viewModel.loadState == .loaded)
            #expect(viewModel.myWishlists.map(\.0.id) == ["owned"])
            #expect(viewModel.errorMessage.isEmpty)
            #expect(viewModel.isGettingList == false)
        }

        /// `GET /wishlists` succeeded, but the task was cancelled while the owner profiles were
        /// loading: the result must be dropped, not published as loaded.
        @Test func cancelAfterListArrivedDropsResultAndKeepsPreviousState() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .success([ownedWishlist])
            let profileGate = AsyncGate()
            service.getProfileGate = profileGate
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())

            let load = Task { await viewModel.getListWishlist() }
            await profileGate.waitUntilEntered()
            load.cancel()
            await load.value

            #expect(viewModel.loadState == .idle)
            #expect(viewModel.myWishlists.isEmpty)
            #expect(viewModel.errorMessage.isEmpty)
            #expect(viewModel.isGettingList == false)
        }

        // MARK: - Session expired

        /// An expired session can't be fixed by "Try again": Home must hand off to logout instead of
        /// showing the failed screen or a network error.
        @Test func sessionExpiredOnFirstLoadAsksToLogOutInsteadOfFailing() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .failure(.sessionExpired)
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())

            await viewModel.getListWishlist()

            #expect(viewModel.isSessionExpired)
            #expect(viewModel.loadState != .failed)
            #expect(viewModel.errorMessage.isEmpty)
            #expect(viewModel.isShowError == false)
            #expect(viewModel.isGettingList == false)
        }

        @Test func sessionExpiredOnRefreshAsksToLogOutWithoutErrorDialog() async {
            signIn()
            defer { signOut() }
            let service = MockWishlistService()
            service.wishlistsResult = .success([ownedWishlist])
            let viewModel = HomeViewModel(service: service, snapshotWriter: MockWidgetSnapshotWriter())
            await viewModel.getListWishlist()

            service.wishlistsResult = .failure(.sessionExpired)
            await viewModel.getListWishlist(showLoading: false)

            #expect(viewModel.isSessionExpired)
            #expect(viewModel.loadState == .loaded)
            #expect(viewModel.isShowError == false)
        }
    }
}
