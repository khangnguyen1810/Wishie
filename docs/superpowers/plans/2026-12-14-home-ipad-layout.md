# Home iPad Layout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Home shows a two-column grid in iPad portrait and a sidebar beside the open wishlist in iPad landscape, keeps the open wishlist, sheets and typed text across rotation, and leaves iPhone as it is.

**Architecture:** `HomeView` measures the window, turns the width into a `WindowLayoutMode` (shared with auth), and places an optional 340pt `HomeSidebar` beside one `NavigationStack` whose path is `[Route]`. The open wishlist is always a `.wishListDetailScreen` entry in that path, so rotating changes only what surrounds the stack. Pure rules (which wishlist is open, when the sidebar shows, what opens automatically) live in `HomeSelection` and are unit-tested.

**Tech Stack:** SwiftUI (iOS 18.5+), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-14-home-ipad-layout-design.md`

## Progress (2026-12-18)

All nine tasks are implemented on `feat/home-ipad-layout`. Each task passed its own review, and the whole branch passed a final review. The full `WishieTests` suite passes on iPhone 17 Pro (837 tests).

| Task | Commits |
|------|---------|
| 1. Spike | Passed, nothing committed. `withTransaction(disablesAnimations) { path = [id] }` with a no-op guard for the same id and `.id(id)` on the destination. |
| 2. `WindowLayout` and `HomeSelection` | `5f115e6` |
| 3. `HomeViewModel` sync | `7f6320b` |
| 4. Detail reload after add | `15dff0b`, then `dba9747` (keeps the sheet loading until the reload ends) |
| 5. One stack, `[Route]` navigation | `232016a` |
| 6. Detail on iPad | `daf082f` |
| 7. `column` grid | `62cba5f`, `ce89a70` |
| 8. `split` sidebar and selection | `bdf29dd`, `c3518c4` (never reopen a closed list from stale data) |
| 9. Tutorial tooltip on iPad | `8473014` |
| Final review fix | `8bc5fc0` (iPhone zoom decided once per push) |

Changes from the plan text:

- Task 5: zoom only for card taps (`zoomSourceId`), not for deep links or the join flow, so the iPhone keeps today's plain push there.
- Task 6: `isFromInfo` was removed from `WishlistDetailView`. `HomeSelection.pathAfterClosingDetail` decides how closing pops the stack.
- Task 7: the grid keeps scroll clipping (no `.scrollClipDisabled()`), and the 32pt gutter sits inside the scroll content, so cards don't draw over the tabs.
- Task 8: `HomeAutoSelectionInput.excludedWishlistId` replaces `isReselectionHeld`. It also blocks reselection when the follow-up reload fails.

Still to do, by hand with a signed-in session (nobody has run these yet):

- [ ] Task 5 Step 7: iPhone regression against the "before" screenshots. Also a widget tap from a cold launch: Detail must not reset when the lists arrive.
- [ ] Task 7 Step 6: `column` on iPad mini and 11-inch portrait.
- [ ] Task 8 Step 7: `split` on 11-inch landscape and 13-inch. An edge swipe on the pane must not pop Detail.
- [ ] Task 9 Steps 2 and 3: the tutorial in all three modes, then the rotation and resizing sweep. Check the tooltip's "arrow down" step on iPad: its height is still estimated at 140pt.
- [ ] Task 9 Step 5: screenshots for the PR.

Known follow-ups (not blocking):

- `getListWishlist` is not single-flight. A late, older reload can bring back a list that was just dropped.
- `HomeView.swift` is about 600 lines. Move the `split` wiring into `HomeView+Split.swift`, and share the pull-to-refresh wrapper used by the phone list, the grid and the sidebar.
- `StickyHeaderView` back and share are 40pt tap gestures without button traits (this was already the case before the branch).
- The −10pt paddings that cancel the insets of `BaseWishieScreen` and `HomeTopBar`.
- `AuthViewModelGoogleLoginTests` can fail under load in full runs. It passed in this session's runs.
- The name `iPhone 17 Pro` may not resolve as a destination. Pass the simulator by id.

## Global Constraints

- Modes by window **width only**: `phone` under 600pt, `column` 600 to 999pt, `split` from 1000pt. Never use height, orientation, size class or idiom to pick the mode. (The one idiom check allowed: zoom transition on iPhone only, see Task 5.)
- `phone` mode keeps today's Home and Detail look and navigation. The only intended iPhone change is Detail reloading after an item is added (Task 4).
- One `NavigationStack` with one call site in all modes. Never put it inside an `if/else` or `switch` on the mode or on whether the sidebar shows.
- Sizes from the spec: `column` content 720pt max **including** 32pt gutters; grid 2 columns, 24pt both ways; greeting 40pt; + and profile buttons 52pt; tab selector 420pt wide, leading. Sidebar 340pt, 20pt side padding, cards 12pt apart, greeting 32pt and buttons at today's size. Selected card: theme primary fill, white text, 3pt `obInk` outline. Detail item columns 2 / 3 / 4 (`phone` / `column` / `split`), 2 at accessibility sizes in `column` and `split`. Detail content under the header 720pt max in `column`. Add sheet 400pt wide on iPad. Tutorial tooltip 360pt max on iPad.
- Grid tilt by index: -1°, 1°, 0.8°, -0.8°, repeating.
- Colours from the asset catalog only. New: `sidebarBg` #F7EDD9, `sidebarDivider` #EADFC9. Fonts `Font.wishies` / `Font.wishiesDisplay` only.
- Copy unchanged ("My list", "Friend's list"). New copy, exactly: "Pick a wishlist to see it here.", "Archived wishlists".
- No API changes. No new `DispatchQueue`. New and touched code compiles under strict concurrency. Don't edit `project.pbxproj`.
- Hit targets at least 44pt, including the Archived link.

## Review Focus

1. **Deleting the open wishlist from the sidebar's long-press menu** in `split`: the pane must not keep showing a deleted list, and must not reopen it from stale data. → Task 3 `deleteReturnsTrueAndReloadsBeforeReturning`, Task 8 manual step.
2. **"You're no longer in this list" in `split`**: OK must not reselect the same list before the reload drops it. → Task 2 `noSelectionWhileListIsNotReady`, Task 8 wiring with `isReselectionHeld`.
3. **Creating or joining a list in `split`**: the new list's card must appear in the sidebar, not only in the pane. → Task 8 reload when the sidebar comes back.
4. **Rotating `split` → `phone`/`column` with Detail open**: Back must lead to Home, not to an empty stack or a stale screen. → Task 2 `pathAfterClosingDetail` tests.
5. **Fast taps through several sidebar cards**: each tap shows that list's content, never the previous list's sheet or dialog. → Task 1 spike, Task 8 `.id(wishlistId)`.

## Setup

- [ ] You are on `feat/home-ipad-layout`, which holds the spec commit. Rebase on the latest `develop` if it moved: `git fetch origin && git rebase origin/develop`.
- [ ] Set these for the commands below. Keep build output out of the repo (`build-output.log` must not change):

```bash
PHONE='platform=iOS Simulator,name=iPhone 17 Pro'
PAD='platform=iOS Simulator,name=iPad Pro 11-inch (M5)'
```

- [ ] Baseline: `xcodebuild test -scheme Wishie -destination "$PHONE" -only-testing:WishieTests 2>&1 | tail -30`. Write down any test that already fails.
- [ ] Save "before" iPhone screenshots outside the repo: Home (both tabs, empty, list), Detail, tutorial. Task 9 compares against them.

---

### Task 1: Spike, replacing the only path entry

The spec's first risk. Prove the selection mechanism before building on it.

**Files:**
- Create (throwaway, not committed): `Wishie/Screens/Home/PathSwapSpike.swift`

- [ ] **Step 1:** Write a `#Preview` with `@State var path: [Int] = [1]`, an `HStack` of three buttons (1, 2, 3) beside `NavigationStack(path: $path) { Color.clear.navigationDestination(for: Int.self) { SpikeDetail(n: $0).id($0) } }`. `SpikeDetail` holds a `@State var text` in a `TextField` and a `.sheet`. Each button runs:

