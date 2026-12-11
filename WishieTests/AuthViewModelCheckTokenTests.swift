//
//  AuthViewModelCheckTokenTests.swift
//  WishieTests
//

import Testing
import Foundation
@testable import Wishie

extension UserDefaultsSharingTests {
    /// The logged-in paths write the device userId into `UserDefaults.standard`, which other suites
    /// (e.g. `WishlistModel.isOwner()`) read — so this suite runs serialized with them and cleans up.
    final class AuthViewModelCheckTokenTests {
        deinit {
            UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey)
        }

        private func sampleSession(userId: String = "u1", email: String = "user@example.com") -> AuthSession {
            AuthSession(accessToken: "a", refreshToken: "r", userId: userId, email: email)
        }

        private func sampleProfile(firstName: String = "Cached") -> UserModel {
            var user = UserModel()
            user.firstName = firstName
            user.email = "user@example.com"
            return user
        }

        /// Each test gets its own UserDefaults suite so a profile cached by the host app (or another
        /// test) never leaks into the launch-state assertions.
        private func makeProfileCache() -> UserProfileCache {
            UserProfileCache(defaults: UserDefaults(suiteName: "AuthViewModelCheckTokenTests.\(UUID().uuidString)")!)
        }

        /// Polls instead of a fixed sleep: under parallel simulator clones checkToken()'s background
        /// Task can take well over 200ms to land.
        private func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async throws {
            let deadline = ContinuousClock.now + timeout
            while !condition(), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
        }

        /// A transient error (offline, decode failure, unexpected 5xx) must not wipe a valid stored
        /// session — only a confirmed-invalid session (WishieError.sessionExpired) should trigger a clear.
        @Test func transportErrorDuringCheckTokenLeavesStoredSessionIntact() async throws {
            let mockService = MockAuthenticateService()
            mockService.getUserInfoError = WishieError.transport("offline")
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            let session = sampleSession()
            await sessionStore.save(session)

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: makeProfileCache())
            try await Task.sleep(for: .milliseconds(200))

