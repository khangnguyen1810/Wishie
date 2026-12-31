//
//  PhotoSource.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import SDWebImage
import UIKit

/// Where the photo for the editor comes from.
enum PhotoSource: Identifiable, Equatable, Sendable {
    case current, library, camera

    var id: Self { self }

    static func options(hasPhoto: Bool, isCameraAvailable: Bool) -> [PhotoSource] {
        (hasPhoto ? [.current] : []) + [.library] + (isCameraAvailable ? [.camera] : [])
    }
}

/// An already uploaded photo, from the image cache when it is on screen, else downloaded.
enum RemotePhotoLoader {
    static func image(at address: String) async -> UIImage? {
        guard let url = URL(string: address) else { return nil }
        return await withCheckedContinuation { continuation in
            SDWebImageManager.shared.loadImage(with: url, options: [], progress: nil) { image, _, _, _, isFinished, _ in
                // Called once more for each partial image; only the last call may resume.
                guard isFinished else { return }
                continuation.resume(returning: image)
            }
        }
    }
}