```swift
var transaction = Transaction()
transaction.disablesAnimations = true
withTransaction(transaction) { path = [n] }
```

- [ ] **Step 2:** Run it on the iPad simulator. Pass means: no push animation, no back button flash, typed text and an open sheet from list 1 do not appear in list 2, and tapping the same number changes nothing.
- [ ] **Step 3:** If it fails, try `.transaction { $0.animation = nil }` on the `NavigationStack`. If that fails too, stop and report to Khang before Task 5: the selection design depends on this.
- [ ] **Step 4:** Delete the file. Note the working variant in the PR description.

---

### Task 2: Shared window layout and Home selection rules

**Files:**
- Create: `Wishie/Utils/WindowLayout.swift`
- Create: `Wishie/Screens/Home/HomeSelection.swift`
- Modify: `Wishie/Screens/Auth/AuthLayout.swift`, `AuthScaffold.swift`, `AuthBrandPane.swift`, `LoginOrSignUpScreen.swift` (renames only)
- Rename test: `WishieTests/AuthLayoutTests.swift` → `WishieTests/WindowLayoutTests.swift`
- Test: `WishieTests/HomeSelectionTests.swift`

**Interfaces:**
- Produces:
  - `enum WindowLayoutMode: Equatable, Sendable { case phone, column, split }`
  - `enum WindowLayout { static let columnMinWidth: CGFloat = 600; static let splitMinWidth: CGFloat = 1000; static func mode(for width: CGFloat) -> WindowLayoutMode }`
  - `EnvironmentValues.windowLayoutMode: WindowLayoutMode` (default `.phone`), replacing `authLayoutMode`
  - `extension View { func clearingWindowControls() -> some View }` (moved from `AuthScaffold`, now internal)
  - `enum HomeSelection` with:
    - `static func openWishlistId(in path: [Route]) -> String?`
    - `static func showsSidebar(mode: WindowLayoutMode, path: [Route]) -> Bool`
    - `static func displayOrder<T>(_ entries: [T], today: Date = Date(), calendar: Calendar = .current, wishlist: (T) -> WishlistModel) -> [T]`
    - `static func automaticSelection(_ input: HomeAutoSelectionInput, today: Date = Date()) -> String?`
    - `static func pathAfterClosingDetail(_ path: [Route]) -> [Route]`
  - `struct HomeAutoSelectionInput: Equatable { var mode: WindowLayoutMode; var path: [Route]; var isListReady: Bool; var isTutorialActive: Bool; var tabWishlists: [WishlistModel]; var createdWishlistId: String? }`

