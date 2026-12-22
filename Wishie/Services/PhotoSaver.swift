//
//  PhotoSaver.swift
//  Wishie
//

import Photos
import UIKit

enum PhotoSaveError: Error, Equatable {
    case denied
    case failed
}

protocol PhotoSaving: Sendable {
    /// Throws `PhotoSaveError`.
    func save(_ image: UIImage) async throws
}

/// Adds images to the photo library. Asks for add-only access, so it never reads the user's photos.
struct PhotoSaver: PhotoSaving {
    func save(_ image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw PhotoSaveError.denied }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
        } catch {
            throw PhotoSaveError.failed
        }
    }
}
