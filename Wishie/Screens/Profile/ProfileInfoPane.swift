//
//  ProfileInfoPane.swift
//  Wishie
//

import SwiftUI

/// The Personal info section beside the profile sidebar: the details and the picked interests.
struct ProfileInfoPane: View {
    let user: UserModel
    let errorMessage: String
    let onEdit: () -> Void
    let onEditInterests: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header

                if !errorMessage.isEmpty {
                    Text(errorMessage)
                        .font(.wishies(.regular, 15, relativeTo: .subheadline))
                        .foregroundStyle(Color.obError)
                }

                detailsCard
                interests
            }
            .padding(.vertical, 36)
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        HStack {
            Text("Profile")
                .font(.wishiesDisplay(.extraBold, 34, relativeTo: .largeTitle))
                .foregroundStyle(Color.obInk)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: onEdit) {
                Text("Edit")
                    .font(.wishies(.bold, 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.wishieWhite)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Color.obInk))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit profile")
        }
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            ProfileDetailRow(label: "Full name", value: user.getFullName())
            ProfileDetailRow(label: "Date of birth", value: user.dateOfBirth?.toShortDateString() ?? "")
            ProfileDetailRow(label: "Email", value: user.email)
            ProfileDetailRow(label: "Phone", value: user.phone, showsDivider: false)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 24).fill(Color.wishieWhite))
    }

    private var interests: some View {
        let items = ProfileLayout.interestItems(for: user.interests)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Interests")
                    .font(.wishies(.bold, 17, relativeTo: .headline))
                    .foregroundStyle(Color.obInk)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Change", action: onEditInterests)
                    .font(.wishies(.bold, 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.obInk)
                    .underline()
                    .frame(minWidth: 44, minHeight: 44)
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change interests")
            }

            if items.isEmpty {
                Text("No interests picked yet. They help Wishie suggest better gifts.")
                    .font(.wishies(.regular, 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.darkGrey)
            } else {
                WishieFlowLayout(spacing: 10) {
                    ForEach(items) { item in
                        Text(item.name)
                            .font(.wishies(.bold, 15, relativeTo: .subheadline))
                            .foregroundStyle(Color.obInk)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                            .frame(minHeight: 44)
                            .background {
                                Capsule()
                                    .fill(Color.wishieWhite)
                                    .overlay(Capsule().strokeBorder(Color.lightYellow, lineWidth: 1.5))
                            }
                    }
                }
            }
        }
    }
}

private struct ProfileDetailRow: View {
    let label: String
    let value: String
    var showsDivider = true

    var body: some View {
        HStack(spacing: 16) {
            Text(label)
                .font(.wishies(.medium, 15, relativeTo: .subheadline))
                .foregroundStyle(Color.darkGrey)
            Spacer(minLength: 8)
            Text(value.isEmpty ? "-" : value)
                .font(.wishies(.bold, 16, relativeTo: .body))
                .foregroundStyle(Color.obInk)
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if showsDivider {
                Rectangle()
                    .fill(Color.obInk.opacity(0.06))
                    .frame(height: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview(traits: .fixedLayout(width: 560, height: 834)) {
    var user = UserModel()
    user.firstName = "Khang"
    user.lastName = "Nguyen"
    user.email = "you@example.com"
    user.interests = ["gaming", "music", "photography", "cooking_baking"]
    return ProfileInfoPane(user: user, errorMessage: "", onEdit: {}, onEditInterests: {})
        .padding(.horizontal, 40)
        .background(Color.lightYellow1)
}
