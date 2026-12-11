//
//  APIServiceNoResponseErrorTests.swift
//  WishieTests
//

import Alamofire
import Foundation
import Testing
@testable import Wishie

/// A failure with no HTTP response is `.transport` only when the request was actually on the wire.
/// Building the request on the device (encoding, multipart, adapting) fails the same way every time,
/// so callers that retry `.transport` without limit (the share inbox) must not see it as one.
struct APIServiceNoResponseErrorTests {
    private struct BuildFailure: Error {}

    @Test(arguments: [
        AFError.sessionTaskFailed(error: URLError(.notConnectedToInternet)),
        .sessionTaskFailed(error: URLError(.timedOut)),
        .sessionTaskFailed(error: URLError(.networkConnectionLost)),
        .explicitlyCancelled
    ])
    func networkFailuresAreTransport(error: AFError) {
        guard case .transport = APIService.noResponseError(for: error) else {
            Issue.record("expected .transport for \(error)")
            return
        }
    }

    @Test(arguments: [
        AFError.multipartEncodingFailed(reason: .bodyPartURLInvalid(url: URL(fileURLWithPath: "/nope"))),
        .parameterEncodingFailed(reason: .missingURL),
        .requestAdaptationFailed(error: BuildFailure()),
        .createUploadableFailed(error: BuildFailure()),
        .invalidURL(url: "not a url")
    ])
    func failuresBuildingTheRequestAreNotTransport(error: AFError) {
        guard case .unknown = APIService.noResponseError(for: error) else {
            Issue.record("expected .unknown for \(error)")
            return
        }
    }
}
