//
//  InterestsSetupRoutingTests.swift
//  WishieTests
//

import Combine
import Foundation
import Testing
import UIKit
@testable import Wishie

struct UserModelInterestsSetupTests {
    @Test func flagWithInterestsIsSetUp() {
        var user = UserModel()
        user.hasCompletedInterestsSetup = true
        user.interests = ["books"]
        #expect(user.hasSetUpInterests)
    }

    /// The server hasn't confirmed setup: ask again, with the existing picks preselected.
    @Test func interestsWithoutFlagIsNotSetUp() {
        var user = UserModel()
        user.interests = ["books"]
        #expect(user.hasSetUpInterests == false)
    }

    /// Gift suggestions need at least one interest, so a flag alone isn't enough.
    @Test func flagWithoutInterestsIsNotSetUp() {
        var user = UserModel()
        user.hasCompletedInterestsSetup = true
        #expect(user.hasSetUpInterests == false)
    }

    @Test func noFlagAndNoInterestsIsNotSetUp() {
        #expect(UserModel().hasSetUpInterests == false)
    }
}

@MainActor
struct RootNavigationCoordinatorInterestsTests {
    private func makeCoordinator(hasCompletedInterests: Bool) throws -> (RootNavigationCoordinator, UserDefaults, NotificationCenter) {
        let defaults = try #require(UserDefaults(suiteName: "RootNavigationCoordinatorInterestsTests.\(UUID().uuidString)"))
        defaults.set(true, forKey: WishieConstants.hasCompletedOnboarding)
        defaults.set(hasCompletedInterests, forKey: WishieConstants.hasCompletedInterested)
        defaults.set("u1", forKey: WishieConstants.userIdKey)
        let auth = AuthViewModel(
            authService: MockAuthenticateService(),
            sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil),
            profileCache: UserProfileCache(defaults: defaults)
        )
        let center = NotificationCenter()
        let coordinator = RootNavigationCoordinator(authViewModel: auth, defaults: defaults, notificationCenter: center)
        auth.isLoggedIn = true
        return (coordinator, defaults, center)
    }

    @Test func loggedInWithoutInterestsShowsInterestsSetup() throws {
        let (coordinator, _, _) = try makeCoordinator(hasCompletedInterests: false)
        #expect(coordinator.appState == .interestsSetup)
    }

    @Test func loggedInWithInterestsGoesHome() throws {
        let (coordinator, _, _) = try makeCoordinator(hasCompletedInterests: true)
        #expect(coordinator.appState == .authenticated(userId: "u1"))
    }

    /// The profile can load after sign-in (e.g. a retry once back online): the screen must follow
    /// the flag it writes instead of staying on interests setup.
    @Test func interestsFlagWrittenLaterLeavesInterestsSetup() throws {
        let (coordinator, defaults, center) = try makeCoordinator(hasCompletedInterests: false)
        try #require(coordinator.appState == .interestsSetup)
        // Some unrelated write first, so the flag change isn't simply the first notification seen.
        defaults.set("x", forKey: "unrelated")
        center.post(name: UserDefaults.didChangeNotification, object: defaults)

        defaults.set(true, forKey: WishieConstants.hasCompletedInterested)
        center.post(name: UserDefaults.didChangeNotification, object: defaults)

        #expect(coordinator.appState == .authenticated(userId: "u1"))
    }
}

extension UserDefaultsSharingTests {
    /// AuthViewModel writes the userId and the interests flag into `UserDefaults.standard`.
    @MainActor
    @Suite
    struct AuthViewModelInterestsFlagTests {
        private let session = AuthSession(accessToken: "a", refreshToken: "r", userId: "u1", email: "me@example.com")

        private func makeViewModel(_ service: MockAuthenticateService) throws -> AuthViewModel {
            let defaults = try #require(UserDefaults(suiteName: "AuthViewModelInterestsFlagTests.\(UUID().uuidString)"))
            return AuthViewModel(
                authService: service,
                sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil),
                profileCache: UserProfileCache(defaults: defaults)
            )
        }

