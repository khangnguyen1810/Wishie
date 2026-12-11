//
//  WishieToast.swift
//  Wishie
//

import SwiftUI
import UIKit

/// A capsule banner that slides in from the top, announces itself to VoiceOver and hides itself.
struct WishieToast: View {
    static let visibleDuration: Duration = .seconds(3)

    let text: String
    var onTap: (() -> Void)?
    var onDismiss: () -> Void

    var body: some View {
        Button {
            onTap?()
            onDismiss()
        } label: {
            Text(text)
                .font(.wishies(.bold, 15, relativeTo: .subheadline))
                .foregroundStyle(Color.lightYellow)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .background(Capsule().fill(Color.obInk))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 24)
        .accessibilityLabel(text)
        .task {
            AccessibilityNotification.Announcement(text).post()
            try? await Task.sleep(for: Self.visibleDuration)
            guard !Task.isCancelled else { return }
            onDismiss()
        }
    }
}

extension View {
    /// Shows `toast` at the top of the view; `onTap` runs when the user taps it.
    func wishieToast(_ toast: Binding<ShareDrainToast?>, onTap: @escaping (ShareDrainToast) -> Void) -> some View {
        overlay(alignment: .top) {
            if let current = toast.wrappedValue {
                WishieToast(
                    text: current.text,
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

#Preview {
    Color.obScreenBg
        .ignoresSafeArea()
        .wishieToast(.constant(ShareDrainToast(text: "Added 3 items to Birthday", wishlistId: "w1")), onTap: { _ in })
}
