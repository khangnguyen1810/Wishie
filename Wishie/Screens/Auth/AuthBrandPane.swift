//
//  AuthBrandPane.swift
//  Wishie
//

import SwiftUI

/// The yellow half shown beside the auth screens in the `split` layout. It sits outside the
/// navigation stack, so it stays still while the form side moves between screens.
struct AuthBrandPane: View {
    var body: some View {
        VStack(spacing: 32) {
            WishlistFanView(maxCardWidth: AuthLayout.padFanCardWidth)
            // Above the fan, so in a short window the fan shrinks before the text is cut off.
            AuthTagline(alignment: .center)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("auth.brand.tagline")
                .layoutPriority(1)
        }
        .padding(.horizontal, 32)
        // Only matters in a short window, where the text would otherwise sit on the edge.
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            UnevenRoundedRectangle(bottomTrailingRadius: 44, topTrailingRadius: 44)
                .fill(Color.lightYellow)
                .ignoresSafeArea(edges: [.top, .bottom, .leading])
        }
        .authStageReveal()
        .background {
            // Shows through the rounded corners, and while the yellow is still fading in.
            Color("obScreenBg")
                .ignoresSafeArea(edges: [.top, .bottom, .leading])
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .ignoresSafeArea(.keyboard)
    }
}

/// What Wishie does, in one headline and one line of copy.
struct AuthTagline: View {
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 8) {
            VStack(alignment: alignment, spacing: -14) {
                Text("Make a list.")
                Text("Share one link.")
            }
            .font(.wishiesDisplay(.bold, 32))
            .foregroundStyle(Color("obInk"))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityElement(children: .combine)
            Text("Friends reserve a gift, so nobody buys the same thing twice.")
                .font(.wishies(.regular, 16))
                .foregroundStyle(Color("obInk").opacity(0.7))
                .lineLimit(3)
                .multilineTextAlignment(alignment == .center ? .center : .leading)
        }
    }
}

private struct AuthStageRevealModifier: ViewModifier {
    @Environment(\.splashPhase) private var splashPhase

    private var revealed: Bool { splashPhase != .covering }

    func body(content: Content) -> some View {
        content
            .opacity(revealed ? 1 : 0)
            .scaleEffect(revealed ? 1 : 0.92, anchor: .top)
            .animation(.bouncy(duration: 0.6, extraBounce: 0.05), value: revealed)
    }
}

extension View {
    /// Entrance of the yellow fan area, timed to the splash collapsing into the logo.
    func authStageReveal() -> some View {
        modifier(AuthStageRevealModifier())
    }
}

#Preview {
    AuthBrandPane()
        .frame(width: 600)
}
