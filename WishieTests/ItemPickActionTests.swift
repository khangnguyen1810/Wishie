// WishieTests/ItemPickActionTests.swift
import Testing
@testable import Wishie

struct ItemPickActionTests {
    @Test func ownerNeverGetsAPickControl() {
        let free = WishlistItem(id: "i1")
        let pickedByOther = WishlistItem(id: "i2", pickedUserId: "friend", isPicked: true)

        #expect(ItemPickAction.resolve(item: free, isOwner: true, currentUserId: "me") == .hidden)
        #expect(ItemPickAction.resolve(item: pickedByOther, isOwner: true, currentUserId: "me") == .hidden)
    }

    @Test func memberCanPickAFreeItem() {
        let item = WishlistItem(id: "i1")

        #expect(ItemPickAction.resolve(item: item, isOwner: false, currentUserId: "me") == .pick)
    }

    @Test func memberCanUnpickTheirOwnPick() {
        let item = WishlistItem(id: "i1", pickedUserId: "me", isPicked: true)

        #expect(ItemPickAction.resolve(item: item, isOwner: false, currentUserId: "me") == .unpick)
    }

    @Test func memberSeesAnotherMembersPickAsTaken() {
        let item = WishlistItem(id: "i1", pickedUserId: "friend", isPicked: true)

        #expect(ItemPickAction.resolve(item: item, isOwner: false, currentUserId: "me") == .pickedByOther)
    }

    @Test func aPickWithNoKnownPickerOrNoSignedInUserIsTreatedAsTaken() {
        let anonymousPick = WishlistItem(id: "i1", pickedUserId: nil, isPicked: true)
        let myPick = WishlistItem(id: "i2", pickedUserId: "me", isPicked: true)

        #expect(ItemPickAction.resolve(item: anonymousPick, isOwner: false, currentUserId: "me") == .pickedByOther)
        #expect(ItemPickAction.resolve(item: myPick, isOwner: false, currentUserId: nil) == .pickedByOther)
    }

    @Test func aStalePickerIdOnAnUnpickedItemDoesNotOfferUnpick() {
        let item = WishlistItem(id: "i1", pickedUserId: "me", isPicked: false)

        #expect(ItemPickAction.resolve(item: item, isOwner: false, currentUserId: "me") == .pick)
    }
}
