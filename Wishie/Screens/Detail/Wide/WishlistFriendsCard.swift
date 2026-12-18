//
//  WishlistFriendsCard.swift
//  Wishie
//

import SwiftUI

/// The "friends joined" card next to the top pick on iPad.
struct WishlistFriendsCard: View {
    let summary: WishlistDetailSummary
    let theme: GradientTheme

    private static let maxCircles = 3

    /// Initials of the friends that get a circle. A friend without a first name would draw
    /// a blank circle, so they are left out here and counted in "+N" instead.
    private var shownInitials: [String] {
        let initials = summary.friends.compactMap { friend -> String? in
            let name = friend.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? nil : String(name.prefix(1)).uppercased()
        }
        return Array(initials.prefix(Self.maxCircles))
    }

    /// Friends without a loaded profile or a name still count, so derive N from the total.
    private var overflowCount: Int {
        max(summary.friendCount - shownInitials.count, 0)
    }

    var body: some View {
        HStack(spacing: 14) {
            leading
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.friendsTitle)
                    .font(.wishies(.bold, 14))
                    .foregroundStyle(Color.obInk)
                Text(summary.friendsSubtitle)
                    .font(.wishies(.medium, 14))
                    .foregroundStyle(Color.darkGrey)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22).fill(Color.white))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.friendsTitle), \(summary.friendsSubtitle)")
    }

    @ViewBuilder
    private var leading: some View {
        if summary.friendCount == 0 {
            Image("gift_img")
                .resizable()
                .scaledToFit()
                .frame(width: 40, height: 40)
        } else {
            HStack(spacing: -10) {
                ForEach(Array(shownInitials.enumerated()), id: \.offset) { _, initial in
                    circle(text: initial)
                }
                if overflowCount > 0 {
                    circle(text: "+\(overflowCount)")
                }
            }
        }
    }

    private func circle(text: String) -> some View {
        Text(text)
            .font(.wishies(.bold, 14))
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(Circle().fill(Color(hex: theme.secondary)))
            .overlay(Circle().stroke(Color.white, lineWidth: 2))
    }
}

#Preview("Friends") {
    func summary(friends: [String], extraWithoutProfile: Int = 0, asMember: Bool = false) -> WishlistDetailSummary {
        var members: [String: WishlistRole] = ["owner": .owner]
        var profiles: [String: UserModel] = [:]
        for (index, name) in friends.enumerated() {
            let id = "friend\(index)"
            members[id] = .member
            profiles[id] = UserModel(dictionary: ["firstName": name])
        }
        for index in 0..<extraWithoutProfile { members["ghost\(index)"] = .member }
        if asMember { members["me"] = .member }
        let wishlist = WishlistModel(
            name: "Birthday",
            items: [WishlistItem(name: "Book", isPicked: true), WishlistItem(name: "Mug")],
            userCreateId: "owner",
            members: members,
            memberProfiles: profiles
        )
        return WishlistDetailSummary(wishlist: wishlist, ownerName: "Anna", currentUserId: asMember ? "me" : "owner")
    }
    return VStack(spacing: 12) {
        WishlistFriendsCard(summary: summary(friends: []), theme: .coral)
        WishlistFriendsCard(summary: summary(friends: [], asMember: true), theme: .coral)
        WishlistFriendsCard(summary: summary(friends: ["Mia"]), theme: .coral)
        WishlistFriendsCard(summary: summary(friends: ["Mia", "Leo"]), theme: .coral)
        WishlistFriendsCard(summary: summary(friends: ["Mia", " "]), theme: .coral)
        WishlistFriendsCard(summary: summary(friends: ["Mia", "Leo", "Zoe", "Ben"], extraWithoutProfile: 1), theme: .coral)
    }
    .padding()
    .background(Color.obScreenBg)
}