        private func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + timeout
            while !condition(), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
        }

        private func cleanUp() {
            UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey)
            UserDefaults.standard.removeObject(forKey: WishieConstants.hasCompletedInterested)
        }

        private func userWithInterests() -> UserModel {
            var user = UserModel()
            user.hasCompletedInterestsSetup = true
            user.interests = ["books"]
            return user
        }

        /// Records the interests flag at the moment `isLoggedIn` turns true, which is when the
        /// coordinator picks the screen.
        private func flagWhenLoggedIn(_ viewModel: AuthViewModel, into box: FlagBox) -> AnyCancellable {
            viewModel.$isLoggedIn
                .dropFirst()
                .filter { $0 }
                .sink { _ in box.value = UserDefaults.standard.bool(forKey: WishieConstants.hasCompletedInterested) }
        }

        @Test func googleLoginWritesInterestsFlagBeforeLoggingIn() async throws {
            cleanUp()
            defer { cleanUp() }
            let service = MockAuthenticateService()
            service.loginWithGoogleResult = .success(session)
            service.userToReturn = userWithInterests()
            let viewModel = try makeViewModel(service)
            let box = FlagBox()
            let cancellable = flagWhenLoggedIn(viewModel, into: box)

            viewModel.loginWithGoogle(presentingViewController: UIViewController())
            try await waitUntil { viewModel.isLoggedIn }

            #expect(box.value == true)
            cancellable.cancel()
        }

        @Test func signUpWritesInterestsFlagBeforeLoggingIn() async throws {
            cleanUp()
            defer { cleanUp() }
            // A previous account left the flag on: a brand new user must still see interests setup.
            UserDefaults.standard.set(true, forKey: WishieConstants.hasCompletedInterested)
            let service = MockAuthenticateService()
            service.signUpResult = .success(session)
            service.userToReturn = UserModel()
            let viewModel = try makeViewModel(service)
            let box = FlagBox()
            let cancellable = flagWhenLoggedIn(viewModel, into: box)

            viewModel.signup(request: SignUpRequest())
            try await waitUntil { viewModel.isLoggedIn }

            #expect(box.value == false)
            cancellable.cancel()
        }

        @Test func emailLoginWithExistingInterestsSetsFlag() async throws {
            cleanUp()
            defer { cleanUp() }
            let service = MockAuthenticateService()
            service.loginResult = .success(session)
            service.userToReturn = userWithInterests()
            let viewModel = try makeViewModel(service)
            let box = FlagBox()
            let cancellable = flagWhenLoggedIn(viewModel, into: box)

            viewModel.login(email: "me@example.com", password: "secret")
            try await waitUntil { viewModel.isLoggedIn }

            #expect(box.value == true)
            cancellable.cancel()
        }

        @Test func logOutClearsInterestsFlag() async throws {
            cleanUp()
            defer { cleanUp() }
            UserDefaults.standard.set(true, forKey: WishieConstants.hasCompletedInterested)
            let viewModel = try makeViewModel(MockAuthenticateService())
            viewModel.isLoggedIn = true

            viewModel.logOut()
            try await waitUntil { !viewModel.isLoggedIn }

            #expect(UserDefaults.standard.object(forKey: WishieConstants.hasCompletedInterested) == nil)
        }

        @Test func expiredSessionClearsInterestsFlag() async throws {
            cleanUp()
            defer { cleanUp() }
            UserDefaults.standard.set(true, forKey: WishieConstants.hasCompletedInterested)
            let viewModel = try makeViewModel(MockAuthenticateService())
            viewModel.isLoggedIn = true

            await viewModel.handleSessionExpired()

            #expect(UserDefaults.standard.object(forKey: WishieConstants.hasCompletedInterested) == nil)
        }
    }
}

@MainActor
private final class FlagBox {
    var value: Bool?
}
