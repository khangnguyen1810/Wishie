//
//  HomePhoneList.swift
//  Wishie
//

import SwiftUI
import DotLottie

/// Home's single-column list: the nearest list as a featured card, the rest as compact cards.
struct HomePhoneList: View {
    /// Already in display order: the featured entry first.
    let entries: [(WishlistModel, UserModel)]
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
            LazyVStack(spacing: 14) {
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
                        WishlistRow(
                            wishlist: entry,
                            index: index,
                            animation: animation,
                            homeAppeared: homeAppeared,
                            onOpen: { actions.open(entry.0.id) }
                        ) {
                            if index == 0 {
                                HomeFeaturedCard(
                                    wishlist: entry.0,
                                    owner: entry.1,
                                    isOwnList: isOwnList,
                                    currentUserId: currentUserId
                                )
                            } else {
                                HomeCompactCard(
                                    wishlist: entry.0,
                                    owner: entry.1,
                                    isOwnList: isOwnList,
                                    currentUserId: currentUserId
                                )
                            }
                        } contextMenu: {
                            HomeWishlistContextMenu(entry: entry, tab: tab, actions: actions)
                        }
                    }
                }
            }
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            withAnimation(.easeOut(duration: 0.2)) { isRefreshing = true }
            await onRefresh()
            withAnimation(.easeIn(duration: 0.2)) { isRefreshing = false }
        }
    }
}

/// The gift Lottie shown at the top of a Home list while pull-to-refresh runs.
struct HomeRefreshIndicator: View {
    var body: some View {
        DotLottieAnimation(
            fileName: "giftloading",
            config: AnimationConfig(autoplay: true, loop: true)
        )
        .view()
        .frame(width: 56, height: 56)
        .transition(.opacity.combined(with: .scale(scale: 0.8)))
    }
}

#Preview {
    @Previewable @Namespace var animation
    let owner = UserModel()
    let entries = [
        (WishlistModel(name: "Birthday", dueDate: Date().addingTimeInterval(86_400 * 5), items: [], themeColor: "coral", userCreateId: "me"), owner),
        (WishlistModel(name: "Christmas", dueDate: Date().addingTimeInterval(86_400 * 20), items: [], themeColor: "mint", userCreateId: "me"), owner)
    ]
    HomePhoneList(
        entries: entries,
        isOwnList: true,
        currentUserId: "me",
        tutorialExample: nil,
        animation: animation,
        homeAppeared: true,
        tab: .myList,
        actions: .preview,
        onRefresh: {}
    )
    .padding(.horizontal, 16)
    .background(Color.obScreenBg)
}
