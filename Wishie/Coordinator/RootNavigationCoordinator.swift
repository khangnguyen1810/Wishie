import SwiftUI
import Combine

class RootNavigationCoordinator: ObservableObject {
    @Published var appState: AppState = .welcome {
        didSet { handleStateChange(from: oldValue) }
    }
    /// A deep link waiting for Home to consume it.
    @Published private(set) var pendingLink: WidgetLink?
    /// A link that arrived before sign-in/interests setup finished; released once authenticated.
    private var heldLink: WidgetLink?
    private let authViewModel: AuthViewModel
    private var cancellables = Set<AnyCancellable>()
    private let defaults: UserDefaults

    // Read through the injected defaults (the same keys the views bind with @AppStorage).
    private var hasCompletedOnboarding: Bool {
        get { defaults.bool(forKey: WishieConstants.hasCompletedOnboarding) }
        set { defaults.set(newValue, forKey: WishieConstants.hasCompletedOnboarding) }
    }
    private var hasCompletedInterestsSetup: Bool {
        get { defaults.bool(forKey: WishieConstants.hasCompletedInterested) }
        set { defaults.set(newValue, forKey: WishieConstants.hasCompletedInterested) }
    }

    init(
        authViewModel: AuthViewModel,
        defaults: UserDefaults = .standard,
        notificationCenter: NotificationCenter = .default
    ) {
        self.authViewModel = authViewModel
        self.defaults = defaults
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

        // The interests flag is watched too: the profile that sets it can land after sign-in.
        notificationCenter.publisher(for: UserDefaults.didChangeNotification)
            .map { [defaults] _ in
                [
                    defaults.bool(forKey: WishieConstants.hasCompletedOnboarding),
                    defaults.bool(forKey: WishieConstants.hasCompletedInterested)
                ]
            }
            .removeDuplicates()
            .sink { [weak self] _ in
                self?.updateAppState()
            }
            .store(in: &cancellables)
    }

    /// Holds the link until the app is authenticated: on a cold launch from a widget the state can
    /// still be `.unauthenticated` while the stored session is being validated.
    func open(_ link: WidgetLink) {
        if case .authenticated = appState {
            pendingLink = link
        } else {
            heldLink = link
        }
    }

    func consumePendingLink() -> WidgetLink? {
        defer { pendingLink = nil }
        return pendingLink
    }

    private func handleStateChange(from oldState: AppState) {
        if case .authenticated = appState {
            guard let heldLink else { return }
            pendingLink = heldLink
            self.heldLink = nil
        } else if case .authenticated = oldState {
            // Logged out: a link from the previous account must not open for the next one.
            heldLink = nil
            pendingLink = nil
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
           let userId = defaults.string(forKey: WishieConstants.userIdKey),
           !userId.isEmpty {
            if !hasCompletedInterestsSetup {
                return .interestsSetup
            }
            return .authenticated(userId: userId)
        }

        return .unauthenticated
    }
}
