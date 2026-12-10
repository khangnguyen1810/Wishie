//
//  WidgetPalette.swift
//  WishieWidget
//

import SwiftUI

/// Theme colours of one wishlist, resolved from `GradientTheme` so no view carries a hex value.
struct WidgetPalette {
    let soft: Color
    let tile: Color
    let ink: Color

    /// Captions and secondary lines: `ink` softened, still readable on `soft`.
    var secondaryInk: Color { ink.opacity(0.75) }

    init(themeRawValue: String) {
        let theme = GradientTheme(rawValue: themeRawValue) ?? .coral
        soft = Color(hex: theme.soft)
        tile = Color(hex: theme.tile)
        ink = Color(hex: theme.ink)
    }
}
