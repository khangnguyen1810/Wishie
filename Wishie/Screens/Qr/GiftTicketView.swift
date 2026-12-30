//
//  GiftTicketView.swift
//  Wishie
//

import DotLottie
import SwiftUI

/// A wishlist's invite as a gift ticket: its name on the theme colour, a tear line, then the QR code.
struct GiftTicketView: View {
    let content: GiftTicketContent
    /// `nil` while the invite code loads: a placeholder of the same size keeps the layout still.
    let code: QRCodeMatrix?
    /// Animates the placeholder. Off once loading failed, so it doesn't look like it's still trying.
    var isLoading = false

    @Environment(\.displayScale) private var displayScale

    private var ink: Color { Color(hex: content.theme.ink) }
    private var tile: Color { Color(hex: content.theme.tile) }

    var body: some View {
        VStack(spacing: 0) {
            header
            qrCode
        }
        // Not `.shadow`: it would show through the notches and darken them. This one only peeks
        // out below the bottom edge.
        .background(alignment: .bottom) {
            RoundedRectangle(cornerRadius: TicketHalf.cornerRadius)
                .fill(Color.obInk.opacity(0.22))
                .frame(height: 80)
                .padding(.horizontal, 24)
                .offset(y: 6)
                .blur(radius: 12)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(content.name)
                .font(.wishiesDisplay(.extraBold, 26, relativeTo: .title))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { pills }
                VStack(alignment: .leading, spacing: 8) { pills }
            }
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 22)
        .background(TicketHalf(tearEdge: .bottom).fill(Color(hex: content.theme.primary)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.accessibilityLabel)
    }

    @ViewBuilder private var pills: some View {
        pill(content.date, systemImage: "calendar")
        pill(content.giftCount, systemImage: "gift")
    }

    private func pill(_ text: String, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.wishiesSymbol(13, weight: .bold))
            Text(text)
                .font(.wishies(.bold, 14, relativeTo: .subheadline))
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(tile))
    }

    private var qrCode: some View {
        Group {
            if let code {
                QRCodeShape(matrix: code, displayScale: displayScale)
                    .fill(ink)
                    .accessibilityLabel("QR code to join this wishlist")
                    .accessibilityAddTraits(.isImage)
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .fill(tile)
                    .overlay {
                        if isLoading {
                            DotLottieAnimation(
                                fileName: "giftloading",
                                config: AnimationConfig(autoplay: true, loop: true)
                            )
                            .view()
                            .frame(width: 96, height: 96)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(isLoading ? "Loading QR code" : "QR code unavailable")
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(minWidth: 200, maxWidth: 256)
        .padding(.top, 28)
        .padding(.bottom, 26)
        .padding(.horizontal, 22)
        .frame(maxWidth: .infinity)
        .background(TicketHalf(tearEdge: .top).fill(Color.wishieWhite))
        .overlay(alignment: .top) {
            TearLine()
                .stroke(tile, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .frame(height: 2)
                .padding(.horizontal, 20)
                .offset(y: -1)
                .accessibilityHidden(true)
        }
    }
}

/// One half of the ticket: rounded at its outer corners, with a quarter circle bitten out of each
/// corner at the tear line. Two halves together make the round notches, wherever the line falls.
private struct TicketHalf: Shape {
    static let cornerRadius: CGFloat = 26
    private static let notchRadius: CGFloat = 12

    let tearEdge: VerticalEdge

    func path(in rect: CGRect) -> Path {
        let radius = Self.cornerRadius
        let notch = Self.notchRadius
        var path = Path()
        path.move(to: CGPoint(x: 0, y: radius))
        path.addArc(tangent1End: .zero, tangent2End: CGPoint(x: radius, y: 0), radius: radius)
        path.addArc(
            tangent1End: CGPoint(x: rect.width, y: 0),
            tangent2End: CGPoint(x: rect.width, y: radius),
            radius: radius
        )
        path.addLine(to: CGPoint(x: rect.width, y: rect.height - notch))
        path.addArc(
            center: CGPoint(x: rect.width, y: rect.height), radius: notch,
            startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true
        )
        path.addLine(to: CGPoint(x: notch, y: rect.height))
        path.addArc(
            center: CGPoint(x: 0, y: rect.height), radius: notch,
            startAngle: .degrees(0), endAngle: .degrees(270), clockwise: true
        )
        path.closeSubpath()

        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: rect.height)
        return (tearEdge == .bottom ? path : path.applying(flip))
            .offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

private struct TearLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

/// The ticket as a picture, for the share sheet and Photos.
@MainActor
enum GiftTicketImage {
    nonisolated static let width: CGFloat = 390
    nonisolated static let margin: CGFloat = 24
    private static let scale: CGFloat = 3

    static func render(content: GiftTicketContent, code: QRCodeMatrix) -> UIImage? {
        let ticket = GiftTicketView(content: content, code: code)
            .padding(.horizontal, margin)
            .padding(.vertical, 36)
            .frame(width: width)
            .background(Color.obScreenBg)
            // The picture is for other people, so it ignores this user's text size.
            .environment(\.dynamicTypeSize, .large)
            .environment(\.displayScale, scale)
        let renderer = ImageRenderer(content: ticket)
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

#Preview("Themes") {
    ScrollView {
        VStack(spacing: 32) {
            ForEach(GradientTheme.allCases, id: \.self) { theme in
                GiftTicketView(
                    content: GiftTicketContent(
                        wishlist: WishlistModel(name: "Birthday wishes", themeColor: theme.rawValue, userCreateId: "u1")
                    ),
                    code: QRCodeGenerator.matrix(from: "https://wishie-web.vercel.app/join/SAMPLE26")
                )
            }
            GiftTicketView(
                content: GiftTicketContent(
                    wishlist: WishlistModel(name: "A long name that wraps onto two lines", userCreateId: "u1")
                ),
                code: nil,
                isLoading: true
            )
        }
        .padding(24)
    }
    .background(Color.obScreenBg)
}
