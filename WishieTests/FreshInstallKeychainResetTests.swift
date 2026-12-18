import Foundation
import Testing
@testable import Wishie

struct FreshInstallKeychainResetTests {
    private func makeDefaults() throws -> UserDefaults {
        let suite = "FreshInstallKeychainResetTests.\(UUID().uuidString)"
        return try #require(UserDefaults(suiteName: suite))
    }

    private func makeKeychainWithSession() -> InMemoryKeychain {
        let keychain = InMemoryKeychain()
        keychain.save(key: "wishie.auth.refreshToken", value: "stale-refresh")
        keychain.save(key: "wishie.auth.accessToken", value: "stale-access")
        return keychain
    }

    @Test func freshInstallWipesKeychainLeftByPreviousInstall() throws {
        let defaults = try makeDefaults()
        let keychain = makeKeychainWithSession()

        FreshInstallKeychainReset(defaults: defaults, keychain: keychain).runIfNeeded()

        #expect(keychain.load(key: "wishie.auth.refreshToken") == nil)
        #expect(keychain.load(key: "wishie.auth.accessToken") == nil)
        #expect(defaults.bool(forKey: FreshInstallKeychainReset.hasLaunchedBeforeKey))
    }

    @Test func laterLaunchesKeepKeychain() throws {
        let defaults = try makeDefaults()
        defaults.set(true, forKey: FreshInstallKeychainReset.hasLaunchedBeforeKey)
        let keychain = makeKeychainWithSession()

        FreshInstallKeychainReset(defaults: defaults, keychain: keychain).runIfNeeded()

        #expect(keychain.load(key: "wishie.auth.refreshToken") == "stale-refresh")
    }

    @Test(arguments: [WishieConstants.userIdKey, WishieConstants.hasCompletedOnboarding])
    func updateFromVersionWithoutFlagKeepsSignedInUser(existingKey: String) throws {
        let defaults = try makeDefaults()
        defaults.set(existingKey == WishieConstants.userIdKey ? "u1" : true as Any, forKey: existingKey)
        let keychain = makeKeychainWithSession()

        FreshInstallKeychainReset(defaults: defaults, keychain: keychain).runIfNeeded()

        #expect(keychain.load(key: "wishie.auth.refreshToken") == "stale-refresh")
        #expect(defaults.bool(forKey: FreshInstallKeychainReset.hasLaunchedBeforeKey))
    }
}
