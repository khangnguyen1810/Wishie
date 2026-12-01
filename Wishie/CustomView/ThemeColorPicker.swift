//
//  ThemeColorPicker.swift
//  Wishie
//

import SwiftUI

extension GradientTheme {
    /// "Mint", shown under the swatches and read by VoiceOver.
    var displayName: String { rawValue.capitalized }
}

/// Round theme swatches. The selected one carries a white check and a double ring
/// (screen-colour gap, then ink); the others sit slightly smaller.
/// At accessibility text sizes the row wraps to two lines.
struct ThemeColorPicker: View {
    @Binding var selectedTheme: GradientTheme?
    var showsName: Bool = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(selectedTheme: Binding<GradientTheme?>, showsName: Bool = true) {
        self._selectedTheme = selectedTheme
        self.showsName = showsName
    }

    /// For callers whose theme is never empty (Create preselects one).
    init(selection: Binding<GradientTheme>, showsName: Bool = true) {
        self._selectedTheme = Binding(
            get: { selection.wrappedValue },
            set: { newValue in
                if let newValue { selection.wrappedValue = newValue }
            }
        )
        self.showsName = showsName
    }

    private static let swatchSize: CGFloat = 52
    /// 52pt swatch + 3pt gap + 3pt ring on each side.
    private static let cellSize: CGFloat = 64

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 3 : GradientTheme.allCases.count
        return Array(repeating: GridItem(.flexible(), spacing: 4), count: count)
    }

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(GradientTheme.allCases, id: \.self) { theme in
                    swatch(theme)
                }
            }
            if showsName, let selectedTheme {
                Text(selectedTheme.displayName)
                    .font(.wishies(.bold, 14))
                    .foregroundStyle(HomePalette.bodyText)
                    .contentTransition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .sensoryFeedback(.selection, trigger: selectedTheme)
    }

    private func swatch(_ theme: GradientTheme) -> some View {
        let isSelected = selectedTheme == theme
        return Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                selectedTheme = theme
            }
        } label: {
            ZStack {
                if isSelected {
                    Circle().fill(Color.obInk)
                    Circle().fill(Color.obScreenBg).padding(3)
                }
                Circle()
                    .fill(Color(hex: theme.primary))
                    .frame(width: Self.swatchSize, height: Self.swatchSize)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.wishiesSymbol(18, weight: .heavy))
                        .foregroundStyle(Color.wishieWhite)
                }
            }
            .frame(width: Self.cellSize, height: Self.cellSize)
            // The swatch is fixed, so the checkmark stops growing before it would overflow it.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .scaleEffect(isSelected ? 1 : 0.92)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.displayName) theme")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    struct Demo: View {
        @State private var theme: GradientTheme = .mint
        var body: some View {
            ThemeColorPicker(selection: $theme)
                .padding(20)
                .background(Color.obScreenBg)
        }
    }
    return Demo()
}