- [ ] **Step 1: Move the mode tests.** `git mv WishieTests/AuthLayoutTests.swift WishieTests/WindowLayoutTests.swift`, rename the suite to `WindowLayoutTests`, and make it assert `WindowLayout.mode(for:) == expected` with `WindowLayoutMode` cases. Same eight width cases.

- [ ] **Step 2: Write `HomeSelectionTests`** (all pure, no `@MainActor` needed beyond what `WishlistModel` requires). Helpers: `detail(_ id: String, fromInfo: Bool = false) -> Route` and `list(_ id: String, dueInDays: Int) -> WishlistModel` with a fixed `today`.

```swift
@Test func openIdIsNilForEmptyPath()            // openWishlistId(in: []) == nil
@Test func openIdForDetailAlone()              // [detail("a")] -> "a"
@Test func openIdForDetailUnderEditInfo()      // [detail("a"), .editWishlistInfo(wishlistId: "a", user: UserModel())] -> "a"
@Test func openIdUsesTheTopmostDetail()        // [.scanQRCode, .wishListInfoScreen(...), detail("j", fromInfo: true)] -> "j"

@Test(arguments: [[], [detail("a")]]) func sidebarShowsInSplit(path: [Route])        // true
@Test(arguments: [WindowLayoutMode.phone, .column]) func sidebarNeverShowsOutsideSplit(mode:) // [] and [detail("a")] -> false
@Test func sidebarHidesUnderFullWindowScreens() // split with [.createNew], [detail("a"), .editWishlistInfo(...)], [.archivedWishlists], [.scanQRCode] -> false

@Test func automaticSelectionPicksTheNearestUpcoming() // lists due -3, +10, +2 days -> the +2 one
@Test func noSelectionWhileListIsNotReady()            // isListReady false -> nil
@Test func noSelectionDuringTutorial()                 // isTutorialActive true -> nil
@Test func noSelectionWithEmptyTab()                   // tabWishlists [] -> nil
@Test func noSelectionWithAWishlistOpen()              // path [detail("a")] -> nil
@Test(arguments: [WindowLayoutMode.phone, .column]) func noSelectionOutsideSplit(mode:)
@Test func createdListWinsOverTheNearest()             // createdWishlistId "new" (not in tabWishlists) -> "new"
@Test func createdListWaitsForTutorialButNotForTheList() // createdWishlistId with isListReady false -> "new"; with isTutorialActive true -> nil

@Test func closingDetailPopsItAndAnythingAbove()   // [.createNew, detail("a"), .editWishlistInfo(...)] -> [.createNew]
@Test func closingDetailReachedFromJoinEmptiesThePath() // [.scanQRCode, .wishListInfoScreen(...), detail("j", fromInfo: true)] -> []
@Test func closingWithoutDetailChangesNothing()    // [.createNew] -> [.createNew]
```

- [ ] **Step 3: Run, expect compile failure.**
`xcodebuild test -scheme Wishie -destination "$PHONE" -only-testing:WishieTests/HomeSelectionTests -only-testing:WishieTests/WindowLayoutTests 2>&1 | grep -E "error|passed|failed" | head`

- [ ] **Step 4: Create `WindowLayout.swift`** with the enum, thresholds, environment entry and `clearingWindowControls()` moved verbatim from `AuthScaffold.swift`. In `AuthLayout.swift` delete `AuthLayoutMode`, the thresholds, `mode(for:)` and the environment entry; keep `contentMaxWidth` and `padFanCardWidth`. Replace `AuthLayoutMode` → `WindowLayoutMode`, `AuthLayout.mode` → `WindowLayout.mode`, `\.authLayoutMode` → `\.windowLayoutMode` in the auth files.

