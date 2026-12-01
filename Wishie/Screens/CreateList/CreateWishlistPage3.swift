//
//  CreateWishlistPage3.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 15/12/25.
//

import SwiftUI

struct CreateWishlistPage3: View {
    @EnvironmentObject private var createWishlistViewModel: CreateWishlistViewModel

    var body: some View {
        ThemeColorPicker(selection: $createWishlistViewModel.selectedTheme)
    }
}
