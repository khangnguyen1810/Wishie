import Testing
import Foundation
@testable import Wishie

struct SessionStoreTests {
    private func sampleSession(accessToken: String = "a", refreshToken: String = "r") -> AuthSession {
        AuthSession(accessToken: accessToken, refreshToken: refreshToken, userId: "u1", email: "user@example.com")
    }

    @Test func savedSessionIsReturnedByCurrent() async {
        let store = SessionStore(keychain: InMemoryKeychain())
        let session = sampleSession()

        await store.save(session)
        let loaded = await store.current()

        #expect(loaded == session)
    }

    @Test func currentReturnsNilWhenNothingSaved() async {
        let store = SessionStore(keychain: InMemoryKeychain())

        let loaded = await store.current()

        #expect(loaded == nil)
    }

    @Test func clearRemovesTheSession() async {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession())

        await store.clear()
        let loaded = await store.current()

        #expect(loaded == nil)
    }

    @Test func refreshedSessionPersistsTheNewSession() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession())
        let newSession = sampleSession(accessToken: "new", refreshToken: "new-refresh")

        let result = try await store.refreshedSession { _ in newSession }

        #expect(result == newSession)
        let stored = await store.current()
        #expect(stored == newSession)
    }

    @Test func concurrentRefreshCallsShareOneInFlightAttempt() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession())

        actor CallCounter {
            private(set) var count = 0
            func increment() { count += 1 }
        }
        let counter = CallCounter()
        let newSession = sampleSession(accessToken: "new", refreshToken: "new-refresh")

        async let first = store.refreshedSession { _ in
            await counter.increment()
            try await Task.sleep(for: .milliseconds(50))
            return newSession
        }
        async let second = store.refreshedSession { _ in
            await counter.increment()
            try await Task.sleep(for: .milliseconds(50))
            return newSession
        }
        _ = try await (first, second)

        let callCount = await counter.count
        #expect(callCount == 1)
    }

    @Test func concurrentRefreshRejectionIsUniformlySessionExpiredForAllCallers() async {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession())

        actor CallCounter {
            private(set) var count = 0
            func increment() { count += 1 }
        }
        let counter = CallCounter()

        async let first: Void = {
            do {
                _ = try await store.refreshedSession { _ in
                    await counter.increment()
                    try await Task.sleep(for: .milliseconds(50))
                    throw WishieError.unauthorized(nil)
                }
                Issue.record("expected refreshedSession to throw")
            } catch let error as WishieError {
                #expect(error == .sessionExpired)
            } catch {
                Issue.record("unexpected error type from first caller: \(error)")
            }
        }()
        async let second: Void = {
            do {
                _ = try await store.refreshedSession { _ in
                    await counter.increment()
                    try await Task.sleep(for: .milliseconds(50))
                    throw WishieError.unauthorized(nil)
                }
                Issue.record("expected refreshedSession to throw")
            } catch let error as WishieError {
                #expect(error == .sessionExpired)
            } catch {
                Issue.record("unexpected error type from second caller: \(error)")
            }
        }()
        _ = await (first, second)

        let callCount = await counter.count
        #expect(callCount == 1)

        let loaded = await store.current()
        #expect(loaded == nil)
    }

    @Test func refreshRejectionClearsTheStoredSession() async {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession())

        do {
            _ = try await store.refreshedSession { _ in throw WishieError.unauthorized(nil) }
            Issue.record("expected refreshedSession to throw")
        } catch {
            // expected
        }

        let loaded = await store.current()
        #expect(loaded == nil)
    }

    @Test func logoutDuringInFlightRefreshDoesNotResurrectTheSession() async {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession())
        let newSession = sampleSession(accessToken: "new", refreshToken: "new-refresh")

        async let refreshResult: Void = {
            do {
                _ = try await store.refreshedSession { _ in
                    try await Task.sleep(for: .milliseconds(50))
                    return newSession
                }
                Issue.record("expected refreshedSession to throw sessionExpired once clear() ran during the await")
            } catch let error as WishieError {
                #expect(error == .sessionExpired)
            } catch {
                Issue.record("unexpected error type: \(error)")
            }
        }()

        // Log out while the refresh above is still suspended in Task.sleep.
        try? await Task.sleep(for: .milliseconds(10))
        await store.clear()

        _ = await refreshResult

        let loaded = await store.current()
        #expect(loaded == nil)
    }

    @Test func refreshWithNoStoredSessionThrowsSessionExpired() async {
        let store = SessionStore(keychain: InMemoryKeychain())

        do {
            _ = try await store.refreshedSession { _ in
                Issue.record("refresher should not be called with no stored session")
                throw WishieError.sessionExpired
            }
            Issue.record("expected sessionExpired to be thrown")
        } catch let error as WishieError {
            #expect(error == .sessionExpired)
        } catch {
            Issue.record("unexpected error type: \(error)")
        }
    }

    // MARK: - Proactive refresh before a request

    private actor RefreshCounter {
        private(set) var count = 0
        func increment() { count += 1 }
    }

    @Test func validSessionReturnsTheStoredSessionWithoutRefreshingWhenTheTokenIsFresh() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        let session = sampleSession(accessToken: TestJWT.valid())
        await store.save(session)

        let result = try await store.validSession { _ in
            Issue.record("a fresh token must not be refreshed")
            return session
        }

        #expect(result == session)
    }

    @Test func validSessionRefreshesFirstWhenTheTokenHasExpired() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession(accessToken: TestJWT.expired(), refreshToken: "old-refresh"))
        let fresh = sampleSession(accessToken: TestJWT.valid(), refreshToken: "new-refresh")

        let result = try await store.validSession { refreshToken in
            #expect(refreshToken == "old-refresh")
            return fresh
        }

        #expect(result == fresh)
        #expect(await store.current() == fresh)
    }

    @Test func validSessionRefreshesWhenTheTokenExpiresWithinTheSafetyMargin() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession(accessToken: TestJWT.valid(for: 20)))
        let fresh = sampleSession(accessToken: TestJWT.valid(), refreshToken: "new-refresh")
        let counter = RefreshCounter()

        _ = try await store.validSession { _ in
            await counter.increment()
            return fresh
        }

        #expect(await counter.count == 1)
    }

    @Test func manyConcurrentCallersWithAnExpiredTokenShareExactlyOneRefresh() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession(accessToken: TestJWT.expired()))
        let fresh = sampleSession(accessToken: TestJWT.valid(), refreshToken: "new-refresh")
        let counter = RefreshCounter()

        let tokens = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<20 {
                group.addTask {
                    try await store.validSession { _ in
                        await counter.increment()
                        try await Task.sleep(for: .milliseconds(50))
                        return fresh
                    }.accessToken
                }
            }
            return try await group.reduce(into: [String]()) { $0.append($1) }
        }

        #expect(await counter.count == 1)
        #expect(tokens.count == 20)
        #expect(tokens.allSatisfy { $0 == fresh.accessToken })
    }

    @Test func validSessionWithNoStoredSessionThrowsSessionExpired() async {
        let store = SessionStore(keychain: InMemoryKeychain())

        await #expect(throws: WishieError.sessionExpired) {
            _ = try await store.validSession { _ in
                Issue.record("refresher should not be called with no stored session")
                throw WishieError.sessionExpired
            }
        }
    }

    // MARK: - 401 fallback

    /// A request sent with the old token whose 401 lands after another caller already refreshed
    /// must reuse the new token instead of starting a second refresh.
    @Test func staleRejectedTokenReusesTheAlreadyRefreshedSession() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        let fresh = sampleSession(accessToken: "already-refreshed", refreshToken: "new-refresh")
        await store.save(fresh)

        let result = try await store.refreshedSession(rejectedAccessToken: "old-token") { _ in
            Issue.record("must not refresh again for a token that was already replaced")
            return fresh
        }

        #expect(result == fresh)
    }

    @Test func rejectionOfTheCurrentTokenRefreshes() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession(accessToken: "current"))
        let fresh = sampleSession(accessToken: "new", refreshToken: "new-refresh")

        let result = try await store.refreshedSession(rejectedAccessToken: "current") { _ in fresh }

        #expect(result == fresh)
    }

    // MARK: - Refresh failures

    /// Being offline says nothing about the refresh token: keep the session so the next attempt
    /// (or the next launch) can still refresh, and surface the network error instead of logging out.
    @Test func transportFailureDuringRefreshKeepsTheSessionAndRethrows() async {
        let store = SessionStore(keychain: InMemoryKeychain())
        let session = sampleSession(accessToken: TestJWT.expired())
        await store.save(session)

        await #expect(throws: WishieError.transport("offline")) {
            _ = try await store.validSession { _ in throw WishieError.transport("offline") }
        }

        #expect(await store.current() == session)
    }

    @Test func serviceUnavailableDuringRefreshKeepsTheSession() async {
        let store = SessionStore(keychain: InMemoryKeychain())
        let session = sampleSession(accessToken: TestJWT.expired())
        await store.save(session)
        let unavailable = WishieError.server(statusCode: 503, message: "Auth service temporarily unavailable", code: "AUTH_REFRESH_UNAVAILABLE")

        await #expect(throws: unavailable) {
            _ = try await store.validSession { _ in throw unavailable }
        }

        #expect(await store.current() == session)
    }

    @Test func rejectedRefreshTokenClearsTheSessionAndThrowsSessionExpired() async {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession(accessToken: TestJWT.expired()))

        await #expect(throws: WishieError.sessionExpired) {
            _ = try await store.validSession { _ in throw WishieError.unauthorized(nil) }
        }

        #expect(await store.current() == nil)
    }

    @Test func aFailedRefreshDoesNotBlockTheNextAttempt() async throws {
        let store = SessionStore(keychain: InMemoryKeychain())
        await store.save(sampleSession(accessToken: TestJWT.expired()))
        let fresh = sampleSession(accessToken: TestJWT.valid(), refreshToken: "new-refresh")

        _ = try? await store.validSession { _ in throw WishieError.transport("offline") }
        let result = try await store.validSession { _ in fresh }

        #expect(result == fresh)
    }
}
