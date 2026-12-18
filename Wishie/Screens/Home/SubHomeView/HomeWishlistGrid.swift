//
//  HomeWishlistGrid.swift
//  Wishie
//

import SwiftUI

/// Measurements of Home's iPad layouts: `column` (portrait) and `split` (landscape).
enum HomeLayout {
    /// Widest the content column gets, gutters included.
    static let columnMaxWidth: CGFloat = 720
    static let columnGutter: CGFloat = 32
    static let gridSpacing: CGFloat = 24
    static let tabSelectorWidth: CGFloat = 420

    /// `split` (iPad landscape): the sidebar of lists beside the open wishlist.
    static let sidebarWidth: CGFloat = 340
    static let sidebarPadding: CGFloat = 20
    static let sidebarCardSpacing: CGFloat = 12

    private static let tiltDegrees: [Double] = [-1, 1, 0.8, -0.8]

    /// A slight, repeating tilt that gives the grid its sticker look.
    static func gridTilt(at index: Int) -> Angle {
        .degrees(tiltDegrees[index % tiltDegrees.count])
    }
}

/// Home's two-column grid of featured cards for `column` mode.
struct HomeWishlistGrid: View {
    /// Already in display order: the nearest list first.
    let entries: [(WishlistModel, UserModel)]
    let isOwnList: Bool
    let currentUserId: String?
    /// Non-nil while the first-run tutorial runs; it replaces the first card.
    let tutorialExample: (WishlistModel, UserModel)?
    let animation: Namespace.ID
    let homeAppeared: Bool
    let tab: HomeView.HomeTab
    let actions: HomeWishlistActions
    let onRefresh: () async -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isRefreshing = false

    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: HomeLayout.gridSpacing), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if isRefreshing {
                    HomeRefreshIndicator()
                }
                grid
            }
            // The gutter lives inside the scroll content: the scroll view spans the window, so
            // tilted corners have room, the margins scroll, and nothing paints outside it.
            .padding(.horizontal, HomeLayout.columnGutter)
            .frame(maxWidth: HomeLayout.columnMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .refreshable {
            withAnimation(.easeOut(duration: 0.2)) { isRefreshing = true }
            await onRefresh()
            withAnimation(.easeIn(duration: 0.2)) { isRefreshing = false }
        }
    }

    private var grid: some View {
            LazyVGrid(columns: columns, spacing: HomeLayout.gridSpacing) {
                if let tutorialExample {
                    HomeFeaturedCard(
                        wishlist: tutorialExample.0,
                        owner: tutorialExample.1,
                        isOwnList: true,
                        currentUserId: currentUserId,
                        reservesTwoNameLines: true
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
                            HomeFeaturedCard(
                                wishlist: entry.0,
                                owner: entry.1,
                                isOwnList: isOwnList,
                                currentUserId: currentUserId,
                                reservesTwoNameLines: true
                            )
                        } contextMenu: {
                            HomeWishlistContextMenu(entry: entry, tab: tab, actions: actions)
                        }
                        .rotationEffect(HomeLayout.gridTilt(at: index))
                    }
                }
            }
            .padding(.vertical, 12)
            .padding(.bottom, 32)
    }
}

#Preview {
    @Previewable @Namespace var animation
    let owner = UserModel()
    let entries = [
        (WishlistModel(name: "Noel 2027", dueDate: Date().addingTimeInterval(86_400 * 5), items: [], themeColor: "coral", userCreateId: "me"), owner),
        (WishlistModel(name: "A birthday party with a very long name", dueDate: Date().addingTimeInterval(86_400 * 20), items: [], themeColor: "mint", userCreateId: "me"), owner),
        (WishlistModel(name: "Housewarming", dueDate: Date().addingTimeInterval(86_400 * 40), items: [], themeColor: "coral", userCreateId: "me"), owner)
    ]
    HomeWishlistGrid(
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
    .background(Color.obScreenBg)
}
