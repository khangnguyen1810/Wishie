# Wishlist Detail on iPad: Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** In `column` and `split`, Detail matches the canvas: themed header with Edit and Share QR, stat tiles, a friends card next to Top pick, image-led item cards and a dark add button. iPhone does not change.

**Architecture:** `WishlistDetailView` keeps its single `@StateObject` view model and all sheets, dialogs and tasks. Its body switches on `layoutMode`: `.phone` renders today's `StickyHeaderView` body unchanged, and other modes render a new `WishlistDetailWideBody` built from small views in `Screens/Detail/Wide/`. The display logic (counts, dates, friends copy, byline) lives in a pure, tested `WishlistDetailSummary`.

**Tech Stack:** Swift 5 mode, SwiftUI, Swift Testing, SDWebImageSwiftUI, DotLottie.

**Spec:** `docs/superpowers/specs/2026-12-18-detail-ipad-redesign-design.md`. Read it first. Sizes, copy and colours below come from it.

## Global Constraints

- iPhone (`WindowLayoutMode.phone`) must look and behave exactly as today. Move its code without changing it.
- Colours come from the asset catalog or the list's `GradientTheme` only. No new hex literals and no system colours in new code. The existing iPhone code keeps its literals.
- Fonts: `Font.wishiesDisplay(.extraBold/.bold/.semiBold, size)` for Baloo 2 and `Font.wishies(.regular/.medium/.bold/.light, size)` for Nunito. Nunito has no semibold or extra-bold, so use `.bold`.
- No Liquid Glass (`.glass`) in new code.
- New views get a `#Preview` with mock data. Tap targets are at least 44pt.
- New code compiles cleanly under strict concurrency: `Sendable` value types and `@MainActor` views. No `DispatchQueue` in new code.
- Branch `feat/detail-ipad-redesign`, created from `feat/home-ipad-layout` because it depends on that work. Do not commit the uncommitted `Wishie.xcodeproj/project.pbxproj` change already in the tree.
- Commit messages follow Conventional Commits, lowercase, ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Test command for one suite: `xcodebuild test -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WishieTests/<Suite> 2>&1 | grep -E "error|Test.*(passed|failed)"`.

## Review Focus

1. **A member viewing a list** must not count themselves among friends. A lone member sees "Only you so far" and no QR invite (Task 1 tests).
2. **A due date in another year** shows the year ("25 Dec 2027"), and one in this year does not. This includes a list due in the past year (Task 1 tests).
3. **Rotating with a sheet open or text half typed** (`split` ↔ `phone` width) loses nothing. The sheets must stay attached outside the body switch (Task 4, manual check).
4. **Returning from Edit info** shows the new name, theme and date, both in the pane and on the sidebar card (Task 5, manual check).
5. **Long name, long description and the largest Dynamic Type size**: the title wraps to 2 lines, the tiles move below it, the cards stack and the grid uses 2 columns (Tasks 2 to 4, previews and manual check).

---

### Task 1: `WishlistDetailSummary`

**Files:**
- Create: `Wishie/Screens/Detail/WishlistDetailSummary.swift`
- Test: `WishieTests/WishlistDetailSummaryTests.swift`

**Interfaces:**
- Produces:
  ```swift
  struct WishlistDetailSummary: Sendable {
      init(wishlist: WishlistModel, ownerName: String, currentUserId: String?,
           now: Date = Date(), calendar: Calendar = .current)
      var itemCount: Int
      var pickedCount: Int
      var itemsLabel: String        // "item" / "items"
      var pickedText: String        // "0/10"
      var dueText: String           // "25 Dec" or "25 Dec 2027"
      var friends: [UserModel]      // memberProfiles whose key has role .member and is not currentUserId, sorted by key
      var friendCount: Int          // members with role .member, excluding currentUserId
      var friendsTitle: String
      var friendsSubtitle: String
      var bylineText: String        // "by Khang · Noel" or "by Khang"
      var accessibilitySummary: String
  }
  ```
  If `WishlistModel` or `UserModel` are not `Sendable`, drop the conformance and do not add `@unchecked`.

