import Foundation
import Synchronization

/// Builds unsigned JWT-shaped tokens for tests. The app only reads the `exp` claim locally (the
/// server verifies the signature), so a fake signature is enough.
enum TestJWT {
    static func make(expiresAt date: Date, subject: String = "user-1") -> String {
        let header = #"{"alg":"HS256","typ":"JWT"}"#
        let payload = #"{"sub":"\#(subject)","exp":\#(Int(date.timeIntervalSince1970))}"#
        return [header, payload, "signature"].map { base64URL(Data($0.utf8)) }.joined(separator: ".")
    }

    static func valid(for interval: TimeInterval = 3600) -> String {
        make(expiresAt: Date().addingTimeInterval(interval))
    }

    static func expired(ago interval: TimeInterval = 86_400) -> String {
        make(expiresAt: Date().addingTimeInterval(-interval))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Thread-safe record of the requests `MockURLProtocol` served, in arrival order.
final class RequestLog: Sendable {
    struct Entry: Sendable, Equatable {
        let path: String
        let authorization: String?
    }

    private let entries = Mutex<[Entry]>([])

    func record(_ request: URLRequest) {
        let entry = Entry(path: request.url?.path ?? "", authorization: request.value(forHTTPHeaderField: "Authorization"))
        entries.withLock { $0.append(entry) }
    }

    var all: [Entry] { entries.withLock { $0 } }
    var paths: [String] { all.map(\.path) }

    func count(of path: String) -> Int {
        all.filter { $0.path == path }.count
    }
}

enum MockResponses {
    static func json(_ request: URLRequest, status: Int = 200, _ body: String) -> (HTTPURLResponse, Data) {
        // Test-only: MockURLProtocol always hands us a request with a URL.
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (response, Data(body.utf8))
    }

    static func refreshed(_ request: URLRequest, accessToken: String, refreshToken: String = "new-refresh") -> (HTTPURLResponse, Data) {
        json(request, status: 201, #"{"accessToken":"\#(accessToken)","refreshToken":"\#(refreshToken)","userId":"user-1","email":"user@example.com"}"#)
    }

    static func refreshRejected(_ request: URLRequest) -> (HTTPURLResponse, Data) {
        json(request, status: 401, #"{"statusCode":401,"code":"AUTH_REFRESH_TOKEN_INVALID","message":"Invalid Refresh Token: Already Used"}"#)
    }

    static func unauthorized(_ request: URLRequest) -> (HTTPURLResponse, Data) {
        json(request, status: 401, #"{"statusCode":401,"message":"Invalid or expired token","error":"Unauthorized"}"#)
    }
}

/// A value a `@Sendable` mock handler can write and the test can read afterwards.
final class Locked<Value: Sendable>: Sendable {
    private let storage: Mutex<Value>

    init(_ value: Value) {
        storage = Mutex(value)
    }

    var value: Value { storage.withLock { $0 } }

    func set(_ newValue: Value) {
        storage.withLock { $0 = newValue }
    }

    func withLock<Result: Sendable>(_ body: (inout Value) -> Result) -> Result {
        storage.withLock { body(&$0) }
    }
}
