import Foundation

protocol KeychainStoring {
    func save(key: String, value: String)
    func load(key: String) -> String?
    func delete(key: String)
    /// Removes every item this app stored, for a fresh install (see `FreshInstallKeychainReset`).
    func deleteAll()
}

extension KeychainManager: KeychainStoring {}

actor SessionStore {
    static let shared = SessionStore()

    /// Immutable and backed by the thread-safe Security framework, so `storedSession()` may read it
    /// synchronously off the actor.
    private nonisolated(unsafe) let keychain: KeychainStoring
    private let accessTokenKey = "wishie.auth.accessToken"
    private let refreshTokenKey = "wishie.auth.refreshToken"
    private let userIdKey = "wishie.auth.userId"
    private let emailKey = "wishie.auth.email"

    private var cachedSession: AuthSession?
    private var refreshTask: Task<AuthSession, Error>?
    /// Bumped by `clear()` so an in-flight refresh that resolves after a logout can detect it ran
    /// during the `await` and avoid resurrecting a session that was explicitly cleared.
    private var generation = 0
    /// An access token that already looked expired when it arrived from a refresh: the device clock
    /// is ahead of the server's. Proactive checks are skipped for it, since every refresh would
    /// return a token that looks just as expired and burn a refresh token per request; the 401
    /// fallback refreshes it once the server actually rejects it.
    private var skewedAccessToken: String?

    /// Tells the widget which account is signed in and wipes its data on sign-out. Nil in tests.
    private let widgetAccount: (any WidgetSnapshotWriting)?
    /// Pending "Add to Wishie" shares belong to the signed-in account, so an explicit sign-out deletes
    /// them (`signOut()`). An expired session keeps them: each item carries its `userId` and is only
    /// sent once that account signs in again. When a different account signs in instead, `save` deletes
    /// them, so another person's links never linger on the device. Nil in tests.
    private let shareInbox: (any ShareInboxStoring)?
    /// Widget and inbox calls are chained so a `clearAll`/`removeAll` fired by a logout can't overtake
    /// (or be overtaken by) the `setAccount` of the next login. `save`/`clear` stay synchronous for
    /// their callers.
    private var widgetTask: Task<Void, Never>?

    init(
        keychain: KeychainStoring = KeychainManager.shared,
        widgetAccount: (any WidgetSnapshotWriting)? = WidgetSnapshotStore.shared,
        shareInbox: (any ShareInboxStoring)? = ShareInboxStore.appGroupRoot().map(ShareInboxStore.init(root:))
    ) {
        self.keychain = keychain
        self.widgetAccount = widgetAccount
        self.shareInbox = shareInbox
    }

    private func enqueueWidgetUpdate(_ update: @escaping @Sendable (any WidgetSnapshotWriting) async -> Void) {
        guard let writer = widgetAccount else { return }
        enqueueOrdered { await update(writer) }
    }

    private func enqueueShareInboxWipe() {
        guard let inbox = shareInbox else { return }
        enqueueOrdered { await inbox.removeAll() }
    }

    /// Ordered after any earlier wipe/cleanup, so the last account to sign in decides what is kept.
    private func enqueueShareInboxCleanup(keeping userId: String) {
        // No account to keep: an empty id would match nothing and delete every pending share.
        guard let inbox = shareInbox, !userId.isEmpty else { return }
        enqueueOrdered { await inbox.removeItems(notOwnedBy: userId) }
    }

    private func enqueueOrdered(_ work: @escaping @Sendable () async -> Void) {
        let previous = widgetTask
        widgetTask = Task {
            await previous?.value
            await work()
        }
    }

    /// For a launch that restores the stored session without a `save`: catches up on a cleanup that a
    /// login started but never finished (the app was killed first). Does nothing when signed out, since
    /// the account whose shares are waiting may be the next one to sign in.
    func removeOtherAccountsShares() {
        guard let userId = current()?.userId else { return }
        enqueueShareInboxCleanup(keeping: userId)
    }

    /// Waits for the widget/inbox work queued so far. For tests.
    func waitForQueuedWork() async {
        await widgetTask?.value
    }

    func current() -> AuthSession? {
        if let cachedSession {
            return cachedSession
        }
        guard let session = storedSession() else { return nil }
        cachedSession = session
        return session
    }

    /// Reads the persisted session straight from the Keychain without hopping onto the actor, so
    /// app launch can decide synchronously whether the user is signed in.
    nonisolated func storedSession() -> AuthSession? {
        guard let accessToken = keychain.load(key: accessTokenKey),
              let refreshToken = keychain.load(key: refreshTokenKey),
              let userId = keychain.load(key: userIdKey),
              let email = keychain.load(key: emailKey) else {
            return nil
        }
        return AuthSession(accessToken: accessToken, refreshToken: refreshToken, userId: userId, email: email)
    }

    func save(_ session: AuthSession) {
        // Read before overwriting: a cold launch has no cached session yet, so this falls back to the Keychain.
        let previousUserId = current()?.userId
        keychain.save(key: accessTokenKey, value: session.accessToken)
        keychain.save(key: refreshTokenKey, value: session.refreshToken)
        keychain.save(key: userIdKey, value: session.userId)
        keychain.save(key: emailKey, value: session.email)
        cachedSession = session
        let userId = session.userId
        enqueueWidgetUpdate { await $0.setAccount(userId: userId) }
        // Every sign-in path (email, sign-up, Google) and every refresh ends here. Only a change of
        // account cleans the inbox, so a refresh never touches it. A cleanup a killed app never ran
        // is caught up at launch by `removeOtherAccountsShares()`.
        if userId != previousUserId {
            enqueueShareInboxCleanup(keeping: userId)
        }
    }

    /// Forgets the session, for a session that ended without the user asking (expired, refresh token
    /// rejected). Pending shares stay for that account's next sign-in; see `signOut()`.
    func clear() {
        keychain.delete(key: accessTokenKey)
        keychain.delete(key: refreshTokenKey)
        keychain.delete(key: userIdKey)
        keychain.delete(key: emailKey)
        cachedSession = nil
        refreshTask = nil
        skewedAccessToken = nil
        generation += 1
        enqueueWidgetUpdate { await $0.clearAll() }
    }

    /// The user signed out on purpose: forgets the session and deletes their pending shares too.
    func signOut() {
        clear()
        enqueueShareInboxWipe()
    }

    /// Exchanges a refresh token for a new session. When the server rejects the refresh token it
    /// answers `401 {"code":"AUTH_REFRESH_TOKEN_INVALID",...}`; the refresher must surface that
    /// `code` in a `.server` error (optionally wrapped in `.unauthorized`). Any other error is
    /// treated as transient.
    typealias Refresher = @Sendable (_ refreshToken: String) async throws -> AuthSession

    /// How close to expiry an access token may be before it is refreshed ahead of a request. Covers
    /// the request's own travel time and modest device clock skew.
    static let refreshLeeway: TimeInterval = 60

    /// The session to send a request with. Refreshes first when the access token has expired or is
    /// about to, so the request never goes out with a token the server will reject with 401.
    func validSession(using refresher: @escaping Refresher) async throws -> AuthSession {
        guard let session = current() else {
            throw WishieError.sessionExpired
        }
        guard session.accessToken != skewedAccessToken,
              session.needsRefresh(at: Date(), leeway: Self.refreshLeeway) else {
            return session
        }
        return try await refreshedSession(rejectedAccessToken: session.accessToken, using: refresher)
    }

    /// Refreshes the session, sharing one in-flight refresh between all concurrent callers.
    ///
    /// Pass the access token the server just rejected: if it has already been replaced (another
    /// request refreshed while this one was in flight) the current session is returned without a
    /// second refresh. Supabase rotates the refresh token on every refresh, so extra refreshes are
    /// not just slower, they also burn tokens.
    ///
    /// Only the server's explicit rejection of the refresh token clears the session
    /// (`sessionExpired`). Any other failure (offline, timeout, 5xx, a bare 401 from a proxy or
    /// captive portal) keeps it and rethrows. This cannot cover a refresh that succeeded on the
    /// server but whose response never arrived: Supabase has already rotated the refresh token, so
    /// the next attempt is rejected and the user is signed out.
    ///
    /// Throws `CancellationError` when `clear()` ran while the refresh was in flight (logout, or
    /// logout and a new login): the caller's request belonged to the old session, and
    /// `sessionExpired` would make the UI sign out the session that replaced it.
    func refreshedSession(rejectedAccessToken: String? = nil, using refresher: @escaping Refresher) async throws -> AuthSession {
        if let refreshTask {
            return try await refreshTask.value
        }
        guard let session = current() else {
            throw WishieError.sessionExpired
        }
        if let rejectedAccessToken, session.accessToken != rejectedAccessToken {
            return session
        }
        let startGeneration = generation
        let refreshToken = session.refreshToken
        // Inherits this actor's isolation, so the result is saved (or the session cleared) exactly
        // once, here, before any joined caller resumes.
        let task = Task<AuthSession, Error> {
            do {
                let newSession = try await refresher(refreshToken)
                return try self.finishRefresh(startedAt: startGeneration, with: .success(newSession))
            } catch {
                return try self.finishRefresh(startedAt: startGeneration, with: .failure(error))
            }
        }
        refreshTask = task
        return try await task.value
    }

    private func finishRefresh(startedAt startGeneration: Int, with result: Result<AuthSession, Error>) throws -> AuthSession {
        // clear() ran while the refresh was in flight (e.g. the user logged out): don't resurrect
        // the session, leave any newer refresh task alone, and don't report `sessionExpired`,
        // which would sign out a session saved after the clear.
        guard generation == startGeneration else {
            throw CancellationError()
        }
        refreshTask = nil
        switch result {
        case .success(let newSession):
            save(newSession)
            skewedAccessToken = newSession.needsRefresh(at: Date(), leeway: Self.refreshLeeway) ? newSession.accessToken : nil
            return newSession
        case .failure(let error):
            guard Self.isRefreshTokenRejection(error) else {
                throw WishieError(error)
            }
            clear()
            throw WishieError.sessionExpired
        }
    }

    /// The `code` the server sends with its 401 when Supabase rejects the refresh token
    /// (`AuthErrorCode.REFRESH_TOKEN_INVALID` in wishie-server).
    static let refreshTokenInvalidCode = "AUTH_REFRESH_TOKEN_INVALID"

    /// Requires the server's own code, not just a status: a 400/403, or a 401 without our JSON body
    /// (proxy, captive portal), says nothing about the refresh token and must not sign the user out.
    private static func isRefreshTokenRejection(_ error: Error) -> Bool {
        guard let error = error as? WishieError else { return false }
        switch error {
        case .unauthorized(let underlying):
            return underlying?.code == refreshTokenInvalidCode
        case .server(_, _, _, let code):
            return code == refreshTokenInvalidCode
        case .sessionExpired, .invalidResponse, .transport, .unknown:
            return false
        }
    }
}
