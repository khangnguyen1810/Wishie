//
//  AuthViewModel.swift
//  Wishie
//

import Foundation
import UIKit

final class AuthViewModel: ObservableObject {
    private let authService: AuthenticateServiceProtocol
    private let sessionStore: SessionStore
    private let profileCache: UserProfileCaching
    /// Bumped on the main thread by `logOut()` so a launch `checkToken()` whose `/profiles/me`
    /// response lands after the user logged out can detect it and not log them back in.
    private var logoutGeneration = 0
    @Published var email: String = ""
    @Published var password: String = ""
    @Published var isLoggedIn: Bool = false
    private let googleSignInErrorDomain = "com.google.GIDSignIn"
    private let googleSignInCanceledCode = -5 // GIDSignInError.Code.canceled's raw value
    @Published var isShowError: Bool = false
    @Published var errorTitle: String = ""
    @Published var errorMessage: String = ""
    @Published var isShowProgress: Bool = false
    @Published var request = SignUpRequest()
    @Published var userInfo = UserModel(dictionary: [:]) {
        didSet {
            // Keep the launch cache in sync with every profile load and local edit.
            if isLoggedIn { profileCache.save(userInfo) }
        }
    }
    @Published var isSentEmail: Bool = false
    @Published var forgotenEmail: String = ""
    @Published var userInfoError: String = ""
    /// Set when the profile load after sign-in failed for a reason other than an expired session
    /// (e.g. briefly offline), so Home can retry it instead of showing an empty profile all session.
    @Published private(set) var hasProfileLoadFailed = false

    init(authService: AuthenticateServiceProtocol = AuthenticateService(), sessionStore: SessionStore = .shared, profileCache: UserProfileCaching = UserProfileCache()) {
        self.authService = authService
        self.sessionStore = sessionStore
        self.profileCache = profileCache
        restoreCachedLogin()
        checkToken()
    }

    /// Opens straight into the signed-in state when both the Keychain session and a cached
    /// profile exist, so launch doesn't wait on `/profiles/me`. `checkToken()` then refreshes the
    /// profile in the background and logs out only if the session turns out to be expired.
    private func restoreCachedLogin() {
        guard let session = sessionStore.storedSession(), let cachedProfile = profileCache.load() else { return }
        userInfo = cachedProfile
        UserDefaults.standard.setValue(session.userId, forKey: WishieConstants.userIdKey)
        isLoggedIn = true
    }

    func checkToken() {
        let startGeneration = logoutGeneration
        Task {
            guard let session = await sessionStore.current() else { return }
            do {
                guard let result = try await authService.getUserInfo() else {
                    await clearSessionAndLogOut()
                    return
                }
                await MainActor.run {
                    guard self.logoutGeneration == startGeneration else { return }
                    Self.storeInterestsSetup(of: result)
                    UserDefaults.standard.setValue(session.userId, forKey: WishieConstants.userIdKey)
                    self.isLoggedIn = true
                    // Assigned after isLoggedIn so userInfo's didSet caches it for the next launch.
                    self.userInfo = result
                }
            } catch {
                if let apiError = error as? WishieError, apiError == .sessionExpired {
                    await clearSessionAndLogOut()
                }
                // Any other error (transport/offline, decode failure, unexpected server error) is
                // not proof the session itself is invalid — leave the stored refresh token alone so
                // a later launch (once back online) can restore the session via checkToken() again.
                // With a cached profile the user stays on Home; without one they simply aren't
                // logged in for *this* launch.
            }
        }
    }

