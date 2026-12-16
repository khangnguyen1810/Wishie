//
//  FullScreenDialogHost.swift
//  Wishie
//

import SwiftUI

/// A dialog a screen hands to the enclosing `FullScreenDialogHost` to draw.
struct HostedDialog {
    let title: String?
    let message: String?
    let showCancel: Bool
    let onOk: (() -> Void)?
    let onCancel: (() -> Void)?
    /// Resets the presenting screen's flag, so closing from the host reads like closing in place.
    let dismiss: () -> Void
}

/// Draws the alert dialogs for a whole container instead of for each screen inside it.
///
/// Same reason as `FullScreenLoadingHost`: a screen in a narrow column (such as Archived beside
/// the iPad profile sidebar) would otherwise dim and center its dialog in its own column only,
/// leaving the sidebar bright and tappable behind it.
@MainActor
final class FullScreenDialogHost: ObservableObject {
    /// Ordered by presentation, so the newest dialog is on top and an older one comes back when it closes.
    @Published private var dialogs: [(id: UUID, dialog: HostedDialog)] = []

    var currentDialog: HostedDialog? { dialogs.last?.dialog }

    func present(_ dialog: HostedDialog, for id: UUID) {
        if let index = dialogs.firstIndex(where: { $0.id == id }) {
            dialogs[index].dialog = dialog
        } else {
            dialogs.append((id, dialog))
        }
    }

    func dismiss(_ id: UUID) {
        dialogs.removeAll { $0.id == id }
    }
}

extension EnvironmentValues {
    @Entry var fullScreenDialogHost: FullScreenDialogHost?
}

extension View {
    /// Makes this view the place where the dialogs of the screens inside it are drawn,
    /// covering and centered on the whole view.
    func hostsFullScreenDialogs(_ host: FullScreenDialogHost) -> some View {
        environment(\.fullScreenDialogHost, host)
            .overlay {
                if let dialog = host.currentDialog {
                    DialogView(
                        isShowDialog: Binding(
                            get: { true },
                            set: { isShown in
                                if !isShown { dialog.dismiss() }
                            }
                        ),
                        errorTitle: dialog.title,
                        errorMessage: dialog.message,
                        showCancel: dialog.showCancel,
                        onConfirm: dialog.onOk,
                        onCancel: dialog.onCancel
                    )
                }
            }
    }
}

/// Shows the dialog on this view, or hands it to the enclosing host if there is one.
struct FullScreenDialogModifier: ViewModifier {
    @Binding var isPresented: Bool
    let title: String?
    let message: String?
    let showCancel: Bool
    let onOk: (() -> Void)?
    let onCancel: (() -> Void)?
    @Environment(\.fullScreenDialogHost) private var host
    @State private var dialogID = UUID()

    func body(content: Content) -> some View {
        if let host {
            content
                .onAppear { sync(with: host) }
                .onChange(of: isPresented) { sync(with: host) }
                // An error message can be set after its flag, so keep the hosted copy current.
                .onChange(of: title) { sync(with: host) }
                .onChange(of: message) { sync(with: host) }
                // A screen left while its dialog is open must not leave the dialog behind.
                .onDisappear { host.dismiss(dialogID) }
        } else {
            content.overlay {
                if isPresented {
                    DialogView(
                        isShowDialog: $isPresented,
                        errorTitle: title,
                        errorMessage: message,
                        showCancel: showCancel,
                        onConfirm: onOk,
                        onCancel: onCancel
                    )
                }
            }
        }
    }

    private func sync(with host: FullScreenDialogHost) {
        guard isPresented else {
            host.dismiss(dialogID)
            return
        }
        let presented = $isPresented
        host.present(
            HostedDialog(
                title: title,
                message: message,
                showCancel: showCancel,
                onOk: onOk,
                onCancel: onCancel,
                dismiss: { presented.wrappedValue = false }
            ),
            for: dialogID
        )
    }
}
