import SwiftUI
import DotLottie
import SDWebImageSwiftUI

struct ProfileView: View {
    @EnvironmentObject private var authViewModel: AuthViewModel
    @StateObject private var editViewModel: EditProfileViewModel = EditProfileViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Route] = []
    /// Used only by the split layout; the stacked layout pushes sections instead.
    @State private var selectedSection: ProfileSection = .personalInfo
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
                        onLogOut: { authViewModel.logOut() }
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
        BaseWishieScreen {
            TopAppBar {
                Circle()
                    .fill(.lightYellow)
                    .frame(width: 40, height: 40)
                    .overlay {
                        Image("back_icon")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 17)
                    }
                    .onTapGesture {
                        dismiss()
                    }
            } center: {
                Text("Profile")
                    .font(.wishies(.bold, 20))
                    .foregroundStyle(.black)
            } trailing: {
                Circle()
                    .fill(.lightYellow)
                    .frame(width: 40, height: 40)
                    .overlay {
                        Image("edit_icon")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 17)
                    }
                    .onTapGesture {
                        path.append(Route.editProfile)
                    }
            }
        } content: {
            ScrollView {
                VStack(spacing: 24) {
                    avatarView
                        .padding(.top, 20)

                    if !authViewModel.userInfoError.isEmpty {
                        Text(authViewModel.userInfoError)
                            .font(.wishies(.regular, 15))
                            .foregroundStyle(.wishiePink)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                    }

                    VStack(spacing: 0) {
                        profileInfoRow(label: "Full Name", value: authViewModel.userInfo.getFullName())
                        profileInfoRow(label: "Date of Birth", value: authViewModel.userInfo.dateOfBirth.toShortDateString())
                        profileInfoRow(label: "Email", value: authViewModel.userInfo.email)
                        profileInfoRow(label: "Phone", value: authViewModel.userInfo.phone)
                        profileInfoRow(
                            label: "Interests",
                            value: authViewModel.userInfo.interests.isEmpty ? "-" : "\(authViewModel.userInfo.interests.count) selected"
                        )
                        .onTapGesture {
                            path.append(Route.editInterests)
                        }
                        profileInfoRow(label: "Archived wishlists", value: "")
                            .onTapGesture {
                                path.append(Route.archivedWishlists)
                            }
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 16)
            }

            WishieButton(
                title: "Log out",
                enabled: true,
                filColor: .wishiePink,
                titleColor: .black
            ) {
                authViewModel.logOut()
            }
            .padding(.bottom, 20)
        }
    }

    @ViewBuilder
    private var avatarView: some View {

        if let avatarUrl = authViewModel.userInfo.avatarUrl,
           !avatarUrl.isEmpty {

            WishieWebImage(url: avatarUrl)
                .transition(.fade(duration: 0.25))
                .frame(width: 100, height: 100)
                .clipped()
                .clipShape(Circle())
            .transition(.fade(duration: 0.25))
            .frame(width: 100, height: 100)
            .clipped()
            .clipShape(Circle())

        } else {

            Circle()
                .fill(.lightYellow)
                .frame(width: 100, height: 100)
                .overlay {
                    Image("user")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 50)
                }
        }
    }

    @ViewBuilder
    private func profileInfoRow(label: String, value: String) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                Text(label)
                    .font(.wishies(.regular, 16))
                    .foregroundStyle(.black)
                Spacer()
                Text(value.isEmpty ? "-" : value)
                    .font(.wishies(.bold, 16))
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.vertical, 14)
        }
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