    /// Clears the persisted session and flips the view model back to a logged-out state.
    /// Shared by `checkToken()` (startup token validation) and `getUserInfo()` (mid-session
    /// `sessionExpired` detection) so both paths respond to an invalid/expired session the same way.
    /// Uses `clear()`, not `signOut()`: the user didn't leave, so their pending shares wait for them.
    @MainActor
    private func clearSessionAndLogOut() async {
        await sessionStore.clear()
        isLoggedIn = false
        profileCache.clear()
        hasProfileLoadFailed = false
        UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey)
        UserDefaults.standard.removeObject(forKey: WishieConstants.hasCompletedInterested)
    }

    func login(email: String, password: String) {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !trimmedPassword.isEmpty, StringUtils.isValidEmail(trimmedEmail) else {
            self.isShowError = true
            self.errorTitle = "Invalid Input"
            self.errorMessage = "Please enter a valid email address and password."
            return
        }
        self.isShowProgress = true
        Task {
            do {
                let session = try await authService.login(trimmedEmail, trimmedPassword)
                await self.getUserInfo()
                await MainActor.run {
                    UserDefaults.standard.setValue(session.userId, forKey: WishieConstants.userIdKey)
                    self.isLoggedIn = true
                    self.isShowProgress = false
                }
            } catch {
                await MainActor.run {
                    self.isShowProgress = false
                    self.isShowError = true
                    self.errorTitle = "Login Failed"
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func signup(request: SignUpRequest) {
        self.isShowProgress = true
        Task {
            do {
                let session = try await authService.signUp(request)
                // Profile first: the coordinator picks interests setup or Home as soon as
                // isLoggedIn flips, from the flag this load writes.
                await self.getUserInfo()
                await MainActor.run {
                    UserDefaults.standard.setValue(session.userId, forKey: WishieConstants.userIdKey)
                    self.isLoggedIn = true
                    self.isShowProgress = false
                }
            } catch {
                await MainActor.run {
                    self.isShowProgress = false
                    self.isShowError = true
                    self.errorTitle = "Signup Failed"
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func loginWithGoogle(presentingViewController: UIViewController) {
        self.isShowProgress = true
        Task {
            do {
                let session = try await authService.loginWithGoogle(presentingViewController: presentingViewController)
                // Profile first: the coordinator picks interests setup or Home as soon as
                // isLoggedIn flips, from the flag this load writes.
                await self.getUserInfo()
                await MainActor.run {
                    UserDefaults.standard.setValue(session.userId, forKey: WishieConstants.userIdKey)
                    self.isLoggedIn = true
                    self.isShowProgress = false
                }
            } catch {
                await MainActor.run {
                    self.isShowProgress = false
                    let nsError = error as NSError
                    if nsError.domain == self.googleSignInErrorDomain, nsError.code == self.googleSignInCanceledCode {
                        return
                    }
                    self.isShowError = true
                    self.errorTitle = "Google Login Failed"
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func logOut() {
        logoutGeneration += 1
        self.isShowProgress = true
        Task {
            try? await authService.logout()
            await MainActor.run {
                UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey)
                // Otherwise the next account to sign in on this device inherits this one's answer.
                UserDefaults.standard.removeObject(forKey: WishieConstants.hasCompletedInterested)
                self.isLoggedIn = false
                self.userInfo = UserModel()
                self.profileCache.clear()
                self.userInfoError = ""
                self.hasProfileLoadFailed = false
                self.isShowProgress = false
            }
        }
    }

    @MainActor
    func getUserInfo() async {
        do {
            guard let result = try await authService.getUserInfo() else { return }
            self.userInfo = result
            self.userInfoError = ""
            self.hasProfileLoadFailed = false
            Self.storeInterestsSetup(of: result)
        } catch {
            if let apiError = error as? WishieError, apiError == .sessionExpired {
                await clearSessionAndLogOut()
            } else {
                self.userInfoError = error.localizedDescription
                self.hasProfileLoadFailed = true
            }
        }
    }

    /// The coordinator reads this flag to choose between interests setup and Home.
    private static func storeInterestsSetup(of user: UserModel) {
        UserDefaults.standard.set(user.hasSetUpInterests, forKey: WishieConstants.hasCompletedInterested)
    }

    /// Called by Home. Only refetches after a failed load, so a normal launch doesn't request
    /// `/profiles/me` twice (checkToken() or sign-in already loaded it).
    @MainActor
    func reloadProfileIfLoadFailed() async {
        guard hasProfileLoadFailed else { return }
        await getUserInfo()
    }

    /// For screens whose own requests found the session expired: log out the same way a
    /// `sessionExpired` profile load does.
    @MainActor
    func handleSessionExpired() async {
        await clearSessionAndLogOut()
    }

    func forgotPassword() {
        Task {
            do {
                let success = try await authService.resetPassword(forgotenEmail)
                await MainActor.run { self.isSentEmail = success }
            } catch {
                print(error.localizedDescription)
            }
        }
    }
}
