//
//  HomeDetailPlaceholder.swift
//  Wishie
//

import SwiftUI

/// The `split` pane when no wishlist is open: blank while the lists load (so the hint can't flash
/// before the first list opens), otherwise a quiet hint to pick one from the sidebar.
struct HomeDetailPlaceholder: View {
    let isLoading: Bool

    var body: some View {
        ZStack {
            Color.obScreenBg.ignoresSafeArea()
            if !isLoading {
                VStack(spacing: 16) {
                    Image("gift_img")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)
                    Text("Pick a wishlist to see it here.")
                        .font(.wishies(.bold, 17))
                        .foregroundStyle(HomePalette.mutedText)
                        .multilineTextAlignment(.center)
                }
                .padding(32)
            }
        }
        .navigationBarBackButtonHidden()
    }
}

#Preview("Nothing open") {
    HomeDetailPlaceholder(isLoading: false)
}

#Preview("Loading") {
    HomeDetailPlaceholder(isLoading: true)
}
