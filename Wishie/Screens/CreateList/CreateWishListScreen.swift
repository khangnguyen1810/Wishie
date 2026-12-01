//
//  CreateWishListScreen.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 13/12/25.
//

import SwiftUI

/// Create wishlist, "Moodboard Steps": Basics → Gifts → Vibe, then the success screen.
struct CreateWishListScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var createWishlistViewModel = CreateWishlistViewModel()
    @Binding var path: NavigationPath
    @State private var errorMessage: String = ""
    @State private var showError: Bool = false
    @State private var creating: Bool = false

    private var step: CreateWishlistStep { createWishlistViewModel.step }

    var body: some View {
        VStack(spacing: 0) {
            CreateStepHeader(step: step, onBack: goBack)
            ZStack {
                CreateStepScaffold(
                    headline: step.headline,
                    subtitle: step.subtitle(hasItems: !createWishlistViewModel.items.isEmpty)
                ) {
                    stepContent
                } dock: {
                    dock
                }
                .id(step)
                .transition(stepTransition)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .background(Color.obScreenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .environmentObject(createWishlistViewModel)
        .showFullScreenDialog($creating)
        .showDialogIfNeeded($showError, title: "Couldn't create wishlist", message: errorMessage)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .basics:
            CreateWishlistPage1()
        case .gifts:
            CreateWishlistPage2()
        case .vibe:
            CreateWishlistPage3()
        }
    }

    @ViewBuilder
    private var dock: some View {
        if step == .gifts && createWishlistViewModel.items.isEmpty {
            Button("Skip, I'll add gifts later", action: goNext)
                .font(.wishies(.bold, 15))
                .foregroundStyle(Color.obInk)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
        } else {
            WishiePrimaryButton(
                title: step.primaryActionTitle,
                isEnabled: createWishlistViewModel.isPrimaryActionEnabled,
                action: step == .vibe ? create : goNext
            )
        }
    }

    // Slides forward/back like a pager; Reduce Motion keeps only the cross-fade.
    private var stepTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        )
    }

    private var stepAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.85)
    }

    private func goNext() {
        withAnimation(stepAnimation) {
            _ = createWishlistViewModel.goToNextStep()
        }
    }

    private func goBack() {
        let didMoveBack = withAnimation(stepAnimation) {
            createWishlistViewModel.goToPreviousStep()
        }
        if !didMoveBack {
            dismiss()
        }
    }

    private func create() {
        Task {
            creating = true
            do {
                let wishlist = try await createWishlistViewModel.saveItem()
                creating = false
                path.append(Route.createSuccess(wishListId: wishlist.id))
            } catch {
                creating = false
                errorMessage = (error as? WishieError)?.errorDescription ?? error.localizedDescription
                showError = true
            }
        }
    }
}

#Preview {
    NavigationStack {
        CreateWishListScreen(path: .constant(NavigationPath()))
    }
}
