//
//  FullScreenLoadingHostTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

@MainActor
struct FullScreenLoadingHostTests {
    @Test func startsIdle() {
        let host = FullScreenLoadingHost()
        #expect(host.isLoading == false)
    }

    @Test func loadsWhileAnyScreenReportsLoading() {
        let host = FullScreenLoadingHost()
        let edit = UUID()
        let archived = UUID()

        host.setLoading(true, for: edit)
        host.setLoading(true, for: archived)
        host.setLoading(false, for: edit)
        #expect(host.isLoading)

        host.setLoading(false, for: archived)
        #expect(host.isLoading == false)
    }

    @Test func clearingAnUnknownScreenKeepsOthersLoading() {
        let host = FullScreenLoadingHost()
        let edit = UUID()

        host.setLoading(true, for: edit)
        host.setLoading(false, for: UUID())
        #expect(host.isLoading)
    }
}
