//
//  PhotoEditorView.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 31/12/26.
//

import SwiftUI

/// The step between picking a photo and using it: move, zoom, rotate, flip. Avatars and gifts get their
/// own stage; the controls and the crop itself are shared.
struct PhotoEditorView: View {
    let image: UIImage
    let style: PhotoEditorStyle
    /// The cropped photo, and the adjustments that made it so they can be picked up again later.
    let onUse: (UIImage, PhotoCropState) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var crop: PhotoCropState
    @State private var isRendering = false

    private static let maxContentWidth: CGFloat = 520

    init(
        image: UIImage,
        style: PhotoEditorStyle,
        crop: PhotoCropState? = nil,
        onUse: @escaping (UIImage, PhotoCropState) -> Void
    ) {
        self.image = image
        self.style = style
        self.onUse = onUse
        _crop = State(initialValue: crop ?? PhotoCropState(imageSize: image.size, frameRatio: style.frameRatio))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            GeometryReader { proxy in
                ScrollView {
                    stage(in: proxy.size)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            PhotoEditorControls(
                zoom: Binding(get: { crop.zoom }, set: { crop.setZoom($0) }),
                isBusy: isRendering,
                onRotate: { animate { crop.rotate() } },
                onFlip: { animate { crop.flip() } },
                onDone: usePhoto
            )
        }
        // iPad reports no safe area inside a full-screen cover, so keep clear of the status bar here.
        .padding(.vertical, horizontalSizeClass == .regular ? 24 : 0)
        .frame(maxWidth: Self.maxContentWidth)
        .frame(maxWidth: .infinity)
        .background(Color.obScreenBg.ignoresSafeArea())
    }

    private var header: some View {
        HStack(spacing: 12) {
            CircleIconButton(systemImage: "xmark", accessibilityLabel: "Close") { dismiss() }
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(style == .avatar ? "Profile photo" : "Fit your photo")
                .font(.wishiesDisplay(.bold, 22, relativeTo: .title2))
                .foregroundStyle(Color.obInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
                .accessibilityAddTraits(.isHeader)
            Button {
                animate { crop.reset() }
            } label: {
                Text("Reset")
                    .font(.wishies(.bold, 16, relativeTo: .body))
                    .foregroundStyle(Color.obInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
        // One row holds two buttons and the title; any bigger and "Reset" gets cut off.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    @ViewBuilder
    private func stage(in available: CGSize) -> some View {
        switch style {
        case .avatar:
            AvatarPhotoStage(image: image, crop: $crop, available: available)
        case .gift(let name):
            GiftPhotoStage(image: image, crop: $crop, name: name, available: available)
        }
    }

    private func animate(_ change: () -> Void) {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.15), change)
    }

    private func usePhoto() {
        isRendering = true
        Task {
            let output = await PhotoCropRenderer.render(image, state: crop, maxWidth: style.maxOutputWidth)
            onUse(output, crop)
            dismiss()
        }
    }
}

// MARK: - Stages

/// A face in a white ring, over an offset yellow disc.
private struct AvatarPhotoStage: View {
    let image: UIImage
    @Binding var crop: PhotoCropState
    let available: CGSize

    private static let ring: CGFloat = 10
    /// Everything on the stage except the photo: ring, disc, hint and spacing.
    private static let otherHeight: CGFloat = 100

    private var width: CGFloat {
        max(160, min(available.width - 100, available.height - Self.otherHeight, 400))
    }

    var body: some View {
        VStack(spacing: 26) {
            PhotoCropCanvas(image: image, state: $crop, width: width)
                .clipShape(Circle())
                .contentShape(Circle())
                .padding(Self.ring)
                .background(
                    Circle()
                        .fill(Color.wishieWhite)
                        .shadow(color: Color.obInk.opacity(0.14), radius: 13, x: 0, y: 10)
                )
                .background(Circle().fill(Color.lightYellow).offset(x: 9, y: 10))
            PhotoEditorHint()
        }
        .padding(.vertical, 12)
    }
}

/// The gift as a tilted sticker card, with how it will look around the app underneath.
private struct GiftPhotoStage: View {
    let image: UIImage
    @Binding var crop: PhotoCropState
    let name: String
    let available: CGSize

    /// Everything on the stage except the photo: card border, name, hint, previews and spacing.
    private static let otherHeight: CGFloat = 270

    private var width: CGFloat {
        max(190, min(available.width - 92, (available.height - Self.otherHeight) * crop.frameRatio, 420))
    }

    private var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Your gift" : trimmed
    }

    var body: some View {
        VStack(spacing: 16) {
            card
            PhotoEditorHint()
            GiftPhotoPreviews(image: image, crop: crop)
        }
        .padding(.vertical, 12)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            PhotoCropCanvas(image: image, state: $crop, width: width)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(displayName)
                .font(.wishiesDisplay(.bold, 20, relativeTo: .title3))
                .foregroundStyle(Color.obInk)
                .lineLimit(1)
                .padding(.horizontal, 4)
                .frame(width: width, alignment: .leading)
        }
        .padding([.horizontal, .top], 14)
        .padding(.bottom, 10)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.wishieWhite)
                .shadow(color: Color.obInk.opacity(0.14), radius: 13, x: 0, y: 10)
        )
        .rotationEffect(.degrees(-1.5))
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.wishiePink)
                .rotationEffect(.degrees(4))
        )
    }
}