- [ ] **Step 5: Create `HomeSelection.swift`.** Rules the tests pin:
  - `showsSidebar`: `mode == .split && (path.isEmpty || path.last is .wishListDetailScreen)`.
  - `displayOrder`: featured (via `HomeCardSummary.splitFeatured`) first, then the rest in their order. Grid, sidebar and auto-selection all use it.
  - `automaticSelection` checks in this order: not `split` → nil; path not empty → nil; tutorial active → nil; `createdWishlistId` → it; list not ready → nil; else `displayOrder(tabWishlists).first?.id`.
  - `pathAfterClosingDetail`: find the last `.wishListDetailScreen`; none → path unchanged; `isFromInfo` → `[]`; else `Array(path[..<index])`.

- [ ] **Step 6: Run the two suites, expect PASS.** Then build the app for `$PHONE` to catch the auth renames.
- [ ] **Step 7: Commit.** `refactor: share window layout modes and add home selection rules`

---

### Task 3: HomeViewModel, Detail sync and silent reloads

**Files:**
- Modify: `Wishie/Screens/Home/HomeViewModel.swift`
- Test: `WishieTests/HomeViewModelSyncTests.swift` (new), `WishieTests/HomeViewModelLeaveWishlistTests.swift` (add one test)

**Interfaces:**
- Produces on `HomeViewModel`:
  - `var showsOverlayOnReload: Bool = true` — when `false`, `getListWishlist()` raises `isGettingList` only if `loadState != .loaded`.
  - `func applyUpdatedWishlist(_ wishlist: WishlistModel)` — replaces the entry with the same id in `myWishlists` or `myFriendWishlists`, keeping its `UserModel`; unknown id or equal model → no change and no snapshot write; otherwise republishes the widget snapshot.
  - `func entry(for wishlistId: String) -> (WishlistModel, UserModel)?` — searches both tabs.
  - `deleteWishlist`, `leaveWishlist`, `archiveWishlist` become `@discardableResult ... async -> Bool` (true only on success, after the list reload finished).

- [ ] **Step 1: Write the failing tests.** Same wrapper as the existing Home suites (`extension UserDefaultsSharingTests { @MainActor @Suite struct HomeViewModelSyncTests { … } }`), userId `"me"` set and removed per test, `MockWishlistService` + `MockWidgetSnapshotWriter`.

```swift
@Test func updatedWishlistReplacesItsCopyInMyLists()       // load "owned"; apply copy with name "Renamed" -> myWishlists[0].0.name == "Renamed", owner unchanged
@Test func updatedWishlistReplacesItsCopyInFriendsLists()  // same for a joined list
@Test func unknownIdChangesNothing()                       // apply id "ghost" -> both arrays equal to before
@Test func changedWishlistRewritesTheWidgetSnapshot()      // after load, wait for 1 snapshot; apply changed -> writer.snapshots.count == 2
@Test func unchangedWishlistDoesNotRewriteTheSnapshot()    // apply an equal copy; waitUntil(timeout: .milliseconds(300)) { $0.snapshots.count > 1 } -> count == 1
@Test func silentReloadNeverSetsIsGettingList()            // load once; showsOverlayOnReload = false; getUserWishlistsGate holds the 2nd load; mid-flight #expect(!isGettingList); open gate; #expect(!isGettingList)
@Test func firstLoadStillShowsOverlayWhenReloadsAreSilent() // showsOverlayOnReload = false before first load; mid-flight #expect(isGettingList)
@Test func entryFindsListsInEitherTab()                    // entry(for: "owned") and entry(for: "joined") non-nil; entry(for: "x") nil
@Test func deleteReturnsTrueAndReloadsBeforeReturning()    // mock returns [] after delete -> result true && myWishlists.isEmpty
```

In `HomeViewModelLeaveWishlistTests` add `leaveReturnsFalseWhenItFails` (use the existing failure setup, `#expect(await viewModel.leaveWishlist(wishlistId: "joined") == false)`).

- [ ] **Step 2: Run, expect FAIL** (`-only-testing:WishieTests/UserDefaultsSharingTests`).
- [ ] **Step 3: Implement** the interfaces above. `applyUpdatedWishlist` reuses `publishWidgetSnapshot(userId:owned:joined:)`.
- [ ] **Step 4: Run, expect PASS**, plus all existing Home suites.
- [ ] **Step 5: Commit.** `feat: let home apply detail updates and reload silently`

---

### Task 4: Detail reloads after adding an item

**Files:**
- Modify: `Wishie/Screens/Detail/WishlistDetailViewController.swift` (`addNewWishlistItem`)
- Test: `WishieTests/WishlistDetailViewControllerAddItemTests.swift` (new)

- [ ] **Step 1: Write the failing tests** (`@MainActor struct`, controller built as in `WishlistDetailViewControllerAddSuggestedItemTests`):

