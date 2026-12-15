import Foundation
import UIKit

@MainActor
class EditProfileViewModel: ObservableObject {
    @Published var firstName: String = ""
    @Published var lastName: String = ""
    @Published var phone: String = ""
    @Published var dateOfBirth: Date = Date()
    @Published var selectedAvatar: UIImage? = nil
    @Published var existingAvatarUrl: String? = nil
    private var email: String = ""
    /// The user being edited, so saving keeps the fields this screen does not show (interests).
    private var originalUser = UserModel()
    /// True from `populate` until `endEditing`. The view model outlives the Edit screen, which
    /// is rebuilt when an iPad rotates, so this tells it to keep the draft instead of reloading.
    @Published private(set) var isEditing = false
    @Published var isLoading: Bool = false
    @Published var errorMessage: String = ""
    @Published var isSaveSuccess: Bool = false
    @Published var updatedUser: UserModel? = nil

    private let authService: AuthenticateServiceProtocol

    init(authService: AuthenticateServiceProtocol = AuthenticateService()) {
        self.authService = authService
    }

    func populate(from user: UserModel) {
        originalUser = user
        isEditing = true
        // The same view model serves every visit to Edit, so a past save must not count for this one.
        isSaveSuccess = false
        errorMessage = ""
        selectedAvatar = nil
        firstName = user.firstName
        lastName = user.lastName
        email = user.email
        phone = user.phone
        dateOfBirth = user.dateOfBirth
        existingAvatarUrl = user.avatarUrl
    }

    func endEditing() {
        isEditing = false
    }

    var isValid: Bool {
        !firstName.trimmingCharacters(in: .whitespaces).isEmpty &&
        !lastName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func saveProfile() async {
        guard isValid else {
            errorMessage = "First name and last name are required."
            return
        }
        guard let userId = UserDefaults.standard.string(forKey: WishieConstants.userIdKey) else {
            errorMessage = "User session not found."
            return
        }
        isLoading = true
        errorMessage = ""
        do {
            let avatarUrl: String?
            if let image = selectedAvatar {
                avatarUrl = try await authService.uploadAvatar(image: image, userId: userId)
            } else {
                avatarUrl = existingAvatarUrl
            }
            try await authService.updateUserInfo(
                userId: userId,
                firstName: firstName,
                lastName: lastName,
                phone: phone,
                dateOfBirth: dateOfBirth
            )
            var model = originalUser
            model.firstName = firstName.trimmingCharacters(in: .whitespaces)
            model.lastName = lastName.trimmingCharacters(in: .whitespaces)
            model.email = email
            model.phone = phone
            model.dateOfBirth = dateOfBirth
            model.avatarUrl = avatarUrl
            updatedUser = model
            isLoading = false
            isSaveSuccess = true
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }
}
