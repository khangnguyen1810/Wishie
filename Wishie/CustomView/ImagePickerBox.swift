//
//  ImagePickerBox.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 17/12/25.
//

import PhotosUI
import SwiftUI

/// Makes `content` a photo spot. With an `editorStyle`, a tap asks whether to edit the current photo,
/// pick one or take one, and the photo goes through `PhotoEditorView`. Without a style a tap opens the
/// library and the photo is handed over untouched (QR scanning needs that).
struct ImagePickerBox<Content: View>: View {
    let height: CGFloat
    @Binding var selectedImage: UIImage?
    /// The uploaded photo that shows while `selectedImage` is `nil`.
    var currentImageURL: String?
    var editorStyle: PhotoEditorStyle?
    @ViewBuilder let content: () -> Content

    @State private var selectedItem: PhotosPickerItem?
    @State private var loadTask: Task<Void, Never>?
    @State private var isLoading = false

    @State private var showsSources = false
    @State private var chosenSource: PhotoSource?
    @State private var showsLibrary = false
    @State private var cover: Cover?
    @State private var cameraPhoto: UIImage?
    @State private var lastEdit: PhotoEdit?

    @State private var problem = Problem.unreadablePhoto
    @State private var showsProblem = false

    @Environment(\.openURL) private var openURL

    private var hasPhoto: Bool { selectedImage != nil || currentImageURL?.isEmpty == false }

    var body: some View {
        Button {
            if editorStyle == nil {
                showsLibrary = true
            } else {
                hideKeyboard()
                showsSources = true
            }
        } label: {
            content()
                .overlay { if isLoading { PhotoLoadingBadge() } }
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .photosPicker(isPresented: $showsLibrary, selection: $selectedItem, matching: .images)
        .onChange(of: selectedItem) { _, newItem in
            guard let newItem else { return }
            // Cleared so that picking the same photo again still counts as a change.
            selectedItem = nil
            load(.picked(newItem))
        }
        // Each step waits for the one before to close: UIKit drops a presentation that starts too early.
        .sheet(isPresented: $showsSources, onDismiss: openChosenSource) {
            PhotoSourceSheet(
                hasPhoto: hasPhoto,
                options: PhotoSource.options(hasPhoto: hasPhoto, isCameraAvailable: CameraPicker.isAvailable)
            ) { source in
                chosenSource = source
                showsSources = false
            }
        }
        .fullScreenCover(item: $cover, onDismiss: openCameraPhoto) { cover in
            switch cover {
            case .camera:
                CameraPicker { photo in
                    cameraPhoto = photo
                    self.cover = nil
                }
                .ignoresSafeArea()
            case .editor(let photo, let style):
                PhotoEditorView(image: photo.original, style: style, crop: photo.crop) { output, crop in
                    lastEdit = PhotoEdit(original: photo.original, crop: crop, output: output)
                    selectedImage = output
                }
            }
        }
        .showDialogIfNeeded(
            $showsProblem,
            title: problem.title,
            message: problem.message,
            showCancel: problem == .cameraOff,
            onOk: {
                guard problem == .cameraOff, let settings = URL(string: UIApplication.openSettingsURLString) else { return }
                openURL(settings)
            }
        )
    }

    // MARK: Steps

    private func openChosenSource() {
        guard let source = chosenSource else { return }
        chosenSource = nil
        switch source {
        case .current:
            load(.current)
        case .library:
            showsLibrary = true
        case .camera:
            Task {
                if await CameraPicker.requestAccess() {
                    cover = .camera
                } else {
                    show(.cameraOff)
                }
            }
        }
    }

    private func openCurrent() async {
        // A photo cropped a moment ago reopens whole, with its adjustments, instead of cropping the crop.
        if let lastEdit, lastEdit.output === selectedImage {
            edit(lastEdit.original, crop: lastEdit.crop)
            return
        }
        var image = selectedImage
        if image == nil, let currentImageURL {
            image = await RemotePhotoLoader.image(at: currentImageURL)
        }
        guard !Task.isCancelled else { return }
        guard let image else { return show(.unreadablePhoto) }
        edit(await PhotoCropRenderer.prepare(image))
    }

    private func openCameraPhoto() {
        guard let photo = cameraPhoto else { return }
        cameraPhoto = nil
        load(.camera(photo))
    }

    private func openPicked(_ item: PhotosPickerItem) async {
        let data = try? await item.loadTransferable(type: Data.self)
        guard !Task.isCancelled else { return }
        guard let data else { return show(.unreadablePhoto) }

        if editorStyle == nil {
            guard let image = UIImage(data: data) else { return show(.unreadablePhoto) }
            selectedImage = image
        } else {
            guard let image = await PhotoCropRenderer.decode(data) else { return show(.unreadablePhoto) }
            edit(image)
        }
    }

    private func edit(_ image: UIImage, crop: PhotoCropState? = nil) {
        guard !Task.isCancelled, let editorStyle else { return }
        cover = .editor(PhotoToEdit(original: image, crop: crop), editorStyle)
    }

    private func load(_ photo: PhotoLoad) {
        loadTask?.cancel()
        isLoading = true
        loadTask = Task {
            switch photo {
            case .picked(let item): await openPicked(item)
            case .current: await openCurrent()
            case .camera(let image): edit(await PhotoCropRenderer.prepare(image))
            }
            // A newer load owns the flag once this one is cancelled.
            if !Task.isCancelled { isLoading = false }
        }
    }

    private func show(_ newProblem: Problem) {
        problem = newProblem
        showsProblem = true
    }
}

// MARK: - State

private enum PhotoLoad {
    case picked(PhotosPickerItem), current, camera(UIImage)
}

private struct PhotoToEdit {
    let id = UUID()
    let original: UIImage
    let crop: PhotoCropState?
}

private struct PhotoEdit {
    let original: UIImage
    let crop: PhotoCropState
    let output: UIImage
}

private enum Cover: Identifiable {
    case camera
    case editor(PhotoToEdit, PhotoEditorStyle)

    var id: String {
        switch self {
        case .camera: "camera"
        case .editor(let photo, _): photo.id.uuidString
        }
    }
}

private enum Problem {
    case unreadablePhoto, cameraOff

    var title: String {
        switch self {
        case .unreadablePhoto: "Couldn't open photo"
        case .cameraOff: "Camera is off"
        }
    }

    var message: String {
        switch self {
        case .unreadablePhoto: "Check your connection and try again, or choose another photo."
        case .cameraOff: "To take a photo, allow Wishie to use the camera in Settings."
        }
    }
}

private struct PhotoLoadingBadge: View {
    var body: some View {
        ProgressView()
            .tint(Color.obInk)
            .padding(12)
            .background(Circle().fill(Color.wishieWhite))
            .accessibilityLabel("Loading photo")
    }
}
