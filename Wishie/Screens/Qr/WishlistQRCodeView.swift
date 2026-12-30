//
//  WishlistQRCodeView.swift
//  Wishie
//
//  Created by Khang Huu Nguyen on 21/1/26.
//

import SwiftUI

/// Shares a wishlist: its QR code on a gift ticket in the list's theme, with the actions below.
struct WishlistQRCodeView: View {
    /// Keeps the ticket and buttons at a comfortable size on iPad.
    private static let contentMaxWidth: CGFloat = 420

    let wishlist: WishlistModel
    @StateObject private var viewModel: WishlistQRCodeViewModel
    @State private var sharedImage: SharedImage?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        wishlist: WishlistModel,
        viewModel: @autoclosure @escaping @MainActor () -> WishlistQRCodeViewModel = WishlistQRCodeViewModel()
    ) {
        self.wishlist = wishlist
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    private var ticket: GiftTicketContent { GiftTicketContent(wishlist: wishlist) }
    private var isReady: Bool { viewModel.qrCode != nil }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CircleIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") { dismiss() }
                Spacer()
            }
            .frame(minHeight: 52)
            .padding(.horizontal, 20)

            // The QR code has to be visible in full first, so where the actions don't fit under it
            // (small phones, large text) they scroll with the ticket instead of covering it.
            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    ticketSection
                    Spacer(minLength: 28).frame(maxHeight: 64)
                    actions
                }
                .modifier(ContentColumn(maxWidth: Self.contentMaxWidth))
                .frame(maxHeight: .infinity)

                ScrollView {
                    VStack(spacing: 32) {
                        ticketSection
                        actions
                    }
                    .modifier(ContentColumn(maxWidth: Self.contentMaxWidth))
                }
                .scrollIndicators(.hidden)
            }
        }
        .background(Color.obScreenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sharedImage) { ShareSheet(items: [$0.image]) }
        .showDialogIfNeeded($viewModel.showError, title: viewModel.errorTitle, message: viewModel.errorMessage)
        .onChange(of: viewModel.confirmation) { _, confirmation in
            switch confirmation {
            case .copied: AccessibilityNotification.Announcement("Link copied").post()
            case .saved: AccessibilityNotification.Announcement("Image saved").post()
            case nil: break
            }
        }
        .task {
            await viewModel.loadQRCode(wishlistId: wishlist.id)
        }
    }

    private var ticketSection: some View {
        VStack(spacing: 22) {
            heading
            GiftTicketView(content: ticket, code: viewModel.qrCode, isLoading: viewModel.isLoading)
        }
    }

    private var heading: some View {
        VStack(spacing: 2) {
            Text("Share your wishlist")
                .font(.wishiesDisplay(.extraBold, 30, relativeTo: .largeTitle))
                .foregroundStyle(Color.obInk)
                .accessibilityAddTraits(.isHeader)
            Text("Friends scan it to pick a gift")
                .font(.wishies(.bold, 15, relativeTo: .subheadline))
                .foregroundStyle(HomePalette.mutedText)
        }
        .multilineTextAlignment(.center)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            WishiePrimaryButton(title: "Share QR code", systemImage: "square.and.arrow.up", isEnabled: isReady) {
                sharedImage = renderTicket().map(SharedImage.init)
            }
            secondaryLayout {
                QRShareSecondaryButton(
                    title: viewModel.confirmation == .copied ? "Copied" : "Copy link",
                    systemImage: viewModel.confirmation == .copied ? "checkmark" : "link",
                    theme: ticket.theme,
                    isEnabled: isReady,
                    action: viewModel.copyLink
                )
                QRShareSecondaryButton(
                    title: viewModel.confirmation == .saved ? "Saved" : "Save image",
                    systemImage: viewModel.confirmation == .saved ? "checkmark" : "arrow.down.to.line",
                    theme: ticket.theme,
                    isEnabled: isReady
                ) {
                    guard let image = renderTicket() else { return }
                    Task { await viewModel.saveImage(image) }
                }
            }
        }
    }

    private var secondaryLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 12))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    private func renderTicket() -> UIImage? {
        viewModel.qrCode.flatMap { GiftTicketImage.render(content: ticket, code: $0) }
    }
}

/// One centred column that stops growing on iPad.
private struct ContentColumn: ViewModifier {
    let maxWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: maxWidth)
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
    }
}

private struct SharedImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// A quieter capsule in the wishlist's theme, next to the dark primary button.
private struct QRShareSecondaryButton: View {
    let title: String
    let systemImage: String
    let theme: GradientTheme
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.wishiesSymbol(15, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.wishies(.bold, 16))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isEnabled ? Color(hex: theme.ink) : HomePalette.placeholderIcon)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(isEnabled ? Color(hex: theme.soft) : HomePalette.track))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .animation(.easeOut(duration: 0.2), value: isEnabled)
    }
}
