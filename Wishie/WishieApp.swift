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
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if FirebaseApp.app() == nil {

            FirebaseApp.configure()

        }
        if let clientID = FirebaseApp.app()?.options.clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID, serverClientID: WishieConstants.googleWebClientID)
        }
        WidgetBackgroundRefresh.register()
        let storedSession = SessionStore.shared.storedSession()
        Task { await WidgetBackgroundRefresh.syncAccountMarker(session: storedSession, writer: WidgetSnapshotStore.shared) }
        let auth = AuthViewModel()
        _authViewModel = StateObject(wrappedValue: auth)
        _coordinator = StateObject(wrappedValue: RootNavigationCoordinator(authViewModel: auth))
    }

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(authViewModel)
                .environmentObject(coordinator)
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
                guard phase == .background else { return }
                WidgetBackgroundRefresh.schedule()
                Task { await WidgetRefresher.shared.refresh() }
            }
        }
    }
}
