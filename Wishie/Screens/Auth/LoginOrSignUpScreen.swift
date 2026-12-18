//
//  LoginOrSignUpScreen.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 7/10/25.
//

import SwiftUI

struct LoginOrSignUpScreen: View {
    @State private var path = NavigationPath()
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.splashPhase) private var splashPhase

    /// Content rises in with a blur once the splash starts collapsing into the logo, like Welcome.
    private var contentRevealed: Bool { splashPhase != .covering }

    var body: some View {
        // A reader rather than measured state: the width is right in the first layout pass, so the
        // splash is told the logo's real position.
        GeometryReader { proxy in
            let mode = WindowLayout.mode(for: proxy.size.width)
            HStack(spacing: 0) {
                if mode == .split {
                    AuthBrandPane()
                        .frame(width: proxy.size.width / 2)
                }
                // One call site for every mode: a second one would give the stack a new identity on
                // rotation and drop the pushed screen with everything typed in it.
                NavigationStack(path: $path) {
                    landing(mode: mode, height: proxy.size.height)
                        .background {
                            Color("obScreenBg")
                                .ignoresSafeArea()
                        }
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .navigationDestination(for: String.self) { path in
                            switch(path) {
                            case "login":
                                LoginView()
                                    .environmentObject(authViewModel)
                                    .navigationBarBackButtonHidden()
                            case "signup":
                                SignUpView()
                                    .environmentObject(authViewModel)
                                    .navigationBarBackButtonHidden()
                            default:
                                ContentUnavailableView("Login Screen", systemImage: "person.fill")
                            }
                        }
                }
            }
            .environment(\.windowLayoutMode, mode)
        }
    }

    // MARK: Layout per mode

    /// The stack gives the modifiers outside it, navigation included, one stable view to hang on
    /// while the mode swaps what is inside.
    private func landing(mode: WindowLayoutMode, height: CGFloat) -> some View {
        ZStack {
            switch mode {
            case .phone: phoneLanding
            case .column: columnLanding(height: height)
            case .split: splitLanding
            }
        }
    }

    private var phoneLanding: some View {
        VStack(spacing: 0) {
            stage()
            // Spare height on a tall phone is split evenly above and below the copy.
            Spacer(minLength: 24)
                .layoutPriority(-1)
            // Above the stage, so on a short phone with large text the fan shrinks before the copy truncates.
            copy
                .padding(.horizontal, 30)
                .layoutPriority(0.5)
            Spacer(minLength: 16)
                .layoutPriority(-1)
            actions
                .padding(.horizontal, 30)
                .layoutPriority(1)
        }
        .safeAreaPadding(.bottom, 40)
    }

    private func columnLanding(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            stage(maxCardWidth: AuthLayout.padFanCardWidth, maxHeight: height / 2)
            // Equal spacers center the group in what the stage leaves over.
            Spacer(minLength: 24)
                .layoutPriority(-1)
            VStack(alignment: .leading, spacing: 32) {
                copy
                actions
            }
            .frame(maxWidth: AuthLayout.contentMaxWidth)
            // Above the stage, so in a short window the fan shrinks before the copy truncates.
            .layoutPriority(1)
            Spacer(minLength: 24)
                .layoutPriority(-1)
        }
    }

    /// The brand pane already shows the fan and the tagline.
    private var splitLanding: some View {
        VStack(alignment: .leading, spacing: 32) {
            logoRow
            actions
        }
        .frame(maxWidth: AuthLayout.contentMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Pieces

    /// Yellow area holding the fanned sample wishlists. Hugs the fan on a tall phone, where the spare
    /// height goes to the spacer above the actions, and shrinks with it on a short one.
    /// With a `maxHeight` it fills up to that height instead, with the fan centered.
    private func stage(
        maxCardWidth: CGFloat = WishlistFanLayout.maxCardWidth,
        maxHeight: CGFloat? = nil
    ) -> some View {
        WishlistFanView(maxCardWidth: maxCardWidth)
            .padding(.horizontal, 16)
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity, maxHeight: maxHeight)
            .background {
                UnevenRoundedRectangle(bottomLeadingRadius: 44, bottomTrailingRadius: 44)
                    .fill(Color.lightYellow)
                    .ignoresSafeArea(edges: .top)
            }
            .authStageReveal()
    }

    private var copy: some View {
        VStack(alignment: .leading, spacing: 8) {
            logoRow
            AuthTagline(alignment: .leading)
                .blur(radius: contentRevealed ? 0 : 15)
                .opacity(contentRevealed ? 1 : 0)
                .offset(y: contentRevealed ? 0 : 120)
                .animation(.bouncy(duration: 0.6, extraBounce: 0.05).delay(0.1), value: contentRevealed)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var logoRow: some View {
        HStack(spacing: 12) {
            // Same asset the launch screen shows, so the splash morphs straight into it.
            Image("SplashLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
                // The splash flies its own copy of the logo here, so this one stays hidden until it lands.
                .opacity(splashPhase == .done ? 1 : 0)
                .splashLogoTarget()
                .accessibilityHidden(true)
            Text("Wishie")
                .font(.wishiesDisplay(.bold, 26))
                .foregroundStyle(Color("obInk"))
                .opacity(contentRevealed ? 1 : 0)
                .offset(x: contentRevealed ? 0 : -12)
                .animation(.bouncy(duration: 0.5).delay(0.2), value: contentRevealed)
        }
    }

    private var actions: some View {
        VStack(spacing: 6) {
            WishieButton(
                title: "Login",
                enabled: true,
                filColor: Color("obInk"),
                titleColor: .white
            ) {
                path.append("login")
            }
            .accessibilityIdentifier("auth.loginButton")

            Button {
                path.append("signup")
            } label: {
                Text("Don't have an account? \(Text("Sign up").font(.wishies(.bold, 15)).underline())")
                    .font(.wishies(.regular, 15))
                    .foregroundStyle(Color("obInk"))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("auth.signUpLink")
        }
        .blur(radius: contentRevealed ? 0 : 15)
        .opacity(contentRevealed ? 1 : 0)
        .offset(y: contentRevealed ? 0 : 240)
        .animation(.bouncy(duration: 0.6, extraBounce: 0.05).delay(0.15), value: contentRevealed)
    }
}

#Preview {
    LoginOrSignUpScreen()
        .environmentObject(AuthViewModel())
}
