import Testing
import Foundation
@testable import Wishie

extension MockURLProtocolSharingTests {
    @Suite
    struct APIServiceTests {
    private func seededKeychain(accessToken: String = "expired-token", refreshToken: String = "refresh-token") -> InMemoryKeychain {
        let keychain = InMemoryKeychain()
        keychain.save(key: "wishie.auth.accessToken", value: accessToken)
        keychain.save(key: "wishie.auth.refreshToken", value: refreshToken)
        keychain.save(key: "wishie.auth.userId", value: "user-1")
        keychain.save(key: "wishie.auth.email", value: "user@example.com")
        return keychain
    }

    private func makeConfiguration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return config
    }

    @Test func sendDecodesASuccessfulJSONResponse() async throws {
        struct Sample: Decodable, Equatable { let value: String }
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"value":"ok"}"#.utf8))
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: seededKeychain(accessToken: "valid-token"), widgetAccount: nil, shareInbox: nil))

        let result: Sample = try await service.send(.getWishlists)

        #expect(result == Sample(value: "ok"))
    }

    @Test func sendAttachesBearerTokenForAuthenticatedRoutes() async throws {
        struct Sample: Decodable { let value: String }
        let capturedAuthHeader = Locked<String?>(nil)
        MockURLProtocol.requestHandler = { request in
            capturedAuthHeader.set(request.value(forHTTPHeaderField: "Authorization"))
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"value":"ok"}"#.utf8))
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: seededKeychain(accessToken: "valid-token"), widgetAccount: nil, shareInbox: nil))

        let _: Sample = try await service.send(.getProfile(id: "u1"))

        #expect(capturedAuthHeader.value == "Bearer valid-token")
    }

    @Test func sendDoesNotAttachBearerTokenForUnauthenticatedRoutes() async throws {
        struct Sample: Decodable { let value: String }
        let capturedAuthHeader = Locked<String?>("not-yet-set")
        MockURLProtocol.requestHandler = { request in
            capturedAuthHeader.set(request.value(forHTTPHeaderField: "Authorization"))
            let response = HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"value":"ok"}"#.utf8))
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil))

        let _: Sample = try await service.send(.login(email: "a@b.com", password: "pw"))

        #expect(capturedAuthHeader.value == nil)
    }

    @Test func sendThrowsServerErrorWithDecodedMessage() async throws {
        struct Sample: Decodable { let value: String }
        MockURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 400, httpVersion: nil, headerFields: nil)!
            let body = Data(#"{"statusCode":400,"message":"Invalid id","error":"Bad Request"}"#.utf8)
            return (response, body)
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: seededKeychain(accessToken: "valid-token"), widgetAccount: nil, shareInbox: nil))

        do {
            let _: Sample = try await service.send(.getProfile(id: "u1"))
            Issue.record("expected WishieError.server to be thrown")
        } catch let error as WishieError {
            #expect(error == .server(statusCode: 400, message: "Invalid id", error: "Bad Request"))
        }
    }

    @Test func on401ItRefreshesThenRetriesTheOriginalRequestOnce() async throws {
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
        let service = APIService(configuration: makeConfiguration(), sessionStore: sessionStore)

        let result: Sample = try await service.send(.getWishlists)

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
        let service = APIService(configuration: makeConfiguration(), sessionStore: sessionStore)

        do {
            let _: Sample = try await service.send(.getWishlists)
            Issue.record("expected WishieError.sessionExpired to be thrown")
        } catch let error as WishieError {
            #expect(error == .sessionExpired)
        }
        let cleared = await sessionStore.current()
        #expect(cleared == nil)
    }

    @Test func on401ForAnUnauthenticatedRouteThrowsWithoutAttemptingRefresh() async throws {
        struct Sample: Decodable { let value: String }
        let keychain = seededKeychain(accessToken: "valid-token", refreshToken: "refresh-token")
        let callCount = Locked(0)
        MockURLProtocol.requestHandler = { request in
            callCount.withLock { $0 += 1 }
            if request.url!.path == "/auth/refresh" {
                Issue.record("refresh should not be called for an unauthenticated route")
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!
            let body = Data(#"{"statusCode":401,"message":"Invalid email or password","error":"Unauthorized"}"#.utf8)
            return (response, body)
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: nil))

        do {
            let _: Sample = try await service.send(.login(email: "a@b.com", password: "wrong"))
            Issue.record("expected WishieError.unauthorized to be thrown")
        } catch let error as WishieError {
            guard case .unauthorized = error else {
                Issue.record("expected WishieError.unauthorized, got \(error)")
                return
            }
        }
        #expect(callCount.value == 1) // only the original login attempt, no refresh retry
    }

    @Test func sendDispatchesMultipartRoutesAsAnUploadRequest() async throws {
        struct Sample: Decodable { let id: String }
        let capturedContentType = Locked<String?>(nil)
        let capturedAuthHeader = Locked<String?>(nil)
        MockURLProtocol.requestHandler = { request in
            capturedContentType.set(request.value(forHTTPHeaderField: "Content-Type"))
            capturedAuthHeader.set(request.value(forHTTPHeaderField: "Authorization"))
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"id":"i1"}"#.utf8))
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: seededKeychain(accessToken: "valid-token"), widgetAccount: nil, shareInbox: nil))

        let result: Sample = try await service.send(.uploadItemImage(wishlistId: "w1", itemId: "i1", imageData: Data([0xFF, 0xD8, 0xFF])))

        #expect(result.id == "i1")
        #expect(capturedContentType.value?.hasPrefix("multipart/form-data") == true)
        #expect(capturedAuthHeader.value == "Bearer valid-token")
    }

    @Test func sendMapsAdaptationFailureToSessionExpiredWithoutSendingARequest() async throws {
        struct Sample: Decodable { let value: String }
        MockURLProtocol.requestHandler = { _ in
            Issue.record("request should never be sent")
            let response = HTTPURLResponse(url: URL(string: "http://localhost:3000")!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data(#"{"value":"ok"}"#.utf8))
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: InMemoryKeychain(), widgetAccount: nil, shareInbox: nil))

        do {
            let _: Sample = try await service.send(.getWishlists)
            Issue.record("expected WishieError.sessionExpired to be thrown")
        } catch let error as WishieError {
            #expect(error == .sessionExpired)
        }
    }

    // MARK: - Proactive refresh

    @Test func freshTokenIsSentWithoutAnyRefresh() async throws {
        let token = TestJWT.valid()
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            return MockResponses.json(request, "[]")
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: seededKeychain(accessToken: token), widgetAccount: nil, shareInbox: nil))

        let result: [WishlistResponse] = try await service.send(.getWishlists)

        #expect(result.isEmpty)
        #expect(log.all == [.init(path: "/wishlists", authorization: "Bearer \(token)")])
    }

    @Test func expiredTokenIsRefreshedBeforeTheRequestIsSent() async throws {
        let newToken = TestJWT.valid()
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            if request.url?.path == "/auth/refresh" {
                return MockResponses.refreshed(request, accessToken: newToken)
            }
            return MockResponses.json(request, "[]")
        }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let service = APIService(configuration: makeConfiguration(), sessionStore: store)

        let _: [WishlistResponse] = try await service.send(.getWishlists)

        #expect(log.all == [
            .init(path: "/auth/refresh", authorization: nil),
            .init(path: "/wishlists", authorization: "Bearer \(newToken)")
        ])
        #expect(await store.current()?.accessToken == newToken)
    }

    @Test func rejectedRefreshThrowsSessionExpiredWithoutSendingTheDataRequest() async throws {
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            return MockResponses.refreshRejected(request)
        }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let service = APIService(configuration: makeConfiguration(), sessionStore: store)

        await #expect(throws: WishieError.sessionExpired) {
            let _: [WishlistResponse] = try await service.send(.getWishlists)
        }

        #expect(log.paths == ["/auth/refresh"])
        #expect(await store.current() == nil)
    }

    /// A proxy or captive portal can answer the refresh with a bare 401. Only the server's
    /// `AUTH_REFRESH_TOKEN_INVALID` body proves the refresh token is dead.
    @Test(arguments: [(401, ""), (401, "<html>Sign in to Wi-Fi</html>"), (400, ""), (403, "")])
    func refreshFailureWithoutTheRejectionCodeKeepsTheSession(status: Int, body: String) async throws {
        MockURLProtocol.requestHandler = { request in
            MockResponses.json(request, status: status, body)
        }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let service = APIService(configuration: makeConfiguration(), sessionStore: store)

        do {
            let _: [WishlistResponse] = try await service.send(.getWishlists)
            Issue.record("expected the refresh failure to be thrown")
        } catch {
            #expect((error as? WishieError) != .sessionExpired)
        }

        #expect(await store.current() != nil)
    }

    /// A request from before a logout must not report `sessionExpired` (which signs out) once the
    /// user has logged in again while its refresh was still in flight.
    @Test func refreshOutlivedByALogoutAndNewLoginSurfacesCancellation() async throws {
        let refreshStarted = Locked(false)
        MockURLProtocol.requestHandler = { request in
            refreshStarted.set(true)
            Thread.sleep(forTimeInterval: 0.2)
            return MockResponses.refreshed(request, accessToken: TestJWT.valid(), refreshToken: "old-user-refresh")
        }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let service = APIService(configuration: makeConfiguration(), sessionStore: store)
        let newLogin = AuthSession(accessToken: TestJWT.valid(), refreshToken: "new-login-refresh", userId: "user-2", email: "other@example.com")

        async let oldRequest: Error? = {
            do {
                let _: [WishlistResponse] = try await service.send(.getWishlists)
                return nil
            } catch {
                return error
            }
        }()
        while !refreshStarted.value {
            try await Task.sleep(for: .milliseconds(5))
        }
        await store.clear()
        await store.save(newLogin)

        let error = await oldRequest
        #expect(error is CancellationError)
        #expect(await store.current() == newLogin)
    }

    @Test func offlineRefreshKeepsTheSessionAndSurfacesATransportError() async throws {
        MockURLProtocol.requestHandler = { _ in throw URLError(.notConnectedToInternet) }
        let store = SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil)
        let service = APIService(configuration: makeConfiguration(), sessionStore: store)

        do {
            let _: [WishlistResponse] = try await service.send(.getWishlists)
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
            return MockResponses.json(request, "[]")
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: seededKeychain(accessToken: TestJWT.expired()), widgetAccount: nil, shareInbox: nil))

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<10 {
                group.addTask {
                    let _: [WishlistResponse] = try await service.send(.getWishlists)
                }
            }
            try await group.waitForAll()
        }

        #expect(log.count(of: "/auth/refresh") == 1)
        #expect(log.count(of: "/wishlists") == 10)
    }

    @Test func a401AfterTheRetryIsNotRetriedAgain() async throws {
        let log = RequestLog()
        MockURLProtocol.requestHandler = { request in
            log.record(request)
            if request.url?.path == "/auth/refresh" {
                return MockResponses.refreshed(request, accessToken: TestJWT.valid())
            }
            return MockResponses.unauthorized(request)
        }
        let service = APIService(configuration: makeConfiguration(), sessionStore: SessionStore(keychain: seededKeychain(accessToken: TestJWT.valid()), widgetAccount: nil, shareInbox: nil))

        do {
            let _: [WishlistResponse] = try await service.send(.getWishlists)
            Issue.record("expected the second 401 to be thrown")
        } catch let error as WishieError {
            #expect(error.statusCode == 401)
        }

        #expect(log.paths == ["/wishlists", "/auth/refresh", "/wishlists"])
    }
    }
}
