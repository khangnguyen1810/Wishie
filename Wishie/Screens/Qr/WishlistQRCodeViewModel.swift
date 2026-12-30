//
//  WishlistQRCodeViewModel.swift
//  Wishie
//

import Foundation
import UIKit

/// Shown for a moment on the button whose action just worked.
enum QRShareConfirmation: Equatable, Sendable {
    case copied
    case saved
}

@MainActor
final class WishlistQRCodeViewModel: ObservableObject {
    /// Shared with the wishlist detail, which stops a member before this screen opens.
    static let cannotShareTitle = "Can't share this wishlist"
    static let ownerOnlyMessage = "Only the wishlist owner can share an invite code."

    @Published private(set) var qrCode: QRCodeMatrix?
    @Published private(set) var isLoading: Bool = false
    @Published private(set) var confirmation: QRShareConfirmation?
    @Published var showError: Bool = false
    @Published private(set) var errorTitle: String = ""
    @Published private(set) var errorMessage: String = ""

    private(set) var joinURL: URL?
    /// Clears `confirmation`. Kept so a newer confirmation can cancel it, and so tests can await it.
    private(set) var confirmationTask: Task<Void, Never>?

    private let wishlistService: WishlistServiceProtocol
    private let photoSaver: PhotoSaving
    private let confirmationDuration: Duration
    private let copyToPasteboard: @MainActor (String) -> Void

    init(
        wishlistService: WishlistServiceProtocol = WishlistService(),
        photoSaver: PhotoSaving = PhotoSaver(),
        confirmationDuration: Duration = .seconds(2),
        copyToPasteboard: @escaping @MainActor (String) -> Void = { UIPasteboard.general.string = $0 }
    ) {
        self.wishlistService = wishlistService
        self.photoSaver = photoSaver
        self.confirmationDuration = confirmationDuration
        self.copyToPasteboard = copyToPasteboard
    }

    /// The link has to carry the wishlist's *invite code*, not its id: `GET|POST
    /// /wishlists/join/:code` matches only against the code and 404s on a UUID. The screen used
    /// to build the link straight from `wishlistId`, so every QR the app produced was unjoinable.
    func loadQRCode(wishlistId: String) async {
        guard !isLoading, qrCode == nil else { return }
        isLoading = true
        defer { isLoading = false }

        switch await wishlistService.getInviteCode(wishlistId: wishlistId) {
        case .success(let inviteCode):
            guard let url = WishieLinks.joinURL(code: inviteCode),
                  let matrix = QRCodeGenerator.matrix(from: url.absoluteString) else {
                showLoadError("Couldn't build the QR code. Please try again.")
                return
            }
            joinURL = url
            qrCode = matrix
        case .failure(let error):
            if case .server(403, _, _, _) = error {
                showLoadError(Self.ownerOnlyMessage)
            } else {
                showLoadError("Couldn't load the invite code. Please try again.")
            }
        }
    }

    func copyLink() {
        guard let joinURL else { return }
        copyToPasteboard(joinURL.absoluteString)
        confirm(.copied)
    }

    func saveImage(_ image: UIImage) async {
        do {
            try await photoSaver.save(image)
            confirm(.saved)
        } catch PhotoSaveError.denied {
            showSaveError("Allow Wishie to add photos in Settings, then try again.")
        } catch {
            showSaveError("Something went wrong while saving. Please try again.")
        }
    }

    private func confirm(_ newConfirmation: QRShareConfirmation) {
        confirmationTask?.cancel()
        confirmation = newConfirmation
        confirmationTask = Task { [weak self, confirmationDuration] in
            try? await Task.sleep(for: confirmationDuration)
            guard !Task.isCancelled else { return }
            self?.confirmation = nil
        }
    }

    private func showLoadError(_ message: String) {
        showError(title: Self.cannotShareTitle, message: message)
    }

    private func showSaveError(_ message: String) {
        showError(title: "Can't save the image", message: message)
    }

    private func showError(title: String, message: String) {
        errorTitle = title
        errorMessage = message
        showError = true
    }
}
