//
//  WishieApp.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 5/10/25.
//

import SwiftUI
import Combine
import Firebase
import GoogleSignIn

@main
struct WishieApp: App {
    @StateObject private var authViewModel: AuthViewModel
    @StateObject private var coordinator: RootNavigationCoordinator
    @StateObject private var shareDrainPresenter = ShareDrainPresenter()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // First: Firebase, Google Sign-In and SessionStore all read the Keychain.
        FreshInstallKeychainReset().runIfNeeded()
        if FirebaseApp.app() == nil {

            FirebaseApp.configure()

        }
        if let clientID = FirebaseApp.app()?.options.clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID, serverClientID: WishieConstants.googleWebClientID)
        }
        WidgetBackgroundRefresh.register()
        let storedSession = SessionStore.shared.storedSession()
        Task { await WidgetBackgroundRefresh.syncAccountMarker(session: storedSession, writer: WidgetSnapshotStore.shared) }
        Task { await SessionStore.shared.removeOtherAccountsShares() }
        let auth = AuthViewModel()
        _authViewModel = StateObject(wrappedValue: auth)
        _coordinator = StateObject(wrappedValue: RootNavigationCoordinator(authViewModel: auth))
    }

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(authViewModel)
                .environmentObject(coordinator)
                .environmentObject(shareDrainPresenter)
                .preferredColorScheme(.light)
                .animation(.easeInOut(duration: 0.4), value: authViewModel.isLoggedIn)
                .animation(RootNavigationAnimations.welcomeToAuth, value: coordinator.appState)
                .splashScreen()
                .onAppear {
                    LocationManager.shared.requestPermission()
                }
            .onOpenURL { url in
                if GIDSignIn.sharedInstance.handle(url) { return }
                if let link = WidgetLink(url: url) { coordinator.open(link) }
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    drainShareInbox()
                case .background:
                    WidgetBackgroundRefresh.schedule()
                    refreshWidgetInBackground()
                default:
                    break
                }
            }
            .onChange(of: authViewModel.isLoggedIn) { _, isLoggedIn in
                if isLoggedIn { drainShareInbox() }
            }
        }
    }

    /// Uploads items shared from other apps. Needs a signed-in user; sign-in itself triggers it again.
    private func drainShareInbox() {
        guard authViewModel.isLoggedIn else { return }
        Task { await shareDrainPresenter.drainAndPresent() }
    }

    /// Keeps the process alive long enough for the snapshot refresh to finish after the app is backgrounded.
    @MainActor
    private func refreshWidgetInBackground() {
        var taskID = UIBackgroundTaskIdentifier.invalid
        let refresh = Task { @MainActor in
            await WidgetRefresher.shared.refresh()
            if taskID != .invalid {
                UIApplication.shared.endBackgroundTask(taskID)
                taskID = .invalid
            }
        }
        taskID = UIApplication.shared.beginBackgroundTask(withName: "WidgetSnapshotRefresh") {
            refresh.cancel()
            if taskID != .invalid {
                UIApplication.shared.endBackgroundTask(taskID)
                taskID = .invalid
            }
        }
    }
}
