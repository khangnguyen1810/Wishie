import Foundation
import Testing
@testable import Wishie

@MainActor
struct RootNavigationCoordinatorDeepLinkTests {
    /// Isolated defaults and notification center: no other suite's writes can recompute the state.
    private func makeCoordinator(state: AppState) throws -> RootNavigationCoordinator {
        let suite = "RootNavigationCoordinatorDeepLinkTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(true, forKey: WishieConstants.hasCompletedOnboarding)
        defaults.set(true, forKey: WishieConstants.hasCompletedInterested)
        defaults.set("u1", forKey: WishieConstants.userIdKey)
        let auth = AuthViewModel(
            authService: MockAuthenticateService(),
            sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil),
            profileCache: UserProfileCache(defaults: defaults)
        )
        let coordinator = RootNavigationCoordinator(authViewModel: auth, defaults: defaults, notificationCenter: NotificationCenter())
        coordinator.appState = state
        return coordinator
    }

    @Test func open_whenAuthenticated_setsPending() throws {
        let coordinator = try makeCoordinator(state: .authenticated(userId: "u1"))
        coordinator.open(.wishlist(id: "w1"))
        #expect(coordinator.pendingLink == .wishlist(id: "w1"))
    }

    @Test(arguments: [AppState.welcome, AppState.unauthenticated])
    func open_whenUnauthenticated_isHeldAndAppliedAfterLogin(state: AppState) throws {
        let coordinator = try makeCoordinator(state: state)
        coordinator.open(.create)
        #expect(coordinator.pendingLink == nil)
        coordinator.appState = .authenticated(userId: "u1")
        #expect(coordinator.pendingLink == .create)
    }

    @Test func logout_dropsHeldAndPendingLinks() throws {
        let coordinator = try makeCoordinator(state: .authenticated(userId: "u1"))
        coordinator.open(.create)
        coordinator.appState = .unauthenticated
        #expect(coordinator.pendingLink == nil)
        coordinator.open(.wishlist(id: "w1"))
        coordinator.appState = .authenticated(userId: "u2")
        coordinator.appState = .unauthenticated
        coordinator.appState = .authenticated(userId: "u3")
        #expect(coordinator.pendingLink == nil)
    }

    @Test func open_newerLinkReplacesHeldLink() throws {
        let coordinator = try makeCoordinator(state: .unauthenticated)
        coordinator.open(.wishlist(id: "old"))
        coordinator.open(.wishlist(id: "new"))
        coordinator.appState = .authenticated(userId: "u1")
        #expect(coordinator.pendingLink == .wishlist(id: "new"))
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
