//
//  FullScreenLoadingHost.swift
//  Wishie
//

import SwiftUI

/// Draws the loading overlay for a whole container instead of for each screen inside it.
///
/// A screen shown in a narrow column (such as a section beside the iPad profile sidebar) would
/// otherwise dim only its own column. When a host is in the environment, `showFullScreenDialog`
/// reports to it, and the container draws one overlay over the full window.
@MainActor
final class FullScreenLoadingHost: ObservableObject {
    /// Keyed by screen, so one screen finishing does not hide the overlay another still needs.
    @Published private var loadingScreens: Set<UUID> = []

    var isLoading: Bool { !loadingScreens.isEmpty }

    func setLoading(_ isLoading: Bool, for screen: UUID) {
        if isLoading {
            loadingScreens.insert(screen)
        } else {
            loadingScreens.remove(screen)
        }
    }
}

extension EnvironmentValues {
    @Entry var fullScreenLoadingHost: FullScreenLoadingHost?
}

extension View {
    /// Makes this view the place where the loading overlay of the screens inside it is drawn,
    /// covering the whole view.
    func hostsFullScreenLoading(_ host: FullScreenLoadingHost) -> some View {
        environment(\.fullScreenLoadingHost, host)
            .overlay {
                if host.isLoading {
                    FullScreenLoading(isShowDialog: .constant(true))
                }
            }
    }
}

/// Shows the loading overlay on this view, or hands it to the enclosing host if there is one.
struct FullScreenLoadingModifier: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(\.fullScreenLoadingHost) private var host
    @State private var screenID = UUID()

    func body(content: Content) -> some View {
        if let host {
            content
                .onAppear { host.setLoading(isPresented, for: screenID) }
                .onChange(of: isPresented) { _, isLoading in
                    host.setLoading(isLoading, for: screenID)
                }
                // A screen popped mid-save must not leave the host dimmed.
                .onDisappear { host.setLoading(false, for: screenID) }
        } else {
            content.overlay {
                if isPresented {
                    FullScreenLoading(isShowDialog: $isPresented)
                }
            }
        }
    }
}
