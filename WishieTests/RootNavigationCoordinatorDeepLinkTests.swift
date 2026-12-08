import Foundation
import Testing
@testable import Wishie

@MainActor
struct RootNavigationCoordinatorDeepLinkTests {
    private func makeCoordinator(state: AppState) throws -> RootNavigationCoordinator {
        let defaults = try #require(UserDefaults(suiteName: "RootNavigationCoordinatorDeepLinkTests.\(UUID().uuidString)"))
        let auth = AuthViewModel(
            authService: MockAuthenticateService(),
            sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil),
            profileCache: UserProfileCache(defaults: defaults)
        )
        let coordinator = RootNavigationCoordinator(authViewModel: auth)
        // Set directly: state is otherwise derived from shared UserDefaults flags.
        coordinator.appState = state
        return coordinator
    }

    @Test func open_whenAuthenticated_setsPending() throws {
        let coordinator = try makeCoordinator(state: .authenticated(userId: "u1"))
        coordinator.open(.wishlist(id: "w1"))
        #expect(coordinator.pendingLink == .wishlist(id: "w1"))
    }

    @Test(arguments: [AppState.welcome, AppState.unauthenticated])
    func open_whenLoggedOut_isDropped(state: AppState) throws {
        let coordinator = try makeCoordinator(state: state)
        coordinator.open(.create)
        coordinator.appState = .authenticated(userId: "u1")
        #expect(coordinator.pendingLink == nil)
    }

    @Test func open_beforeInterestsSetupDone_appliesAfterAuthenticated() throws {
        let coordinator = try makeCoordinator(state: .interestsSetup)
        coordinator.open(.wishlist(id: "w1"))
        #expect(coordinator.pendingLink == nil)
        coordinator.appState = .authenticated(userId: "u1")
        #expect(coordinator.pendingLink == .wishlist(id: "w1"))
    }

    @Test func consume_returnsOnceThenNil() throws {
        let coordinator = try makeCoordinator(state: .authenticated(userId: "u1"))
        coordinator.open(.create)
        #expect(coordinator.consumePendingLink() == .create)
        #expect(coordinator.consumePendingLink() == nil)
        #expect(coordinator.pendingLink == nil)
    }
}
