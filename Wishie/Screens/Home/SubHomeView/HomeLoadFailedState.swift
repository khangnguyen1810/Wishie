//
//  HomeLoadFailedState.swift
//  Wishie
//

import SwiftUI

/// Shown when Home has never managed to load the wishlists. Showing the empty state here would
/// tell the user they have no wishlists, which we don't know.
struct HomeLoadFailedState: View {
    var onRetry: () -> Void
    var onRefresh: () async -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.wishiesSymbol(34, weight: .semibold))
                    .foregroundStyle(HomePalette.accent)
                    .accessibilityHidden(true)
                    .padding(.bottom, 8)
                Text("We couldn't load your wishlists")
                    .font(.wishiesDisplay(.extraBold, 24))
                    .foregroundStyle(Color.obInk)
                    .accessibilityAddTraits(.isHeader)
                Text("Check your connection, then try again.")
                    .font(.wishies(.regular, 15))
                    .foregroundStyle(HomePalette.bodyText)
                    .lineSpacing(4)

                WishiePrimaryButton(
                    title: "Try again",
                    systemImage: "arrow.clockwise",
                    height: 54,
                    font: .wishies(.bold, 16),
                    action: onRetry
                )
                .padding(.horizontal, 12)
                .padding(.top, 20)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.top, 48)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .refreshable { await onRefresh() }
    }
}

#Preview {
    HomeLoadFailedState(onRetry: {}, onRefresh: {})
        .padding(.horizontal, 16)
        .background(Color.obScreenBg)
}
