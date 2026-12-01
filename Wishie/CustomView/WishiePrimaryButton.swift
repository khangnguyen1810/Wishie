//
//  WishiePrimaryButton.swift
//  Wishie
//

import SwiftUI

/// The dark capsule call to action of the "Warm Refined" screens (Home empty state, Create flow).
/// Disabled, it turns into a pale track so it reads as "not yet" rather than as a faded dark button.
struct WishiePrimaryButton: View {
    let title: String
    var systemImage: String?
    var isEnabled: Bool = true
    var height: CGFloat = 56
    var font: Font = .wishies(.bold, 17)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.wishiesSymbol(17, weight: .bold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isEnabled ? Color.obScreenBg : HomePalette.placeholderIcon)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Capsule().fill(isEnabled ? Color.obInk : HomePalette.track))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .animation(.easeOut(duration: 0.2), value: isEnabled)
    }
}

#Preview {
    VStack(spacing: 16) {
        WishiePrimaryButton(title: "Next: add gifts") {}
        WishiePrimaryButton(title: "Create wishlist", systemImage: "plus") {}
        WishiePrimaryButton(title: "Next: add gifts", isEnabled: false) {}
    }
    .padding(20)
    .background(Color.obScreenBg)
}
