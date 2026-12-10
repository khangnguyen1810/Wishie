import Testing
import Foundation
@testable import Wishie

extension MockURLProtocolSharingTests {
    /// Launch fires the profile load (`APIClient`, from `AuthViewModel.checkToken()`) and the list
    /// load (`APIService`, from Home) at the same time, against one shared `SessionStore`. These
    /// drive both real clients the way launch does.
    @Suite
    struct LaunchSessionRefreshTests {
        private func makeStore(accessToken: String) -> SessionStore {
            let keychain = InMemoryKeychain()
            keychain.save(key: "wishie.auth.accessToken", value: accessToken)
            keychain.save(key: "wishie.auth.refreshToken", value: "refresh-token")
            keychain.save(key: "wishie.auth.userId", value: "user-1")
            keychain.save(key: "wishie.auth.email", value: "user@example.com")
            return SessionStore(keychain: keychain, widgetAccount: nil, shareInbox: nil)
        }

        private let profileBody = #"{"id":"user-1","firstName":"A","lastName":"B","email":"user@example.com","phone":"","dateOfBirth":null,"avatarUrl":null,"interests":[],"hasCompletedInterestsSetup":true,"createdAt":"2026-01-01T00:00:00.000Z"}"#

        private func makeConfiguration() -> URLSessionConfiguration {
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [MockURLProtocol.self]
            return config
        }

        /// Loads the profile and the lists concurrently, like launch does.
        private func launchLoads(_ store: SessionStore) async -> (profile: Result<ProfileResponse, Error>, lists: Result<[WishlistResponse], Error>) {
            let client = APIClient(session: MockURLProtocol.makeSession(), baseURL: URL(string: "http://localhost:3000")!, sessionStore: store)
            let service = APIService(configuration: makeConfiguration(), sessionStore: store)
            async let profile = Result<ProfileResponse, Error>(awaiting: { try await client.send(.get("/profiles/me")) })
            async let lists = Result<[WishlistResponse], Error>(awaiting: { try await service.send(.getWishlists) })
            return await (profile, lists)
        }

        private func handler(log: RequestLog, refresh: @escaping @Sendable (URLRequest) -> (HTTPURLResponse, Data), validToken: @escaping @Sendable () -> String) -> @Sendable (URLRequest) throws -> (HTTPURLResponse, Data) {
            let profileBody = profileBody
            return { request in
                log.record(request)
                switch request.url?.path {
                case "/auth/refresh":
                    return refresh(request)
                case _ where request.value(forHTTPHeaderField: "Authorization") != "Bearer \(validToken())":
                    return MockResponses.unauthorized(request)
                case "/profiles/me":
                    return MockResponses.json(request, profileBody)
                default:
                    return MockResponses.json(request, "[]")
                }
            }
        }

        @Test func validTokenLoadsProfileAndListsWithoutRefreshing() async throws {
            let token = TestJWT.valid()
            let log = RequestLog()
            MockURLProtocol.requestHandler = handler(log: log, refresh: { MockResponses.refreshRejected($0) }, validToken: { token })

            let (profile, lists) = await launchLoads(makeStore(accessToken: token))

            _ = try profile.get()
            _ = try lists.get()
            #expect(log.count(of: "/auth/refresh") == 0)
            #expect(Set(log.paths) == ["/profiles/me", "/wishlists"])
        }

        @Test func expiredTokenRefreshesOnceBeforeLoadingProfileAndLists() async throws {
            let newToken = TestJWT.valid()
            let log = RequestLog()
            MockURLProtocol.requestHandler = handler(
                log: log,
                refresh: { MockResponses.refreshed($0, accessToken: newToken) },
                validToken: { newToken }
            )
            let store = makeStore(accessToken: TestJWT.expired())

            let (profile, lists) = await launchLoads(store)

            _ = try profile.get()
            _ = try lists.get()
            #expect(log.paths.first == "/auth/refresh")
            #expect(log.count(of: "/auth/refresh") == 1)
            // No request ever went out with the stale token, so nothing waited on a 401.
            #expect(log.all.filter { $0.path != "/auth/refresh" }.allSatisfy { $0.authorization == "Bearer \(newToken)" })
            #expect(log.all.count == 3)
            #expect(await store.current()?.accessToken == newToken)
        }

        @Test func rejectedRefreshEndsBothLoadsWithSessionExpiredAndClearsTheSession() async throws {
            let log = RequestLog()
            MockURLProtocol.requestHandler = handler(log: log, refresh: { MockResponses.refreshRejected($0) }, validToken: { "never" })
            let store = makeStore(accessToken: TestJWT.expired())

            let (profile, lists) = await launchLoads(store)

            #expect(throws: WishieError.sessionExpired) { try profile.get() }
            #expect(throws: WishieError.sessionExpired) { try lists.get() }
            #expect(log.paths == ["/auth/refresh"])
            #expect(await store.current() == nil)
        }
    }
}

private extension Result where Failure == Error {
    init(awaiting body: () async throws -> Success) async {
        do {
            self = .success(try await body())
        } catch {
            self = .failure(error)
        }
    }
}
