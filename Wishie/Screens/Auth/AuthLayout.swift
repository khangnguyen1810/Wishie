//
//  AuthLayout.swift
//  Wishie
//

import SwiftUI

/// How the auth screens arrange themselves for the width they are given.
enum AuthLayoutMode: Equatable, Sendable {
    /// Full-width, single column: iPhones and narrow iPad windows.
    case phone
    /// A centered, width-capped column.
    case column
    /// Brand panel beside the form.
    case split
}

/// Width thresholds and sizes shared by the auth screens. Decided from the width the screen is
/// actually given (not the device idiom) so Split View and Stage Manager resizing just work.
enum AuthLayout {
    static let columnMinWidth: CGFloat = 600
    static let splitMinWidth: CGFloat = 1000
    /// Keeps forms and buttons at a comfortable reading width on large screens.
    static let contentMaxWidth: CGFloat = 420
    /// Fan card width on iPad, larger than the phone default so the fan fills the bigger canvas.
    static let padFanCardWidth: CGFloat = 300

    static func mode(for width: CGFloat) -> AuthLayoutMode {
        if width >= splitMinWidth { return .split }
        if width >= columnMinWidth { return .column }
        return .phone
    }
}

extension EnvironmentValues {
    @Entry var authLayoutMode: AuthLayoutMode = .phone
}
