import Testing
import Foundation
@testable import Wishie

struct SessionStoreTests {
    /// What both refreshers throw for the server's real rejection:
    /// `401 {"statusCode":401,"code":"AUTH_REFRESH_TOKEN_INVALID","message":...}`.
    static let refreshTokenInvalid = WishieError.unauthorized(
        .server(statusCode: 401, message: "Invalid Refresh Token: Already Used", code: "AUTH_REFRESH_TOKEN_INVALID")
    )

    private func sampleSession(accessToken: String = "a", refreshToken: String = "r") -> AuthSession {
        AuthSession(accessToken: accessToken, refreshToken: refreshToken, userId: "u1", email: "user@example.com")
    }

    @Test func savedSessionIsReturnedByCurrent() async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        let session = sampleSession()

        await store.save(session)
        let loaded = await store.current()

        #expect(loaded == session)
    }

    @Test func currentReturnsNilWhenNothingSaved() async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)

        let loaded = await store.current()

        #expect(loaded == nil)
    }

    @Test func clearRemovesTheSession() async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession())

        await store.clear()
        let loaded = await store.current()

        #expect(loaded == nil)
    }

    @Test func refreshedSessionPersistsTheNewSession() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession())
        let newSession = sampleSession(accessToken: "new", refreshToken: "new-refresh")

        let result = try await store.refreshedSession { _ in newSession }

        #expect(result == newSession)
        let stored = await store.current()
        #expect(stored == newSession)
    }

    @Test func concurrentRefreshCallsShareOneInFlightAttempt() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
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
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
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
                    throw SessionStoreTests.refreshTokenInvalid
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
                    throw SessionStoreTests.refreshTokenInvalid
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
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession())

        do {
            _ = try await store.refreshedSession { _ in throw SessionStoreTests.refreshTokenInvalid }
            Issue.record("expected refreshedSession to throw")
        } catch {
            // expected
        }

        let loaded = await store.current()
        #expect(loaded == nil)
    }

    @Test func logoutDuringInFlightRefreshDoesNotResurrectTheSession() async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession())
        let newSession = sampleSession(accessToken: "new", refreshToken: "new-refresh")

        async let refreshResult: Void = {
            do {
                _ = try await store.refreshedSession { _ in
                    try await Task.sleep(for: .milliseconds(50))
                    return newSession
                }
                Issue.record("expected refreshedSession to throw once clear() ran during the await")
            } catch {
                #expect(error is CancellationError)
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
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)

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
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        let session = sampleSession(accessToken: TestJWT.valid())
        await store.save(session)

        let result = try await store.validSession { _ in
            Issue.record("a fresh token must not be refreshed")
            return session
        }

        #expect(result == session)
    }

    @Test func validSessionRefreshesFirstWhenTheTokenHasExpired() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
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
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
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
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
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
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)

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
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        let fresh = sampleSession(accessToken: "already-refreshed", refreshToken: "new-refresh")
        await store.save(fresh)

        let result = try await store.refreshedSession(rejectedAccessToken: "old-token") { _ in
            Issue.record("must not refresh again for a token that was already replaced")
            return fresh
        }

        #expect(result == fresh)
    }

    @Test func rejectionOfTheCurrentTokenRefreshes() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: "current"))
        let fresh = sampleSession(accessToken: "new", refreshToken: "new-refresh")

        let result = try await store.refreshedSession(rejectedAccessToken: "current") { _ in fresh }

        #expect(result == fresh)
    }

    // MARK: - Refresh failures

    /// Being offline says nothing about the refresh token: keep the session so the next attempt
    /// (or the next launch) can still refresh, and surface the network error instead of logging out.
    @Test func transportFailureDuringRefreshKeepsTheSessionAndRethrows() async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        let session = sampleSession(accessToken: TestJWT.expired())
        await store.save(session)

        await #expect(throws: WishieError.transport("offline")) {
            _ = try await store.validSession { _ in throw WishieError.transport("offline") }
        }

        #expect(await store.current() == session)
    }

    @Test func serviceUnavailableDuringRefreshKeepsTheSession() async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        let session = sampleSession(accessToken: TestJWT.expired())
        await store.save(session)
        let unavailable = WishieError.server(statusCode: 503, message: "Auth service temporarily unavailable", code: "AUTH_REFRESH_UNAVAILABLE")

        await #expect(throws: unavailable) {
            _ = try await store.validSession { _ in throw unavailable }
        }

        #expect(await store.current() == session)
    }

    @Test func rejectedRefreshTokenClearsTheSessionAndThrowsSessionExpired() async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: TestJWT.expired()))

        await #expect(throws: WishieError.sessionExpired) {
            _ = try await store.validSession { _ in throw SessionStoreTests.refreshTokenInvalid }
        }

        #expect(await store.current() == nil)
    }

    @Test func aFailedRefreshDoesNotBlockTheNextAttempt() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: TestJWT.expired()))
        let fresh = sampleSession(accessToken: TestJWT.valid(), refreshToken: "new-refresh")

        _ = try? await store.validSession { _ in throw WishieError.transport("offline") }
        let result = try await store.validSession { _ in fresh }

        #expect(result == fresh)
    }

    // MARK: - Only the server's explicit rejection signs the user out

    /// A 400 from the refresh endpoint is not the server's "refresh token invalid" answer (that one
    /// is a 401 with `AUTH_REFRESH_TOKEN_INVALID`), so it must not sign the user out.
    @Test(arguments: [
        WishieError.server(statusCode: 400, message: "Bad Request"),
        WishieError.server(statusCode: 403, message: "Forbidden"),
        // A proxy or captive portal answering 401 without our JSON body: decodeServerError's fallback.
        WishieError.unauthorized(.server(statusCode: 401, message: "Unexpected error")),
        WishieError.unauthorized(nil)
    ])
    func refreshFailureWithoutTheRejectionCodeKeepsTheSession(_ failure: WishieError) async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        let session = sampleSession(accessToken: TestJWT.expired())
        await store.save(session)

        await #expect(throws: failure) {
            _ = try await store.validSession { _ in throw failure }
        }

        #expect(await store.current() == session)
    }

    @Test func rejectionCodeClearsTheSessionEvenWithoutTheUnauthorizedWrapper() async {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: TestJWT.expired()))
        let rejection = WishieError.server(statusCode: 401, message: "Invalid Refresh Token", code: "AUTH_REFRESH_TOKEN_INVALID")

        await #expect(throws: WishieError.sessionExpired) {
            _ = try await store.validSession { _ in throw rejection }
        }

        #expect(await store.current() == nil)
    }

    // MARK: - Device clock skew

    /// With the device clock running ahead of the server, a token the server just issued can
    /// already look expired locally. Refreshing before every request would burn a refresh token
    /// per request, so the proactive check stands down for that token and the 401 path covers it.
    @Test func aFreshlyRefreshedTokenThatStillLooksExpiredIsNotRefreshedBeforeEveryRequest() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: TestJWT.expired(ago: 7200), refreshToken: "old-refresh"))
        let skewed = sampleSession(accessToken: TestJWT.expired(ago: 600), refreshToken: "new-refresh")
        let counter = RefreshCounter()

        for _ in 0..<5 {
            let result = try await store.validSession { _ in
                await counter.increment()
                return skewed
            }
            #expect(result == skewed)
        }

        #expect(await counter.count == 1)
    }

    @Test func aSkewedTokenReceivedThroughThe401PathIsNotRefreshedProactively() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: "rejected"))
        let skewed = sampleSession(accessToken: TestJWT.expired(ago: 600), refreshToken: "new-refresh")
        _ = try await store.refreshedSession(rejectedAccessToken: "rejected") { _ in skewed }

        let result = try await store.validSession { _ in
            Issue.record("a token that looked expired right after its refresh must not be refreshed again")
            return skewed
        }

        #expect(result == skewed)
    }

    @Test func proactiveRefreshResumesOnceARefreshReturnsATokenThatLooksValid() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: "rejected"))
        let skewed = sampleSession(accessToken: TestJWT.expired(ago: 600), refreshToken: "skewed-refresh")
        _ = try await store.refreshedSession(rejectedAccessToken: "rejected") { _ in skewed }
        // The skewed token is later rejected by the server; this refresh returns a token that is
        // about to expire locally but did not look expired when it arrived.
        let aboutToExpire = sampleSession(accessToken: TestJWT.valid(for: 3600), refreshToken: "next-refresh")
        _ = try await store.refreshedSession(rejectedAccessToken: skewed.accessToken) { _ in aboutToExpire }
        await store.save(sampleSession(accessToken: TestJWT.expired(), refreshToken: "next-refresh"))
        let counter = RefreshCounter()

        _ = try await store.validSession { _ in
            await counter.increment()
            return aboutToExpire
        }

        #expect(await counter.count == 1)
    }

    @Test func clearForgetsTheSkewedToken() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: "rejected"))
        let skewed = sampleSession(accessToken: TestJWT.expired(ago: 600), refreshToken: "skewed-refresh")
        _ = try await store.refreshedSession(rejectedAccessToken: "rejected") { _ in skewed }
        await store.clear()
        await store.save(skewed)
        let counter = RefreshCounter()

        _ = try await store.validSession { _ in
            await counter.increment()
            return sampleSession(accessToken: TestJWT.valid(), refreshToken: "next-refresh")
        }

        #expect(await counter.count == 1)
    }

    // MARK: - Logout and login again while an old refresh is in flight

    @Test func refreshFromBeforeALogoutDoesNotSignOutTheNewSession() async throws {
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil)
        await store.save(sampleSession(accessToken: TestJWT.expired(), refreshToken: "old-refresh"))
        let fromOldRefresh = sampleSession(accessToken: TestJWT.valid(), refreshToken: "old-user-new-refresh")
        let newLogin = sampleSession(accessToken: TestJWT.valid(), refreshToken: "new-login-refresh")

        async let oldRefresh: Error? = {
            do {
                _ = try await store.validSession { _ in
                    try await Task.sleep(for: .milliseconds(100))
                    return fromOldRefresh
                }
                return nil
            } catch {
                return error
            }
        }()

        try await Task.sleep(for: .milliseconds(20))
        await store.clear()
        await store.save(newLogin)

        let error = await oldRefresh
        // sessionExpired would make AuthViewModel/Home log out, wiping the session just saved.
        #expect(error is CancellationError)
        #expect(await store.current() == newLogin)
    }

    @Test func save_setsWidgetAccount() async {
        let writer = MockWidgetSnapshotWriter()
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: writer, shareInbox: nil)

        await store.save(sampleSession())
        await writer.waitUntil { !$0.accountUserIds.isEmpty }

        #expect(await writer.accountUserIds == ["u1"])
    }

    @Test func clear_clearsWidget() async {
        let writer = MockWidgetSnapshotWriter()
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: writer, shareInbox: nil)
        await store.save(sampleSession())

        await store.clear()
        await writer.waitUntil { $0.clearAllCount > 0 }

        #expect(await writer.clearAllCount == 1)
    }

    @Test func rejectedRefresh_clearsWidget() async {
        let writer = MockWidgetSnapshotWriter()
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: writer, shareInbox: nil)
        await store.save(sampleSession(accessToken: TestJWT.expired()))

        _ = try? await store.validSession { _ in throw SessionStoreTests.refreshTokenInvalid }
        await writer.waitUntil { $0.clearAllCount > 0 }

        #expect(await writer.clearAllCount == 1)
    }

    private func pendingItem() -> PendingShareItem {
        PendingShareItem(
            version: PendingShareItem.currentVersion, id: "i1", userId: "u1", wishlistId: "w1", wishlistName: "Birthday",
            url: "https://example.com/p", name: "Shoes", imageFile: nil, createdAt: Date(timeIntervalSince1970: 0), attemptCount: 0
        )
    }

    /// An expired session isn't the user leaving: the shares stay for when the same account signs back in
    /// (the processor only sends an item with its own account's token).
    @Test func clear_keepsShareInbox() async {
        let inbox = MockShareInboxStore(items: [pendingItem()])
        let writer = MockWidgetSnapshotWriter()
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: writer, shareInbox: inbox)
        await store.save(sampleSession())

        await store.clear()
        await store.waitForQueuedWork()

        #expect(await inbox.pendingItems() == [pendingItem()])
    }

    @Test func rejectedRefresh_keepsShareInbox() async {
        let inbox = MockShareInboxStore(items: [pendingItem()])
        let writer = MockWidgetSnapshotWriter()
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: writer, shareInbox: inbox)
        await store.save(sampleSession(accessToken: TestJWT.expired()))

        _ = try? await store.validSession { _ in throw SessionStoreTests.refreshTokenInvalid }
        await store.waitForQueuedWork()

        #expect(await store.current() == nil)
        #expect(await inbox.pendingItems() == [pendingItem()])
    }

    private func pendingItem(id: String, userId: String) -> PendingShareItem {
        PendingShareItem(
            version: PendingShareItem.currentVersion, id: id, userId: userId, wishlistId: "w1", wishlistName: "Birthday",
            url: "https://example.com/\(id)", name: "Shoes", imageFile: nil, createdAt: Date(timeIntervalSince1970: 0), attemptCount: 0
        )
    }

    /// The old account's links and names must not stay on the device, invisible and unsendable, under someone else.
    @Test func loginAsAnotherAccountAfterExpiry_deletesTheOldAccountsShares() async {
        let inbox = MockShareInboxStore(items: [pendingItem(id: "old", userId: "u1")])
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: inbox)
        await store.save(sampleSession())

        await store.clear()
        await store.save(AuthSession(accessToken: "a2", refreshToken: "r2", userId: "u2", email: "other@example.com"))
        await store.waitForQueuedWork()

        #expect(await inbox.pendingItems().isEmpty)
        #expect(await inbox.removedIds == ["old"])
    }

    @Test func sameAccountLoggingBackIn_keepsItsShares() async {
        let inbox = MockShareInboxStore(items: [pendingItem(id: "mine", userId: "u1")])
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: inbox)
        await store.save(sampleSession())

        await store.clear()
        await store.save(sampleSession(accessToken: "a2", refreshToken: "r2"))
        await store.waitForQueuedWork()

        #expect(await inbox.pendingItems().map(\.id) == ["mine"])
    }

    /// A refresh keeps the same account, so it must never touch the inbox queue.
    @Test func refreshForSameAccount_keepsSharesAndSkipsCleanup() async throws {
        let inbox = MockShareInboxStore(items: [pendingItem(id: "mine", userId: "u1")])
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: inbox)
        await store.save(sampleSession(accessToken: TestJWT.expired()))
        await store.waitForQueuedWork()
        let callsAfterLogin = await inbox.removeItemsCalls.count
        try await inbox.add(pendingItem(id: "theirs", userId: "u9"), imageJPEG: nil)

        _ = try await store.validSession { _ in self.sampleSession(accessToken: TestJWT.valid(), refreshToken: "r2") }
        await store.waitForQueuedWork()

        #expect(await inbox.removeItemsCalls.count == callsAfterLogin)
        #expect(await inbox.pendingItems().map(\.id).sorted() == ["mine", "theirs"])
    }

    @Test func saveWithEmptyUserId_deletesNothing() async {
        let inbox = MockShareInboxStore(items: [pendingItem(id: "mine", userId: "u1")])
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: inbox)

        await store.save(AuthSession(accessToken: "a", refreshToken: "r", userId: "", email: "user@example.com"))
        await store.waitForQueuedWork()

        #expect(await inbox.pendingItems().map(\.id) == ["mine"])
        #expect(await inbox.removeItemsCalls.isEmpty)
    }

    /// Covers a launch with a cached session after a cleanup that never ran (app killed mid-login).
    @Test func pruneForRestoredSession_deletesOtherAccountsShares() async {
        let keychain = InMemoryKeychain()
        await SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: nil).save(sampleSession())
        let inbox = MockShareInboxStore(items: [pendingItem(id: "mine", userId: "u1"), pendingItem(id: "theirs", userId: "u9")])
        let store = SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: inbox)

        await store.removeOtherAccountsShares()
        await store.waitForQueuedWork()

        #expect(await inbox.pendingItems().map(\.id) == ["mine"])
    }

    @Test func pruneWithoutSession_keepsEveryShare() async {
        let inbox = MockShareInboxStore(items: [pendingItem(id: "mine", userId: "u1")])
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: inbox)

        await store.removeOtherAccountsShares()
        await store.waitForQueuedWork()

        #expect(await inbox.pendingItems().map(\.id) == ["mine"])
    }

    /// Queued work runs in order: a logout's wipe and the next login's cleanup can't overtake each other.
    @Test func signOutThenLogin_wipesThenKeepsTheNewAccountsLaterShares() async throws {
        let inbox = MockShareInboxStore(items: [pendingItem(id: "old", userId: "u1")])
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: inbox)
        await store.save(sampleSession())

        await store.signOut()
        await store.save(AuthSession(accessToken: "a2", refreshToken: "r2", userId: "u2", email: "other@example.com"))
        await store.waitForQueuedWork()
        try await inbox.add(pendingItem(id: "new", userId: "u2"), imageJPEG: nil)

        #expect(await inbox.pendingItems().map(\.id) == ["new"])
    }

    @Test func signOut_clearsSessionAndShareInbox() async {
        let inbox = MockShareInboxStore(items: [pendingItem()])
        let writer = MockWidgetSnapshotWriter()
        let store = SessionStore(keychain: InMemoryKeychain(), widgetAccount: writer, shareInbox: inbox)
        await store.save(sampleSession())

        await store.signOut()
        await inbox.waitUntilEmpty()

        #expect(await store.current() == nil)
        #expect(await inbox.pendingItems().isEmpty)
        #expect(await writer.clearAllCount == 1)
    }
}
