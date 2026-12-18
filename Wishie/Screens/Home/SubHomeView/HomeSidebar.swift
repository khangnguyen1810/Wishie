//
//  HomeSidebar.swift
//  Wishie
//
//  The wishlist column beside the open wishlist in Home's `split` layout (iPad landscape).
//

import SwiftUI

/// Sidebar chrome: a fixed header, a list that fills and scrolls, and the Archived link at the
/// bottom. Its slightly darker fill and trailing divider set it apart from the Detail pane.
struct HomeSidebar<Header: View, List: View>: View {
    let header: Header
    let list: List
    let onArchivedTapped: () -> Void

    init(
        @ViewBuilder header: () -> Header,
        @ViewBuilder list: () -> List,
        onArchivedTapped: @escaping () -> Void
    ) {
        self.header = header()
        self.list = list()
        self.onArchivedTapped = onArchivedTapped
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, HomeLayout.sidebarPadding)
            list
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            archivedLink
                .padding(.horizontal, HomeLayout.sidebarPadding)
        }
        .background(Color.sidebarBg.ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.sidebarDivider)
                .frame(width: 1)
                .ignoresSafeArea()
        }
    }

    private var archivedLink: some View {
        Button(action: onArchivedTapped) {
            HStack(spacing: 10) {
                Image(systemName: "archivebox")
                    .font(.wishiesSymbol(17))
                    .accessibilityHidden(true)
                Text("Archived wishlists")
                    .font(.wishies(.bold, 16))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.obInk)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 8)
    }
}

/// The sidebar's wishlists as compact cards in display order, with the open one highlighted.
struct HomeSidebarList: View {
    /// Already in display order: the nearest list first.
    let entries: [(WishlistModel, UserModel)]
    /// The wishlist open in the pane. Nil, or an id from the other tab, highlights nothing.
    let selectedId: String?
    let isOwnList: Bool
    let currentUserId: String?
    /// Non-nil while the first-run tutorial runs; it replaces the real cards.
    let tutorialExample: (WishlistModel, UserModel)?
    let animation: Namespace.ID
    let homeAppeared: Bool
    let tab: HomeView.HomeTab
    let actions: HomeWishlistActions
    let onRefresh: () async -> Void

    @State private var isRefreshing = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: HomeLayout.sidebarCardSpacing) {
                if isRefreshing {
                    HomeRefreshIndicator()
                }
                if let tutorialExample {
                    HomeCompactCard(
                        wishlist: tutorialExample.0,
                        owner: tutorialExample.1,
                        isOwnList: true,
                        currentUserId: currentUserId
                    )
                    .anchorPreference(key: CoachMarkBoundsKey.self, value: .bounds) { ["homeExampleItem": $0] }
                    .allowsHitTesting(false)
                    .opacity(0.95)
                } else {
                    ForEach(Array(entries.enumerated()), id: \.element.0.id) { index, entry in
                        let isSelected = entry.0.id == selectedId
                        WishlistRow(
                            wishlist: entry,
                            index: index,
                            animation: animation,
                            homeAppeared: homeAppeared,
                            onOpen: { actions.open(entry.0.id) }
                        ) {
                            HomeCompactCard(
                                wishlist: entry.0,
                                owner: entry.1,
                                isOwnList: isOwnList,
                                currentUserId: currentUserId,
                                isSelected: isSelected
                            )
                        } contextMenu: {
                            HomeWishlistContextMenu(entry: entry, tab: tab, actions: actions)
                        }
                        // On the button itself: it is the element VoiceOver reads for the card.
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
            .padding(.horizontal, HomeLayout.sidebarPadding)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            withAnimation(.easeOut(duration: 0.2)) { isRefreshing = true }
            await onRefresh()
            withAnimation(.easeIn(duration: 0.2)) { isRefreshing = false }
        }
    }
}

// MARK: - Previews

private struct HomeSidebarPreview: View {
    let tab: HomeView.HomeTab

    @Namespace private var animation
    @State private var selectedTab: HomeView.HomeTab

    init(tab: HomeView.HomeTab) {
        self.tab = tab
        _selectedTab = State(initialValue: tab)
    }

    private var entries: [(WishlistModel, UserModel)] {
        let owner = UserModel()
        return [
            (WishlistModel(id: "noel", name: "Noel 2027", dueDate: Date().addingTimeInterval(86_400 * 11), items: [], themeColor: "coral", userCreateId: "me"), owner),
            (WishlistModel(id: "birthday", name: "Birthday", dueDate: Date().addingTimeInterval(86_400 * 30), items: [], themeColor: "mint", userCreateId: "me"), owner),
            (WishlistModel(id: "house", name: "Housewarming", dueDate: Date().addingTimeInterval(86_400 * 60), items: [], themeColor: "coral", userCreateId: "me"), owner)
        ]
    }

    var body: some View {
        HStack(spacing: 0) {
            HomeSidebar {
                VStack(spacing: 0) {
                    HomeTopBar(
                        firstName: "Khang",
                        subtitle: "3 coming up",
                        homeAppeared: true,
                        onAddTapped: {},
                        onProfileTapped: {},
                        avatarUrl: ""
                    )
                    .padding(.horizontal, -10)
                    HomeTabSelector(selectedTab: $selectedTab, animation: animation)
                        .padding(.vertical, 12)
                }
            } list: {
                HomeSidebarList(
                    entries: entries,
                    selectedId: "birthday",
                    isOwnList: tab == .myList,
                    currentUserId: "me",
                    tutorialExample: nil,
                    animation: animation,
                    homeAppeared: true,
                    tab: tab,
                    actions: .preview,
                    onRefresh: {}
                )
            } onArchivedTapped: {}
            .frame(width: HomeLayout.sidebarWidth)
            HomeDetailPlaceholder(isLoading: false)
        }
        .environment(\.windowLayoutMode, .split)
    }
}

#Preview("Sidebar, my lists", traits: .landscapeLeft) {
    HomeSidebarPreview(tab: .myList)
}

#Preview("Sidebar, friends' lists", traits: .landscapeLeft) {
    HomeSidebarPreview(tab: .friendsList)
}
