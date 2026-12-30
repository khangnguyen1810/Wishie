//
//  ProfileLayout.swift
//  Wishie
//

import SwiftUI

/// The parts of the profile that the iPad landscape sidebar lists.
enum ProfileSection: CaseIterable, Hashable, Sendable {
    case personalInfo
    case interests
    case archived

    var title: String {
        switch self {
        case .personalInfo: "Personal info"
        case .interests: "Interests"
        case .archived: "Archived wishlists"
        }
    }

    /// The route that pushes this section in the stacked layout. Personal info is the stack's root there.
    var stackedRoute: Route? {
        switch self {
        case .personalInfo: nil
        case .interests: .editInterests
        case .archived: .archivedWishlists
        }
    }
}

/// Sizes and rules for the profile on wide windows: a sidebar of sections beside the chosen one.
enum ProfileLayout {
    static let sidebarWidth: CGFloat = 340
    /// Keeps the chosen section at a comfortable reading width beside the sidebar.
    static let contentMaxWidth: CGFloat = 560

    /// Same breakpoint as every other adaptive screen, so the whole app switches to two panes at one width.
    static func usesSplit(for width: CGFloat) -> Bool {
        width >= WindowLayout.splitMinWidth
    }

    /// What the split layout shows: the section picked in the sidebar, and what is pushed on top of it.
    struct SplitState: Equatable {
        var section: ProfileSection
        var path: [Route]
    }

    /// Maps the stacked navigation onto the split layout when the window gets wide, so a pushed
    /// Interests or Archived screen stays on screen as the selected section.
    static func splitState(fromStacked path: [Route]) -> SplitState {
        guard let first = path.first,
              let section = ProfileSection.allCases.first(where: { $0.stackedRoute == first })
        else {
            return SplitState(section: .personalInfo, path: path)
        }
        return SplitState(section: section, path: Array(path.dropFirst()))
    }

    /// The reverse of `splitState(fromStacked:)`, for when the window gets narrow.
    static func stackedPath(from state: SplitState) -> [Route] {
        guard let route = state.section.stackedRoute else { return state.path }
        return [route] + state.path
    }

    /// The user's interests as catalog items, in catalog order. Ids the catalog no longer has are left out.
    static func interestItems(for ids: [String], in catalog: [HobbyCategory] = hobbyCategories) -> [HobbyItem] {
        let picked = Set(ids)
        return catalog.flatMap(\.items).filter { picked.contains($0.id) }
    }

    /// The first few interests by name, for the Interests row of the stacked layout.
    /// When the profile failed to load, an empty list means "unknown", so it doesn't invite the user to
    /// pick again: that would replace the interests they already saved.
    static func interestsSummary(
        for ids: [String],
        didLoad: Bool = true,
        in catalog: [HobbyCategory] = hobbyCategories
    ) -> String {
        let names = interestItems(for: ids, in: catalog).map(\.name)
        guard !names.isEmpty else { return didLoad ? "Pick some to get better gift ideas" : "-" }
        let shown = names.prefix(3).joined(separator: ", ")
        let hiddenCount = names.count - 3
        return hiddenCount > 0 ? "\(shown) +\(hiddenCount)" : shown
    }

    static func interestsHint(count: Int) -> String {
        count == 0 ? "None yet" : "\(count) picked"
    }
}
