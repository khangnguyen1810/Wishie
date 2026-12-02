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
    @StateObject private var createWishlistViewModel: CreateWishlistViewModel
    @Binding var path: NavigationPath
    @State private var errorMessage: String = ""
    @State private var showError: Bool = false
    @State private var creating: Bool = false
    @State private var giftSheet: CreateGiftSheet?
    @State private var isConfirmingDiscard: Bool = false

    // Two inits rather than a default argument: default-argument expressions are evaluated
    // outside the main actor, where the view model can't be created.
    @MainActor
    init(path: Binding<NavigationPath>) {
        self.init(path: path, viewModel: CreateWishlistViewModel())
    }

    /// Previews pass a filled-in view model; `StateObject` still creates it only once.
    @MainActor
    init(path: Binding<NavigationPath>, viewModel: @autoclosure @escaping () -> CreateWishlistViewModel) {
        self._path = path
        self._createWishlistViewModel = StateObject(wrappedValue: viewModel())
    }

    private var step: CreateWishlistStep { createWishlistViewModel.step }

    var body: some View {
        VStack(spacing: 0) {
            CreateStepHeader(step: step, onBack: goBack)
            ZStack {
                CreateStepScaffold(
                    headline: step.headline,
                    subtitle: step.subtitle(hasItems: !createWishlistViewModel.items.isEmpty),
                    container: step == .gifts ? .list : .scroll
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
        .sheet(item: $giftSheet, content: giftSheetContent)
        .showFullScreenDialog($creating)
        .showDialogIfNeeded($showError, title: "Couldn't create wishlist", message: errorMessage)
        .showDialogIfNeeded(
            $isConfirmingDiscard,
            title: "Discard this wishlist?",
            message: "The gifts you added will be lost.",
            showCancel: true,
            onOk: { dismiss() }
        )
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .basics:
            CreateBasicsStep()
        case .gifts:
            CreateGiftsStep(sheet: $giftSheet)
        case .vibe:
            CreateVibeStep()
        }
    }

    @ViewBuilder
    private func giftSheetContent(_ sheet: CreateGiftSheet) -> some View {
        switch sheet {
        case .pasteLink:
            PasteLinkSheet()
                .environmentObject(createWishlistViewModel)
                .presentationDetents([.large])
        case .editor(let item, let isNew):
            ItemEditorSheet(
                item: item,
                isNew: isNew,
                theme: createWishlistViewModel.selectedTheme,
                onSave: { createWishlistViewModel.saveGift($0) },
                onDelete: { createWishlistViewModel.deleteGift(itemId: item.id) }
            )
        case .suggestions:
            GiftSuggestionsSheet(
                existingItemNames: GiftSuggestionInputBuilder.existingItemNames(from: createWishlistViewModel.items)
            ) { item in
                createWishlistViewModel.saveGift(item)
            }
            .presentationDetents([.large])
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

    // Slides like a pager: Next brings the step in from the right, Back from the left.
    // Reduce Motion keeps only the cross-fade.
    private var stepTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return AnyTransition(CreateStepSlideTransition(viewModel: createWishlistViewModel))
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
        let action = withAnimation(stepAnimation) {
            createWishlistViewModel.goBack()
        }
        switch action {
        case .movedBack: break
        case .dismiss: dismiss()
        case .confirmDiscard: isConfirmingDiscard = true
        }
    }

    private func create() {
        Task {
            creating = true
            do {
                let wishlist = try await createWishlistViewModel.saveItem()
                creating = false
                path.append(Route.createSuccess(wishlist: createWishlistViewModel.successWishlist(from: wishlist)))
            } catch {
                creating = false
                errorMessage = (error as? WishieError)?.errorDescription ?? error.localizedDescription
                showError = true
            }
        }
    }
}

extension CreateWishlistStepDirection {
    /// The edge the new step slides in from: Next brings it from the right, Back from the left.
    var insertionEdge: HorizontalEdge {
        self == .forward ? .trailing : .leading
    }

    /// The edge the old step leaves through, opposite to where the new one comes from.
    var removalEdge: HorizontalEdge {
        self == .forward ? .leading : .trailing
    }
}

/// Pager slide between create steps.
///
/// It reads the direction from the view model each time a phase is applied instead of capturing
/// it: SwiftUI animates a removed step with the transition from that step's last render, which
/// still holds the previous direction, so a captured value would send the old step the wrong way.
private struct CreateStepSlideTransition: Transition {
    let viewModel: CreateWishlistViewModel

    func body(content: Content, phase: TransitionPhase) -> some View {
        let offsetSign = Self.offsetSign(phase: phase, direction: viewModel.stepDirection)
        return content
            .opacity(phase.isIdentity ? 1 : 0)
            .visualEffect { effect, proxy in
                effect.offset(x: offsetSign * proxy.size.width)
            }
    }

    private static func offsetSign(phase: TransitionPhase, direction: CreateWishlistStepDirection) -> CGFloat {
        let edge: HorizontalEdge
        switch phase {
        case .identity: return 0
        case .willAppear: edge = direction.insertionEdge
        case .didDisappear: edge = direction.removalEdge
        }
        return edge == .trailing ? 1 : -1
    }
}

#Preview {
    NavigationStack {
        CreateWishListScreen(path: .constant(NavigationPath()))
    }
}
