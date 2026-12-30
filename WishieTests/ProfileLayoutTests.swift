//
//  ProfileLayoutTests.swift
//  WishieTests
//

import Testing
import CoreGraphics
@testable import Wishie

struct ProfileLayoutTests {
    @Test(arguments: [
        (402, false), (834, false), (999, false),
        (1000, true), (1194, true), (1366, true),
    ] as [(CGFloat, Bool)])
    func splitDependsOnWidth(width: CGFloat, expected: Bool) {
        #expect(ProfileLayout.usesSplit(for: width) == expected)
    }

    @Test(arguments: [
        ([], ProfileLayout.SplitState(section: .personalInfo, path: [])),
        ([.editProfile], ProfileLayout.SplitState(section: .personalInfo, path: [.editProfile])),
        ([.editInterests], ProfileLayout.SplitState(section: .interests, path: [])),
        ([.archivedWishlists], ProfileLayout.SplitState(section: .archived, path: [])),
    ] as [([Route], ProfileLayout.SplitState)])
    func stackedPathBecomesSplitState(path: [Route], expected: ProfileLayout.SplitState) {
        #expect(ProfileLayout.splitState(fromStacked: path) == expected)
    }

    @Test(arguments: [
        (ProfileLayout.SplitState(section: .personalInfo, path: []), []),
        (ProfileLayout.SplitState(section: .personalInfo, path: [.editProfile]), [.editProfile]),
        (ProfileLayout.SplitState(section: .interests, path: []), [.editInterests]),
        (ProfileLayout.SplitState(section: .archived, path: []), [.archivedWishlists]),
    ] as [(ProfileLayout.SplitState, [Route])])
    func splitStateBecomesStackedPath(state: ProfileLayout.SplitState, expected: [Route]) {
        #expect(ProfileLayout.stackedPath(from: state) == expected)
    }

    @Test func interestItemsFollowCatalogOrderAndSkipUnknownIds() {
        let catalog = [
            HobbyCategory(id: "a", title: "A", items: [
                HobbyItem(id: "music", name: "Music", emoji: "🎵"),
                HobbyItem(id: "gaming", name: "Gaming", emoji: "🎮"),
            ]),
            HobbyCategory(id: "b", title: "B", items: [
                HobbyItem(id: "cooking", name: "Cooking", emoji: "🍳"),
            ]),
        ]

        let items = ProfileLayout.interestItems(for: ["cooking", "retired_id", "music"], in: catalog)

        #expect(items.map(\.id) == ["music", "cooking"])
    }

    @Test(arguments: [(0, "None yet"), (1, "1 picked"), (6, "6 picked")] as [(Int, String)])
    func interestsHint(count: Int, expected: String) {
        #expect(ProfileLayout.interestsHint(count: count) == expected)
    }

    @Test(arguments: [
        ([], "Pick some to get better gift ideas"),
        (["retired_id"], "Pick some to get better gift ideas"),
        (["music"], "Music"),
        (["reading", "music", "gaming"], "Reading, Music, Gaming"),
        (["traveling", "gaming", "retired_id", "music", "reading"], "Reading, Music, Gaming +1"),
    ] as [([String], String)])
    func interestsSummary(ids: [String], expected: String) {
        let catalog = [
            HobbyCategory(id: "a", title: "A", items: [
                HobbyItem(id: "reading", name: "Reading", emoji: "📚"),
                HobbyItem(id: "music", name: "Music", emoji: "🎵"),
            ]),
            HobbyCategory(id: "b", title: "B", items: [
                HobbyItem(id: "gaming", name: "Gaming", emoji: "🎮"),
                HobbyItem(id: "traveling", name: "Traveling", emoji: "✈️"),
            ]),
        ]

        #expect(ProfileLayout.interestsSummary(for: ids, in: catalog) == expected)
    }

    /// After a failed load the list is empty because it is unknown, so don't suggest picking again.
    @Test func interestsSummaryDoesNotInviteWhenTheProfileDidNotLoad() {
        #expect(ProfileLayout.interestsSummary(for: [], didLoad: false) == "-")
        #expect(ProfileLayout.interestsSummary(for: ["music"], didLoad: false) == "Music")
    }
}
