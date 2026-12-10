//
//  WidgetStateViews.swift
//  WishieWidget
//

import SwiftUI
import WidgetKit

/// No account on this device: cream card that opens the app.
struct SignedOutWidgetView: View {
    let family: WidgetFamily

    var body: some View {
        if family == .accessoryRectangular {
            Text("Sign in to see your wishlists")
                .font(.wishies(.bold, 13))
                .lineLimit(3)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 8) {
                Image("SplashLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(height: family == .systemSmall ? 44 : 72)
                    .accessibilityHidden(true)
                Text("Sign in to see your wishlists")
                    .font(.wishies(.bold, 14))
                    .foregroundStyle(Color.obInk)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Signed in but nothing to show: invites the user to make a list.
struct NoListsWidgetView: View {
    let family: WidgetFamily

    var body: some View {
        content
            .widgetURL(WidgetLink.create.url)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Make your first wishlist")
    }

    @ViewBuilder
    private var content: some View {
        if family == .accessoryRectangular {
            Text("Make your first wishlist")
                .font(.wishies(.bold, 13))
                .lineLimit(2)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "gift")
                    .font(.wishiesSymbol(family == .systemSmall ? 30 : 44))
                    .foregroundStyle(Color.obInk)
                    .accessibilityHidden(true)
                Text("Make your first wishlist")
                    .font(.wishiesDisplay(.bold, family == .systemSmall ? 15 : 18))
                    .foregroundStyle(Color.obInk)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