```swift
@Test func successfulAddReloadsTheList() async {
    // newItemName = "Lego"; getWishlistResult = .success(WishlistModel(id: "w1", name: "Reloaded", userCreateId: "me"))
    await controller.addNewWishlistItem(wishlistId: "w1")
    #expect(service.getWishlistCallCount == 1)
    #expect(controller.wishlistInfo.name == "Reloaded")
}
@Test func failedAddDoesNotReload() async {
    // addWishlistItemResult = .failure(.server(statusCode: 500, message: "Boom", error: "Internal"))
    await controller.addNewWishlistItem(wishlistId: "w1")
    #expect(service.getWishlistCallCount == 0)
    #expect(controller.isShowError)
}
```

- [ ] **Step 2: Run, expect FAIL.**
- [ ] **Step 3:** In the `.success` branch, after clearing the fields and `isShowLoading = false`, `await getDetailWishlist(wishlistId: wishlistId)`, as `addSuggestedItem` does.
- [ ] **Step 4: Run both Detail controller suites, expect PASS.**
- [ ] **Step 5: Commit.** `fix: show a newly added item in detail without reopening it`

---

### Task 5: One stack, value-based navigation, iPhone unchanged

Restructure Home for all modes while it still renders only the phone layout. At the end iPhone must look and behave exactly as before.

