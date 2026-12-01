//
//  CreateStepChrome.swift
//  Wishie
//
//  Chrome shared by the three Create steps: the nav row with progress, the scrolling
//  headline + content, and the bottom dock that content always scrolls above.
//

import SwiftUI

// MARK: - Nav row + progress

/// Back/close button, "Step N of 3" and the three progress capsules.
struct CreateStepHeader: View {
    let step: CreateWishlistStep
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                CircleIconButton(
                    systemImage: "chevron.left",
                    accessibilityLabel: step == .basics ? "Close" : "Back",
                    action: onBack
                )
                Spacer()
                Text(step.progressLabel)
                    .font(.wishies(.bold, 13))
                    .foregroundStyle(HomePalette.mutedText)
                    .accessibilityHidden(true)
            }
            .frame(height: 52)

            CreateStepProgress(step: step)
                .padding(.top, 6)
                .padding(.bottom, 18)
        }
        .padding(.horizontal, 20)
    }
}

/// Three equal capsules; done and current steps are coral. Read as one element.
struct CreateStepProgress: View {
    let step: CreateWishlistStep

    var body: some View {
        HStack(spacing: 6) {
            ForEach(CreateWishlistStep.allCases, id: \.self) { item in
                Capsule()
                    .fill(item <= step ? HomePalette.accent : HomePalette.track)
                    .frame(height: 6)
            }
        }
        .animation(.spring(response: 0.35), value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(step.accessibilityProgress)
    }
}

/// 44pt white circle with an ink glyph and a soft shadow: back, close.
struct CircleIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    let action: () -> Void
    /// Grows with the glyph but never below the 44pt tap target.
    @ScaledMetric(relativeTo: .body) private var scaledSize: CGFloat = 44
    private var size: CGFloat { max(44, scaledSize) }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.wishiesSymbol(18, weight: .bold))
                .foregroundStyle(Color.obInk)
                .frame(width: size, height: size)
                .background(Circle().fill(Color.wishieWhite))
                .shadow(color: Color.obInk.opacity(0.08), radius: 6, x: 0, y: 2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Step body

/// Headline, subtitle and the step's content, with `dock` pinned under it. The dock sits in the
/// safe-area inset so the last field or row can always scroll above it.
///
/// `.list` lays the content out as plain list rows instead of a scroll view, so rows can use
/// `.swipeActions` (the Gifts step). Each top-level view of `content` becomes one row.
struct CreateStepScaffold<Content: View, Dock: View>: View {
    enum Container {
        case scroll
        case list
    }

    let headline: String
    let subtitle: String
    var container: Container = .scroll
    @ViewBuilder let content: Content
    @ViewBuilder let dock: Dock

    var body: some View {
        Group {
            switch container {
            case .scroll:
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        content
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
            case .list:
                List {
                    Group {
                        header
                        content
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.defaultMinListRowHeight, 0)
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CreateBottomDock { dock }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(headline)
                .font(.wishiesDisplay(.extraBold, 30))
                .foregroundStyle(Color.obInk)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.wishies(.medium, 15))
                .foregroundStyle(HomePalette.mutedText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 20)
    }
}

/// Bottom dock: screen background with a 24pt fade above it.
struct CreateBottomDock<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.obScreenBg.opacity(0), Color.obScreenBg],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 24)
                    Color.obScreenBg
                }
                .padding(.top, -24)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }
    }
}

#Preview {
    VStack(spacing: 0) {
        CreateStepHeader(step: .gifts) {}
        CreateStepScaffold(headline: "Add gift ideas", subtitle: "Photos and prices help friends pick.") {
            ForEach(0..<12, id: \.self) { index in
                RoundedRectangle(cornerRadius: 20).fill(Color.wishieWhite).frame(height: 84)
                    .overlay(Text("Row \(index)").font(.wishies(.bold, 15)))
                    .padding(.bottom, 10)
            }
        } dock: {
            WishiePrimaryButton(title: "Next: pick a vibe") {}
        }
    }
    .background(Color.obScreenBg)
}
