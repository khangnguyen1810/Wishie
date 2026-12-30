//
//  EditProfileViewModelTests.swift
//  WishieTests
//

import Testing
import Foundation
@testable import Wishie

extension UserDefaultsSharingTests {
    @MainActor
    @Suite
    struct EditProfileViewModelTests {
        private func makeUser() -> UserModel {
            var user = UserModel()
            user.firstName = "Teser"
            user.lastName = "Tan"
            user.email = "test@example.com"
            user.interests = ["gaming", "music"]
            user.hasCompletedInterestsSetup = true
            return user
        }

        /// Reproduces "the sidebar shows None yet after saving the profile": the saved user was
        /// built from scratch, so it dropped the interests.
        @Test func savedUserKeepsInterests() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let viewModel = EditProfileViewModel(authService: MockAuthenticateService())
            viewModel.populate(from: makeUser())
            viewModel.firstName = "Tess"

            await viewModel.saveProfile()

            let saved = try? #require(viewModel.updatedUser)
            #expect(saved?.firstName == "Tess")
            #expect(saved?.interests == ["gaming", "music"])
            #expect(saved?.hasCompletedInterestsSetup == true)
        }

        /// Reproduces "Edit no longer closes after saving a second time": the view model outlives
        /// the Edit screen, and `isSaveSuccess` stayed true, so the change that closes it never fired.
        @Test func startingAnotherEditRearmsSaveSuccess() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let viewModel = EditProfileViewModel(authService: MockAuthenticateService())
            viewModel.populate(from: makeUser())
            await viewModel.saveProfile()
            #expect(viewModel.isSaveSuccess)

            viewModel.populate(from: makeUser())

            #expect(!viewModel.isSaveSuccess)
            #expect(viewModel.errorMessage.isEmpty)
        }

        /// Reproduces "changing the phone number also saved today as the birthday".
        @Test func savingWithoutABirthdayKeepsItUnset() async {
            UserDefaults.standard.set("me", forKey: WishieConstants.userIdKey)
            defer { UserDefaults.standard.removeObject(forKey: WishieConstants.userIdKey) }
            let service = MockAuthenticateService()
            let viewModel = EditProfileViewModel(authService: service)
            viewModel.populate(from: makeUser())
            viewModel.phone = "999"

            await viewModel.saveProfile()

            #expect(service.savedDatesOfBirth == [nil])
            #expect(viewModel.updatedUser?.phone == "999")
            #expect(viewModel.updatedUser?.dateOfBirth == nil)
        }

        @Test func draftSurvivesUntilEditingEnds() {
            let viewModel = EditProfileViewModel(authService: MockAuthenticateService())
            #expect(!viewModel.isEditing)

            viewModel.populate(from: makeUser())
            viewModel.firstName = "Typed"
            #expect(viewModel.isEditing)

            viewModel.endEditing()
            #expect(!viewModel.isEditing)
        }
    }
}
