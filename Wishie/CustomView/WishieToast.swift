//
//  WishieToast.swift
//  Wishie
//

import SwiftUI
import UIKit

/// A capsule banner that slides in from the top, announces itself to VoiceOver and hides itself.
/// While `isInProgress` it shows a spinner, stays up and ignores taps; it starts its timer once done.
struct WishieToast: View {
    static let visibleDuration: Duration = .seconds(3)

    let text: String
    var isInProgress = false
    var onTap: (() -> Void)?
    var onDismiss: () -> Void

    var body: some View {
        Button {
            onTap?()
            onDismiss()
        } label: {
            HStack(spacing: 10) {
                if isInProgress {
                    WishieSpinner()
                        .frame(width: 18, height: 18)
                        .transition(.scale.combined(with: .opacity))
                }
                Text(text)
                    .font(.wishies(.bold, 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.lightYellow)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(Color.obInk))
            .animation(.spring(duration: 0.3), value: isInProgress)
        }
        .buttonStyle(.plain)
        .disabled(isInProgress)
        .padding(.horizontal, 24)
        .accessibilityLabel(text)
        // Restarts when the upload finishes: announces the result and only then starts the hide timer.
        .task(id: text) {
            AccessibilityNotification.Announcement(text).post()
            guard !isInProgress else { return }
            try? await Task.sleep(for: Self.visibleDuration)
            guard !Task.isCancelled else { return }
            onDismiss()
        }
    }
}

/// A rotating arc in the toast's text color; the system spinner doesn't fit the Warm Refined look.
private struct WishieSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRotating = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.7)
            .stroke(Color.lightYellow, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            .rotationEffect(.degrees(isRotating ? 360 : 0))
            .animation(
                reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false),
                value: isRotating
            )
            .onAppear { isRotating = true }
            .accessibilityHidden(true)
    }
}

extension View {
    /// Shows `toast` at the top of the view; `onTap` runs when the user taps it.
    func wishieToast(_ toast: Binding<ShareDrainToast?>, onTap: @escaping (ShareDrainToast) -> Void) -> some View {
        overlay(alignment: .top) {
            if let current = toast.wrappedValue {
                WishieToast(
                    text: current.text,
                    isInProgress: current.isInProgress,
                    onTap: { onTap(current) },
                    onDismiss: { toast.wrappedValue = nil }
                )
                .id(current.id)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: toast.wrappedValue)
    }
}

#Preview("Added") {
    Color.obScreenBg
        .ignoresSafeArea()
        .wishieToast(.constant(ShareDrainToast(text: "Added 3 items to Birthday", wishlistId: "w1")), onTap: { _ in })
}

#Preview("Adding") {
    Color.obScreenBg
        .ignoresSafeArea()
        .wishieToast(
            .constant(ShareDrainToast(text: "Adding 1 item to Birthday…", wishlistId: nil, isInProgress: true)),
            onTap: { _ in }
        )
}
