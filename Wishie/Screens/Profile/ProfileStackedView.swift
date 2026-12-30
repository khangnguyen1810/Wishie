//
//  ProfileStackedView.swift
//  Wishie
//

import SwiftUI

/// The profile on iPhone and iPad portrait: who is signed in, their details, and the screens for their wishes.
struct ProfileStackedView: View {
    let user: UserModel
    let errorMessage: String
    let onBack: () -> Void
    let onEdit: () -> Void
    let onEditInterests: () -> Void
    let onOpenArchived: () -> Void
    let onLogOut: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                HStack {
                    CircleIconButton(systemImage: "arrow.left", accessibilityLabel: "Back", action: onBack)
                    Spacer(minLength: 0)
                }
                .clearingWindowControls()

                VStack(alignment: .leading, spacing: 24) {
                    header

                    if !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(.wishies(.regular, 15, relativeTo: .subheadline))
                            .foregroundStyle(Color.obError)
                    }

                    aboutYou
                    yourWishes
                    logOutButton
                }
                // Keeps labels near their values in iPad portrait.
                .frame(maxWidth: ProfileLayout.contentMaxWidth)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Color.obScreenBg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Header

    private var header: some View {
        // Beside the photo and Edit, large text would cut ordinary names short.
        let layout = dynamicTypeSize >= .xxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            ProfileAvatar(avatarUrl: user.avatarUrl, size: 76)
            VStack(alignment: .leading, spacing: 2) {
                Text(user.getFullName().isEmpty ? "-" : user.getFullName())
                    .font(.wishiesDisplay(.extraBold, 28, relativeTo: .title))
                    .foregroundStyle(Color.obInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                if !user.email.isEmpty {
                    Text(user.email)
                        .font(.wishies(.medium, 14, relativeTo: .footnote))
                        .foregroundStyle(Color.darkGrey)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            editButton
        }
    }

    private var editButton: some View {
        Button(action: onEdit) {
            Text("Edit")
                .font(.wishies(.bold, 15, relativeTo: .subheadline))
                .foregroundStyle(Color.wishieWhite)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(Capsule().fill(Color.obInk))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Edit profile")
    }

    // MARK: Groups

    private var aboutYou: some View {
        ProfileGroup(title: "About you") {
            ProfileValueRow(
                systemImage: "birthday.cake",
                label: "Date of birth",
                value: user.dateOfBirth?.toShortDateString() ?? ""
            )
            ProfileRowDivider()
            ProfileValueRow(systemImage: "phone", label: "Phone", value: user.phone)
        }
    }

    private var yourWishes: some View {
        ProfileGroup(title: "Your wishes") {
            ProfileLinkRow(
                systemImage: "heart",
                title: "Interests",
                detail: ProfileLayout.interestsSummary(for: user.interests, didLoad: errorMessage.isEmpty),
                action: onEditInterests
            )
            ProfileRowDivider()
            ProfileLinkRow(
                systemImage: "archivebox",
                title: "Archived wishlists",
                detail: "Lists you have put away",
                action: onOpenArchived
            )
        }
    }

    private var logOutButton: some View {
        Button(action: onLogOut) {
            Text("Log out")
                .font(.wishies(.bold, 16, relativeTo: .body))
                .foregroundStyle(Color.obError)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(RoundedRectangle(cornerRadius: 22).fill(Color.wishieWhite))
                .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Parts

/// A titled white card of rows.
private struct ProfileGroup<Rows: View>: View {
    let title: String
    @ViewBuilder let rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.wishiesDisplay(.extraBold, 19, relativeTo: .headline))
                .foregroundStyle(Color.obInk)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { rows }
                .background(RoundedRectangle(cornerRadius: 22).fill(Color.wishieWhite))
        }
    }
}

private struct ProfileRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(HomePalette.track)
            .frame(height: 1)
    }
}

private struct ProfileRowIcon: View {
    let systemImage: String
    let theme: GradientTheme
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 34

    var body: some View {
        Image(systemName: systemImage)
            .font(.wishiesSymbol(16, weight: .semibold))
            .foregroundStyle(Color.obInk)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: 11).fill(Color(hex: theme.tile)))
            .accessibilityHidden(true)
    }
}

/// A detail to read. It has no chevron, because tapping it does nothing.
private struct ProfileValueRow: View {
    let systemImage: String
    let label: String
    let value: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        HStack(spacing: 12) {
            ProfileRowIcon(systemImage: systemImage, theme: .gold)
            layout {
                Text(label)
                    .font(.wishies(.medium, 16, relativeTo: .body))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(value.isEmpty ? "-" : value)
                    .font(.wishies(.bold, 16, relativeTo: .body))
            }
            .foregroundStyle(Color.obInk)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .accessibilityElement(children: .combine)
    }
}

/// A row that opens another screen.
private struct ProfileLinkRow: View {
    let systemImage: String
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ProfileRowIcon(systemImage: systemImage, theme: .coral)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.wishies(.bold, 16, relativeTo: .body))
                        .foregroundStyle(Color.obInk)
                    Text(detail)
                        .font(.wishies(.medium, 13, relativeTo: .footnote))
                        .foregroundStyle(Color.darkGrey)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.wishiesSymbol(14, weight: .semibold))
                    .foregroundStyle(Color.darkGrey)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    var user = UserModel()
    user.firstName = "Linh"
    user.lastName = "Tran"
    user.email = "linh.tran@example.com"
    user.phone = "090 555 0123"
    user.dateOfBirth = Calendar.current.date(from: DateComponents(year: 1998, month: 3, day: 14))
    user.interests = ["reading", "photography", "traveling", "cooking_baking"]
    return ProfileStackedView(
        user: user,
        errorMessage: "",
        onBack: {},
        onEdit: {},
        onEditInterests: {},
        onOpenArchived: {},
        onLogOut: {}
    )
}
