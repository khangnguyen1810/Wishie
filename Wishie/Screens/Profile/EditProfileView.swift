//
//  EditProfileView.swift
//  Wishie
//

import SwiftUI

/// Edit profile. The photo card and fields are shared; the frame around them depends on where it shows:
/// - iPhone (and iPad portrait): the usual top bar, with Save pinned at the bottom.
/// - Beside the iPad profile sidebar (`usesPaneLayout`): a back link and a large heading, with Save in
///   the header, where the keyboard never covers it. The parent sets the width and side insets.
struct EditProfileView: View {
    let user: UserModel
    @ObservedObject var viewModel: EditProfileViewModel
    var usesPaneLayout = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // One view for both frames, so an iPad rotation swaps the frame but keeps this screen.
        Group {
            if usesPaneLayout {
                paneLayout
            } else {
                phoneLayout
            }
        }
        .showFullScreenDialog($viewModel.isLoading)
        .onAppear {
            // A draft already in progress came across an iPad rotation: keep it.
            if !viewModel.isEditing {
                viewModel.populate(from: user)
            }
        }
        .onChange(of: viewModel.isSaveSuccess) { _, success in
            if success {
                dismiss()
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !viewModel.errorMessage.isEmpty {
                ProfileEditErrorBanner(message: viewModel.errorMessage)
            }
            photoCard
            details
        }
    }

    private func save() {
        hideKeyboard()
        Task { await viewModel.saveProfile() }
    }

    // MARK: Phone layout

