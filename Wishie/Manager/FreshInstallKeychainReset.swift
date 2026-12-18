import Foundation

/// The Keychain survives deleting the app, UserDefaults does not. So a missing launch flag in
/// UserDefaults means the app was just (re)installed, and anything in the Keychain is a session left
/// by the previous install that would otherwise sign the user straight back in.
struct FreshInstallKeychainReset {
    static let hasLaunchedBeforeKey = WishieConstants.hasLaunchedBefore
    /// Keys an install written before the flag existed already has. Finding one means this is an
    /// app update, not a fresh install, and the signed-in user must stay signed in.
    private static let existingInstallKeys = [WishieConstants.userIdKey, WishieConstants.hasCompletedOnboarding]

    private let defaults: UserDefaults
    private let keychain: KeychainStoring

    init(defaults: UserDefaults = .standard, keychain: KeychainStoring = KeychainManager.shared) {
        self.defaults = defaults
        self.keychain = keychain
    }

    /// Must run before anything reads the session from the Keychain.
    func runIfNeeded() {
        guard !defaults.bool(forKey: Self.hasLaunchedBeforeKey) else { return }
        let isExistingInstall = Self.existingInstallKeys.contains { defaults.object(forKey: $0) != nil }
        if !isExistingInstall {
            keychain.deleteAll()
        }
        defaults.set(true, forKey: Self.hasLaunchedBeforeKey)
    }
}
