//
//  PhotoCropCanvas.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import SwiftUI

/// The cropped photo filling a `size` box. A box with another shape than the crop frame center-crops it
/// again, exactly like the app's own thumbnails do.
struct PhotoCropImage: View {
    let image: UIImage
    let state: PhotoCropState
    let size: CGSize

    private var frameWidth: CGFloat { max(size.width, size.height * state.frameRatio) }

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .frame(
                width: state.imageSize.width * state.scale * frameWidth,
                height: state.imageSize.height * state.scale * frameWidth
            )
            .rotationEffect(.degrees(Double(state.quarterTurns) * 90))
            .scaleEffect(x: state.isFlipped ? -1 : 1)
            .offset(x: state.offset.width * frameWidth, y: state.offset.height * frameWidth)
            .frame(width: size.width, height: size.height)
            .background(Color.wishieWhite)
            .clipped()
    }
}

/// The photo inside its crop frame: drag to move it, pinch to zoom. The parent clips it to a shape.
struct PhotoCropCanvas: View {
    let image: UIImage
    @Binding var state: PhotoCropState
    let width: CGFloat

    /// Resets by itself when the system cancels a gesture, which `onEnded` never reports.
    @GestureState private var isInteracting = false
    @State private var lastTranslation: CGSize?
    @State private var lastMagnification: CGFloat?

    private static let accessibilityStep: CGFloat = 0.1

    var body: some View {
        PhotoCropImage(image: image, state: state, size: CGSize(width: width, height: width / state.frameRatio))
            .overlay {
                ThirdsGrid()
                    .stroke(Color.wishieWhite.opacity(0.75), lineWidth: 1)
                    .opacity(isInteracting ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: isInteracting)
            }
            .contentShape(Rectangle())
            // High priority, so a drag that starts on the photo never scrolls the screen instead.
            .highPriorityGesture(moveAndZoom)
            .onChange(of: isInteracting) { _, isActive in
                guard !isActive else { return }
                lastTranslation = nil
                lastMagnification = nil
            }
            .accessibilityElement()
            .accessibilityLabel("Photo")
            .accessibilityAddTraits(.isImage)
            .accessibilityAction(named: "Move up") { move(x: 0, y: -1) }
            .accessibilityAction(named: "Move down") { move(x: 0, y: 1) }
            .accessibilityAction(named: "Move left") { move(x: -1, y: 0) }
            .accessibilityAction(named: "Move right") { move(x: 1, y: 0) }
    }

    private var moveAndZoom: some Gesture {
        SimultaneousGesture(DragGesture(minimumDistance: 1), MagnifyGesture(minimumScaleDelta: 0))
            .updating($isInteracting) { _, isInteracting, _ in isInteracting = true }
            .onChanged { value in
                // Step by step rather than from the start: lifting one finger of a pinch doesn't make the
                // photo jump, and it follows at once when a drag past the edge turns back.
                if let magnification = value.second?.magnification {
                    state.setZoom(state.zoom * magnification / (lastMagnification ?? 1))
                    lastMagnification = magnification
                }
                if let translation = value.first?.translation {
                    let last = lastTranslation ?? .zero
                    state.move(by: CGSize(
                        width: (translation.width - last.width) / width,
                        height: (translation.height - last.height) / width
                    ))
                    lastTranslation = translation
                }
            }
    }

    private func move(x: CGFloat, y: CGFloat) {
        state.move(by: CGSize(width: x * Self.accessibilityStep, height: y * Self.accessibilityStep))
    }
}

private struct ThirdsGrid: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for third in [CGFloat(1) / 3, CGFloat(2) / 3] {
                path.move(to: CGPoint(x: rect.width * third, y: 0))
                path.addLine(to: CGPoint(x: rect.width * third, y: rect.height))
                path.move(to: CGPoint(x: 0, y: rect.height * third))
                path.addLine(to: CGPoint(x: rect.width, y: rect.height * third))
            }
        }
    }
}