- [x] **Step 1: Write the failing tests** in the style of `HomeCardSummaryTests`: a fixed Gregorian calendar, `today` = 2026-12-18, owner id `"owner"`, a member `"me"` and a member `"t"`.

  ```swift
  @Test func countsAndPickedText()            // 3 items, 1 picked → itemCount 3, pickedText "1/3", itemsLabel "items"
  @Test func singleItemLabel()                // 1 item → itemsLabel "item"
  @Test func emptyListPickedText()            // 0 items → pickedText "0/0"
  @Test func dueThisYearOmitsYear()           // 2026-12-25 → "25 Dec"
  @Test func dueNextYearShowsYear()           // 2027-01-13 → "13 Jan 2027"
  @Test func duePastYearShowsYear()           // 2025-12-25 → "25 Dec 2025"
  @Test func ownerWithNoFriends()             // members [owner: .owner], viewer "owner" → friendCount 0, title "No friends yet", subtitle "Share the QR to invite them"
  @Test func loneMemberSeesOnlyYou()          // members [owner, me: .member], viewer "me" → friendCount 0, title "Only you so far", subtitle "Nobody has picked a gift yet"
  @Test func viewerIsNotAFriend()             // members [owner, me, t], profiles firstName "Me"/"T", viewer "me" → friends.map(\.firstName) == ["T"], title "1 friend joined"
  @Test func ownerIsNeverAFriend()            // viewer "owner", members [owner, me, t] → friendCount 2, title "2 friends joined"
  @Test func pickedSubtitle()                 // with friends: 0 picked "Nobody has picked a gift yet", 1 "1 gift picked", 2 "2 gifts picked"
  @Test func bylineWithDescription()          // "by Khang · Noel celebration"
  @Test func bylineWithoutDescription()       // description "" or whitespace → "by Khang"
  @Test func accessibilitySummary()           // 10 items, 0 picked, due 2026-12-25 → "10 items, 0 of 10 picked, due 25 December"
  ```
  `UserModel` has no id field, so friends are identified by their `members`/`memberProfiles` key. A member with a role but no profile counts in `friendCount` and gets no circle.

- [x] **Step 2: Run and see them fail.** Suite `WishlistDetailSummaryTests`. Expected: build error, type not found.

- [x] **Step 3: Implement `WishlistDetailSummary`.** Use `en_US_POSIX` `DateFormatter`s like `HomeCardDate`: `"d MMM"` and `"d MMM yyyy"` for `dueText`, and `"d MMMM"` (adding `" yyyy"` in another year) for the spoken date. Compare years with the injected calendar.

- [x] **Step 4: Run and see them pass.** Same suite, all passed.

- [x] **Step 5: Commit** `feat: add wishlist detail summary for the ipad layout`

---

### Task 2: Small wide views (stat tile, friends card, item card) and colours

