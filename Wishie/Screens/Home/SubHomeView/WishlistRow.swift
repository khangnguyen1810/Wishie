//
//  WishlistRow.swift
//  Wishie
//

import SwiftUI

/// What a Home card can ask Home to do. Home decides how (push, select in the pane, confirm first).
struct HomeWishlistActions {
    var open: (String) -> Void
    var editInfo: ((WishlistModel, UserModel)) -> Void
    var archive: (String) -> Void
    var delete: ((WishlistModel, UserModel)) -> Void
    var leave: ((WishlistModel, UserModel)) -> Void

    static let preview = HomeWishlistActions(
        open: { _ in },
        editInfo: { _ in },
        archive: { _ in },
        delete: { _ in },
        leave: { _ in }
    )
}

/// The long-press menu of a Home card: owners edit, archive or delete, members leave.
struct HomeWishlistContextMenu: View {
    let entry: (WishlistModel, UserModel)
    let tab: HomeView.HomeTab
    let actions: HomeWishlistActions

    init(entry: (WishlistModel, UserModel), tab: HomeView.HomeTab, actions: HomeWishlistActions) {
        self.entry = entry
        self.tab = tab
        self.actions = actions
    }

    var body: some View {
        switch tab {
        case .myList:
            Button {
                actions.editInfo(entry)
            } label: {
                Label("Change info", systemImage: "pencil")
            }
            Button {
                actions.archive(entry.0.id)
            } label: {
                Label("Archive", systemImage: "archivebox")
            }
            Button(role: .destructive) {
                actions.delete(entry)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        case .friendsList:
            Button(role: .destructive) {
                actions.leave(entry)
            } label: {
                Label("Leave", systemImage: "rectangle.portrait.and.arrow.right")
            }
        }
    }
}

/// A Home card as a button that opens the wishlist, with its context menu and the entrance animation.
struct WishlistRow<Card: View, Menu: View>: View {
    var wishlist: (WishlistModel, UserModel)
    var index: Int
    var animation: Namespace.ID
    var homeAppeared: Bool
    var onOpen: () -> Void
    var card: () -> Card
    var contextMenu: () -> Menu

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.windowLayoutMode) private var layoutMode

    /// The rise-in is kept on iPhone; on iPad's wider grid it is dropped for Reduce Motion.
    private var risesIn: Bool { !(reduceMotion && layoutMode != .phone) }

    init(
        wishlist: (WishlistModel, UserModel),
        index: Int,
        animation: Namespace.ID,
        homeAppeared: Bool,
        onOpen: @escaping () -> Void,
        @ViewBuilder card: @escaping () -> Card,
        @ViewBuilder contextMenu: @escaping () -> Menu
    ) {
        self.wishlist = wishlist
        self.index = index
        self.animation = animation
        self.homeAppeared = homeAppeared
        self.onOpen = onOpen
        self.card = card
        self.contextMenu = contextMenu
    }

    var body: some View {
        Button(action: onOpen) {
            card()
        }
        .buttonStyle(.plain)
        .opacity(homeAppeared ? 1 : 0)
        .offset(y: homeAppeared || !risesIn ? 0 : 26)
        .animation(
            .timingCurve(0.22, 1, 0.36, 1, duration: 0.5)
                .delay(0.24 + Double(min(index, 6)) * 0.08),
            value: homeAppeared
        )
        .matchedTransitionSource(id: wishlist.0.id, in: animation)
        .contextMenu { contextMenu() }
    }
}
