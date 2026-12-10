import Testing
import Foundation
@testable import Wishie

extension MockURLProtocolSharingTests {
    @Suite
    struct APIClientTests {
    private func seededKeychain(accessToken: String = "expired-token", refreshToken: String = "refresh-token") -> InMemoryKeychain {
        let keychain = InMemoryKeychain()
        keychain.save(key: "wishie.auth.accessToken", value: accessToken)
        keychain.save(key: "wishie.auth.refreshToken", value: refreshToken)
        keychain.save(key: "wishie.auth.userId", value: "user-1")
        keychain.save(key: "wishie.auth.email", value: "user@example.com")
        return keychain
    }

    @Test func sendDecodesASuccessfulJSONResponse() async throws {
        struct Sample: Decodable, Equatable { let value: String }
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"value":"ok"}"#.utf8))
        }
        let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil))

        let result: Sample = try await client.send(.get("/sample", requiresAuth: false))

        #expect(result == Sample(value: "ok"))
    }

    @Test func sendAttachesBearerTokenForAuthenticatedEndpoints() async throws {
        struct Sample: Decodable { let value: String }
        let capturedAuthHeader = Locked<String?>(nil)
        MockURLProtocol.requestHandler = { request in
            capturedAuthHeader.set(request.value(forHTTPHeaderField: "Authorization"))
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"value":"ok"}"#.utf8))
        }
        let keychain = seededKeychain(accessToken: "valid-token")
        let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: nil))

        let _: Sample = try await client.send(.get("/profiles/me"))

        #expect(capturedAuthHeader.value == "Bearer valid-token")
    }

    @Test func sendThrowsServerErrorWithDecodedMessage() async throws {
        struct Sample: Decodable { let value: String }
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 400, httpVersion: nil, headerFields: nil)!
            let body = Data(#"{"statusCode":400,"message":"Invalid email","error":"Bad Request"}"#.utf8)
            return (response, body)
        }
        let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil))

        do {
            let _: Sample = try await client.send(.post("/auth/signup", json: Data()))
            Issue.record("expected WishieError.server to be thrown")
        } catch let error as WishieError {
            #expect(error == .server(statusCode: 400, message: "Invalid email", error: "Bad Request"))
        }
    }

    @Test func on401ClientRefreshesThenRetriesTheOriginalRequestOnce() async throws {
        struct Sample: Decodable { let value: String }
        let keychain = seededKeychain(accessToken: "expired-token", refreshToken: "refresh-token")
        let callCount = Locked(0)
        MockURLProtocol.requestHandler = { request in
            callCount.withLock { $0 += 1 }
            if request.url!.path == "/auth/refresh" {
                let response = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!
                let body = Data(#"{"accessToken":"new-token","refreshToken":"new-refresh","userId":"user-1","email":"user@example.com"}"#.utf8)
                return (response, body)
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer expired-token" {
                let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                return (response, Data())
            }
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer new-token")
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"value":"ok"}"#.utf8))
        }
        let sessionStore = SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: nil)
        let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: sessionStore)

        let result: Sample = try await client.send(.get("/profiles/me"))

        #expect(result.value == "ok")
        #expect(callCount.value == 3) // original 401 + refresh + retry
        let refreshed = await sessionStore.current()
        #expect(refreshed?.accessToken == "new-token")
    }

    @Test func whenRefreshFailsSessionIsClearedAndSessionExpiredIsThrown() async throws {
        struct Sample: Decodable { let value: String }
        let keychain = seededKeychain(accessToken: "expired-token", refreshToken: "bad-refresh")
        MockURLProtocol.requestHandler = { request in
            if request.url!.path == "/auth/refresh" {
                let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
                let body = Data(#"{"statusCode":401,"code":"AUTH_REFRESH_TOKEN_INVALID","message":"Invalid Refresh Token"}"#.utf8)
                return (response, body)
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }
        let sessionStore = SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: nil)
        let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: sessionStore)

        do {
            let _: Sample = try await client.send(.get("/profiles/me"))
            Issue.record("expected WishieError.sessionExpired to be thrown")
        } catch let error as WishieError {
            #expect(error == .sessionExpired)
        }
        let cleared = await sessionStore.current()
        #expect(cleared == nil)
    }

    @Test func uploadMultipartEndpointSendsFileFieldsAndDecodesResponse() async throws {
        struct AvatarResponse: Decodable { let avatarUrl: String }
        let capturedContentType = Locked<String?>(nil)
        let capturedBodyContainsFileBytes = Locked(false)
        let fileData = Data([0xFF, 0xD8, 0xFF])
        MockURLProtocol.requestHandler = { request in
            capturedContentType.set(request.value(forHTTPHeaderField: "Content-Type"))
            // Read body from either httpBody or httpBodyStream (URLSession may convert)
            let body: Data?
            if let httpBody = request.httpBody {
                body = httpBody
            } else if let httpBodyStream = request.httpBodyStream {
                var streamData = Data()
                let bufferSize = 4096
                var buffer = [UInt8](repeating: 0, count: bufferSize)
                httpBodyStream.open()
                while httpBodyStream.hasBytesAvailable {
                    let bytesRead = httpBodyStream.read(&buffer, maxLength: bufferSize)
                    if bytesRead > 0 {
                        streamData.append(&buffer, count: bytesRead)
                    } else {
                        break
                    }
                }
                httpBodyStream.close()
                body = streamData
            } else {
                body = nil
            }
            capturedBodyContainsFileBytes.set(body.map { $0.range(of: fileData) != nil } ?? false)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"avatarUrl":"https://cdn.example.com/u1.jpg"}"#.utf8))
        }
        let keychain = seededKeychain(accessToken: "valid-token")
        let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: nil))

        let endpoint = Endpoint.postMultipart("/profiles/me/avatar", fieldName: "file", fileName: "u1.jpg", mimeType: "image/jpeg", fileData: fileData)
        let result: AvatarResponse = try await client.send(endpoint)

        #expect(result.avatarUrl == "https://cdn.example.com/u1.jpg")
        #expect(capturedContentType.value?.hasPrefix("multipart/form-data; boundary=") == true)
        #expect(capturedBodyContainsFileBytes.value)
    }

    @Test func sendNoContentSucceedsWithoutDecodingABody() async throws {
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"success":true}"#.utf8))
        }
        let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil))

        try await client.sendNoContent(.post("/auth/logout", json: Data(), requiresAuth: false))
    }

    @Test func on401UnauthenticatedEndpointThrowsUnauthorizedWithoutRefresh() async throws {
        struct Sample: Decodable { let value: String }
        let keychain = seededKeychain(accessToken: "valid-token", refreshToken: "refresh-token")
        let callCount = Locked(0)
        MockURLProtocol.requestHandler = { request in
            callCount.withLock { $0 += 1 }
            // All requests should be the original login attempt (no refresh)
            if request.url!.path == "/auth/refresh" {
                Issue.record("refresh should not be called for requiresAuth: false endpoint")
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            let body = Data(#"{"statusCode":401,"message":"Invalid email or password","error":"Unauthorized"}"#.utf8)
            return (response, body)
        }
        let sessionStore = SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: nil)
        let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: sessionStore)

        do {
            let _: Sample = try await client.send(.post("/auth/login", json: Data(), requiresAuth: false))
            Issue.record("expected WishieError.unauthorized to be thrown")
        } catch let error as WishieError {
            guard case .unauthorized(let underlying) = error else {
                Issue.record("expected WishieError.unauthorized, got \(error)")
                return
            }
            // The server's error message must survive, not be discarded in favor of a generic string.
            #expect(underlying?.errorDescription == "Invalid email or password")
            #expect(error.errorDescription == "Invalid email or password")
        }
        #expect(callCount.value == 1) // only the original login attempt, no refresh retry
    }

    // MARK: - Proactive refresh

    private func makeClient(_ store: SessionStore) -> APIClient {
        APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: store)
    }

    @Test func freshTokenIsSentWithoutAnyRefresh() async throws {
        struct Sample: Decodable { let value: String }
        let token = TestJWT.valid()
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            return MockResponses.json(request, #"{"value":"ok"}"#)
        }
        let client = makeClient(SessionStore(keychain: seededKeychain(accessToken: token), widgetAccount: nil, shareInbox: nil))

        let result: Sample = try await client.send(.get("/profiles/me"))

        #expect(result.value == "ok")
        #expect(log.all == [.init(path: "/profiles/me", authorization: "Bearer \(token)")])
    }

    /// The launch bug: an expired token must be refreshed before the data request goes out, not
    /// after the server answered 401.
    @Test func expiredTokenIsRefreshedBeforeTheRequestIsSent() async throws {
        struct Sample: Decodable { let value: String }
        let newToken = TestJWT.valid()
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            if request.url?.path == "/auth/refresh" {
                return MockResponses.refreshed(request, accessToken: newToken)
            }
            return MockResponses.json(request, #"{"value":"ok"}"#)
        }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let client = makeClient(store)

        let result: Sample = try await client.send(.get("/profiles/me"))

        #expect(result.value == "ok")
        #expect(log.all == [
            .init(path: "/auth/refresh", authorization: nil),
            .init(path: "/profiles/me", authorization: "Bearer \(newToken)")
        ])
        #expect(await store.current()?.accessToken == newToken)
    }

    @Test func rejectedRefreshClearsTheSessionWithoutSendingTheDataRequest() async throws {
        struct Sample: Decodable { let value: String }
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            return MockResponses.refreshRejected(request)
        }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let client = makeClient(store)

        await #expect(throws: WishieError.sessionExpired) {
            let _: Sample = try await client.send(.get("/profiles/me"))
        }

        #expect(log.paths == ["/auth/refresh"])
        #expect(await store.current() == nil)
    }

    /// A proxy or captive portal can answer the refresh with a bare 401. Only the server's
    /// `AUTH_REFRESH_TOKEN_INVALID` body proves the refresh token is dead.
    @Test(arguments: [(401, ""), (401, "<html>Sign in to Wi-Fi</html>"), (400, ""), (403, "")])
    func refreshFailureWithoutTheRejectionCodeKeepsTheSession(status: Int, body: String) async throws {
        struct Sample: Decodable { let value: String }
        MockURLProtocol.requestHandler = { request in
            MockResponses.json(request, status: status, body)
        }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let client = makeClient(store)

        do {
            let _: Sample = try await client.send(.get("/profiles/me"))
            Issue.record("expected the refresh failure to be thrown")
        } catch {
            #expect((error as? WishieError) != .sessionExpired)
        }

        #expect(await store.current() != nil)
    }

    @Test func offlineRefreshKeepsTheSessionAndSurfacesATransportError() async throws {
        struct Sample: Decodable { let value: String }
        MockURLProtocol.requestHandler = { _ in throw URLError(.notConnectedToInternet) }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let client = makeClient(store)

        do {
            let _: Sample = try await client.send(.get("/profiles/me"))
            Issue.record("expected a transport error")
        } catch let error as WishieError {
            guard case .transport = error else {
                Issue.record("expected .transport, got \(error)")
                return
            }
        }

        #expect(await store.current() != nil)
    }

    @Test func concurrentRequestsWithAnExpiredTokenTriggerExactlyOneRefresh() async throws {
        struct Sample: Decodable { let value: String }
        let newToken = TestJWT.valid()
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            if request.url?.path == "/auth/refresh" {
                return MockResponses.refreshed(request, accessToken: newToken)
            }
            guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(newToken)" else {
                return MockResponses.unauthorized(request)
            }
            return MockResponses.json(request, #"{"value":"ok"}"#)
        }
        let client = makeClient(SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil))

        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<10 {
                group.addTask {
                    let _: Sample = try await client.send(.get("/profiles/\(index)"))
                }
            }
            try await group.waitForAll()
        }

        #expect(log.count(of: "/auth/refresh") == 1)
        #expect(log.all.filter { $0.path != "/auth/refresh" }.allSatisfy { $0.authorization == "Bearer \(newToken)" })
        #expect(log.all.count == 11)
    }

    /// The server can still reject a token the app thought was valid (e.g. revoked, clock skew):
    /// refresh once and retry once, then give up instead of looping.
    @Test func a401AfterTheRetryIsNotRetriedAgain() async throws {
        struct Sample: Decodable { let value: String }
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            if request.url?.path == "/auth/refresh" {
                return MockResponses.refreshed(request, accessToken: TestJWT.valid())
            }
            return MockResponses.unauthorized(request)
        }
        let client = makeClient(SessionStore(keychain: seededKeychain(accessToken: TestJWT.valid()), widgetAccount: nil, shareInbox: nil))

        do {
            let _: Sample = try await client.send(.get("/profiles/me"))
            Issue.record("expected the second 401 to be thrown")
        } catch let error as WishieError {
            #expect(error.statusCode == 401)
        }

        #expect(log.paths == ["/profiles/me", "/auth/refresh", "/profiles/me"])
    }
    }
}
