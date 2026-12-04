import Foundation

/// Reads the `exp` claim of a Supabase access token (a JWT) so the app can refresh it before
/// sending a request, instead of learning it expired from a 401. The signature is not checked:
/// the server stays the authority and the 401 fallback still covers a token it rejects.
enum AccessTokenExpiry {
    static func expirationDate(of token: String) -> Date? {
        let segments = token.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3,
              let payload = Data(base64URLEncoded: String(segments[1])),
              let json = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
              let exp = json["exp"] as? NSNumber else {
            return nil
        }
        return Date(timeIntervalSince1970: exp.doubleValue)
    }
}

extension AuthSession {
    /// True when the access token is expired or expires within `leeway`, so a request started now
    /// could reach the server with a dead token. A token without a readable `exp` is left to the
    /// server to judge.
    func needsRefresh(at now: Date, leeway: TimeInterval) -> Bool {
        guard let expiry = AccessTokenExpiry.expirationDate(of: accessToken) else { return false }
        return expiry.timeIntervalSince(now) <= leeway
    }
}

private extension Data {
    init?(base64URLEncoded string: String) {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        self.init(base64Encoded: base64)
    }
}
