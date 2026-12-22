//
//  HomeView.swift
//  Wishie
//
//  Created by Nguyễn Khang Hữu on 14/10/25.
//

import SwiftUI

enum SheetType: String, Identifiable {
    case add
    var id: String { self.rawValue }
}

struct HomeView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject private var coordinator: RootNavigationCoordinator
    @EnvironmentObject private var shareDrainPresenter: ShareDrainPresenter
    @StateObject var homeViewModel: HomeViewModel = HomeViewModel()
    @State private var isShowError = false
    @State private var path: [Route] = []
    /// The list whose Home card was tapped to push its Detail. Set only with that push and never
    /// derived from loaded data, so the zoom stays the same for the whole life of the pushed view.
    @State private var zoomSourceId: String?
    /// Set once the first list load finishes, so returning to Home reloads but launch doesn't twice.
    @State private var hasLoadedOnce = false
    @State private var activeSheet: SheetType?
    @State private var isShowProfile: Bool = false
    @Namespace private var animation
    @State private var selectedWishlist: (WishlistModel, UserModel)?
    @State private var showDeleteConfirm = false
    @State private var showLeaveConfirm = false
    @AppStorage(WishieConstants.hasSeenHomeTutorial) private var hasSeenHomeTutorial: Bool = false
    @State private var homeAppeared: Bool = false
    /// Mirrors the mode measured in `body`, so the sheet and the root can size by it.
    @State private var layoutMode: WindowLayoutMode = .phone
    /// `split` only: the list Create's "Back to Home" asked to open, consumed by automatic selection.
    @State private var createdWishlistId: String?
    /// `split` only: the list just closed (deleted, archived, left, no longer a member). Automatic
    /// selection skips it until a reload actually drops it, so a failed or late reload's stale
    /// copy can't reopen it. A tap on its card is an explicit choice and clears it.
    @State private var excludedWishlistId: String?
    enum HomeTab {
        case myList
        case friendsList
    }
    @State private var selectedTab: HomeTab = .myList
    private var currentWishlists: [(WishlistModel, UserModel)] {
        switch selectedTab {
        case .myList:
            return homeViewModel.myWishlists
        case .friendsList:
            return homeViewModel.myFriendWishlists
        }
    }

    private var exampleWishlistForTutorial: (WishlistModel, UserModel) {
        let userId = UUID().uuidString
        let exampleWishlist = WishlistModel(
            id: "tutorial-example",
            name: "My Birthday Party",
            description: "Swipe left on this item to see options",
            dueDate: Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date(),
            items: [
                WishlistItem(
                    id: "item1",
                    name: "Example Gift",
                    description: "",
                    image: nil,
                    pickedUserId: nil,
                    isPicked: false,
                    localImage: nil,
                    itemLink: ""
                )
            ],
            themeColor: "coral",
            userCreateId: userId,
            members: [userId: .owner], ownerName: ""
        )
        return (exampleWishlist, authViewModel.userInfo)
    }

    private var orderedWishlists: [(WishlistModel, UserModel)] {
        HomeSelection.displayOrder(currentWishlists) { $0.0 }
    }

    private var tutorialExample: (WishlistModel, UserModel)? {
        hasSeenHomeTutorial ? nil : exampleWishlistForTutorial
    }

    private var listContent: HomeListContent {
        homeViewModel.loadState.content(isListEmpty: currentWishlists.isEmpty)
    }

    private var isShowingGrid: Bool {
        if case .list = listContent { return true }
        return false
    }

    private var currentUserId: String? {
        UserDefaults.standard.string(forKey: WishieConstants.userIdKey)
    }

    private var headerSubtitle: String {
        HomeCardSummary.subtitle(
            isMyList: selectedTab == .myList,
            mine: homeViewModel.myWishlists.map(\.0),
            friends: homeViewModel.myFriendWishlists.map(\.0)
        )
    }

    private var showsSidebar: Bool {
        HomeSelection.showsSidebar(mode: layoutMode, path: path)
    }

    private var autoSelectionInput: HomeAutoSelectionInput {
        HomeAutoSelectionInput(
            mode: layoutMode,
            path: path,
            isListReady: homeViewModel.loadState == .loaded,
            isTutorialActive: !hasSeenHomeTutorial,
            tabWishlists: currentWishlists.map(\.0),
            createdWishlistId: createdWishlistId,
            excludedWishlistId: excludedWishlistId
        )
    }

    /// Nil without an exclusion; otherwise whether the excluded list is still in the loaded lists.
    private var isExcludedWishlistLoaded: Bool? {
        excludedWishlistId.map { homeViewModel.entry(for: $0) != nil }
    }

    private var wishlistActions: HomeWishlistActions {
        HomeWishlistActions(
            open: { id in
                if layoutMode == .split {
                    if id == excludedWishlistId { excludedWishlistId = nil }
                    select(id)
                } else {
                    zoomSourceId = id
                    path.append(.wishListDetailScreen(wishlistId: id, isFromInfo: false))
                }
            },
            editInfo: { entry in path.append(.editWishlistInfo(wishlistId: entry.0.id, user: entry.1)) },
            archive: { id in
                Task {
                    guard await homeViewModel.archiveWishlist(wishlistId: id) else { return }
                    closeIfOpen(id)
                }
            },
            delete: { entry in
                selectedWishlist = entry
                showDeleteConfirm = true
            },
            leave: { entry in
                selectedWishlist = entry
                showLeaveConfirm = true
            }
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let mode = WindowLayout.mode(for: proxy.size.width)
            HStack(spacing: 0) {
                if HomeSelection.showsSidebar(mode: mode, path: path) {
                    sidebar
                        .frame(width: HomeLayout.sidebarWidth)
                        // VoiceOver reads the lists first, then the open wishlist.
                        .accessibilitySortPriority(1)
                }
                // The one call site of the stack in every mode: rotation changes what surrounds it,
                // never its identity, so the open Detail keeps its state.
                NavigationStack(path: $path) {
                    homeRoot
                        .navigationDestination(for: Route.self) { route in
                            destination(route)
                        }
                }
            }
            .accessibilityElement(children: .contain)
            .environment(\.windowLayoutMode, mode)
            .onChange(of: mode, initial: true) { _, newMode in
                layoutMode = newMode
                // In `split` Home never leaves the screen, so only the first load may cover it.
                homeViewModel.showsOverlayOnReload = newMode != .split
            }
        }
        .onChange(of: autoSelectionInput, initial: true) { _, input in
            guard let id = HomeSelection.automaticSelection(input) else { return }
            select(id)
            createdWishlistId = nil
        }
        .onChange(of: isExcludedWishlistLoaded) { _, isLoaded in
            // A reload dropped the closed list, so the stale copy is gone.
            if isLoaded == false { excludedWishlistId = nil }
        }
        .onChange(of: showsSidebar) { _, isShown in
            // A full-window screen (Create, join, Edit info, Archived) just closed: it may have
            // changed the lists, and in `split` Home's root never reappears to reload them.
            guard isShown, hasLoadedOnce else { return }
            Task { await homeViewModel.getListWishlist(showLoading: false) }
        }
        .onChange(of: coordinator.pendingLink) { _, _ in
            applyPendingLink()
        }
        .onChange(of: shareDrainPresenter.itemsAddedCount) { _, _ in
            Task { await homeViewModel.getListWishlist(showLoading: false) }
        }
        .task {
            // Cold launch: the link may have been set before this view started observing.
            applyPendingLink()
            // Not awaited before the list: checkToken() (launch) and login/sign-up/Google
            // Sign-In already load the profile, so waiting on it here only delayed the list.
            await homeViewModel.getListWishlist()
            hasLoadedOnce = true
        }
        .task(id: authViewModel.hasProfileLoadFailed) {
            // Runs alongside the list load. Retries only a failed profile load after sign-in,
            // which would otherwise leave the profile empty for the whole session. Keyed on the
            // flag because Home usually appears before that load has failed.
            await authViewModel.reloadProfileIfLoadFailed()
        }
        .task(id: homeViewModel.isSessionExpired) {
            guard homeViewModel.isSessionExpired else { return }
            await authViewModel.handleSessionExpired()
        }
        .sheet(item: $activeSheet) { type in
            HomeAddSheet(
                type: type,
                bottomPadding: layoutMode == .phone ? 0 : 16,
                onScanQR: {
                    path.append(Route.scanQRCode)
                    activeSheet = nil
                },
                onCreateNew: {
                    path.append(Route.createNew)
                    activeSheet = nil
                }
            )
            .frame(idealWidth: layoutMode == .phone ? nil : 400)
            .presentationSizing(.fitted)
            // A fraction detent is taken of the fitted size on iPad, which crushed the sheet to a
            // sliver; there the fitted content height is the size, so only iPhone gets the detent.
            .presentationDetents(layoutMode == .phone ? [.fraction(0.2)] : [.large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $isShowProfile) {
            ProfileView()
                .environmentObject(authViewModel)
        }
        .overlayPreferenceValue(CoachMarkBoundsKey.self) { anchors in
            if !hasSeenHomeTutorial {
                HomeTutorialOverlayView(
                    anchors: anchors,
                    onComplete: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            hasSeenHomeTutorial = true
                        }
                    }
                )
            }
        }
        .showDialogIfNeeded(
            $isShowError, title: "You want to leave?",
            message: "You can login again later, please come back :3",
            onOk:  {
                authViewModel.logOut()
            }
        )
        .showDialogIfNeeded($showDeleteConfirm, title: "Are you sure to delete it?", message: "When you delete this wishlist, you can't recover it again.", onOk: {
            Task {
                guard let id = selectedWishlist?.0.id,
                      await homeViewModel.deleteWishlist(wishlistId: id) else { return }
                closeIfOpen(id)
            }
            showDeleteConfirm = false
        }, onCancel: {
            showDeleteConfirm = false
        })
        .showDialogIfNeeded($showLeaveConfirm, title: "Are you sure to leave this wishlist?", message: "Any gifts you picked in this list will be unpicked so others can choose them. You can join this wishlist later, please come back :3", showCancel: true, onOk: {
            Task {
                guard let id = selectedWishlist?.0.id,
                      await homeViewModel.leaveWishlist(wishlistId: id) else { return }
                closeIfOpen(id)
            }
            showLeaveConfirm = false
        }, onCancel: {
            showLeaveConfirm = false
        })
        .showFullScreenDialog($homeViewModel.isGettingList)
        .showFullScreenDialog($authViewModel.isShowProgress)
        .showDialogIfNeeded($homeViewModel.isShowError, title: "Something went wrong", message: homeViewModel.errorMessage)
    }

    /// The stack's root: the list or grid, or in `split` the empty pane under the open wishlist.
    /// The ZStack keeps one identity across modes, so rotating doesn't fire appear/disappear.
    private var homeRoot: some View {
        ZStack {
            if layoutMode == .split {
                HomeDetailPlaceholder(isLoading: listContent == .loading)
            } else {
                homeList
            }
        }
        .onAppear {
            homeAppeared = true
            // Coming back from a pushed screen: lists may have changed there. The first load
            // belongs to the `.task` above, so launch doesn't load twice. `split` reloads when the
            // sidebar returns instead, since this root sits under the open wishlist.
            guard hasLoadedOnce, layoutMode != .split else { return }
            Task { await homeViewModel.getListWishlist() }
        }
        .onDisappear {
            // In `split` the sidebar stays on screen, so its entrance must not replay.
            guard layoutMode != .split else { return }
            homeAppeared = false
        }
    }

    private var homeList: some View {
        BaseWishieScreen(
            background: {
                Color.obScreenBg
            },
            topBar: {
                HomeTopBar(
                    firstName: authViewModel.userInfo.firstName,
                    subtitle: headerSubtitle,
                    homeAppeared: homeAppeared,
                    onAddTapped: { activeSheet = .add },
                    onProfileTapped: { isShowProfile = true },
                    avatarUrl: authViewModel.userInfo.avatarUrl ?? ""
                )
                // Column edge: the bar insets itself 10pt, so 22 more reaches the 32pt gutter. The
                // -10 cancels BaseWishieScreen's own inset so the 720pt frame matches the tabs'.
                .padding(.horizontal, layoutMode == .column ? HomeLayout.columnGutter - 10 : 0)
                .frame(maxWidth: layoutMode == .column ? HomeLayout.columnMaxWidth : nil)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, layoutMode == .column ? -10 : 0)
            },
            content: {
                HomeTabSelector(selectedTab: $selectedTab, animation: animation)
                    .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selectedTab)
                    .opacity(homeAppeared ? 1 : 0)
                    .offset(y: homeAppeared ? 0 : 26)
                    .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.5).delay(0.18), value: homeAppeared)
                    .padding(.top, 8)
                    .padding(.bottom, 18)
                    .modifier(HomeColumnFrame(isColumn: layoutMode == .column, contentWidth: HomeLayout.tabSelectorWidth))
                    .padding(.horizontal, layoutMode == .column ? 0 : 16)
                listArea
                    .padding(.horizontal, layoutMode == .column ? 0 : 16)
                    // The grid carries its own gutter inside its scroll view, so the cards are not clipped.
                    .modifier(HomeColumnFrame(isColumn: layoutMode == .column && !isShowingGrid))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            },
            contentPadding: 0
        )
    }

    /// The `split` sidebar: today's greeting and tabs above the lists as compact cards.
    private var sidebar: some View {
        HomeSidebar {
            VStack(spacing: 0) {
                HomeTopBar(
                    firstName: authViewModel.userInfo.firstName,
                    subtitle: headerSubtitle,
                    homeAppeared: homeAppeared,
                    onAddTapped: { activeSheet = .add },
                    onProfileTapped: { isShowProfile = true },
                    avatarUrl: authViewModel.userInfo.avatarUrl ?? ""
                )
                // The bar insets itself 10pt; the sidebar's own padding already sets the edge.
                .padding(.horizontal, -10)
                HomeTabSelector(selectedTab: $selectedTab, animation: animation)
                    .animation(.spring(response: 0.25, dampingFraction: 0.8), value: selectedTab)
                    .opacity(homeAppeared ? 1 : 0)
                    .offset(y: homeAppeared ? 0 : 26)
                    .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.5).delay(0.18), value: homeAppeared)
                    .padding(.top, 8)
                    .padding(.bottom, 18)
            }
        } list: {
            sidebarListArea
        } onArchivedTapped: {
            path.append(.archivedWishlists)
        }
        // A widget link at launch can cover the root before it ever appears, so the sidebar
        // starts the entrance itself.
        .onAppear { homeAppeared = true }
    }

    @ViewBuilder
    private var sidebarListArea: some View {
        switch listContent {
        case .list:
            HomeSidebarList(
                entries: orderedWishlists,
                selectedId: HomeSelection.openWishlistId(in: path),
                isOwnList: selectedTab == .myList,
                currentUserId: currentUserId,
                tutorialExample: tutorialExample,
                animation: animation,
                homeAppeared: homeAppeared,
                tab: selectedTab,
                actions: wishlistActions,
                onRefresh: refreshList
            )
        case .loading, .failed, .empty:
            listArea
                .padding(.horizontal, HomeLayout.sidebarPadding)
        }
    }

    @ViewBuilder
    private var listArea: some View {
        switch listContent {
        case .loading:
            // The full-screen loading overlay covers the first load; keep the area
            // blank so the empty state can't flash before the lists arrive.
            Color.clear
        case .failed:
            HomeLoadFailedState(
                onRetry: { Task { await homeViewModel.getListWishlist() } },
                onRefresh: refreshList
            )
        case .empty:
            HomeEmptyState(
                selectedTab: selectedTab,
                action: {
                    path.append(selectedTab == .myList ? Route.createNew : Route.scanQRCode)
                    activeSheet = nil
                },
                onRefresh: refreshList
            )
        case .list where layoutMode == .column:
            HomeWishlistGrid(
                entries: orderedWishlists,
                isOwnList: selectedTab == .myList,
                currentUserId: currentUserId,
                tutorialExample: tutorialExample,
                animation: animation,
                homeAppeared: homeAppeared,
                tab: selectedTab,
                actions: wishlistActions,
                onRefresh: refreshList
            )
        case .list:
            HomePhoneList(
                entries: orderedWishlists,
                isOwnList: selectedTab == .myList,
                currentUserId: currentUserId,
                tutorialExample: tutorialExample,
                animation: animation,
                homeAppeared: homeAppeared,
                tab: selectedTab,
                actions: wishlistActions,
                onRefresh: refreshList
            )
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .createNew:
            CreateWishListScreen(path: $path)
        case .scanQRCode:
            ScanQRScreen(path: $path)
        case .createSuccess(wishlist: let wishlist):
            CreateWishlistSuccessScreen(path: $path, wishlist: wishlist, onBackToHome: { id in
                // Only `split` opens the new list; elsewhere "Back to Home" means the list or grid.
                guard layoutMode == .split else { return }
                createdWishlistId = id
            })
        case .qrCodeScreen(wishlist: let wishlist):
            WishlistQRCodeView(wishlist: wishlist)
        case .wishListInfoScreen(let preview):
            WishListInformationView(preview: preview, path: $path)
        case .editWishlistInfo(wishlistId: let id, user: let user):
            EditWishlistInfoView(wishlistId: id, user: user)
        case .wishListDetailScreen(wishlistId: let id, isFromInfo: let isFromInfo):
            detail(wishlistId: id, isFromInfo: isFromInfo)
        case .archivedWishlists:
            ArchivedWishlistsView()
        default:
            EmptyView()
        }
    }

    private func detail(wishlistId: String, isFromInfo: Bool) -> some View {
        let entry = homeViewModel.entry(for: wishlistId)
        return WishlistDetailView(
            wishlistId: wishlistId,
            wishlist: entry?.0,
            owner: entry?.1,
            showsBackButton: !showsSidebar,
            onClose: { reason in closeDetail(reason) },
            onWishlistChange: { homeViewModel.applyUpdatedWishlist($0) },
            onEditInfo: { path.append(.editWishlistInfo(wishlistId: wishlistId, user: entry?.1 ?? authViewModel.userInfo)) }
        )
        // A new identity per list, so nothing typed or presented in one list leaks into the next.
        .id(wishlistId)
        // Only a tapped Home card is a zoom source; widget links and the QR join push from nowhere.
        // Not tied to `entry`: loading or dropping lists must not swap the modifier's branch,
        // which would give the on-screen Detail a new identity and reset it.
        .modifier(PhoneZoomTransition(
            isEnabled: !isFromInfo && zoomSourceId == wishlistId,
            sourceID: wishlistId,
            namespace: animation
        ))
    }

    /// `split`: opens a wishlist in the pane by replacing the path, without a push animation.
    /// The destination's `.id` gives each list fresh state, so fast taps never show the previous
    /// list's sheet or dialog.
    private func select(_ id: String) {
        guard HomeSelection.openWishlistId(in: path) != id else { return }
        replacePathWithoutAnimation([.wishListDetailScreen(wishlistId: id, isFromInfo: false)])
    }

    /// After deleting, archiving or leaving a list: if it is the open one, close it so the pane
    /// never keeps showing it. The view model's reload may have failed and left it in the lists,
    /// so it is excluded from reselection either way.
    private func closeIfOpen(_ id: String) {
        guard HomeSelection.openWishlistId(in: path) == id else { return }
        excludedWishlistId = id
        replacePathWithoutAnimation([])
    }

    private func replacePathWithoutAnimation(_ newPath: [Route]) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) { path = newPath }
    }

    private func closeDetail(_ reason: WishlistDetailCloseReason) {
        let isSplit = layoutMode == .split
        switch reason {
        case .back:
            path = HomeSelection.pathAfterClosingDetail(path)
        case .noLongerMember where isSplit:
            // Excluded so the stale copy can't reopen it; the reload then drops it. Elsewhere
            // Home's root reloads when it reappears.
            excludedWishlistId = HomeSelection.openWishlistId(in: path)
            replacePathWithoutAnimation(HomeSelection.pathAfterClosingDetail(path))
            Task { await homeViewModel.getListWishlist(showLoading: false) }
        case .noLongerMember:
            path = HomeSelection.pathAfterClosingDetail(path)
        }
    }

    private func applyPendingLink() {
        guard let link = coordinator.consumePendingLink() else { return }
        // Clear anything covering Home so the widget tap lands visibly and repeated links don't stack.
        activeSheet = nil
        isShowProfile = false
        switch link {
        case .wishlist(let id) where layoutMode == .split:
            // Opens in the pane like a sidebar tap, even when the list isn't loaded yet.
            replacePathWithoutAnimation([.wishListDetailScreen(wishlistId: id, isFromInfo: false)])
        case .wishlist(let id):
            path = [.wishListDetailScreen(wishlistId: id, isFromInfo: false)]
        case .create:
            path = [.createNew]
        }
    }

    /// Pull-to-refresh. Runs in an unstructured Task so SwiftUI cancelling the refreshable
    /// action doesn't propagate into the network request.
    private func refreshList() async {
        // Not awaited: a profile retry must not hold up the list or the refresh indicator.
        Task { await authViewModel.reloadProfileIfLoadFailed() }
        await Task { await homeViewModel.getListWishlist(showLoading: false) }.value
    }
}

/// The zoom from a Home card into its Detail. iPhone only: on iPad the list opens beside the
/// sidebar or over a grid where the zoom has no card to come from after a rotation.
private struct PhoneZoomTransition: ViewModifier {
    let isEnabled: Bool
    let sourceID: String
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if isEnabled, UIDevice.current.userInterfaceIdiom == .phone {
            content.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            content
        }
    }
}

/// In `column` mode, holds a Home section to the centred, width-capped column so the header,
/// tabs and grid share one leading edge. Other modes are untouched.
private struct HomeColumnFrame: ViewModifier {
    let isColumn: Bool
    /// A fixed width for the content, leading-aligned in the column. Nil fills the column.
    var contentWidth: CGFloat?

    func body(content: Content) -> some View {
        if isColumn {
            content
                .frame(width: contentWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, HomeLayout.columnGutter)
                .frame(maxWidth: HomeLayout.columnMaxWidth)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}
