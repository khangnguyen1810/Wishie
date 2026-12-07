//
//  ItemPickAction.swift
//  Wishie
//

import Foundation

/// Which pick control the item sheet shows for the current user.
enum ItemPickAction: Equatable, Sendable {
    /// The owner can't pick in their own list (the server answers 403), so there's no control.
    case hidden
    case pick
    /// The current user holds the pick and can release it.
    case unpick
    /// Someone else holds the pick: shown disabled so the state is still visible.
    case pickedByOther

    static func resolve(item: WishlistItem, isOwner: Bool, currentUserId: String?) -> ItemPickAction {
        guard !isOwner else { return .hidden }
        guard item.isPicked else { return .pick }
        guard let currentUserId, item.pickedUserId == currentUserId else { return .pickedByOther }
        return .unpick
    }
}
