//
//  AuthScaffold.swift
//  Wishie
//

import SwiftUI

private struct AuthScrollToFieldKey: EnvironmentKey {
    static let defaultValue: (String) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Scrolls the scaffold so the field with this id sits clear of the keyboard.
    var authScrollToField: (String) -> Void {
        get { self[AuthScrollToFieldKey.self] }
        set { self[AuthScrollToFieldKey.self] = newValue }
    }
}

/// The frame shared by the auth form screens: a yellow stage holding the title, a back button
/// that stays put, a scrolling body, and an optional footer that rides above the keyboard.
/// On iPad the body is a width-capped column, the footer follows it, and in `split` the stage gives
/// way to the brand pane beside it.
struct AuthScaffold<Content: View, Footer: View>: View {
    let screenID: String
    let title: String
    let subtitle: String
    let cardTheme: GradientTheme
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.authLayoutMode) private var mode

    /// Height of the pane with the keyboard down, so a centered form does not jump when it rises.
    @State private var paneHeight: CGFloat = 0

    /// Width the decorative card is drawn at.
    private let cardWidth: CGFloat = 130
    /// How far the yellow runs past the top edge, so pulling down never shows cream above it.
    private let overscrollCover: CGFloat = 1000

    init(
        screenID: String,
        title: String,
        subtitle: String,
        cardTheme: GradientTheme,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder footer: @escaping () -> Footer
    ) {
        self.screenID = screenID
        self.title = title
        self.subtitle = subtitle
        self.cardTheme = cardTheme
        self.content = content
        self.footer = footer
    }

    private var columnMaxWidth: CGFloat {
        mode == .phone ? .infinity : AuthLayout.contentMaxWidth
    }

    /// The card gives way to the title at accessibility text sizes.
    private var showsCard: Bool {
        !dynamicTypeSize.isAccessibilitySize
    }

    /// Below accessibility sizes the title is drawn one Text per line, pulled together. At
    /// accessibility sizes it is a single Text that wraps, so no line is cut short. Dynamic Type
    /// for the title stops at accessibility1.
    @ViewBuilder
    private var titleView: some View {
        if dynamicTypeSize.isAccessibilitySize {
            Text(spokenTitle)
                .font(.wishiesDisplay(.bold, 32))
                .foregroundStyle(Color("obInk"))
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        } else {
            VStack(alignment: .leading, spacing: -14) {
                ForEach(Array(titleLines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.wishiesDisplay(.bold, 32))
                        .foregroundStyle(Color("obInk"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    private var titleLines: [String] {
        title.components(separatedBy: "\n")
    }

    private var spokenTitle: String {
        titleLines.joined(separator: " ")
    }

    var body: some View {
        ScrollViewReader { proxy in
            scrollingBody
                .environment(\.authScrollToField) { id in
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(id)
                    }
                }
        }
    }

    private var scrollingBody: some View {
        ScrollView {
            VStack(spacing: 0) {
                if mode != .split {
                    stage
                }
                VStack(alignment: .leading, spacing: 18) {
                    if mode == .split {
                        titleBlock
                    }
                    // One call site for every mode: a second one would give the fields a new
                    // identity on rotation and drop the typed text and focus.
                    content()
                    if mode != .phone {
                        footer()
                    }
                }
                .frame(maxWidth: columnMaxWidth, alignment: .leading)
                .padding(.horizontal, 30)
                // In split, the same 68pt the stage uses to clear the back button, on both sides so
                // the column stays centered.
                .padding(.vertical, mode == .split ? 68 : 24)
            }
            .frame(maxWidth: .infinity, minHeight: mode == .split ? paneHeight : nil)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background {
            // Measured inside the modifier that ignores the keyboard, so the keyboard never counts.
            Color.clear
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
                .ignoresSafeArea(.keyboard)
        }
        .background {
            Color("obScreenBg")
                .ignoresSafeArea()
        }
        .onTapGesture {
            hideKeyboard()
        }
        .overlay(alignment: .top) {
            backStrip
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if mode == .phone, Footer.self != EmptyView.self {
                footer()
                    .padding(.horizontal, 30)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity)
                    .background(Color("obScreenBg"))
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    hideKeyboard()
                }
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            titleView
                .accessibilityRepresentation {
                    Text(spokenTitle)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("auth.\(screenID).title")
                }
            Text(subtitle)
                .font(.wishies(.regular, 16))
                .foregroundStyle(Color("obInk").opacity(0.7))
        }
    }

    private var stage: some View {
        titleBlock
            .frame(maxWidth: columnMaxWidth, alignment: .leading)
            .padding(.leading, 30)
            // On iPad the capped block is already clear of the card.
            .padding(.trailing, mode == .phone && showsCard ? 120 : 30)
            .frame(maxWidth: .infinity)
            // 8pt gap, the 44pt back button, 16pt gap.
            .padding(.top, 68)
            .padding(.bottom, 24)
            .background {
                ZStack(alignment: .bottomTrailing) {
                    Color.lightYellow
                    if showsCard {
                        decorativeCard
                    }
                }
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 44, bottomTrailingRadius: 44))
                .padding(.top, -overscrollCover)
            }
    }

    /// One sample wishlist peeking out of the stage's corner, echoing the landing's fan.
    private var decorativeCard: some View {
        SampleWishlistCard(wishlist: .sample(for: cardTheme))
            .scaleEffect(cardWidth / WishlistFanLayout.designCardWidth, anchor: .bottomTrailing)
            .rotationEffect(.degrees(-9))
            // y is 68 so the card's top edge clears the pinned back strip at rest.
            .offset(x: 40, y: 68)
            .dynamicTypeSize(.large)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// A solid strip behind the back button, so scrolled content passes under it. At rest it matches
    /// the stage, or the cream pane in split, and cannot be seen.
    private var backStrip: some View {
        HStack(spacing: 0) {
            backButton
            Spacer(minLength: 0)
        }
        .clearingWindowControls()
        .padding(.leading, 30)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background {
            (mode == .split ? Color("obScreenBg") : Color.lightYellow)
                .ignoresSafeArea(edges: .top)
        }
    }

    private var backButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "arrow.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color("obInk"))
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.white))
                .overlay {
                    // White on cream needs an edge; on yellow it stands out by itself.
                    if mode == .split {
                        Circle().strokeBorder(Color("obInk").opacity(0.14), lineWidth: 1.5)
                    }
                }
        }
        .accessibilityLabel("Back")
        .accessibilityIdentifier("auth.backButton")
    }
}

private extension View {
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

extension AuthScaffold where Footer == EmptyView {
    init(
        screenID: String,
        title: String,
        subtitle: String,
        cardTheme: GradientTheme,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            screenID: screenID,
            title: title,
            subtitle: subtitle,
            cardTheme: cardTheme,
            content: content,
            footer: { EmptyView() }
        )
    }
}

private struct AuthScaffoldPreview: View {
    var body: some View {
        AuthScaffold(
            screenID: "login",
            title: "Welcome back.",
            subtitle: "Log in to see your lists.",
            cardTheme: .coral
        ) {
            WishieTextField("Email", text: .constant(""), kind: .email)
            WishieTextField("Password", text: .constant(""), kind: .password(isNew: false))
        } footer: {
            WishieButton(title: "Log in", enabled: true, filColor: Color("obInk"), titleColor: .white) {}
        }
    }
}

#Preview("Phone") {
    AuthScaffoldPreview()
}

#Preview("Column", traits: .fixedLayout(width: 834, height: 1194)) {
    AuthScaffoldPreview()
        .environment(\.authLayoutMode, .column)
}

#Preview("Split", traits: .fixedLayout(width: 597, height: 834)) {
    AuthScaffoldPreview()
        .environment(\.authLayoutMode, .split)
}
