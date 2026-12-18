//
//  CreateWishlistSuccessScreen.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 30/12/25.
//

import SwiftUI
import DotLottie

/// "It's live!": the new list's Home card drops in and lands tilted like a sticker.
struct CreateWishlistSuccessScreen: View {
    @Binding var path: [Route]
    let wishlist: WishlistModel
    var onBackToHome: (String) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasLanded = false

    private var currentUserId: String? {
        UserDefaults.standard.string(forKey: WishieConstants.userIdKey)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                CircleIconButton(systemImage: "xmark", accessibilityLabel: "Close", action: backToHome)
            }
            .frame(height: 52)
            .padding(.horizontal, 20)

            ScrollView {
                VStack(spacing: 30) {
                    card
                    VStack(spacing: 8) {
                        Text("It's live!")
                            .font(.wishiesDisplay(.extraBold, 34))
                            .foregroundStyle(Color.obInk)
                            .accessibilityAddTraits(.isHeader)
                        Text("Share it so friends can start picking.")
                            .font(.wishies(.medium, 15))
                            .foregroundStyle(HomePalette.mutedText)
                    }
                    .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CreateBottomDock {
                    VStack(spacing: 4) {
                        WishiePrimaryButton(title: "Share with friends", systemImage: "qrcode") {
                            path.append(Route.qrCodeScreen(wishlistId: wishlist.id))
                        }
                        Button(action: backToHome) {
                            Text("Back to Home")
                                .font(.wishies(.bold, 15))
                                .foregroundStyle(Color.obInk)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .background(Color.obScreenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.6)) {
                hasLanded = true
            }
        }
    }

    private var card: some View {
        HomeFeaturedCard(
            wishlist: wishlist,
            owner: UserModel(),
            isOwnList: true,
            currentUserId: currentUserId
        )
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your new wishlist, \(wishlist.name)")
        // The one tilted card of the flow: the sticker lands at +3°.
        .rotationEffect(.degrees(hasLanded ? 3 : (reduceMotion ? 3 : -4)))
        .offset(y: hasLanded || reduceMotion ? 0 : -420)
        .opacity(hasLanded ? 1 : 0)
        .background {
            // Celebration behind the card, played once.
            DotLottieAnimation(fileName: "Done", config: AnimationConfig(autoplay: true, loop: false))
                .view()
                .frame(width: 260, height: 260)
                .opacity(0.9)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func backToHome() {
        path.removeAll()
        onBackToHome(wishlist.id)
    }
}

#Preview {
    NavigationStack {
        CreateWishlistSuccessScreen(
            path: .constant([]),
            wishlist: WishlistModel(
                name: "Khang's farewell",
                dueDate: Calendar.current.date(byAdding: .day, value: 24, to: Date()) ?? Date(),
                items: [WishlistItem(name: "Nintendo Switch 2", isMostDesired: true), WishlistItem(name: "Kindle")],
                themeColor: "mint",
                userCreateId: "u1"
            )
        )
    }
}
