//
//  WishieCustomFont.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 5/10/25.
//

import Foundation
import SwiftUI
enum WishieFont: String {
    case regular = "Nunito-Regular"
    case medium = "Nunito-Medium"
    case bold = "Nunito-Bold"
    case light = "Nunito-Light"
    case italic = "Nunito-Italic"
}

extension Font {
    static func wishies(_ weight: WishieFont, _ size: CGFloat) -> Font {
        return .custom(weight.rawValue, size: size)
    }

    /// Same font, scaling with Dynamic Type like `style` instead of the default `.body`.
    static func wishies(_ weight: WishieFont, _ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom(weight.rawValue, size: size, relativeTo: style)
    }

    /// For SF Symbols: a custom font scales with Dynamic Type like the text next to it, where
    /// `.system(size:)` stays fixed. `weight` sets the symbol's stroke weight.
    static func wishiesSymbol(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom(WishieFont.regular.rawValue, size: size).weight(weight)
    }
}

enum WishieDisplayFont: String {
    case semiBold = "Baloo2-SemiBold"
    case bold = "Baloo2-Bold"
    case extraBold = "Baloo2-ExtraBold"
}

extension Font {
    static func wishiesDisplay(_ weight: WishieDisplayFont, _ size: CGFloat) -> Font {
        return .custom(weight.rawValue, size: size)
    }

    /// Same font, scaling with Dynamic Type like `style` instead of the default `.body`.
    static func wishiesDisplay(_ weight: WishieDisplayFont, _ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        .custom(weight.rawValue, size: size, relativeTo: style)
    }
}
