import Alamofire
import Foundation

protocol APIServiceProtocol: Sendable {
    func send<T: Decodable>(_ route: APIRoute) async throws -> T
}

final class APIService: APIServiceProtocol {
    private let session: Alamofire.Session

    /// A shorter-than-default timeout so a slow/unreachable backend can't block the UI (e.g.
    /// Home's blocking full-screen overlay while `isGettingList`/`isLoading` is true) for the
    /// system default of 60 seconds. Mirrors `APIClient.defaultSession`'s timeout.
    static let defaultConfiguration: URLSessionConfiguration = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        return config
    }()

    init(configuration: URLSessionConfiguration = APIService.defaultConfiguration, sessionStore: SessionStore = .shared) {
        session = Alamofire.Session(configuration: configuration, interceptor: WishieRequestInterceptor(sessionStore: sessionStore))
    }

    func send<T: Decodable>(_ route: APIRoute) async throws -> T {
        let request: DataRequest
        if let multipartFormData = route.multipartFormData {
            request = session.upload(multipartFormData: multipartFormData, with: route)
        } else {
            request = session.request(route)
        }
        #if DEBUG
        request.cURLDescription { curl in
            print("➡️ [API] \(Self.redactAuthorization(in: curl))")
        }
        #endif
        let dataResponse = await request
            .validate()
            .serializingData()
            .response
        #if DEBUG
        print("⬅️ [API] \(dataResponse.response?.statusCode ?? 0) \(route.path)\n\(Self.prettyPrinted(dataResponse.data ?? Data()))")
        #endif

        if let afError = dataResponse.error {
            if case .requestRetryFailed(let retryError, _) = afError, let apiError = retryError as? WishieError {
                throw apiError
            }
            if case .requestAdaptationFailed(let adaptError) = afError, let apiError = adaptError as? WishieError {
                throw apiError
            }
            // A refresh outlived by a logout: not an error of this request's own, see SessionStore.
            if case .requestAdaptationFailed(let adaptError) = afError, adaptError is CancellationError {
                throw adaptError
            }
            if case .requestRetryFailed(let retryError, _) = afError, retryError is CancellationError {
                throw retryError
            }
            guard let httpResponse = dataResponse.response else {
                throw Self.noResponseError(for: afError)
            }
            let data = dataResponse.data ?? Data()
            if httpResponse.statusCode == 401 {
                throw WishieError.unauthorized(WishieError.decodeServerError(data: data, statusCode: httpResponse.statusCode))
            }
            throw WishieError.decodeServerError(data: data, statusCode: httpResponse.statusCode)
        }

        let data = dataResponse.data ?? Data()
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw WishieError.invalidResponse
        }
    }

    /// `.transport` only when the request went out and the network failed it (offline, timeout,
    /// connection lost, cancelled). A request that couldn't be built on the device (parameter or
    /// multipart encoding, an adapter error, an invalid URL) fails the same way on every retry, so it
    /// is `.unknown`: callers that retry transport errors without limit would otherwise loop on it.
    static func noResponseError(for afError: AFError) -> WishieError {
        if afError.isSessionTaskError || afError.isExplicitlyCancelledError
            || afError.isSessionInvalidatedError || afError.isServerTrustEvaluationError {
            return .transport(afError.localizedDescription)
        }
        return .unknown(afError.localizedDescription)
    }

    private static func prettyPrinted(_ data: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted]),
              let string = String(data: pretty, encoding: .utf8) else {
            return String(data: data, encoding: .utf8) ?? "<empty>"
        }
        return string
    }

    private static func redactAuthorization(in curl: String) -> String {
        curl.replacingOccurrences(
            of: "-H \"Authorization: [^\"]*\"",
            with: "-H \"Authorization: Bearer <redacted>\"",
            options: .regularExpression
        )
    }
}