**Files:**
- Modify: `Wishie/Resources/Assets.xcassets`: add `detailCardBorder.colorset` (#F1E4C4) and `detailPriceInk.colorset` (#8A5A2B), copying the `Contents.json` shape of `sidebarDivider.colorset`.
- Create: `Wishie/Screens/Detail/Wide/WishlistStatTile.swift`
- Create: `Wishie/Screens/Detail/Wide/WishlistFriendsCard.swift`
- Create: `Wishie/Screens/Detail/Wide/WishItemCard.swift`

**Interfaces:**
- Consumes: `WishlistDetailSummary` (Task 1).
- Produces:
  ```swift
  struct WishlistStatTile: View { let value: String; let label: String }
  struct WishlistFriendsCard: View { let summary: WishlistDetailSummary; let theme: GradientTheme }
  struct WishItemCard: View { let item: WishlistItem; let theme: GradientTheme; let currentUserId: String? }
  ```
  `WishItemCard` has no tap handler. The parent adds a `Button` around it, so it reads as one VoiceOver button.

- [x] **Step 1: `WishlistStatTile`.** `obScreenBg` fill, 16pt corners, 10 × 16 padding, `minWidth: 88`, leading aligned. The value is `wishiesDisplay(.extraBold, 22)` in `obInk`, and the label is `wishies(.bold, 12)` in `darkGrey`. Preview: three tiles in a row.

- [x] **Step 2: `WishlistFriendsCard`.** White, 22pt corners, 14 × 18 padding. It shows up to 3 overlapping 36pt initial circles (spacing -10, fill `Color(hex: theme.secondary)`, 2pt white stroke) plus a "+N" circle. With 0 friends it shows the `gift_img` image at 40pt instead. The title is `wishies(.bold, 14)` in `obInk` and the subtitle is `wishies(.medium, 14)` in `darkGrey`, both from `summary`. The circles are hidden from VoiceOver, and the card is one element reading "title, subtitle". Previews: 0 friends as owner, a lone member, 2 friends, 5 friends.

- [x] **Step 3: `WishItemCard`.**
  - White fill, 18pt corners, 10pt padding, 8pt spacing, 1pt `detailCardBorder` stroke.
  - Image: `WebImage` at `aspectRatio(4/3, contentMode: .fill)`, clipped to 12pt corners. The placeholder is `Color(hex: theme.primary).lightened(by: 0.8)` with the `giftloading` Lottie at 30pt, as in today's `gridItemCard`.
  - Name: `wishies(.bold, 14)`, `obInk`, `lineLimit(2, reservesSpace: true)`.
  - Price: `wishies(.bold, 13)`, `detailPriceInk`, hidden when nil or empty.
  - A picked item keeps today's cue: the "🎁 Picked" capsule top-right on the image in `Color(hex: theme.secondary)`, and a 2pt border in that colour instead of the cream one.
  - Accessibility: combined label "{name}, {price}, picked" (parts omitted when absent).
  - Previews: picked, unpicked, no price, 60-character name, all in a 4-column `LazyVGrid`.

- [x] **Step 4: Build.** `xcodebuild build -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' 2>&1 | grep -E "error|warning: .*Wide/"`. Expected: no errors and no warnings from the new files.

- [x] **Step 5: Commit** `feat: add detail stat tile, friends card and item card for ipad`

---

### Task 3: `WishlistDetailWideHeader`

**Files:**
- Create: `Wishie/Screens/Detail/Wide/WishlistDetailWideHeader.swift`

**Interfaces:**
- Consumes: `WishlistDetailSummary`, `WishlistStatTile`.
- Produces:
  ```swift
  struct WishlistDetailWideHeader: View {
      let title: String
      let summary: WishlistDetailSummary
      let theme: GradientTheme
      let showsBackButton: Bool
      let showsEdit: Bool
      let titleFocus: AccessibilityFocusState<Bool>.Binding
      let onBack: () -> Void
      let onEdit: () -> Void
      let onShare: () -> Void
  }
  ```

- [x] **Step 1: Button row.**
  - Right-aligned with 10pt spacing:
    - Edit, only when `showsEdit`: a 44pt high capsule with 18pt horizontal padding, `Color.white.opacity(0.7)` fill, the `pen` asset and "Edit" in `wishies(.bold, 15)` `obInk`.
    - Share QR: the same shape in `obInk` fill, with the `qr_icon` asset and "Share QR" in white.
  - When `showsBackButton`, put today's back button on the left: a 40pt circle in `theme.secondary` with `back_icon`, wrapped in a 44pt hit area. Its accessibility label is "Back". Apply `.clearingWindowControls()` to the row, as `StickyHeaderView` does.

- [x] **Step 2: Title block.**
  - The title is `wishiesDisplay(.extraBold, 40)`, `lineLimit(2)`, `obInk`, with the existing `OptionalAccessibilityFocus`-style focus. Make that modifier `fileprivate` → internal in `StickyHeaderView.swift`, or use `.accessibilityFocused(titleFocus)` directly.
  - The byline is `summary.bylineText` in `wishies(.medium, 15)`, `obInk`.
  - Byline expansion: `@State private var isBylineExpanded = false`. While collapsed the line limit is 1. Detect truncation with `ViewThatFits(in: .horizontal)`, or by comparing the measured height of a hidden unlimited copy with the 1-line height. The byline is a `Button` only when truncated or expanded. Its accessibility hint is "Shows the full description" or "Shows less". The expand/collapse animation is optional.

- [x] **Step 3: Title and stats row.**
  - `ViewThatFits(in: .horizontal)`: first an `HStack(alignment: .bottom, spacing: 24)` with the title block and the three tiles; then a `VStack(alignment: .leading, spacing: 14)` with the tiles below.
  - At `dynamicTypeSize.isAccessibilitySize`, always use the stacked form.
  - The tiles are `(summary.itemCount, summary.itemsLabel)`, `(summary.pickedText, "picked")` and `(summary.dueText, "due date")`. Put them in an `HStack(spacing: 10)` with `.accessibilityElement(children: .ignore)` and the label `summary.accessibilitySummary`.

- [x] **Step 4: Container.** A 14pt `VStack` with 22pt top (plus the safe area top), 32pt horizontal and 56pt bottom padding. The background is `Color(hex: theme.primary).lightened(by: 0.45)`, ignoring the top safe area.

- [x] **Step 5: Previews.**
  - Owner in `split` width (854pt): short and long name, long description.
  - Member in `column` width (720pt) with the back button.
  - Accessibility XXL.

- [x] **Step 6: Build** as in Task 2. Expected: no errors.

- [x] **Step 7: Commit** `feat: add the ipad wishlist detail header`

---

### Task 4: `WishlistDetailWideBody` and the body switch

**Files:**
- Create: `Wishie/Screens/Detail/Wide/WishlistDetailWideBody.swift`
- Modify: `Wishie/Screens/Detail/WishlistDetailView.swift` (the `body` at about line 313, and the add button block at about 341–374)

**Interfaces:**
- Consumes: Tasks 1–3, `TopPickCard`, `WishlistDetailLayout.itemColumnCount`.
- Produces:
  ```swift
  struct WishlistDetailWideBody: View {
      let wishlist: WishlistModel          // viewModel.wishlistInfo
      let summary: WishlistDetailSummary
      let mostDesiredItem: WishlistItem?
      let isOwner: Bool
      let showsBackButton: Bool
      let currentUserId: String?
      let addButtonNamespace: Namespace.ID
      let titleFocus: AccessibilityFocusState<Bool>.Binding
      let onBack: () -> Void
      let onEdit: () -> Void
      let onShare: () -> Void
      let onAdd: () -> Void
      let onSelectItem: (WishlistItem) -> Void
  }
  ```
  `onEdit` is wired to a no-op in this task, and Task 5 fills it in. Until then, `showsEdit` is `isOwner`.

- [x] **Step 1: Body layout.**
  - `ScrollView(.vertical, showsIndicators: false)` containing a `VStack(spacing: 0)`:
    - the header
    - the content sheet: `obScreenBg`, `UnevenRoundedRectangle` with top corners 28, `.padding(.top, -32)`, inner padding 24 top, 32 horizontal and 120 bottom (room for the add button), section spacing 16, and the inner content `.frame(maxWidth: layoutMode == .column ? WishlistDetailLayout.contentMaxWidth : .infinity)` centred
  - The scroll view's background is `obScreenBg`, so overscroll at the bottom is not white.

- [x] **Step 2: Top pick and friends row.**
  - With `mostDesiredItem`: an `HStack(alignment: .center, spacing: 16)` with `TopPickCard(item:onTap:).equatable()` and `WishlistFriendsCard`. Use `.layoutPriority` or a `GeometryReader`-free `containerRelativeFrame` to get about 1.4 : 1. The exact method is your call.
  - Without one: the friends card fills the width.
  - At accessibility sizes, use a `VStack`.
  - The "Most Desired" label is not shown in this body.

- [x] **Step 3: Items.**
  - "All wishes · \(count)" in `wishies(.bold, 17)` `obInk`, accessibility heading trait.
  - `LazyVGrid` with `WishlistDetailLayout.itemColumnCount(mode:isAccessibilitySize:)` flexible columns and 14pt spacing. Each cell is `Button { onSelectItem(item) } label: { WishItemCard(...) }.buttonStyle(.plain)`.
  - Empty state:
    - `gift_img` at 120pt
    - for the owner: "No wishes yet. Tap + to add the first one."
    - otherwise: "No wishes yet."
    - `wishies(.medium, 15)` `darkGrey`, centred, 40pt vertical padding

- [x] **Step 4: Add button.**
  - Owner only, overlaid bottom-trailing on the body: a `Button(action: onAdd)` with a 64pt circle in `obInk` and a white `plus` symbol via `Font.wishiesSymbol(24, weight: .bold)`.
  - `.matchedTransitionSource(id: "addButton", in: addButtonNamespace)`, `.shadow(color: .obInk.opacity(0.25), radius: 10, y: 8)`, padding 32 trailing and 28 bottom, accessibility label "Add a wish".
  - No `.glass`.

- [x] **Step 5: Switch in `WishlistDetailView`.**
  - Extract the current `ZStack(alignment: .bottom) { StickyHeaderView … add button }` verbatim into `@ViewBuilder private var phoneBody: some View`.
  - `body` becomes `Group { if layoutMode == .phone { phoneBody } else { wideBody } }` followed by every existing modifier (sheets, dialogs, `.task`, `.onAppear`, `.onChange`, `.navigationBarBackButtonHidden()`), unchanged and in the same order.
  - `wideBody` builds `WishlistDetailWideBody`, using:
    - `summary` from `WishlistDetailSummary(wishlist: viewModel.wishlistInfo, ownerName: owner?.getFullName() ?? viewModel.wishlistInfo.ownerName ?? "", currentUserId: currentUserId)`
    - `onShare: { isSharing = true }`
    - `onAdd: { viewModel.showAddItemOptionSheet = true }`
    - `onSelectItem` setting `itemSelected` and `showBottomSheet` (the same as `gridItemCard`'s tap)
    - `onBack: { onClose(.back) }`

- [x] **Step 6: Preview** of `WishlistDetailWideBody` with sample data, at 854 × 834 (split pane) and 720 × 1194, as owner and member.

- [x] **Step 7: Build, and run the full unit tests.** `xcodebuild test … -only-testing:WishieTests 2>&1 | grep -E "error|Test.*(passed|failed)" | tail -20`. Expected: all passed.

- [ ] **Step 8: Quick simulator check.**
  - iPad Pro 11" landscape: open a list, an item sheet, add, and Share QR.
  - iPhone 17 Pro: Detail is unchanged.
  - Save screenshots to the scratchpad, not the repo.

- [x] **Step 9: Commit** `feat: show the redesigned wishlist detail on ipad`

---

### Task 5: Edit button

**Files:**
- Modify: `Wishie/Screens/Detail/WishlistDetailView.swift` (init and `wideBody`)
- Modify: `Wishie/Screens/Home/HomeView.swift` (`detail(wishlistId:isFromInfo:)` at about line 487)

**Interfaces:**
- Consumes: `Route.editWishlistInfo(wishlistId:user:)`, `homeViewModel.entry(for:)`, `authViewModel.userInfo`.
- Produces: the `WishlistDetailView.init` parameter `onEditInfo: (() -> Void)? = nil`. With `nil`, Edit is hidden.

- [x] **Step 1: Add `onEditInfo`** to `WishlistDetailView` and pass `showsEdit: isOwner && onEditInfo != nil` to the wide body. Before calling `onEditInfo`, set `@State private var isReturningFromEditInfo = true`. In `.onAppear`, if it is set, reset it and run `Task { await viewModel.getDetailWishlist(wishlistId: wishlistId, reportsErrors: false) }`. This silent reload makes the header and, through `onWishlistChange`, the sidebar card pick up the edit.

- [x] **Step 2: Wire it in `HomeView.detail`:**

  ```swift
  onEditInfo: { path.append(.editWishlistInfo(wishlistId: wishlistId, user: entry?.1 ?? authViewModel.userInfo)) }
  ```

- [x] **Step 3: Build and run `WishieTests`.** Expected: all passed.

- [ ] **Step 4: Simulator check in `split` and `column`.** Edit, change the name, theme and date, then save. Back in Detail, the header shows the new values, and in `split` the sidebar card does too. As a member, Edit is not shown.

- [x] **Step 5: Commit** `feat: open edit info from the ipad wishlist detail`

---

### Task 6: Manual checks and docs

**Files:**
- Modify: `docs/superpowers/specs/2026-12-18-detail-ipad-redesign-design.md` (Status line)
- Modify: this plan (tick the boxes and add a short "Progress" note with any deviations)

- [ ] **Step 1: Work through the spec's "Manual check with screenshots" list.** Cover iPhone 17 Pro, iPad 11" and 13" in both orientations, owner and member, the empty and long content cases, and rotation with the item sheet open and with the add-manual sheet half filled. Also check the largest text size. Record any failure as a task to fix before going on.

- [x] **Step 2: Set the spec status** to "implemented" and note which checks are still open, if any.

- [x] **Step 3: Commit** `docs: record detail ipad redesign completion and manual checks`

## Progress

Branch `feat/detail-ipad-redesign`. Steps 8 (Task 4) and 4 (Task 5), the simulator checks, and Task 6 Step 1 are left unticked: they need a signed-in account with real lists, and none was available.

Commits per task:

- Task 1: `7bd510b` feat: add wishlist detail summary for the ipad layout
- Task 2: `40ec977` feat: add detail stat tile, friends card and item card for ipad
- Task 3: `d56aeea` feat: add the ipad wishlist detail header
- Task 4: `6595aa4` feat: show the redesigned wishlist detail on ipad (plus fix `42a136d` style and reset the ipad detail byline)
- Task 5: `88eb613` feat: open edit info from the ipad wishlist detail

Verified without an account: the iPad Pro 11-inch (M5) simulator build succeeds, and the full `WishieTests` suite passes on iPhone 17 Pro.

Deviations from the plan:

- `WishItemCard` and the wide body dropped the unused `currentUserId`.
- `WishlistDetailWideBody.onEdit` is optional, and `showsEdit` is computed in the body.
- Top pick and friends use a private `TopPickRowLayout` for the 1.4 : 1 ratio.
- Detail applies the `wishlist` it was created with only on its first appearance. Coming back from Edit info (or any pushed screen, iPhone included) it relies on the `.task` reload instead of reapplying that stale copy.
- The friends circles come from `wishlist.memberProfiles`, not `memberUsers`: `memberUsers` has no ids, so the viewer could not be excluded. Friends without a first name get no circle and count in "+N".
- The header is one accessibility container with sort priorities, so VoiceOver reads back, title, byline, stats, then Edit and Share QR, while the buttons stay above the title visually.

### Open manual checks

- [ ] iPhone 17 Pro, before and after: Detail looks the same, owner and member.
- [ ] iPad 11-inch and 13-inch, landscape (`split`) and portrait (`column`), as owner and as member: 0 items, 1 item, 10 items, with and without a most desired item, 0 and 5 friends, a long name, a long description.
- [ ] Edit from `split`: change name, theme and date, then come back and check the header and the sidebar card.
- [ ] Share QR from both modes.
- [ ] Rotate `split` -> `phone`-width window -> `split` with the item sheet open and with the add-manual sheet half filled in. Nothing is lost.
- [ ] Largest text size in both iPad modes.

### Things to look at during the device pass

- The friends card may sit about 6pt low next to `TopPickCard` because of the badge overhang.
- The byline jumps from one line to 44pt when it becomes tappable.
- In `column` the header contents are not capped at 720pt like the sheet; check alignment on device.