**Files:**
- Modify: `Wishie/Screens/Home/HomeView.swift`
- Create: `Wishie/Screens/Home/SubHomeView/HomePhoneList.swift` (today's `wishlistScrollContent`, moved)
- Modify: `Wishie/Screens/Home/SubHomeView/WishlistRow.swift`
- Modify: `Wishie/Screens/Detail/WishlistDetailView.swift`
- Modify (path type only): `CreateList/CreateWishListScreen.swift`, `CreateList/CreateWishlistSuccessScreen.swift`, `Qr/ScanQRScreen.swift`, `Information/WishListInformationView.swift` (and their previews: `.constant([])`)

**Interfaces:**
- Consumes: Task 2 `WindowLayout`, `HomeSelection.pathAfterClosingDetail`, `displayOrder`; Task 3 `entry(for:)`, `applyUpdatedWishlist`.
- Produces:
  - `struct HomeWishlistActions { var open: (String) -> Void; var editInfo: ((WishlistModel, UserModel)) -> Void; var archive: (String) -> Void; var delete: ((WishlistModel, UserModel)) -> Void; var leave: ((WishlistModel, UserModel)) -> Void }` and `struct HomeWishlistContextMenu: View { init(entry:tab:actions:) }` in `WishlistRow.swift` (today's `contextMenu(for:)` moved out of `HomeView`).
  - `WishlistRow(wishlist:index:animation:homeAppeared:onOpen:card:contextMenu:)` — a `Button` calling `onOpen`, no `NavigationLink`, no `path`.
  - `HomePhoneList(entries:isOwnList:currentUserId:tutorialExample:animation:homeAppeared:tab:actions:onRefresh:)` where `entries` is already in display order and `tutorialExample: (WishlistModel, UserModel)?` is non-nil while the tutorial runs.
  - `WishlistDetailView(wishlistId: String, wishlist: WishlistModel?, owner: UserModel?, isFromInfo: Bool, showsBackButton: Bool = true, onClose: @escaping (WishlistDetailCloseReason) -> Void, onWishlistChange: @escaping (WishlistModel) -> Void = { _ in })` — `navigationPath` and `dismiss` removed.
  - `enum WishlistDetailCloseReason { case back, noLongerMember }`
  - `CreateWishlistSuccessScreen(path:wishlist:onBackToHome: @escaping (String) -> Void = { _ in })` — calls `onBackToHome(wishlist.id)` after clearing the path.
  - `HomeView` state: `@State private var path: [Route] = []`.

- [ ] **Step 1: Path type.** Change the four screens' `Binding<NavigationPath>` to `Binding<[Route]>`. `removeLast(path.count)` becomes `removeAll()`. Add `onBackToHome` to Create success.

- [ ] **Step 2: Detail close.** Replace `navigationPath`/`dismiss` with `onClose`. Back calls `onClose(.back)`; the "You're no longer in this list" OK calls `onClose(.noLongerMember)`. Add `.onChange(of: viewModel.wishlistInfo) { _, new in onWishlistChange(new) }`. `showsBackButton` is wired in Task 6; accept it now.

- [ ] **Step 3: Home structure.** Body becomes the spec's shape: `GeometryReader` → `mode` → `HStack(spacing: 0) { NavigationStack(path: $path) { homeRoot.navigationDestination(for: Route.self) { destination($0) } } }` with `.environment(\.windowLayoutMode, mode)` on the `HStack`. (The sidebar slot is added in Task 8.) `homeRoot` is today's `BaseWishieScreen` with `HomePhoneList` in the `.list` case.

- [ ] **Step 4: Destinations.** Add `.wishListDetailScreen` built from `homeViewModel.entry(for: id)`, with `.id(id)` and, on iPhone only (`UIDevice.current.userInterfaceIdiom == .phone`), `.navigationTransition(.zoom(sourceID: id, in: animation))` via a small private `ViewModifier`. `onClose` sets `path = HomeSelection.pathAfterClosingDetail(path)` (Task 8 adds the `.noLongerMember` handling). `onWishlistChange` calls `homeViewModel.applyUpdatedWishlist`. Add `.archivedWishlists` → `ArchivedWishlistsView()`. Card taps call `path.append(.wishListDetailScreen(wishlistId: id, isFromInfo: false))`.

- [ ] **Step 5: Move work off the root.** Attach to the `GeometryReader` (outside the stack): the first-load `.task` (pending link, then `getListWishlist()`), the profile-retry `.task(id:)`, the session-expiry `.task(id:)`, `.onChange(of: coordinator.pendingLink)`, and `.onChange(of: shareDrainPresenter.itemsAddedCount)`. `applyPendingLink` sets `path = []` then appends, as today. On the root keep only: `.onAppear` sets `homeAppeared = true` and, if `hasLoadedOnce` (a new `@State` set by the first-load task), calls `getListWishlist()`; `.onDisappear` sets `homeAppeared = false`. That gives one reload per return and none extra on launch.

- [ ] **Step 6: Build and run all unit tests on `$PHONE`, expect PASS.**
- [ ] **Step 7: Manual check on iPhone 17 Pro against the "before" screenshots:** open a list (zoom in), swipe back and pinch back (zoom out), Home reloads once per return; create a list and Back to Home; join by QR then close Detail (returns to Home); context menus; widget link to a list and to Create; pull to refresh; tutorial; add an item in Detail and see it appear.
- [ ] **Step 8: Commit.** `refactor: drive home navigation from a route array`

---

### Task 6: Detail adapts to iPad width

**Files:**
- Modify: `Wishie/Screens/Detail/WishlistDetailView.swift`, `Wishie/Screens/Detail/StickyHeaderView.swift`
- Test: `WishieTests/WishlistDetailLayoutTests.swift`

**Interfaces:**
- Produces: `enum WishlistDetailLayout { static let contentMaxWidth: CGFloat = 720; static func itemColumnCount(mode: WindowLayoutMode, isAccessibilitySize: Bool) -> Int }` (in `WishlistDetailView.swift`); `StickyHeaderView.backAction` becomes `(() -> Void)?`.

- [ ] **Step 1: Test** `itemColumnCount` with arguments: `(.phone,false)→2, (.phone,true)→2, (.column,false)→3, (.column,true)→2, (.split,false)→4, (.split,true)→2`. Run, expect FAIL.
- [ ] **Step 2: Implement.** `listContent()` builds that many `GridItem(.flexible(), spacing: 12)`, reading `@Environment(\.windowLayoutMode)` and `@Environment(\.dynamicTypeSize).isAccessibilitySize`. In `column`, wrap the content `VStack` in `.frame(maxWidth: WishlistDetailLayout.contentMaxWidth).frame(maxWidth: .infinity)` so the white background and coloured header still span the window.
- [ ] **Step 3: Optional back.** Detail passes `showsBackButton ? { onClose(.back) } : nil`. With `nil`, `StickyHeaderView` draws `Color.clear.frame(width: 40, height: 40)` in its place so the header height and share position don't move. Apply `.clearingWindowControls()` to the header's button row.
- [ ] **Step 4: VoiceOver focus.** Add `@AccessibilityFocusState private var isTitleFocused` in Detail, pass it to `StickyHeaderView` (`titleFocus: AccessibilityFocusState<Bool>.Binding?`, applied to the wishlist title `Text`), and set it `true` in `.onAppear` when `!showsBackButton`.
- [ ] **Step 5: Run the test, expect PASS. Build.** Check iPhone Detail is unchanged (2 columns, back button).
- [ ] **Step 6: Commit.** `feat: adapt wishlist detail columns and width to ipad`

---

### Task 7: `column` mode, the two-column grid

**Files:**
- Create: `Wishie/Screens/Home/SubHomeView/HomeWishlistGrid.swift` (with `#Preview`)
- Modify: `HomeView.swift`, `HomeTopBar.swift`, `HomeMoodboardCards.swift`, `HomeAddSheet.swift` call site in `HomeView`, `WishlistRow.swift`

**Interfaces:**
- Produces:
  - `HomeWishlistGrid(entries:isOwnList:currentUserId:tutorialExample:animation:homeAppeared:tab:actions:onRefresh:)` — same parameters as `HomePhoneList`.
  - `enum HomeLayout` in `HomeWishlistGrid.swift`: `columnMaxWidth = 720`, `columnGutter = 32`, `gridSpacing = 24`, `tabSelectorWidth = 420`, `static func gridTilt(at index: Int) -> Angle` (−1, 1, 0.8, −0.8 degrees repeating).
  - `HomeFeaturedCard.reservesTwoNameLines: Bool = false` → name uses `.lineLimit(2, reservesSpace: true)` when true.

- [ ] **Step 1: Card and top bar.** Add `reservesTwoNameLines`. `HomeTopBar` reads `\.windowLayoutMode`: in `column` the greeting is 40pt and both buttons 52pt (avatar 48 inside the 2pt ring); `phone` and `split` unchanged.
- [ ] **Step 2: Grid.** `LazyVGrid` with two `.flexible()` columns (one at accessibility sizes), 24pt both ways, every entry a `WishlistRow` around `HomeFeaturedCard(…, reservesTwoNameLines: true)` with `.rotationEffect(HomeLayout.gridTilt(at: index))`. During the tutorial the first cell is the example card carrying the `homeExampleItem` anchor, as `HomePhoneList` does. `ScrollView` with `.scrollClipDisabled()`, `.refreshable` and the same lottie refresh indicator as the phone list.
- [ ] **Step 3: Reduce Motion.** In `WishlistRow`, when `accessibilityReduceMotion` is on and the mode is not `phone`, skip the 26pt rise-in offset (opacity fade only). Tilt is applied outside `WishlistRow` and stays.
- [ ] **Step 4: Root in `column`.** `homeRoot` switches its inner layout on `mode` (the stack itself does not): in `column`, top bar, tab selector (`.frame(width: HomeLayout.tabSelectorWidth)`, leading) and the grid share one leading edge inside `.padding(.horizontal, 32).frame(maxWidth: 720)`, centred. Empty and failed states use the same column.
- [ ] **Step 5: Add sheet.** Follow `WishieBirthdayField`: in `HomeView`'s `.sheet`, `.frame(idealWidth: mode == .phone ? nil : 400)`, `.presentationSizing(.fitted)`, keep `.presentationDetents([.fraction(0.2)])` for iPhone.
- [ ] **Step 6: Build. Manual check** on iPad mini and 11-inch portrait: 0, 1, 2 and 10 lists on both tabs; tilted corners not clipped; long names take two lines and rows stay equal height; opening a list pushes Detail with 3 columns, content 720pt max; Back returns to the grid; largest text size gives one column.
- [ ] **Step 7: Commit.** `feat: show home as a two-column grid on ipad portrait`

---

### Task 8: `split` mode, sidebar and selection

**Files:**
- Create: `Wishie/Resources/Assets.xcassets/sidebarBg.colorset/Contents.json`, `sidebarDivider.colorset/Contents.json` (copy `obScreenBg.colorset` format, same value in both appearances)
- Create: `Wishie/Screens/Home/SubHomeView/HomeSidebar.swift`, `HomeDetailPlaceholder.swift` (each with `#Preview`)
- Modify: `HomeView.swift`, `HomeMoodboardCards.swift`

**Interfaces:**
- Consumes: everything above.
- Produces:
  - `HomeCompactCard.isSelected: Bool = false` and `WishlistCompactCardShell.isSelected: Bool = false` (selected: theme primary fill, white foreground, 3pt `obInk` stroke; `.accessibilityAddTraits(.isSelected)`).
  - `HomeSidebar<Header: View, List: View>(header:list:onArchivedTapped:)` — 340pt, 20pt side padding, `sidebarBg`, 1pt `sidebarDivider` trailing edge; header fixed, list fills and scrolls, "Archived wishlists" link (archivebox icon, 44pt min height) at the bottom.
  - `HomeSidebarList(entries:selectedId:isOwnList:currentUserId:tutorialExample:animation:homeAppeared:tab:actions:onRefresh:)` — compact cards, 12pt apart, `.refreshable`.
  - `HomeDetailPlaceholder(isLoading: Bool)` — `obScreenBg`; blank while loading, otherwise `gift_img` and "Pick a wishlist to see it here."

- [ ] **Step 1: Card selected style and the two new views.** Previews: sidebar with 3 lists one selected, own and friends tab; placeholder both states.
- [ ] **Step 2: Place the sidebar.** In the `HStack`, before the stack: `if HomeSelection.showsSidebar(mode: mode, path: path) { HomeSidebar(...).frame(width: 340) }`, with `.accessibilitySortPriority(1)` so VoiceOver reads it first. Toggle it without animation (`.transaction { $0.animation = nil }` on the sidebar) if hiding during a push looks rough. In `split`, `homeRoot` is `HomeDetailPlaceholder(isLoading: listContent == .loading)` and the root's top bar and tabs live in the sidebar header (greeting 32pt, today's buttons).
- [ ] **Step 3: Selection.**
  - `private func select(_ id: String)` in `HomeView`: if `HomeSelection.openWishlistId(in: path) == id` return; else set `path = [.wishListDetailScreen(wishlistId: id, isFromInfo: false)]` inside a transaction with animations disabled (the variant Task 1 proved).
  - In `split`, `actions.open` is `select`; in other modes it appends.
  - Compute `HomeAutoSelectionInput` from state (`isListReady = loadState == .loaded && !isReselectionHeld`, `isTutorialActive = !hasSeenHomeTutorial`, the current tab's models, `createdWishlistId`). `.onChange(of: input, initial: true)` → if `automaticSelection` returns an id, `select` it and clear `createdWishlistId`.
  - `onBackToHome` from Create success sets `createdWishlistId = id` only in `split`.
- [ ] **Step 4: Closing the open list.**
  - Context-menu delete, archive and leave: `if await homeViewModel.deleteWishlist(…)` (etc.) succeeds and `HomeSelection.openWishlistId(in: path) == id`, set `path = []`. Failure leaves the path alone.
  - Detail `onClose(.noLongerMember)`: set `isReselectionHeld = true`, apply `pathAfterClosingDetail`, then `await homeViewModel.getListWishlist(showLoading: false)` and set `isReselectionHeld = false`.
- [ ] **Step 5: Keeping in step.** `.onChange(of: mode, initial: true)` sets `homeViewModel.showsOverlayOnReload = mode != .split`. `.onChange(of: showsSidebar)`: when it becomes `true` and Home has loaded once, run a silent reload (covers return from Create, join, Edit info, Archived). The root `.onAppear` reload from Task 5 skips when `mode == .split`. `homeAppeared` is reset by the root's `.onDisappear` only when `mode != .split`, so the sidebar's entrance doesn't replay. Pass `showsBackButton: !showsSidebar` to Detail.
- [ ] **Step 6: Build and run all unit tests, expect PASS.**
- [ ] **Step 7: Manual check on 11-inch landscape and 13-inch both orientations:** nearest list opens on arrival; tapping cards swaps without animation; tapping the selected one does nothing; switching tabs keeps the pane and highlights nothing on the other tab; empty tab and failed load show the placeholder; pick and add an item and watch the sidebar card update; delete, archive and leave the open list (and a failing one, offline); "no longer in this list" (leave from another device, then pick); create a list → Back to Home opens it and its card appears; join by QR opens in the pane and its card appears; widget link opens in the pane; Archived opens full-window and returns; Detail dialogs cover only the pane; fast taps through 5 lists; edge swipe, pinch and drag on the pane do not close it.
- [ ] **Step 8: Commit.** `feat: show home lists beside the open wishlist on ipad landscape`

---

### Task 9: Tutorial on iPad, rotation sweep

**Files:**
- Modify: `Wishie/CustomView/CoachMarkOverlayView.swift`

- [ ] **Step 1: Tooltip.** When the overlay is at least `WindowLayout.columnMinWidth` wide, cap `tooltipCard` at 360pt and place it horizontally under (or above) the highlighted rect: leading x = `min(max(rect.midX - 180, 20), width - 380)`, the arrow still at `rect.midX`. Narrower windows keep today's layout.
- [ ] **Step 2: Check the tutorial** in all three modes: it highlights the + button, the tab selector and the example card; in `split` no list opens until it is finished, then the nearest opens.
- [ ] **Step 3: Rotation and resizing sweep** (spec table): `column` grid → `split` opens nearest; `column` Detail → `split` keeps it highlighted; `split` → `column`/`phone` keeps Detail with a Back that leads to Home; Create open across rotation keeps typed text. Repeat with the add-item sheet open and text typed, and with an item sheet open. Drag a resizable window across both thresholds with a list open; the back button clears the window controls. Largest text size in both iPad modes.
- [ ] **Step 4: Full tests and iPhone regression.** `xcodebuild test -scheme Wishie -destination "$PHONE" -only-testing:WishieTests`, then repeat Task 5 Step 7 on iPhone and compare with the "before" screenshots.
- [ ] **Step 5: Commit.** `feat: fit the home tutorial to ipad`. Collect screenshots (iPhone before/after, iPad mini/11/13 both orientations) for the PR.

---

## Notes for the executor

- `HomeView.HomeTab` stays where it is; `HomeTabSelector` and `HomeEmptyState` keep using it.
- Two additions not named in the spec's file table: `HomeLayout` (constants, inside `HomeWishlistGrid.swift`) and `WishlistDetailLayout` (inside `WishlistDetailView.swift`). Both are small; don't create more files for them.
- The Reduce Motion change is limited to iPad modes so iPhone stays as it is today, per the Global Constraints.
- The add sheet switches on `mode`, not idiom, like everything else here: a narrow iPad window gets the phone detent.
