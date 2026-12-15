//
//  FullScreenDialogHostTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

@MainActor
struct FullScreenDialogHostTests {
    private func dialog(_ title: String, onDismiss: @escaping () -> Void = {}) -> HostedDialog {
        HostedDialog(title: title, message: nil, showCancel: false, onOk: nil, onCancel: nil, dismiss: onDismiss)
    }

    @Test func startsWithNoDialog() {
        let host = FullScreenDialogHost()
        #expect(host.currentDialog == nil)
    }

    @Test func showsThePresentedDialog() {
        let host = FullScreenDialogHost()
        host.present(dialog("Delete?"), for: UUID())
        #expect(host.currentDialog?.title == "Delete?")
    }

    @Test func showsTheLatestDialogAndFallsBackWhenItCloses() {
        let host = FullScreenDialogHost()
        let confirm = UUID()
        let error = UUID()

        host.present(dialog("Delete?"), for: confirm)
        host.present(dialog("Something went wrong"), for: error)
        #expect(host.currentDialog?.title == "Something went wrong")

        host.dismiss(error)
        #expect(host.currentDialog?.title == "Delete?")

        host.dismiss(confirm)
        #expect(host.currentDialog == nil)
    }

    @Test func presentingAgainUpdatesInPlace() {
        let host = FullScreenDialogHost()
        let first = UUID()
        let second = UUID()

        host.present(dialog("Old message"), for: first)
        host.present(dialog("Other"), for: second)
        host.present(dialog("New message"), for: first)

        #expect(host.currentDialog?.title == "Other")
        host.dismiss(second)
        #expect(host.currentDialog?.title == "New message")
    }

    @Test func dismissingAnUnknownDialogKeepsTheCurrentOne() {
        let host = FullScreenDialogHost()
        host.present(dialog("Delete?"), for: UUID())
        host.dismiss(UUID())
        #expect(host.currentDialog?.title == "Delete?")
    }

    @Test func closingTheCurrentDialogTellsItsScreen() throws {
        let host = FullScreenDialogHost()
        var didDismiss = false
        host.present(dialog("Delete?", onDismiss: { didDismiss = true }), for: UUID())

        try #require(host.currentDialog).dismiss()
        #expect(didDismiss)
    }
}
