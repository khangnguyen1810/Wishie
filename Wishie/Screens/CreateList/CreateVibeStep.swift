//
//  CreateVibeStep.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 15/12/25.
//

import SwiftUI

/// Step 3: the exact Home card the list will get, upright, above the theme swatches.
struct CreateVibeStep: View {
    @EnvironmentObject private var viewModel: CreateWishlistViewModel

    private var currentUserId: String {
        UserDefaults.standard.string(forKey: WishieConstants.userIdKey) ?? ""
    }

    var body: some View {
        VStack(spacing: 22) {
            HomeFeaturedCard(
                wishlist: viewModel.draftWishlist(userId: currentUserId),
                owner: UserModel(),
                isOwnList: true,
                currentUserId: currentUserId,
                isDraft: true
            )
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: viewModel.selectedTheme)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(viewModel.previewAccessibilityLabel)

            ThemeColorPicker(selection: $viewModel.selectedTheme)
        }
    }
}

#Preview {
    let viewModel = CreateWishlistViewModel()
    viewModel.name = "Khang's farewell"
    viewModel.selectedTheme = .mint
    viewModel.items = [WishlistItem(name: "Nintendo Switch 2", isMostDesired: true), WishlistItem(name: "Kindle")]
    return ScrollView {
        CreateVibeStep().padding(20)
    }
    .background(Color.obScreenBg)
    .environmentObject(viewModel)
}
