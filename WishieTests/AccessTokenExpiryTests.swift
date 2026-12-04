import Testing
import Foundation
@testable import Wishie

struct AccessTokenExpiryTests {
    @Test func readsTheExpClaimFromAJWT() throws {
        let expiry = Date(timeIntervalSince1970: 1_800_000_000)
        let token = TestJWT.make(expiresAt: expiry)

        let decoded = try #require(AccessTokenExpiry.expirationDate(of: token))

        #expect(decoded == expiry)
    }

    @Test func returnsNilForATokenThatIsNotAJWT() {
        #expect(AccessTokenExpiry.expirationDate(of: "opaque-token") == nil)
        #expect(AccessTokenExpiry.expirationDate(of: "a.%%%.c") == nil)
        #expect(AccessTokenExpiry.expirationDate(of: "") == nil)
    }

    @Test func returnsNilWhenThePayloadHasNoExp() {
        let payload = Data(#"{"sub":"u1"}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        #expect(AccessTokenExpiry.expirationDate(of: "h.\(payload).s") == nil)
    }

    @Test func tokenExpiringWithinTheLeewayNeedsRefresh() {
        let now = Date()
        let session = AuthSession(accessToken: TestJWT.make(expiresAt: now.addingTimeInterval(30)), refreshToken: "r", userId: "u", email: "e")

        #expect(session.needsRefresh(at: now, leeway: 60))
    }

    @Test func tokenExpiringAfterTheLeewayDoesNotNeedRefresh() {
        let now = Date()
        let session = AuthSession(accessToken: TestJWT.make(expiresAt: now.addingTimeInterval(600)), refreshToken: "r", userId: "u", email: "e")

        #expect(!session.needsRefresh(at: now, leeway: 60))
    }

    @Test func expiredTokenNeedsRefresh() {
        let session = AuthSession(accessToken: TestJWT.expired(), refreshToken: "r", userId: "u", email: "e")

        #expect(session.needsRefresh(at: Date(), leeway: 60))
    }

    /// Without a readable `exp` the server is the only judge, so the token is sent as-is and the
    /// 401 fallback handles a rejection.
    @Test func tokenWithoutReadableExpiryIsNotRefreshedProactively() {
        let session = AuthSession(accessToken: "opaque-token", refreshToken: "r", userId: "u", email: "e")

        #expect(!session.needsRefresh(at: Date(), leeway: 60))
    }
}
