//
//  ProfileSidebar.swift
//  Wishie
//

import SwiftUI

/// Left pane of the profile on wide windows: who is signed in, the sections, and Log out.
struct ProfileSidebar: View {
    let user: UserModel
    let selection: ProfileSection
    let onSelect: (ProfileSection) -> Void
    let onBack: () -> Void
    let onLogOut: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            backButton
                .padding(.bottom, 10)

            header
                .padding(.horizontal, 6)
                .padding(.top, 8)
                .padding(.bottom, 20)

            ForEach(ProfileSection.allCases, id: \.self) { section in
                ProfileSidebarRow(
                    title: section.title,
                    hint: hint(for: section),
                    isSelected: section == selection
                ) {
                    onSelect(section)
                }
            }

            Spacer(minLength: 20)

            logOutButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
        .frame(width: ProfileLayout.sidebarWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.obScreenBg.ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.obInk.opacity(0.08))
                .frame(width: 1)
                .ignoresSafeArea()
        }
    }

    private var backButton: some View {
        Button(action: onBack) {
            HStack(spacing: 10) {
                Image("back_icon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 15)
                Text("My lists")
                    .font(.wishies(.bold, 15, relativeTo: .subheadline))
            }
            .foregroundStyle(Color.darkGrey)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to my lists")
    }

    private var header: some View {
        HStack(spacing: 14) {
            ProfileAvatar(avatarUrl: user.avatarUrl, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(user.getFullName().isEmpty ? "-" : user.getFullName())
                    .font(.wishiesDisplay(.extraBold, 22, relativeTo: .title3))
                    .foregroundStyle(Color.obInk)
                    .lineLimit(2)
                if !user.email.isEmpty {
                    Text(user.email)
                        .font(.wishies(.medium, 13, relativeTo: .footnote))
                        .foregroundStyle(Color.darkGrey)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
    }

    private var logOutButton: some View {
        Button(action: onLogOut) {
            Text("Log out")
                .font(.wishies(.bold, 16, relativeTo: .body))
                .foregroundStyle(Color.obError)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.obError.opacity(0.35), lineWidth: 1.5)
                }
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func hint(for section: ProfileSection) -> String? {
        switch section {
        case .interests: ProfileLayout.interestsHint(count: ProfileLayout.interestItems(for: user.interests).count)
        case .personalInfo, .archived: nil
        }
    }
}

private struct ProfileSidebarRow: View {
    let title: String
    let hint: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title)
                    .font(.wishies(.bold, 16, relativeTo: .body))
                    .foregroundStyle(Color.obInk)
                Spacer(minLength: 8)
                if let hint {
                    Text(hint)
                        .font(.wishies(.medium, 13, relativeTo: .footnote))
                        .foregroundStyle(Color.darkGrey)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background {
                RoundedRectangle(cornerRadius: 16)
                    .fill(isSelected ? Color.wishieWhite : Color.clear)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The user's photo, or the placeholder figure when there is none.
struct ProfileAvatar: View {
    let avatarUrl: String?
    let size: CGFloat

    var body: some View {
        if let avatarUrl, !avatarUrl.isEmpty {
            WishieWebImage(url: avatarUrl)
                .frame(width: size, height: size)
                .clipShape(Circle())
                .accessibilityHidden(true)
        } else {
            Circle()
                .fill(Color.lightYellow)
                .frame(width: size, height: size)
                .overlay {
                    Image("user")
                        .resizable()
                        .scaledToFit()
                        .frame(width: size / 2)
                }
                .accessibilityHidden(true)
        }
    }
}

#Preview(traits: .fixedLayout(width: 340, height: 834)) {
    var user = UserModel()
    user.firstName = "Khang"
    user.lastName = "Nguyen"
    user.email = "you@example.com"
    user.interests = ["gaming", "music", "photography"]
    return ProfileSidebar(user: user, selection: .personalInfo, onSelect: { _ in }, onBack: {}, onLogOut: {})
}