            #expect(viewModel.isLoggedIn == false)
            let stored = await sessionStore.current()
            #expect(stored == session)
        }

        /// A confirmed-expired session should still be cleared and the user logged out.
        @Test func sessionExpiredErrorDuringCheckTokenClearsStoredSession() async throws {
            let mockService = MockAuthenticateService()
            mockService.getUserInfoError = WishieError.sessionExpired
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(sampleSession())

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: makeProfileCache())
            try await Task.sleep(for: .milliseconds(200))

            #expect(viewModel.isLoggedIn == false)
            let stored = await sessionStore.current()
            #expect(stored == nil)
        }

        /// The session expiring isn't the user signing out: pending shares stay for the next sign-in.
        @Test func sessionExpiredDuringCheckTokenKeepsPendingShares() async throws {
            let mockService = MockAuthenticateService()
            mockService.getUserInfoError = WishieError.sessionExpired
            let pending = PendingShareItem(
                version: PendingShareItem.currentVersion, id: "i1", userId: "u1", wishlistId: "w1", wishlistName: "Birthday",
                url: "https://example.com/p", name: "Shoes", imageFile: nil, createdAt: Date(timeIntervalSince1970: 0), attemptCount: 0
            )
            let inbox = MockShareInboxStore(items: [pending])
            let writer = MockWidgetSnapshotWriter()
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: writer, shareInbox: inbox)
            await sessionStore.save(sampleSession())

            _ = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: makeProfileCache())
            await writer.waitUntil(timeout: .seconds(5)) { $0.clearAllCount > 0 }
            // Widget and inbox work is chained: once a later save's setAccount ran, any wipe queued by the clear has too.
            await sessionStore.save(sampleSession(userId: "u2"))
            await writer.waitUntil { $0.accountUserIds.count == 2 }

            #expect(await writer.clearAllCount == 1)
            #expect(await inbox.pendingItems() == [pending])
        }

        /// Stored tokens + cached profile → logged in synchronously in init, before any API call,
        /// so the root coordinator opens Home immediately.
        @Test func storedSessionAndCachedProfileLogsInImmediately() async throws {
            let mockService = MockAuthenticateService()
            mockService.getUserInfoError = WishieError.transport("offline")
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(sampleSession())
            let cache = makeProfileCache()
            cache.save(sampleProfile())

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: cache)

            #expect(viewModel.isLoggedIn == true)
            #expect(viewModel.userInfo.firstName == "Cached")
        }

        /// Offline at launch with a cached profile keeps the user logged in on the cached data.
        @Test func transportErrorWithCachedProfileStaysLoggedIn() async throws {
            let mockService = MockAuthenticateService()
            mockService.getUserInfoError = WishieError.transport("offline")
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(sampleSession())
            let cache = makeProfileCache()
            cache.save(sampleProfile())

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: cache)
            try await Task.sleep(for: .milliseconds(200))

            #expect(viewModel.isLoggedIn == true)
            #expect(cache.load()?.firstName == "Cached")
        }

        /// The background refresh replaces the cached profile with the server's copy.
        @Test func successfulCheckTokenRefreshesCachedProfile() async throws {
            let mockService = MockAuthenticateService()
            mockService.userToReturn = sampleProfile(firstName: "Fresh")
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(sampleSession())
            let cache = makeProfileCache()
            cache.save(sampleProfile())

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: cache)
            try await waitUntil { viewModel.userInfo.firstName == "Fresh" }

            #expect(viewModel.isLoggedIn == true)
            #expect(viewModel.userInfo.firstName == "Fresh")
            #expect(cache.load()?.firstName == "Fresh")
        }

        /// A confirmed-expired session sends a cached user back to login and drops the cached profile.
        @Test func sessionExpiredWithCachedProfileLogsOutAndClearsCache() async throws {
            let mockService = MockAuthenticateService()
            mockService.getUserInfoError = WishieError.sessionExpired
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(sampleSession())
            let cache = makeProfileCache()
            cache.save(sampleProfile())

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: cache)
            try await waitUntil { !viewModel.isLoggedIn }

            #expect(viewModel.isLoggedIn == false)
            #expect(cache.load() == nil)
            let stored = await sessionStore.current()
            #expect(stored == nil)
        }

        /// A cached profile without tokens is not a login — show the login/sign-up screen.
        @Test func cachedProfileWithoutSessionIsNotLoggedIn() async throws {
            let mockService = MockAuthenticateService()
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            let cache = makeProfileCache()
            cache.save(sampleProfile())

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: cache)
            try await Task.sleep(for: .milliseconds(200))

            #expect(viewModel.isLoggedIn == false)
        }

        /// Upgrade path (Option A): tokens but no cached profile → wait for /profiles/me, then log in
        /// and cache the profile so the next launch is instant.
        @Test func storedSessionWithoutCachedProfileLogsInAfterFetchAndCaches() async throws {
            let mockService = MockAuthenticateService()
            mockService.userToReturn = sampleProfile(firstName: "Fetched")
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(sampleSession())
            let cache = makeProfileCache()

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: cache)
            #expect(viewModel.isLoggedIn == false)
            try await waitUntil { viewModel.isLoggedIn }

            #expect(viewModel.isLoggedIn == true)
            #expect(cache.load()?.firstName == "Fetched")
        }

        @Test func logOutClearsCachedProfile() async throws {
            let mockService = MockAuthenticateService()
            mockService.userToReturn = sampleProfile(firstName: "Fresh")
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(sampleSession())
            let cache = makeProfileCache()
            cache.save(sampleProfile())

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: cache)
            // Let the launch refresh land first so it can't race the logout below.
            try await waitUntil { viewModel.userInfo.firstName == "Fresh" }
            viewModel.logOut()
            try await waitUntil { !viewModel.isLoggedIn }

            #expect(viewModel.isLoggedIn == false)
            #expect(cache.load() == nil)
        }

        /// A launch refresh that lands after the user logged out must not log them back in or
        /// re-cache their profile.
        @Test func lateCheckTokenResponseAfterLogOutDoesNotResurrectLogin() async throws {
            let mockService = MockAuthenticateService()
            mockService.userToReturn = sampleProfile(firstName: "Fresh")
            mockService.getUserInfoDelay = .milliseconds(300)
            let sessionStore = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
            await sessionStore.save(sampleSession())
            let cache = makeProfileCache()
            cache.save(sampleProfile())

            let viewModel = AuthViewModel(authService: mockService, sessionStore: sessionStore, profileCache: cache)
            viewModel.logOut()
            try await waitUntil { !viewModel.isLoggedIn }
            // Outlast the delayed /profiles/me response.
            try await Task.sleep(for: .milliseconds(800))

            #expect(viewModel.isLoggedIn == false)
            #expect(viewModel.userInfo.firstName != "Fresh")
            #expect(cache.load() == nil)
        }
    }
}
