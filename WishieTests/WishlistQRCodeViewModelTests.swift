//
//  WishlistQRCodeViewModelTests.swift
//  WishieTests
//

import Testing
import Foundation
import UIKit
@testable import Wishie

@MainActor
private final class FakePhotoSaver: PhotoSaving {
    var error: PhotoSaveError?
    private(set) var savedImages: [UIImage] = []

    func save(_ image: UIImage) async throws {
        if let error { throw error }
        savedImages.append(image)
    }
}

@MainActor
@Suite
struct WishlistQRCodeViewModelTests {
    private let service = MockWishlistService()
    private let photoSaver = FakePhotoSaver()

    private func makeViewModel(
        confirmationDuration: Duration = .seconds(60),
        copy: @escaping @MainActor (String) -> Void = { _ in }
    ) -> WishlistQRCodeViewModel {
        WishlistQRCodeViewModel(
            wishlistService: service,
            photoSaver: photoSaver,
            confirmationDuration: confirmationDuration,
            copyToPasteboard: copy
        )
    }

    @Test func loadPublishesTheJoinLinkAndItsCode() async throws {
        let viewModel = makeViewModel()

        await viewModel.loadQRCode(wishlistId: "w1")

        let url = try #require(WishieLinks.joinURL(code: "K7XQPM2Z"))
        #expect(service.inviteCodeRequestedWishlistIds == ["w1"])
        #expect(viewModel.joinURL == url)
        #expect(viewModel.qrCode == QRCodeGenerator.matrix(from: url.absoluteString))
        #expect(!viewModel.showError)
        #expect(!viewModel.isLoading)
    }

    @Test func secondLoadDoesNotRefetch() async {
        let viewModel = makeViewModel()

        await viewModel.loadQRCode(wishlistId: "w1")
        await viewModel.loadQRCode(wishlistId: "w1")

        #expect(service.inviteCodeRequestedWishlistIds.count == 1)
    }

    @Test func isLoadingWhileTheInviteCodeIsInFlight() async {
        let gate = AsyncGate()
        service.inviteCodeGate = gate
        let viewModel = makeViewModel()

        let load = Task { await viewModel.loadQRCode(wishlistId: "w1") }
        await gate.waitUntilEntered()
        #expect(viewModel.isLoading)

        gate.open()
        await load.value
        #expect(!viewModel.isLoading)
        #expect(viewModel.qrCode != nil)
    }

    @Test(arguments: [
        (403, "Only the wishlist owner can share an invite code."),
        (500, "Couldn't load the invite code. Please try again.")
    ])
    func loadFailureExplainsItself(statusCode: Int, message: String) async {
        service.inviteCodeResult = .failure(.server(statusCode: statusCode, message: "x"))
        let viewModel = makeViewModel()

        await viewModel.loadQRCode(wishlistId: "w1")

        #expect(viewModel.showError)
        #expect(viewModel.errorTitle == "Can't share this wishlist")
        #expect(viewModel.errorMessage == message)
        #expect(viewModel.qrCode == nil)
    }

    @Test func copyLinkCopiesTheJoinURLAndConfirms() async {
        var copied: [String] = []
        let viewModel = makeViewModel { copied.append($0) }
        await viewModel.loadQRCode(wishlistId: "w1")

        viewModel.copyLink()

        #expect(copied == [viewModel.joinURL?.absoluteString])
        #expect(viewModel.confirmation == .copied)
    }

    @Test func copyLinkDoesNothingWithoutACode() {
        var copied: [String] = []
        let viewModel = makeViewModel { copied.append($0) }

        viewModel.copyLink()

        #expect(copied.isEmpty)
        #expect(viewModel.confirmation == nil)
    }

    @Test func confirmationClearsItself() async throws {
        let viewModel = makeViewModel(confirmationDuration: .milliseconds(10))
        await viewModel.loadQRCode(wishlistId: "w1")

        viewModel.copyLink()
        await viewModel.confirmationTask?.value

        #expect(viewModel.confirmation == nil)
    }

    @Test func aNewConfirmationCancelsTheOldTimer() async throws {
        let viewModel = makeViewModel()
        await viewModel.loadQRCode(wishlistId: "w1")

        viewModel.copyLink()
        let firstTimer = try #require(viewModel.confirmationTask)
        await viewModel.saveImage(UIImage())
        await firstTimer.value

        #expect(firstTimer.isCancelled)
        #expect(viewModel.confirmation == .saved)
    }

    @Test func saveImageStoresItAndConfirms() async {
        let viewModel = makeViewModel()

        await viewModel.saveImage(UIImage())

        #expect(photoSaver.savedImages.count == 1)
        #expect(viewModel.confirmation == .saved)
        #expect(!viewModel.showError)
    }

    @Test(arguments: [
        (PhotoSaveError.denied, "Allow Wishie to add photos in Settings, then try again."),
        (PhotoSaveError.failed, "Something went wrong while saving. Please try again.")
    ])
    func saveFailureShowsADialogInsteadOfSaved(error: PhotoSaveError, message: String) async {
        photoSaver.error = error
        let viewModel = makeViewModel()

        await viewModel.saveImage(UIImage())

        #expect(viewModel.confirmation == nil)
        #expect(viewModel.showError)
        #expect(viewModel.errorTitle == "Can't save the image")
        #expect(viewModel.errorMessage == message)
    }
}
