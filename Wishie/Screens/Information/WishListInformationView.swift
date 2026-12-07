//
//  WishListInformationView.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 28/1/26.
//

import SwiftUI

/// Join preview after scanning a wishlist QR ("Friendly Invite"): who invited you, the list, its
/// numbers, and one Join action. See `docs/superpowers/specs/2026-12-04-wishlist-join-preview-friendly-invite-design.md`.
struct WishListInformationView: View {
    @Binding var path: NavigationPath
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var viewModel: WishListInformationViewModel
    @State private var hasAppeared = false

    /// Everything shown here comes from the scanned join code's preview response — the screen
    /// deliberately does not re-fetch, because the caller is not a member yet and the full
    /// wishlist endpoint would reject them.
    init(preview: WishlistJoinPreview, path: Binding<NavigationPath>) {
        self.init(path: path, viewModel: WishListInformationViewModel(preview: preview))
    }

    init(path: Binding<NavigationPath>, viewModel: @autoclosure @escaping () -> WishListInformationViewModel) {
        self._path = path
        self._viewModel = StateObject(wrappedValue: viewModel())
    }

    private var theme: GradientTheme { viewModel.preview.theme }

    var body: some View {
        VStack(spacing: 0) {
            navRow
            ScrollView {
                VStack(spacing: 0) {
                    JoinInviteHero(
                        theme: theme,
                        ownerInitial: viewModel.ownerInitial,
                        headline: viewModel.inviteHeadline,
                        subtitle: viewModel.inviteSubtitle,
                        accessibilityLabel: viewModel.heroAccessibilityLabel,
                        hasAppeared: hasAppeared
                    )
                    JoinPreviewCard(
                        theme: theme,
                        name: viewModel.preview.name,
                        ownerName: viewModel.ownerName,
                        ownerLine: viewModel.ownerLine,
                        filledTileCount: viewModel.filledMosaicTileCount,
                        accessibilityLabel: viewModel.cardAccessibilityLabel
                    )
                    .opacity(hasAppeared ? 1 : 0)
                    .offset(y: hasAppeared ? 0 : 8)
                    JoinStatTiles(gifts: viewModel.giftStat, countdown: viewModel.countdownStat, dueDate: viewModel.dueDateStat)
                        .padding(.top, 14)
                    if let description = viewModel.descriptionText {
                        JoinDescriptionBlock(text: description)
                            .padding(.top, 14)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CreateBottomDock {
                    WishiePrimaryButton(title: "Join wishlist", isEnabled: !viewModel.isLoading) {
                        Task { await viewModel.join() }
                    }
                }
            }
        }
        .background(Color.obScreenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: appear)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { viewModel.refreshDates() }
        }
        // Covers the screen staying open in the foreground past midnight.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            viewModel.refreshDates()
        }
        .showFullScreenDialog($viewModel.isLoading)
        .showDialogIfNeeded($viewModel.joinFailed, title: "Can not join", message: viewModel.joinErrorMessage)
        .onChange(of: viewModel.joinedWishlistId) { _, wishlistId in
            guard let wishlistId else { return }
            path.append(
                Route.wishListDetailScreen(
                    wishlistId: wishlistId,
                    isFromInfo: true
                )
            )
        }
    }

    private var navRow: some View {
        HStack {
            CircleIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") { dismiss() }
            Spacer()
        }
        .frame(height: 52)
        .padding(.horizontal, 20)
    }

    private func appear() {
        viewModel.refreshDates()
        guard !hasAppeared else { return }
        guard !reduceMotion else {
            hasAppeared = true
            return
        }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
            hasAppeared = true
        }
    }
}

#Preview("With owner") {
    NavigationStack {
        WishListInformationView(
            preview: WishlistJoinPreview(
                code: "ABC123",
                id: "136D375B-7015-4C9A-97BE-830C5C46F24A",
                name: "Test new home screen",
                description: "A few things I'd love this year. Anything cosy for the new flat, books, or a good board game.",
                dueDate: Calendar.current.date(byAdding: .day, value: 52, to: Date()) ?? Date(),
                themeColor: "mint",
                itemCount: 5,
                ownerName: "Khang Nguyễn"
            ),
            path: .constant(NavigationPath())
        )
    }
}

#Preview("Without owner") {
    NavigationStack {
        WishListInformationView(
            preview: WishlistJoinPreview(
                code: "ABC123",
                id: "136D375B-7015-4C9A-97BE-830C5C46F24A",
                name: "Birthday wishlist",
                description: "",
                dueDate: Calendar.current.date(byAdding: .day, value: -3, to: Date()) ?? Date(),
                themeColor: nil,
                itemCount: 1,
                ownerName: nil
            ),
            path: .constant(NavigationPath())
        )
    }
}