private struct GiftPhotoPreviews: View {
    let image: UIImage
    let crop: PhotoCropState

    private static let height: CGFloat = 68

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How it will look")
                .font(.wishiesDisplay(.bold, 17, relativeTo: .headline))
                .foregroundStyle(Color.obInk)
            HStack(alignment: .top, spacing: 0) {
                preview("Gift list", width: Self.height)
                Spacer(minLength: 8)
                preview("Gift card", width: Self.height * 4 / 3)
                Spacer(minLength: 8)
                preview("Details", width: Self.height * 2.2)
            }
        }
        .padding(.horizontal, 20)
        // Three more copies of the same photo say nothing to VoiceOver.
        .accessibilityHidden(true)
    }

    private func preview(_ title: String, width: CGFloat) -> some View {
        VStack(spacing: 6) {
            PhotoCropImage(image: image, state: crop, size: CGSize(width: width, height: Self.height))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(title)
                .font(.wishies(.medium, 13, relativeTo: .caption))
                .foregroundStyle(Color.darkGrey)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: width)
        }
    }
}

private struct PhotoEditorHint: View {
    var body: some View {
        Text("Drag to move, pinch to zoom")
            .font(.wishies(.regular, 15, relativeTo: .subheadline))
            .foregroundStyle(Color.darkGrey)
            .multilineTextAlignment(.center)
    }
}

// MARK: - Controls

private struct PhotoEditorControls: View {
    @Binding var zoom: CGFloat
    let isBusy: Bool
    let onRotate: () -> Void
    let onFlip: () -> Void
    let onDone: () -> Void

    private static let zoomStep: CGFloat = 0.2

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                zoomButton("minus", label: "Zoom out", change: -Self.zoomStep)
                Slider(value: $zoom, in: PhotoCropState.zoomRange)
                    .tint(Color.obInk)
                    .accessibilityLabel("Zoom")
                    .accessibilityValue(Text(Double(zoom), format: .percent.precision(.fractionLength(0))))
                zoomButton("plus", label: "Zoom in", change: Self.zoomStep)
            }
            HStack(spacing: 10) {
                toolButton("Rotate", systemImage: "rotate.left", action: onRotate)
                toolButton(
                    "Flip",
                    systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                    action: onFlip
                )
            }
            WishiePrimaryButton(title: "Looks good", systemImage: "checkmark", isEnabled: !isBusy, action: onDone)
        }
        .disabled(isBusy)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        // The controls stay pinned, so they stop growing before they squeeze out the photo.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func zoomButton(_ systemImage: String, label: String, change: CGFloat) -> some View {
        Button {
            zoom += change
        } label: {
            Image(systemName: systemImage)
                .font(.wishiesSymbol(17, weight: .bold))
                .foregroundStyle(Color.obInk)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func toolButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.wishiesSymbol(17, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.wishies(.bold, 16))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.obInk)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(Color.wishieWhite))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

#Preview("Gift") {
    PhotoEditorView(image: UIImage(resource: .giftImg), style: .gift(name: "Peach heart mug")) { _, _ in }
}

#Preview("Avatar") {
    PhotoEditorView(image: UIImage(resource: .giftImg), style: .avatar) { _, _ in }
}
