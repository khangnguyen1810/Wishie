//
//  ShareRootView.swift
//  WishieShare
//

import SwiftUI

/// The "Add to Wishie" sheet: link preview, editable name, own lists and the Add button.
struct ShareRootView: View {
    @ObservedObject var model: ShareViewModel

    var body: some View {
        VStack(spacing: 0) {
            ShareHeader(isCancelEnabled: model.canCancel, onCancel: model.cancel)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.obScreenBg.ignoresSafeArea())
        .tint(Color.obInk)
        .sensoryFeedback(.impact(weight: .light), trigger: isSaved) { _, saved in saved }
    }

    private var isSaved: Bool {
        if case .saved = model.phase { return true }
        return false
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .tint(Color.obInk)
                .accessibilityLabel("Loading")
        case .error(let message):
            ShareMessageView(message: message, closeAction: model.cancel)
        case .saved(let message):
            ShareMessageView(message: message, closeAction: nil)
        case .ready:
            ShareFormView(model: model)
        }
    }
}

// MARK: - Header

private struct ShareHeader: View {
    /// Off while saving and after saving: the item may already be written, so the sheet must not cancel.
    let isCancelEnabled: Bool
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            Text(ShareSheetCopy.title)
                .font(.wishiesDisplay(.bold, 22, relativeTo: .title2))
                .foregroundStyle(Color.obInk)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Cancel", action: onCancel)
                    .font(.wishies(.bold, 17, relativeTo: .body))
                    .foregroundStyle(Color.obInk)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                    .disabled(!isCancelEnabled)
                    .opacity(isCancelEnabled ? 1 : 0.4)
                    .accessibilityLabel("Cancel")
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

// MARK: - Form

private struct ShareFormView: View {
    @ObservedObject var model: ShareViewModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SharePreviewTile(
                        image: model.previewImage,
                        title: model.name,
                        host: model.host,
                        isLoading: model.preview == .loading
                    )
                    ShareNameField(text: $model.name)
                    listPicker
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
    }

    private var listPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add to list")
                .font(.wishies(.bold, 15, relativeTo: .subheadline))
                .foregroundStyle(Color.obInk)
                .accessibilityAddTraits(.isHeader)
            ForEach(model.options) { option in
                ShareListRow(option: option, isSelected: option.id == model.selectedListId) {
                    model.selectedListId = option.id
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if let addError = model.addError {
                Text(addError)
                    .font(.wishies(.medium, 14, relativeTo: .footnote))
                    .foregroundStyle(Color.obError)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            WishieButton(
                title: "Add",
                enabled: model.canAdd,
                filColor: Color.obInk,
                titleColor: Color.white,
                height: 56,
                cornerRadius: 18,
                font: .wishies(.bold, 18, relativeTo: .body)
            ) {
                Task { await model.add() }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

// MARK: - Preview tile

private struct SharePreviewTile: View {
    let image: UIImage?
    let title: String
    let host: String
    let isLoading: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            thumbnail
            VStack(alignment: .leading, spacing: 4) {
                if isLoading {
                    ShimmerBar()
                        .frame(height: 18)
                        .frame(maxWidth: 180)
                } else if !title.isEmpty {
                    Text(title)
                        .font(.wishies(.bold, 16, relativeTo: .body))
                        .foregroundStyle(Color.obInk)
                        .lineLimit(2)
                }
                Text(host)
                    .font(.wishies(.medium, 14, relativeTo: .footnote))
                    .foregroundStyle(Color.darkGrey)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var thumbnail: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if isLoading {
                ShimmerBar()
            } else {
                ZStack {
                    Color.lightGrey
                    Image(systemName: "gift.fill")
                        .font(.wishiesSymbol(28, weight: .semibold))
                        .foregroundStyle(Color.obInk)
                }
            }
        }
        .frame(width: 72, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityHidden(true)
    }
}

/// Pulsing placeholder while LinkPresentation runs; static when Reduce Motion is on.
private struct ShimmerBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDimmed = false

    var body: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color.lightGrey)
            .opacity(isDimmed ? 0.45 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                    isDimmed = true
                }
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Name field

/// Same chrome as `WishieTextField` (white box, ink border, yellow focus ring). That component is
/// tied to the auth screens' scroll environment, so the extension keeps this small copy.
private struct ShareNameField: View {
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Name")
                .font(.wishies(.bold, 15, relativeTo: .subheadline))
                .foregroundStyle(Color.obInk)
                .accessibilityHidden(true)
            TextField(
                "",
                text: $text,
                prompt: Text(ShareSheetCopy.namePlaceholder).foregroundStyle(Color.darkGrey)
            )
            .focused($isFocused)
            .font(.wishies(.regular, 17, relativeTo: .body))
            .foregroundStyle(Color.obInk)
            .submitLabel(.done)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(Color.obInk.opacity(isFocused ? 1 : 0.12), lineWidth: isFocused ? 2 : 1.5)
            }
            .background {
                if isFocused {
                    RoundedRectangle(cornerRadius: 19)
                        .fill(Color.lightYellow)
                        .padding(-3)
                }
            }
            .accessibilityLabel("Name")
        }
    }
}

// MARK: - Message

/// Whole-sheet message: blocking errors (with Close) and the short "Saved!" state.
private struct ShareMessageView: View {
    let message: String
    let closeAction: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text(message)
                    .font(.wishiesDisplay(.semiBold, 20, relativeTo: .title3))
                    .foregroundStyle(Color.obInk)
                    .multilineTextAlignment(.center)
                if let closeAction {
                    WishieButton(
                        title: "Close",
                        enabled: true,
                        filColor: Color.obInk,
                        titleColor: Color.white,
                        height: 56,
                        cornerRadius: 18,
                        font: .wishies(.bold, 18, relativeTo: .body),
                        action: closeAction
                    )
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
        }
    }
}

#Preview("Ready") {
    ShareRootView(model: .preview())
}

#Preview("Loading preview") {
    ShareRootView(model: .preview(preview: .loading))
}

#Preview("Signed out") {
    ShareRootView(model: .preview(phase: .error(ShareSheetCopy.signedOut)))
}

#Preview("Saved") {
    ShareRootView(model: .preview(phase: .saved(ShareSheetCopy.saved(listName: "Birthday Bash"))))
}
