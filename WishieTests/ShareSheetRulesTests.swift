//
//  ShareSheetRulesTests.swift
//  WishieTests
//

import Foundation
import Testing
@testable import Wishie

struct ShareSheetRulesTests {
    private let list = ShareListOption(id: "w1", name: "Birthday Bash", theme: "coral", daysLeftText: "12d")

    // MARK: - Link

    private static let shopeeText = "Cơ hội sở hữu (SẴN) Đèn ngủ DONUT bánh rán decor để bàn, treo tường thủy tinh Cảm Ứng 3 màu Sạc pin đế Gỗ 148 với giá chỉ 452.000₫! Mua ngay trên Shopee! https://vn.shp.ee/uFPhvmUR"

    @Test func attachedURLWinsOverText() {
        let url = ShareSheetRules.link(
            attachedURLs: [URL(string: "https://tiki.vn/p/1.html?utm_source=x")!],
            sharedTexts: ["See https://shopee.vn/other"]
        )
        #expect(url?.absoluteString == "https://tiki.vn/p/1.html")
    }

    @Test func textIsUsedWhenNoAttachedURL() {
        let url = ShareSheetRules.link(attachedURLs: [], sharedTexts: ["Giảm 50% https://s.shopee.vn/abc123 mua ngay"])
        #expect(url?.absoluteString == "https://s.shopee.vn/abc123")
    }

    @Test func nonWebAttachedURLFallsBackToText() {
        let url = ShareSheetRules.link(
            attachedURLs: [URL(string: "file:///tmp/a.txt")!],
            sharedTexts: ["https://a.com/x"]
        )
        #expect(url?.absoluteString == "https://a.com/x")
    }

    @Test func shopeeShareTextFindsShortLink() {
        let url = ShareSheetRules.link(attachedURLs: [], sharedTexts: [Self.shopeeText])
        #expect(url?.absoluteString == "https://vn.shp.ee/uFPhvmUR")
    }

    /// Apps such as Shopee can hand the whole message over as a "URL" attachment: it isn't a web
    /// URL, but the link inside its text still is.
    @Test func linkInsideNonWebAttachedURLIsFound() throws {
        let encoded = try #require(Self.shopeeText.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed))
        let wholeMessage = try #require(URL(string: encoded))
        let url = ShareSheetRules.link(attachedURLs: [wholeMessage], sharedTexts: [])
        #expect(url?.absoluteString == "https://vn.shp.ee/uFPhvmUR")
    }

    @Test func laterTextIsUsedWhenEarlierHasNoLink() {
        let url = ShareSheetRules.link(attachedURLs: [], sharedTexts: ["Đèn ngủ DONUT", Self.shopeeText])
        #expect(url?.absoluteString == "https://vn.shp.ee/uFPhvmUR")
    }

    @Test func noLinkAnywhereIsNil() {
        #expect(ShareSheetRules.link(attachedURLs: [], sharedTexts: ["no link here"]) == nil)
        #expect(ShareSheetRules.link(attachedURLs: [], sharedTexts: []) == nil)
    }

    // MARK: - Messages

    @Test func blockingMessages() {
        #expect(ShareSheetRules.blockingMessage(for: .signedOut) == "Open Wishie and sign in first.")
        #expect(ShareSheetRules.blockingMessage(for: .noLists) == "Create a list in Wishie first.")
        #expect(ShareSheetRules.blockingMessage(for: .ready(options: [list], preselectedId: "w1")) == nil)
    }

    @Test func inboxErrorMessages() {
        #expect(ShareSheetRules.message(for: .full) == "Open Wishie to finish adding your saved items first.")
        #expect(ShareSheetRules.message(for: .unavailable) == ShareSheetCopy.saveFailed)
        #expect(ShareSheetRules.message(for: .writeFailed) == ShareSheetCopy.saveFailed)
    }

    @Test func savedMessageNamesTheList() {
        #expect(ShareSheetCopy.saved(listName: "Birthday Bash") == "Saved! It'll appear in Birthday Bash when you open Wishie.")
    }

    // MARK: - Name

    @Test func previewTitleFillsUntouchedName() {
        #expect(ShareSheetRules.nameAfterPreview(current: "", isEdited: false, previewTitle: "Nike Air Max") == "Nike Air Max")
    }

    @Test func previewTitleNeverOverwritesUserInput() {
        #expect(ShareSheetRules.nameAfterPreview(current: "My shoes", isEdited: true, previewTitle: "Nike") == "My shoes")
        // Typed and then cleared is still the user's choice.
        #expect(ShareSheetRules.nameAfterPreview(current: "", isEdited: true, previewTitle: "Nike") == "")
    }

    // MARK: - Pending item

    @Test func pendingItemCarriesTheSelection() throws {
        let id = UUID()
        let createdAt = Date(timeIntervalSince1970: 1_800_000_000)
        let url = try #require(URL(string: "https://shopee.vn/p-i.1.2"))

        let item = ShareSheetRules.pendingItem(
            id: id, userId: "u1", list: list, url: url, name: "  Nike Air Max \n", createdAt: createdAt
        )

        #expect(item == PendingShareItem(
            version: PendingShareItem.currentVersion,
            id: id.uuidString,
            userId: "u1",
            wishlistId: "w1",
            wishlistName: "Birthday Bash",
            url: "https://shopee.vn/p-i.1.2",
            name: "Nike Air Max",
            imageFile: nil,
            createdAt: createdAt,
            attemptCount: 0
        ))
        #expect(UUID(uuidString: item.id) != nil)
    }

    // MARK: - Host and accessibility

    @Test func hostLabelDropsWWW() throws {
        #expect(ShareSheetRules.hostLabel(for: try #require(URL(string: "https://www.tiki.vn/p/1"))) == "tiki.vn")
        #expect(ShareSheetRules.hostLabel(for: try #require(URL(string: "https://shopee.vn/x"))) == "shopee.vn")
    }

    @Test(arguments: [
        ("12d", true, "Birthday Bash, 12 days left, selected"),
        ("1d", false, "Birthday Bash, 1 day left"),
        ("Today", false, "Birthday Bash, today"),
        ("Past", true, "Birthday Bash, past, selected"),
    ])
    func rowAccessibilityLabel(daysLeftText: String, isSelected: Bool, expected: String) {
        let option = ShareListOption(id: "w1", name: "Birthday Bash", theme: "coral", daysLeftText: daysLeftText)
        #expect(ShareSheetRules.accessibilityLabel(for: option, isSelected: isSelected) == expected)
    }
}
