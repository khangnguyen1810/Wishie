import Alamofire
import Foundation

/// Attaches the bearer token from `SessionStore` to routes marked via `APIRoute.requiresAuthHeader`.
///
/// The token is refreshed *before* the request when it has expired or is about to (one refresh
/// shared by every concurrent request), so a launch after a long break doesn't first send every
/// request with a dead token and wait for the 401s. A 401 is still retried once after a refresh,
/// but only for requests that actually carried an `Authorization` header, so an unauthenticated
/// route's own 401 (e.g. bad login credentials) isn't mistaken for an expired session.
final class WishieRequestInterceptor: RequestInterceptor {
    private let sessionStore: SessionStore

    init(sessionStore: SessionStore) {
        self.sessionStore = sessionStore
    }

    func adapt(_ urlRequest: URLRequest, for session: Session, completion: @escaping @Sendable (Result<URLRequest, Error>) -> Void) {
        guard urlRequest.value(forHTTPHeaderField: APIRoute.requiresAuthHeader) == "true" else {
            completion(.success(urlRequest))
            return
        }
        let sessionStore = sessionStore
        Task {
            var request = urlRequest
            request.setValue(nil, forHTTPHeaderField: APIRoute.requiresAuthHeader)
            do {
                let authSession = try await sessionStore.validSession(using: Self.refresher(using: session))
                request.setValue("Bearer \(authSession.accessToken)", forHTTPHeaderField: "Authorization")
                completion(.success(request))
            } catch {
                completion(.failure(Self.mapped(error)))
            }
        }
    }

    func retry(_ request: Request, for session: Session, dueTo error: Error, completion: @escaping @Sendable (RetryResult) -> Void) {
        // Requiring an `Authorization` header also keeps the refresh request itself from triggering
        // another refresh: `.refresh` has `requiresAuth == false` and never carries a bearer token.
        guard let statusCode = (request.task?.response as? HTTPURLResponse)?.statusCode,
              statusCode == 401,
              let rejectedAccessToken = Self.bearerToken(of: request.request),
              request.retryCount < 1 else {
            completion(.doNotRetry)
            return
        }
        let sessionStore = sessionStore
        Task {
            do {
                _ = try await sessionStore.refreshedSession(rejectedAccessToken: rejectedAccessToken, using: Self.refresher(using: session))
                // The retry goes back through `adapt`, which picks up the refreshed token.
                completion(.retry)
            } catch {
                completion(.doNotRetryWithError(Self.mapped(error)))
            }
        }
    }

    /// Keeps `CancellationError` (a refresh outlived by a logout) recognizable instead of turning it
    /// into `.unknown`.
    private static func mapped(_ error: Error) -> Error {
        error is CancellationError ? error : WishieError(error)
    }

    private static func bearerToken(of request: URLRequest?) -> String? {
        guard let header = request?.value(forHTTPHeaderField: "Authorization"), header.hasPrefix("Bearer ") else {
            return nil
        }
        return String(header.dropFirst("Bearer ".count))
    }

    /// Maps the refresh response so `SessionStore` can tell a rejected refresh token (sign out) from
    /// a network or server problem (keep the session).
    private static func refresher(using session: Session) -> SessionStore.Refresher {
        { refreshToken in
            let dataResponse = await session.request(APIRoute.refresh(refreshToken: refreshToken))
                .validate()
                .serializingData()
                .response
            guard let httpResponse = dataResponse.response else {
                throw WishieError.transport(dataResponse.error?.localizedDescription ?? "The refresh request failed.")
            }
            let data = dataResponse.data ?? Data()
            guard (200..<300).contains(httpResponse.statusCode) else {
                let serverError = WishieError.decodeServerError(data: data, statusCode: httpResponse.statusCode)
                throw httpResponse.statusCode == 401 ? WishieError.unauthorized(serverError) : serverError
            }
            do {
                return try JSONDecoder().decode(AuthSession.self, from: data)
            } catch {
                throw WishieError.invalidResponse
            }
        }
    }
}
