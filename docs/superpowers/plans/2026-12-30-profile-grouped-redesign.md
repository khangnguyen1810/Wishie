# Profile "Tidy groups" Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Replace the stacked Profile layout with grouped cards and confirm before logging out.

**Architecture:** A new `ProfileStackedView` draws the layout from a user and closures. `ProfileView` keeps navigation,
dialogs and the split layout. The Interests line is a pure function in `ProfileLayout`.

**Tech Stack:** SwiftUI, Swift Testing, iOS 18.5.

**Spec:** `docs/superpowers/specs/2026-12-30-profile-grouped-redesign-design.md`

## Global Constraints

- Asset-catalog colours, `HomePalette` and `GradientTheme` only; Baloo 2 and Nunito only, with `relativeTo:`.
- Tap targets of at least 44pt. No new API calls. No commits until the owner asks.

## Review Focus

- Only retired interest ids: reads as none picked (unit test).
- Long name or email: wraps or truncates without pushing Edit off screen (visual check).
- Largest text size: header and plain rows stack (visual check).
- Log out on the split layout: asks once, over the whole window (visual check).

### Task 1: Interests line

**Files:** Modify `Wishie/Screens/Profile/ProfileLayout.swift`; test `WishieTests/ProfileLayoutTests.swift`.

**Produces:** `ProfileLayout.interestsSummary(for: [String], in: [HobbyCategory] = hobbyCategories) -> String`

- [x] Write tests: none, one, three, four, and only retired ids. Run them and see them fail.
- [x] Implement on top of `interestItems(for:in:)`; run `ProfileLayoutTests` and see it pass.

### Task 2: Stacked layout and log out confirmation

**Files:** Create `Wishie/Screens/Profile/ProfileStackedView.swift`; modify `Wishie/Screens/Profile/ProfileView.swift`.

**Produces:** `ProfileStackedView(user:errorMessage:onBack:onEdit:onEditInterests:onOpenArchived:onLogOut:)`

- [x] Build the layout in the spec, with a `#Preview`.
- [x] Use it in `ProfileView`; delete `stackedProfile`, `avatarView`, `profileInfoRow` and unused imports.
- [x] Route both Log out buttons through one `showDialogIfNeeded` with Cancel, inside `hostsFullScreenDialogs`.
- [x] Build, run all of `WishieTests`, and check the screen at normal and largest text sizes.
