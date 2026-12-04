import Foundation

protocol KeychainStoring {
    func save(key: String, value: String)
    func load(key: String) -> String?
    func delete(key: String)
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

    init(keychain: KeychainStoring = KeychainManager.shared) {
        self.keychain = keychain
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
        keychain.save(key: accessTokenKey, value: session.accessToken)
        keychain.save(key: refreshTokenKey, value: session.refreshToken)
        keychain.save(key: userIdKey, value: session.userId)
        keychain.save(key: emailKey, value: session.email)
        cachedSession = session
    }

    func clear() {
        keychain.delete(key: accessTokenKey)
        keychain.delete(key: refreshTokenKey)
        keychain.delete(key: userIdKey)
        keychain.delete(key: emailKey)
        cachedSession = nil
        refreshTask = nil
        generation += 1
    }

    /// Exchanges a refresh token for a new session. Must throw `WishieError.unauthorized` (or a
    /// 400/401/403 `.server` error) when the server rejects the refresh token; any other error is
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
        guard session.needsRefresh(at: Date(), leeway: Self.refreshLeeway) else {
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
    /// Only a rejected refresh token clears the session (`sessionExpired`). A transient failure
    /// (offline, timeout, 5xx) keeps it and rethrows, so being offline never signs the user out.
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
        // the session, and leave any newer refresh task alone.
        guard generation == startGeneration else {
            throw WishieError.sessionExpired
        }
        refreshTask = nil
        switch result {
        case .success(let newSession):
            save(newSession)
            return newSession
        case .failure(let error):
            guard Self.isRefreshTokenRejection(error) else {
                throw WishieError(error)
            }
            clear()
            throw WishieError.sessionExpired
        }
    }

    private static func isRefreshTokenRejection(_ error: Error) -> Bool {
        guard let error = error as? WishieError else { return false }
        switch error {
        case .unauthorized, .sessionExpired:
            return true
        case .server(let statusCode, _, _, _):
            return [400, 401, 403].contains(statusCode)
        case .invalidResponse, .transport, .unknown:
            return false
        }
    }
}
