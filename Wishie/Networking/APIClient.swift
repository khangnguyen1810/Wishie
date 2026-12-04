import Foundation

protocol APIClientProtocol {
    func send<T: Decodable>(_ endpoint: Endpoint) async throws -> T
    func sendNoContent(_ endpoint: Endpoint) async throws
}

/// `Sendable`: every stored property is an immutable `Sendable` value (URLSession, URL, the SessionStore actor).
final class APIClient: APIClientProtocol, Sendable {
    private let session: URLSession
    private let baseURL: URL
    private let sessionStore: SessionStore

    /// A shorter-than-default timeout so a slow/unreachable backend can't block the UI (e.g. a
    /// blocking progress overlay during logout) for the system default of 60 seconds.
    private static let defaultSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    init(session: URLSession = APIClient.defaultSession, baseURL: URL = APIConfig.baseURL, sessionStore: SessionStore = .shared) {
        self.session = session
        self.baseURL = baseURL
        self.sessionStore = sessionStore
    }

    func send<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        let data = try await executeWithRefresh(endpoint)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw WishieError.invalidResponse
        }
    }

    func sendNoContent(_ endpoint: Endpoint) async throws {
        _ = try await executeWithRefresh(endpoint)
    }

    private func executeWithRefresh(_ endpoint: Endpoint) async throws -> Data {
        guard endpoint.requiresAuth else {
            return try await execute(endpoint, accessToken: nil)
        }
        let refresher = makeRefresher()
        let session = try await sessionStore.validSession(using: refresher)
        do {
            return try await execute(endpoint, accessToken: session.accessToken)
        } catch let error as WishieError {
            // Fallback for a token the server rejects even though it looked valid locally (revoked,
            // clock skew): refresh once and retry once.
            guard case .unauthorized = error else { throw error }
            let refreshed = try await sessionStore.refreshedSession(rejectedAccessToken: session.accessToken, using: refresher)
            return try await execute(endpoint, accessToken: refreshed.accessToken)
        }
    }

    /// Captures only `Sendable` values, not `self`, so it can run inside `SessionStore`'s shared task.
    private func makeRefresher() -> SessionStore.Refresher {
        let session = session
        let baseURL = baseURL
        return { refreshToken in
            struct RefreshBody: Encodable { let refreshToken: String }
            let json = try JSONEncoder().encode(RefreshBody(refreshToken: refreshToken))
            let data = try await Self.execute(.post("/auth/refresh", json: json, requiresAuth: false), accessToken: nil, session: session, baseURL: baseURL)
            do {
                return try JSONDecoder().decode(AuthSession.self, from: data)
            } catch {
                throw WishieError.invalidResponse
            }
        }
    }

    private func execute(_ endpoint: Endpoint, accessToken: String?) async throws -> Data {
        try await Self.execute(endpoint, accessToken: accessToken, session: session, baseURL: baseURL)
    }

    private static func execute(_ endpoint: Endpoint, accessToken: String?, session: URLSession, baseURL: URL) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent(endpoint.path))
        request.httpMethod = endpoint.method

        switch endpoint.body {
        case .json(let data):
            request.httpBody = data
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        case .multipart(let fieldName, let fileName, let mimeType, let fileData):
            let boundary = "Boundary-\(UUID().uuidString)"
            var body = Data()
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(fileName)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(fileData)
            body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
            request.httpBody = body
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        case .none:
            break
        }

        if let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }

        #if DEBUG
        print("➡️ [API] \(curlCommand(for: request))")
        #endif

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw WishieError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw WishieError.invalidResponse
        }
        #if DEBUG
        print("⬅️ [API] \(http.statusCode) \(endpoint.path)\n\(prettyPrinted(data))")
        #endif
        if http.statusCode == 401 {
            throw WishieError.unauthorized(WishieError.decodeServerError(data: data, statusCode: http.statusCode))
        }
        guard (200..<300).contains(http.statusCode) else {
            throw WishieError.decodeServerError(data: data, statusCode: http.statusCode)
        }
        return data
    }

    private static func prettyPrinted(_ data: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted]),
              let string = String(data: pretty, encoding: .utf8) else {
            return String(data: data, encoding: .utf8) ?? "<empty>"
        }
        return string
    }

    private static func curlCommand(for request: URLRequest) -> String {
        guard let url = request.url else { return "curl <invalid request>" }
        var components = ["curl -v"]
        let method = request.httpMethod ?? "GET"
        if method != "GET" {
            components.append("-X \(method)")
        }
        for (key, value) in request.allHTTPHeaderFields ?? [:] {
            let displayValue = key == "Authorization" ? "Bearer <redacted>" : value
            components.append("-H \"\(key): \(displayValue)\"")
        }
        if let body = request.httpBody, let bodyString = String(data: body, encoding: .utf8) {
            let escaped = bodyString.replacingOccurrences(of: "\"", with: "\\\"")
            components.append("-d \"\(escaped)\"")
        }
        components.append("\"\(url.absoluteString)\"")
        return components.joined(separator: " ")
    }
}
