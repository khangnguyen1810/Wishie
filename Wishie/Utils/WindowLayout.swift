//
//  WindowLayout.swift
//  Wishie
//

import SwiftUI

/// How a screen arranges itself for the width it is given.
enum WindowLayoutMode: Equatable, Sendable {
    /// Full-width, single column: iPhones and narrow iPad windows.
    case phone
    /// A centered, width-capped column.
    case column
    /// Two panes side by side (brand panel, or sidebar plus detail).
    case split
}

/// Width thresholds shared by every adaptive screen. Decided from the width the screen is
/// actually given (not the device idiom) so Split View and Stage Manager resizing just work.
enum WindowLayout {
    static let columnMinWidth: CGFloat = 600
    static let splitMinWidth: CGFloat = 1000

    static func mode(for width: CGFloat) -> WindowLayoutMode {
        if width >= splitMinWidth { return .split }
        if width >= columnMinWidth { return .column }
        return .phone
    }
}

extension EnvironmentValues {
    @Entry var windowLayoutMode: WindowLayoutMode = .phone
}

extension View {
    /// In a resizable iPadOS window the system draws its controls over the top leading corner.
    @ViewBuilder
    func clearingWindowControls() -> some View {
        if #available(iOS 26.0, *) {
            containerCornerOffset(.leading, sizeToFit: true)
        } else {
            self
        }
    }
}