    private var phoneLayout: some View {
        BaseWishieScreen {
            TopAppBar {
                Button {
                    dismiss()
                } label: {
                    Circle()
                        .fill(.lightYellow)
                        .frame(width: 40, height: 40)
                        .overlay {
                            Image("back_icon")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 17)
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            } center: {
                Text("Edit Profile")
                    .font(.wishies(.bold, 20))
                    .foregroundStyle(.black)
                    .accessibilityAddTraits(.isHeader)
            }
        } content: {
            ScrollView {
                form
                    .padding(.horizontal, 6)
                    .padding(.top, 16)
                    .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            WishieButton(
                title: "Save",
                enabled: !viewModel.isLoading,
                filColor: .wishiePink,
                titleColor: .black,
                action: save
            )
            .padding(.horizontal, 6)
            .padding(.bottom, 20)
        }
    }

    // MARK: Pane layout (iPad split)

    private var paneLayout: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    paneBackButton
                    paneHeader
                }
                form
            }
            .padding(.top, 20)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .navigationBarBackButtonHidden()
    }

    private var paneBackButton: some View {
        Button {
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Image("back_icon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 15)
                Text("Profile")
                    .font(.wishies(.bold, 15, relativeTo: .subheadline))
            }
            .foregroundStyle(Color.darkGrey)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to profile")
    }

    private var paneHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Edit profile")
                    .font(.wishiesDisplay(.extraBold, 34, relativeTo: .largeTitle))
                    .foregroundStyle(Color.obInk)
                    .accessibilityAddTraits(.isHeader)
                Text("Friends see your name and photo on the lists you share.")
                    .font(.wishies(.regular, 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.darkGrey)
            }
            Spacer(minLength: 8)
            paneSaveButton
        }
    }

    private var paneSaveButton: some View {
        let isEnabled = viewModel.isValid && !viewModel.isLoading
        return Button(action: save) {
            Text("Save")
                .font(.wishies(.bold, 16, relativeTo: .body))
                .foregroundStyle(Color.wishieWhite)
                .padding(.horizontal, 24)
                .frame(minHeight: 44)
                .background(Capsule().fill(Color.obInk))
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityHint(viewModel.isValid ? "" : "Enter your first and last name to save")
    }

    // MARK: Photo

    private var photoCard: some View {
        ImagePickerBox(
            height: 88,
            selectedImage: $viewModel.selectedAvatar,
            currentImageURL: viewModel.existingAvatarUrl,
            editorStyle: .avatar
        ) {
            // The Change pill only when the copy still fits on one line beside it (iPad);
            // on a phone the whole card and the camera badge already say it is tappable.
            ViewThatFits(in: .horizontal) {
                photoRow(showsChangeLabel: true)
                photoRow(showsChangeLabel: false)
            }
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 24).fill(Color.wishieWhite))
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Profile photo")
        .accessibilityHint("Edit, choose or take a photo")
        .accessibilityAddTraits(.isButton)
    }

    private func photoRow(showsChangeLabel: Bool) -> some View {
        HStack(spacing: 18) {
            avatar
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(Color.obInk)
                        .frame(width: 30, height: 30)
                        .overlay {
                            Image(systemName: "camera.fill")
                                .font(.wishiesSymbol(13, weight: .semibold))
                                .foregroundStyle(Color.wishieWhite)
                        }
                        .overlay(Circle().strokeBorder(Color.wishieWhite, lineWidth: 2))
                }
            VStack(alignment: .leading, spacing: 4) {
                Text("Profile photo")
                    .font(.wishies(.bold, 17, relativeTo: .headline))
                    .foregroundStyle(Color.obInk)
                Text("Tap to edit it or add a new one.")
                    .font(.wishies(.regular, 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.darkGrey)
                    .multilineTextAlignment(.leading)
                    // Kept to one line beside the pill, so ViewThatFits drops the pill rather than wrap.
                    .fixedSize(horizontal: showsChangeLabel, vertical: false)
            }
            Spacer(minLength: 8)
            if showsChangeLabel {
                Text("Change")
                    .font(.wishies(.bold, 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.obInk)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(Capsule().strokeBorder(Color.obInk.opacity(0.14), lineWidth: 1.5))
            }
        }
    }

    @ViewBuilder
    private var avatar: some View {
        if let image = viewModel.selectedAvatar {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 88, height: 88)
                .clipShape(Circle())
        } else {
            ProfileAvatar(avatarUrl: viewModel.existingAvatarUrl, size: 88)
        }
    }

    // MARK: Details

    private var details: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Your details")
                .font(.wishies(.bold, 17, relativeTo: .headline))
                .foregroundStyle(Color.obInk)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .top, spacing: 14) {
                WishieTextField("First name", text: $viewModel.firstName, kind: .firstName)
                WishieTextField("Last name", text: $viewModel.lastName, kind: .lastName)
            }
            WishieTextField("Phone", text: $viewModel.phone, kind: .phone)
            WishieBirthdayField(date: $viewModel.dateOfBirth, label: "Date of birth")
            readOnlyEmail
        }
    }

    private var readOnlyEmail: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Email")
                .font(.wishies(.bold, 15))
                .foregroundStyle(Color.obInk)
                .accessibilityHidden(true)
            HStack(spacing: 10) {
                Text(user.email.isEmpty ? "-" : user.email)
                    .font(.wishies(.regular, 17))
                    .foregroundStyle(Color.darkGrey)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                Image(systemName: "lock.fill")
                    .font(.wishiesSymbol(14, weight: .semibold))
                    .foregroundStyle(Color.darkGrey)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.obInk.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.obInk.opacity(0.08), lineWidth: 1.5))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Email, \(user.email), can't be changed")
            Text("You log in with this email, so it can't be changed here.")
                .font(.wishies(.medium, 13, relativeTo: .footnote))
                .foregroundStyle(Color.darkGrey)
        }
    }
}

private struct ProfileEditErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.wishiesSymbol(16, weight: .semibold))
                .accessibilityHidden(true)
            Text(message)
                .font(.wishies(.medium, 15, relativeTo: .subheadline))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Color.obError)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.obError.opacity(0.08)))
        .accessibilityElement(children: .combine)
    }
}

#Preview("iPad pane", traits: .fixedLayout(width: 640, height: 900)) {
    var user = UserModel()
    user.firstName = "Teser"
    user.lastName = "Tan"
    user.email = "test@example.com"
    user.phone = "0834391858"
    return NavigationStack {
        EditProfileView(user: user, viewModel: EditProfileViewModel(), usesPaneLayout: true)
            .padding(.horizontal, 40)
            .background(Color.lightYellow1)
    }
}

#Preview("iPhone") {
    var user = UserModel()
    user.firstName = "Teser"
    user.lastName = "Tan"
    user.email = "test@example.com"
    return NavigationStack {
        EditProfileView(user: user, viewModel: EditProfileViewModel())
    }
}
