//
//  HomeEmptyState.swift
//  Wishie
//

import SwiftUI

/// Empty Home tab: a placeholder card in the shape of a real one, then the call to action.
struct HomeEmptyState: View {
    var selectedTab: HomeView.HomeTab
    var action: () -> Void
    var onRefresh: () async -> Void

    private var isMyList: Bool { selectedTab == .myList }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Button(action: action) { WishPlaceholderCard(variant: isMyList ? .myList : .friends) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isMyList ? "Create your first wish" : "Scan a friend's QR code")

                VStack(spacing: 8) {
                    Text(isMyList ? "Start your first wishlist" : "Your friends' wishes land here")
                        .font(.wishiesDisplay(.extraBold, 24))
                        .foregroundStyle(Color.obInk)
                    Text(isMyList
                         ? "Add a few things you'd love, pick the date, then share the QR so friends know what to get you."
                         : "Scan a friend's Wishie QR code to see what they're hoping for, then quietly pick a gift.")
                        .font(.wishies(.regular, 15))
                        .foregroundStyle(HomePalette.bodyText)
                        .lineSpacing(4)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.top, 28)

                WishiePrimaryButton(
                    title: isMyList ? "Create wishlist" : "Scan a friend's QR",
                    systemImage: isMyList ? "plus" : "qrcode",
                    height: 54,
                    font: .wishies(.bold, 16),
                    action: action
                )
                .padding(.horizontal, 12)
                .padding(.top, 20)

                if !isMyList {
                    Text("Already joined one? Pull down to refresh.")
                        .font(.wishies(.regular, 14))
                        .foregroundStyle(HomePalette.mutedText)
                        .padding(.top, 14)
                }
            }
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .refreshable { await onRefresh() }
    }
}
