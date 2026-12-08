import SwiftUI
import Combine

class RootNavigationCoordinator: ObservableObject {
    @Published var appState: AppState = .welcome {
        didSet { applyHeldLinkIfNeeded() }
    }
    /// A deep link waiting for Home to consume it.
    @Published private(set) var pendingLink: WidgetLink?
    /// A link that arrived before sign-in/interests setup finished; released once authenticated.
    private var heldLink: WidgetLink?
    private let authViewModel: AuthViewModel
    private var cancellables = Set<AnyCancellable>()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false
    @AppStorage("hasCompletedInterestsSetup") private var hasCompletedInterestsSetup: Bool = false

    init(authViewModel: AuthViewModel) {
        self.authViewModel = authViewModel
        self.appState = deriveAppState(isLoggedIn: authViewModel.isLoggedIn)

        authViewModel.$isLoggedIn
            .sink { [weak self] isLoggedIn in
                guard let self else { return }
                let newState = self.deriveAppState(isLoggedIn: isLoggedIn)
                if self.appState != newState {
                    self.appState = newState
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .map { _ in UserDefaults.standard.bool(forKey: "hasCompletedOnboarding") }
            .removeDuplicates()
            .sink { [weak self] _ in
                self?.updateAppState()
            }
            .store(in: &cancellables)
    }

    func open(_ link: WidgetLink) {
        switch appState {
        case .welcome, .unauthenticated:
            return
        case .interestsSetup:
            heldLink = link
        case .authenticated:
            pendingLink = link
        }
    }

    func consumePendingLink() -> WidgetLink? {
        defer { pendingLink = nil }
        return pendingLink
    }

    private func applyHeldLinkIfNeeded() {
        switch appState {
        case .authenticated:
            guard let heldLink else { return }
            pendingLink = heldLink
            self.heldLink = nil
        case .welcome, .unauthenticated:
            heldLink = nil
            pendingLink = nil
        case .interestsSetup:
            break
        }
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
        updateAppState()
    }

    func completeInterestsSetup() {
        hasCompletedInterestsSetup = true
        updateAppState()
    }

    func logout() {
        authViewModel.logOut()
        updateAppState()
    }

    private func updateAppState() {
        let newState = deriveAppState(isLoggedIn: authViewModel.isLoggedIn)
        if appState != newState {
            appState = newState
        }
    }

    private func deriveAppState(isLoggedIn: Bool) -> AppState {
        if !hasCompletedOnboarding {
            return .welcome
        }

        if isLoggedIn,
           let userId = UserDefaults.standard.string(forKey: "userid"),
           !userId.isEmpty {
            if !hasCompletedInterestsSetup {
                return .interestsSetup
            }
            return .authenticated(userId: userId)
        }

        return .unauthenticated
    }
}
