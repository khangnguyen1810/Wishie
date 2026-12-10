//
//  AuthViewModelProfileRecoveryTests.swift
//  WishieTests
//

import Testing
import Foundation
@testable import Wishie

extension UserDefaultsSharingTests {
    /// Signing in writes the userId into `UserDefaults.standard`, so this suite runs serialized
    /// with the other suites that read it.
    @MainActor
    @Suite
    struct AuthViewModelProfileRecoveryTests {
        private func makeViewModel(_ service: MockAuthenticateService, sessionStore: SessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)) throws -> AuthViewModel {
            let defaults = try #require(UserDefaults(suiteName: "AuthViewModelProfileRecoveryTests.\(UUID().uuidString)"))
            return AuthViewModel(authService: service, sessionStore: sessionStore, profileCache: UserProfileCache(defaults: defaults))
        }

        private func profile(firstName: String) -> UserModel {
            var user = UserModel()
            user.firstName = firstName
            return user
        }

        /// `login()` runs in its own Task, so poll for its result instead of sleeping a fixed time.
        private func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + timeout
            while !condition(), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
        }

        /// The profile load right after login can fail (offline for a moment). Home must still get
        /// the profile when it appears, instead of showing an empty profile for the whole session.
        @Test func profileLoadFailingAfterLoginIsRetriedWhenHomeAppears() async throws {
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let service = MockAuthenticateService()
            service.loginResult = .success(AuthSession(accessToken: "a", refreshToken: "r", userId: "u1", email: "me@example.com"))
            service.getUserInfoError = WishieError.transport("offline")
            let viewModel = try makeViewModel(service)

            viewModel.login(email: "me@example.com", password: "secret")
            try await waitUntil { !viewModel.userInfoError.isEmpty }
            try #require(viewModel.isLoggedIn)
            try #require(viewModel.userInfo.firstName.isEmpty)
            // Home keys its retry on this flag, since it usually appears before the load fails.
            #expect(viewModel.hasProfileLoadFailed)

            service.getUserInfoError = nil
            service.userToReturn = profile(firstName: "Me")
            await viewModel.reloadProfileIfLoadFailed()

            #expect(viewModel.userInfo.firstName == "Me")
            #expect(viewModel.userInfoError.isEmpty)
            #expect(viewModel.hasProfileLoadFailed == false)
        }

        /// A profile that already loaded is not fetched again every time Home appears.
        @Test func loadedProfileIsNotFetchedAgain() async throws {
            let service = MockAuthenticateService()
            service.userToReturn = profile(firstName: "Me")
            let viewModel = try makeViewModel(service)
            await viewModel.getUserInfo()
            let callsAfterLoad = service.getUserInfoCallCount

            await viewModel.reloadProfileIfLoadFailed()

            #expect(service.getUserInfoCallCount == callsAfterLoad)
        }

        /// Home reports an expired session here; it must end the session like `getUserInfo()` does.
        @Test func handleSessionExpiredLogsOutAndClearsStoredSession() async throws {
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let service = MockAuthenticateService()
            service.userToReturn = profile(firstName: "Me")
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(AuthSession(accessToken: "a", refreshToken: "r", userId: "u1", email: "me@example.com"))
            let viewModel = try makeViewModel(service, sessionStore: sessionStore)
            // Let the launch checkToken() land first so it can't race the logout below.
            try await waitUntil { viewModel.userInfo.firstName == "Me" }
            try #require(viewModel.isLoggedIn)

            await viewModel.handleSessionExpired()

            #expect(viewModel.isLoggedIn == false)
            #expect(await sessionStore.current() == nil)
            #expect(UserDefaults.standard.string(forKey: WishieConstants.userIdKey) == nil)
        }
    }
}
