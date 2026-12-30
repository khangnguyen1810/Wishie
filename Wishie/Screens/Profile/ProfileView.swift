import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var authViewModel: AuthViewModel
    @StateObject private var editViewModel: EditProfileViewModel = EditProfileViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Route] = []
    /// Used only by the split layout; the stacked layout pushes sections instead.
    @State private var selectedSection: ProfileSection = .personalInfo
    @State private var isConfirmingLogOut = false
    /// Sections and pushed screens report saves here, so the overlay dims the whole window and
    /// not only the reading column beside the iPad sidebar.
    @StateObject private var loadingHost = FullScreenLoadingHost()
    /// Same for dialogs, such as Archived's delete confirmation.
    @StateObject private var dialogHost = FullScreenDialogHost()

    var body: some View {
        GeometryReader { proxy in
            let isSplit = ProfileLayout.usesSplit(for: proxy.size.width)
            HStack(spacing: 0) {
                if isSplit {
                    ProfileSidebar(
                        user: authViewModel.userInfo,
                        selection: selectedSection,
                        onSelect: select,
                        onBack: { dismiss() },
                        onLogOut: { isConfirmingLogOut = true }
                    )
                }
                // One stack for both layouts: two stacks in an if/else would get a new identity on
                // rotation and drop a pushed Edit screen with everything typed in it.
                NavigationStack(path: $path) {
                    ZStack {
                        if isSplit {
                            splitSection
                        } else {
                            stackedProfile
                        }
                    }
                    .navigationDestination(for: Route.self) { route in
                        destination(for: route, isSplit: isSplit)
                    }
                }
            }
            .onChange(of: isSplit) { _, nowSplit in
                convertNavigation(toSplit: nowSplit)
            }
        }
        .onChange(of: path) { _, newPath in
            // Leaving Edit (saved or backed out) drops the draft, so the next visit starts fresh.
            if !newPath.contains(.editProfile) {
                editViewModel.endEditing()
            }
        }
        .onChange(of: editViewModel.updatedUser) { _, updated in
            if let updated {
                authViewModel.userInfo = updated
            }
        }
        .showDialogIfNeeded(
            $isConfirmingLogOut,
            title: "Log out?",
            message: "You can sign back in any time.",
            showCancel: true,
            onOk: { authViewModel.logOut() }
        )
        .hostsFullScreenLoading(loadingHost)
        // After loading, so a dialog (such as an error once a save fails) sits above the spinner.
        .hostsFullScreenDialogs(dialogHost)
        .showFullScreenDialog($authViewModel.isShowProgress)
    }

    // MARK: Navigation

    private func select(_ section: ProfileSection) {
        selectedSection = section
        path = []
    }

    /// Carries the current screen across a rotation or resize: a pushed Interests or Archived page
    /// becomes the selected section in the split, and the selected section is pushed again when narrow.
    private func convertNavigation(toSplit isSplit: Bool) {
        if isSplit {
            let state = ProfileLayout.splitState(fromStacked: path)
            selectedSection = state.section
            path = state.path
        } else {
            path = ProfileLayout.stackedPath(from: .init(section: selectedSection, path: path))
            selectedSection = .personalInfo
        }
    }

    @ViewBuilder
    private func destination(for route: Route, isSplit: Bool) -> some View {
        switch route {
        case .editProfile:
            EditProfileView(user: authViewModel.userInfo, viewModel: editViewModel, usesPaneLayout: isSplit)
                .profileSplitColumn(isSplit)
        case .editInterests:
            InterestsSelectionView(isOnboarding: false)
        case .archivedWishlists:
            ArchivedWishlistsView()
        default:
            EmptyView()
        }
    }

    // MARK: Split layout

    @ViewBuilder
    private var splitSection: some View {
        switch selectedSection {
        case .personalInfo:
            ProfileInfoPane(
                user: authViewModel.userInfo,
                errorMessage: authViewModel.userInfoError,
                onEdit: { path.append(.editProfile) },
                onEditInterests: { select(.interests) }
            )
            .profileSplitColumn(true)
        case .interests:
            InterestsSelectionView(isOnboarding: false, onSaved: { select(.personalInfo) })
                .profileSplitColumn(true)
        case .archived:
            ArchivedWishlistsView(showsBackButton: false)
                .profileSplitColumn(true)
        }
    }

    // MARK: Stacked layout

    private var stackedProfile: some View {
        ProfileStackedView(
            user: authViewModel.userInfo,
            errorMessage: authViewModel.userInfoError,
            onBack: { dismiss() },
            onEdit: { path.append(.editProfile) },
            onEditInterests: { path.append(.editInterests) },
            onOpenArchived: { path.append(.archivedWishlists) },
            onLogOut: { isConfirmingLogOut = true }
        )
    }
}

private extension View {
    /// In the split, caps the section at the reading width and centers it on the pane's background,
    /// so the screens built for iPhone do not stretch across the detail pane.
    @ViewBuilder
    func profileSplitColumn(_ isSplit: Bool) -> some View {
        if isSplit {
            self
                .frame(maxWidth: ProfileLayout.contentMaxWidth)
                .padding(.horizontal, 40)
                .frame(maxWidth: .infinity)
                .background(Color.lightYellow1.ignoresSafeArea())
        } else {
            self
        }
    }
}
