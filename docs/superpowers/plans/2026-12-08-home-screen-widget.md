# Home Screen Widget ("Wish Moodboard") Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A configurable WidgetKit widget (small / medium / large / Lock Screen rectangular) that shows one wishlist as a miniature of the Home featured card, fed by a snapshot the app writes to an App Group.

**Architecture:** The app builds a `WidgetSnapshot` (JSON + downsampled images) from the lists it already loads and writes it to the App Group through one `actor WidgetSnapshotStore`; a `BGAppRefreshTask` and the app going to background refresh it. The widget extension never touches the network or tokens: it reads the snapshot, resolves the configured list with pure functions shared with the app, and renders. Taps deep-link via `wishie://` into the existing navigation.

**Tech Stack:** Swift 5 mode with `SWIFT_STRICT_CONCURRENCY = complete` on new code, SwiftUI, WidgetKit, App Intents, BackgroundTasks, ImageIO, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-08-home-screen-widget-design.md` (read it first; section numbers below refer to it). Visual source: canvas Option B, https://claude.ai/artifact/SYk2RLXa7df1qc7K5BdNAx

## Global Constraints

- Deployment target iOS 18.5 for both targets; widget target `SWIFT_VERSION = 5`, `SWIFT_STRICT_CONCURRENCY = complete`.
- The widget extension never calls the API, never reads Keychain tokens, never links Alamofire / Firebase / Supabase / GoogleSignIn.
- Colours only from the asset catalog and `GradientTheme` (`soft`, `tile`, `ink`); fonts only `Font.wishiesDisplay` (Baloo 2) and `Font.wishies` (Nunito). No system font, no system colours.
- Copy, verbatim: `"N of M picked"` (own), `"N of M still free"` (friend's), `"No gifts yet"`, `"days left"` / `"day left"`, `"Today!"`, `"Past"`, short `"12d"` / `"Today"` / `"Past"`, `"Top wish"`, `"{Owner}'s list"`, `"Next up"`, `"Your list"`, `"Sign in to see your wishlists"`, `"Make your first wishlist"`, locked Lock Screen `"Wishie · 12d"`.
- Snapshot keeps at most **5** items per list, top wish first; images downsampled to max **200 px** long side, JPEG quality **0.8**.
- Timeline: entry at `now` + one at each of the next **7** local midnights, policy `.atEnd`.
- Background refresh `earliestBeginDate` = now + **4 h**.
- Files live under `<AppGroup>/widget/`: `snapshot.json`, `account.json`, `images/`. Write with file protection `.completeUntilFirstUserAuthentication`.
- Deep links: `wishie://wishlist/{id}`, `wishie://create`.
- App Group id: `group.com.khangnguyen.Wishie` (valid for both Debug `com.khangnguyen.personal.Wishie` and Release `com.khangnguyen.Wishie`). BG task id: `com.khangnguyen.Wishie.widget-refresh`.
- Branch `feat/home-screen-widget` off `develop`. Conventional Commits. Only commit when the user has asked for commits in this session (CLAUDE.md); otherwise stage and report.
- Test command for one suite: `xcodebuild test -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WishieTests/<Suite> 2>&1 | grep -E "error|Test.*(passed|failed)"`.

## Review Focus

1. **Account switch before first Home load**: A logs out, B logs in, widget timeline reloads before B's Home fetch → widget must show signed-out state, never A's lists. Test in Task 3 (`readContent_snapshotForOtherAccount_isSignedOut`) and Task 7 (resolver).
2. **Configured list disappears** (deleted / archived / left) → widget falls back to Next up, no blank or error. Test in Task 7.
3. **Midnight / time zone**: countdown on Home and widget must match in UTC+7 and UTC-8 and roll over at local midnight. Tests in Task 1 and Task 7.
4. **Cold launch from widget tap** (app not running, session valid) → lands on that list's detail once; a second `onAppear` of Home must not push it again. Test in Task 6.
5. **Corrupt / old-version snapshot or a missing image file** → widget renders (empty state or `tile` placeholder) instead of crashing. Tests in Task 3.

---

### Task 1: Shared wishlist rules (countdown, featured pick, status text)

Pull the pure rules out of `HomeCardSummary` so the widget uses the very same code.

**Files:**
- Create: `Wishie/Shared/WishlistRules.swift`
- Modify: `Wishie/Screens/Home/HomeCardSummary.swift` (delegate to the shared rules; keep its public API)
- Test: `WishieTests/WishlistRulesTests.swift`

**Interfaces:**
- Produces:
  - `enum WishCountdown: Equatable, Sendable { case daysLeft(Int), today, past }` with `value`, `caption`, `relativeText`, `short` (same strings as today's `HomeCardSummary.Countdown`).
  - `enum WishlistRules` (no instances):
    - `static func countdown(to dueDate: Date, today: Date, calendar: Calendar) -> WishCountdown`
    - `static func daysBetween(_ from: Date, _ to: Date, calendar: Calendar) -> Int`
    - `static func featuredIndex(dueDates: [Date], today: Date, calendar: Calendar) -> Int?` (nearest due today or later, else `0`, `nil` for empty)
    - `static func statusText(isOwn: Bool, itemCount: Int, pickedCount: Int) -> String`
  - `HomeCardSummary.Countdown` becomes `typealias Countdown = WishCountdown`.
- `Wishie/Shared/` must only import Foundation (it will compile into the widget in Task 7).

- [ ] **Step 1: Branch** — `git checkout develop && git checkout -b feat/home-screen-widget`
- [ ] **Step 2: Write failing tests** in `WishlistRulesTests`:
  - `countdown_futureDay_isDaysLeft`: due = today + 12 days → `.daysLeft(12)`, `short == "12d"`, `caption == "days left"`.
  - `countdown_oneDay_singularCaption`: `.daysLeft(1).caption == "day left"`.
  - `countdown_sameDay_isToday` (`value == "Today!"`, `short == "Today"`), `countdown_yesterday_isPast`.
  - `countdown_matchesInUTCPlus7AndUTCMinus8`: same due date, calendars with `TimeZone(secondsFromGMT: 7*3600)` and `-8*3600`, each at 23:30 local the day before → `.daysLeft(1)` in both.
  - `featuredIndex_picksNearestUpcoming`, `featuredIndex_allPast_returnsZero`, `featuredIndex_empty_returnsNil`.
  - `statusText`: `(true, 9, 2) == "2 of 9 picked"`, `(false, 10, 6) == "4 of 10 still free"`, `(true, 0, 0) == "No gifts yet"`.
- [ ] **Step 3: Run** `-only-testing:WishieTests/WishlistRulesTests` → FAIL (`WishlistRules` not found).
- [ ] **Step 4: Implement** `WishlistRules.swift`; move the bodies from `HomeCardSummary` (`daysBetween`, countdown, `splitFeatured`'s selection, `statusText`) and make `HomeCardSummary` call them.
- [ ] **Step 5: Run** `WishlistRulesTests` and `HomeCardSummaryTests` → both PASS (existing Home tests unchanged).
- [ ] **Step 6: Commit** `refactor: extract shared wishlist countdown and status rules`

### Task 2: Snapshot model and builder

**Files:**
- Create: `Wishie/Shared/WidgetSnapshot.swift` (models, Foundation only)
- Create: `Wishie/Widget/WidgetSnapshotBuilder.swift` (app-only, knows `WishlistModel`)
- Test: `WishieTests/WidgetSnapshotBuilderTests.swift`

**Interfaces:**
- Produces `WidgetSnapshot`, `WidgetWishlist`, `WidgetItem` exactly as in spec §2 (all `Codable, Sendable, Equatable`), plus `static let currentVersion = 1` on `WidgetSnapshot`.
- Produces `enum WidgetSnapshotBuilder { static func build(userId: String, owned: [(WishlistModel, UserModel)], joined: [(WishlistModel, UserModel)], now: Date) -> WidgetSnapshot }`. `imageFile` is `nil` here; Task 3 fills it. Items also carry the source URL for Task 3: add `let imageURL: String?` to `WidgetItem` (encoded; the widget ignores it).

- [ ] **Step 1: Failing tests**:
  - `build_ownList_isOwnWithoutOwnerName`: `isOwn == true`, `ownerFirstName == nil`.
  - `build_joinedList_carriesOwnerFirstName`: profile firstName "Minh" → `"Minh"`, `isOwn == false`.
  - `build_excludesArchived`.
  - `build_topWishFirst_thenListOrder_maxFive`: 7 items, 4th is most desired → ids `[4,1,2,3,5]`, `itemCount == 7`.
  - `build_countsPicked`: 2 of 9 picked → `pickedCount == 2`.
  - `build_setsVersionUserAndTheme`: `version == 1`, `userId`, `theme == "mint"`; unknown theme raw value → `"coral"`.
- [ ] **Step 2: Run** `-only-testing:WishieTests/WidgetSnapshotBuilderTests` → FAIL.
- [ ] **Step 3: Implement** models and builder (top wish via `HomeCardSummary.topItem` rule: first `isMostDesired`, else first).
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: add widget snapshot model and builder`

### Task 3: Snapshot store (files, images, account marker)

**Files:**
- Create: `Wishie/Shared/WidgetSnapshotReader.swift` (Foundation only; used by widget and app)
- Create: `Wishie/Widget/WidgetSnapshotStore.swift` (app-only actor; writes)
- Create: `Wishie/Widget/ImageDownsampler.swift`
- Test: `WishieTests/WidgetSnapshotStoreTests.swift`

**Interfaces:**
- Produces (shared):
  - `enum WidgetStorage { static let appGroupId = "group.com.khangnguyen.Wishie"; static func rootDirectory() -> URL? }` (`<container>/widget`).
  - `struct WidgetSnapshotReader: Sendable { init(root: URL); func snapshot() -> WidgetSnapshot?; func accountUserId() -> String?; func imageURL(for fileName: String) -> URL? }`. `snapshot()` returns `nil` for missing, undecodable or `version != currentVersion`. `imageURL` returns `nil` if the file is missing.
- Produces (app):
  - `protocol WidgetSnapshotWriting: Sendable { func write(_ snapshot: WidgetSnapshot) async; func setAccount(userId: String) async; func clearAll() async }`
  - `protocol ImageFetching: Sendable { func data(for url: URL) async throws -> Data }` (default impl: SDWebImage cache then `URLSession` is fine here — it is the app, not a ViewModel; keep it behind this protocol).
  - `actor WidgetSnapshotStore: WidgetSnapshotWriting { init(root: URL, images: ImageFetching, reloadTimelines: @Sendable () -> Void = { WidgetCenter.shared.reloadAllTimelines() }); static let shared }`.
  - `enum ImageDownsampler { static func jpeg(from data: Data, maxPixel: Int = 200, quality: Double = 0.8) -> Data? }` (ImageIO `CGImageSourceCreateThumbnailAtIndex`).
- `write`: for each item with `imageURL`, file name = `"\(item.id)-\(stableHash(imageURL)).jpg"` (stable across launches — not `hashValue`; use SHA256 prefix from CryptoKit); reuse the file if present, else fetch + downsample; failures leave `imageFile = nil`. Write JSON atomically, set file protection, delete image files not referenced, then call `reloadTimelines`.
- `setAccount` writes `account.json` `{"userId": …}`; `clearAll` removes the whole `widget/` directory, then reloads.

- [ ] **Step 1: Failing tests** (temp directory root, stub `ImageFetching` returning a tiny PNG or throwing, reload counter):
  - `write_thenRead_roundTrips`.
  - `write_downsamplesImagesAndFillsImageFile`: decoded JPEG max side ≤ 200.
  - `write_failedImage_leavesImageFileNil`.
  - `write_reusesExistingImageWithoutFetching`: second write with same URL → fetch count stays 1.
  - `write_removesOrphanImages`.
  - `write_reloadsTimelinesOnce`.
  - `read_corruptJSON_isNil`, `read_otherVersion_isNil`.
  - `imageURL_missingFile_isNil`.
  - `clearAll_removesSnapshotImagesAndAccount`.
  - `setAccount_thenAccountUserId_matches`.
- [ ] **Step 2: Run** `-only-testing:WishieTests/WidgetSnapshotStoreTests` → FAIL.
- [ ] **Step 3: Implement** the three files.
- [ ] **Step 4: Run** → PASS.
- [ ] **Step 5: Commit** `feat: add widget snapshot store with downsampled images`

### Task 4: App Group + wiring (Home load, session save/clear, backgrounding)

**Files:**
- Modify: `Wishie/Wishie.entitlements` (add `com.apple.security.application-groups` = `[group.com.khangnguyen.Wishie]`); enable App Groups capability for the Wishie target in Xcode (signing).
- Modify: `Wishie/Screens/Home/HomeViewModel.swift` (inject `snapshotWriter: WidgetSnapshotWriting`, default `WidgetSnapshotStore.shared`; after a successful load build + write)
- Modify: `Wishie/Networking/SessionStore.swift` (inject `widgetAccount: WidgetSnapshotWriting?`, default `WidgetSnapshotStore.shared`; `save` → `setAccount(userId:)`, `clear` → `clearAll()`)
- Create: `Wishie/Widget/WidgetRefresher.swift`
- Modify: `Wishie/WishieApp.swift` (on `scenePhase == .background` → `WidgetRefresher.shared.refresh()` in a `Task`)
- Add: `MockWidgetSnapshotWriter` in `WishieTests/MockWidgetSnapshotWriter.swift`
- Test: `WishieTests/HomeViewModelGetListWishlistTests.swift`, `WishieTests/SessionStoreTests.swift`, `WishieTests/WidgetRefresherTests.swift`

**Interfaces:**
- Consumes: `WidgetSnapshotBuilder.build`, `WidgetSnapshotWriting`.
- Produces: `final class WidgetRefresher: Sendable { init(service: WishlistServiceProtocol, session: SessionStore, writer: WidgetSnapshotWriting); static let shared; func refresh() async -> Bool }` — returns `false` and writes nothing when there is no stored session or the fetch fails (any error); otherwise fetches `getUserWishlists()`, splits owned/joined by the stored `userId` exactly like `HomeViewModel`, pairs owner profiles, builds, writes, returns `true`. Used by Task 5 and by backgrounding.
- `SessionStore.clear()` stays synchronous for callers: fire `Task { await widgetAccount?.clearAll() }` and keep the existing generation logic untouched.

- [ ] **Step 1: Failing tests**:
  - Home: `successfulLoad_writesSnapshotWithOwnedAndJoined` (mock writer receives 1 snapshot with both ids, `userId == "me"`); `failedLoad_doesNotWriteSnapshot`; `sessionExpiredLoad_doesNotWriteSnapshot`.
  - SessionStore: `save_setsWidgetAccount`; `clear_clearsWidget`; `rejectedRefresh_clearsWidget` (reuse the existing rejected-refresh test setup).
  - Refresher: `refresh_noSession_returnsFalseWithoutFetching`; `refresh_fetchFails_keepsOldSnapshot` (no write); `refresh_success_writesSnapshot`.
- [ ] **Step 2: Run** the three suites → FAIL.
- [ ] **Step 3: Implement** wiring + entitlements.
- [ ] **Step 4: Run** the three suites, then full `-only-testing:WishieTests` (cross-cutting change) → PASS.
- [ ] **Step 5: Build** `xcodebuild build -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro'` → `BUILD SUCCEEDED`.
- [ ] **Step 6: Commit** `feat: write widget snapshot from home load and session changes`

### Task 5: Background refresh

**Files:**
- Create: `Wishie/Widget/WidgetBackgroundRefresh.swift`
- Modify: `Wishie/Info.plist` (`BGTaskSchedulerPermittedIdentifiers` = `[com.khangnguyen.Wishie.widget-refresh]`; `UIBackgroundModes` += `fetch`)
- Modify: `Wishie/WishieApp.swift` (register at launch in `init`; schedule on `.background`)
- Test: `WishieTests/WidgetBackgroundRefreshTests.swift`

**Interfaces:**
- Consumes: `WidgetRefresher.refresh()`.
- Produces: `enum WidgetBackgroundRefresh { static let taskId = "com.khangnguyen.Wishie.widget-refresh"; static func register(); static func schedule(now: Date = .now, submit: (BGAppRefreshTaskRequest) throws -> Void = BGTaskScheduler.shared.submit) }` and `static func makeRequest(now: Date) -> BGAppRefreshTaskRequest`. Handler: schedule next, run `refresh()` in a `Task`, `setTaskCompleted(success:)` with its result, cancel the task in `expirationHandler`. Skip scheduling when `SessionStore.shared.storedSession()` is `nil`.

- [ ] **Step 1: Failing tests**: `makeRequest_usesTaskIdAndFourHourDelay` (`identifier`, `earliestBeginDate == now + 4*3600`); `schedule_submitsOneRequest`.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Manual check** on simulator: background the app, pause in debugger, `e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"com.khangnguyen.Wishie.widget-refresh"]`, resume → `snapshot.json` mtime updates.
- [ ] **Step 6: Commit** `feat: refresh widget snapshot in background`

### Task 6: Deep links into the app

**Files:**
- Create: `Wishie/Shared/WidgetLink.swift`
- Modify: `Wishie/Info.plist` (add a second `CFBundleURLTypes` entry, scheme `wishie`)
- Modify: `Wishie/WishieApp.swift` (`onOpenURL`: `if GIDSignIn.sharedInstance.handle(url) { return }`, else `WidgetLink(url:)` → `coordinator.open(_:)`)
- Modify: `Wishie/Coordinator/RootNavigationCoordinator.swift`
- Modify: `Wishie/Screens/Home/HomeView.swift` (observe pending link; push onto its `path`)
- Test: `WishieTests/WidgetLinkTests.swift`, `WishieTests/RootNavigationCoordinatorDeepLinkTests.swift`

**Interfaces:**
- Produces: `enum WidgetLink: Equatable, Sendable { case wishlist(id: String), create; init?(url: URL); var url: URL }`.
- Coordinator: `@Published private(set) var pendingLink: WidgetLink?`; `func open(_ link: WidgetLink)` (ignored unless `appState` is `.authenticated`; otherwise stored and applied when state becomes `.authenticated`); `func consumePendingLink() -> WidgetLink?` (returns and clears).
- HomeView: on `.onChange(of: coordinator.pendingLink)` and in its first `.task`, call `consumePendingLink()`; `.wishlist(id)` → reset `path` then append `Route.wishListDetailScreen(wishlistId: id, isFromInfo: false)`; `.create` → append `Route.createNew`.

- [ ] **Step 1: Failing tests**:
  - `WidgetLink`: round-trip both cases; `wishie://wishlist/` (empty id) → `nil`; `https://wishie-web.vercel.app/join/abc` → `nil`; Google scheme URL → `nil`.
  - Coordinator: `open_whenAuthenticated_setsPending`; `open_whenUnauthenticated_isDropped` (spec: ignore when logged out); `open_beforeInterestsSetupDone_appliesAfterAuthenticated`; `consume_returnsOnceThenNil`.
- [ ] **Step 2: Run** both suites → FAIL. **Step 3: Implement.** **Step 4: Run** → PASS.
- [ ] **Step 5: Manual check**: `xcrun simctl openurl booted "wishie://wishlist/<real id>"` with the app killed and with it running → detail opens once; back returns to Home.
- [ ] **Step 6: Commit** `feat: open wishlist from wishie deep link`

### Task 7: Widget extension target, configuration and timeline

**Files:**
- Create target **WishieWidget** with Xcode → File → New → Target → Widget Extension ("Include Configuration App Intent" on, no Live Activity). Bundle ids `<app id>.WishieWidget`. Then in the target:
  - App Groups capability (`group.com.khangnguyen.Wishie`), deployment 18.5, `SWIFT_STRICT_CONCURRENCY = complete`.
  - Add `Wishie/Shared/` as a synchronized folder of the widget target (membership), plus `Wishie/Helper/ColorExtension.swift`, `Wishie/Resources/WishieCustomFont.swift`, the Baloo 2 + Nunito `.ttf` files, and the asset catalog (for `obScreenBg`, `obInk`, logo). List the fonts in the widget `Info.plist` `UIAppFonts`.
  - Verify those shared files compile without UIKit/Firebase imports; move any app-only bit out rather than importing it.
- Create: `WishieWidget/SelectWishlistIntent.swift`, `WishieWidget/WishlistEntity.swift`, `WishieWidget/WishMoodboardProvider.swift`, `WishieWidget/WishieWidgetBundle.swift`
- Create: `Wishie/Shared/WidgetEntryResolver.swift`
- Test: `WishieTests/WidgetEntryResolverTests.swift`
- Inspect the `project.pbxproj` diff before committing: only the new target, its embed phase, membership exceptions and entitlements.

**Interfaces:**
- Consumes: `WidgetSnapshotReader`, `WishlistRules`, `WidgetSnapshot` models.
- Produces (shared, testable from `WishieTests`):
  - `enum WidgetContent: Equatable, Sendable { case signedOut, noLists, wishlist(WidgetWishlist, upNext: [WidgetWishlist]) }` — `upNext` = up to 2 other upcoming lists by due date (for Large).
  - `enum WidgetEntryResolver { static func resolve(snapshot: WidgetSnapshot?, accountUserId: String?, selectedId: String?, now: Date, calendar: Calendar) -> WidgetContent; static func timelineDates(now: Date, calendar: Calendar) -> [Date] }`
- Widget side: `SelectWishlistIntent: WidgetConfigurationIntent` with `@Parameter(title: "Wishlist") var wishlist: WishlistEntity?` (nil shows "Next up"); `WishlistEntity: AppEntity` (`id`, `name`, subtitle `"Your list"` / `"{Owner}'s list"`), its `EntityQuery` reads `WidgetSnapshotReader` and suggests upcoming first by due date; `WishMoodboardProvider: AppIntentTimelineProvider` with `WishMoodboardEntry: TimelineEntry { date, content, family-independent }`; widget `kind = "WishMoodboard"`, `supportedFamilies` = `.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular`, display name "Wish Moodboard". Views come in Task 8 (use a placeholder `Text` view for now).

- [ ] **Step 1: Failing resolver tests**:
  - `nilSnapshot_isSignedOut`; `accountMismatch_isSignedOut` (Review Focus 1); `nilAccount_isSignedOut`.
  - `emptyLists_isNoLists`.
  - `nilSelection_isNextUp` (nearest upcoming across own + joined); `allPast_nextUpIsFirst`.
  - `selectedPresent_showsIt`; `selectedMissing_fallsBackToNextUp` (Review Focus 2).
  - `upNext_excludesShownAndPast_maxTwo_sortedByDueDate`.
  - `timelineDates_nowPlusSevenMidnights` (8 dates, dates 1…7 are `startOfDay` of following days) in UTC+7 and UTC-8 (Review Focus 3).
- [ ] **Step 2: Run** `-only-testing:WishieTests/WidgetEntryResolverTests` → FAIL. **Step 3: Implement** resolver. **Step 4: Run** → PASS.
- [ ] **Step 5: Create the target and intent/provider files**; build both schemes: `xcodebuild build -scheme Wishie …` and `-scheme WishieWidgetExtension …` → `BUILD SUCCEEDED`, no new strict-concurrency warnings in widget files.
- [ ] **Step 6: Manual check**: add the widget on the simulator, Edit Widget shows "Next up" plus real list names after a Home load.
- [ ] **Step 7: Commit** `feat: add wish moodboard widget extension with list configuration`

### Task 8: Widget views, states and lock privacy

**Files:**
- Create in `WishieWidget/Views/`: `MoodboardMosaic.swift`, `SmallMoodboardView.swift`, `MediumMoodboardView.swift`, `LargeMoodboardView.swift`, `LockRectangularView.swift`, `WidgetStateViews.swift` (signed out, no lists), `WishMoodboardEntryView.swift` (switches on family + content), `WidgetSampleData.swift` (placeholder: coral, "Birthday Bash", 12 days, 2 of 9 picked)
- Modify: `WishieWidget/WishMoodboardProvider.swift` (`placeholder` / gallery snapshot use sample data)

**Interfaces:**
- Consumes: `WidgetContent`, `WishlistRules`, `WidgetSnapshotReader.imageURL(for:)`, `GradientTheme(rawValue:)` colours via `Color(hex:)`.
- Mosaic tiles load images synchronously from file (`UIImage(contentsOfFile:)`), falling back to `theme.tile` + gift glyph when `imageURL` is nil (Review Focus 5).

Layout per spec §6 and canvas Option B (sizes/paddings from the canvas). Must-haves a reviewer checks:
- [ ] **Step 1: Small / Medium / Large** per §6: "Top wish" badge only when `isMostDesired`; "+N" tile uses `itemCount - shown`; friend's lists show `"{Owner}'s list"` and the still-free status; zero items → gift glyph + "No gifts yet". Medium/Large main card `widgetURL(WidgetLink.wishlist(id:).url)`; Large `upNext` rows wrapped in `Link` to their own list. `.containerBackground(for: .widget)` = `theme.soft` (Large: white container, card in `soft`).
- [ ] **Step 2: Lock Screen rectangular** per §6: name + short countdown, picked progress bar, status line.
- [ ] **Step 3: States** per §7: signed out (`obScreenBg`, logo, "Sign in to see your wishlists", opens app); no lists ("Make your first wishlist", `widgetURL(WidgetLink.create.url)`).
- [ ] **Step 4: Lock privacy** per §6b: `.privacySensitive()` on name, owner line, item names, status text and mosaic images; countdown and Wishie mark stay. Lock Screen when `redactionReasons.contains(.privacy)` renders exactly `"Wishie · 12d"` and hides the other lines (no placeholder bars). Accessibility: one combined label per widget (`"Birthday Bash, 12 days left, 2 of 9 picked"`, friend: `"Minh's list, Birthday Bash, 12 days left, 4 of 10 still free"`, redacted: `"Wishie, 12 days left"`); mosaic images `accessibilityHidden(true)`. Names `lineLimit` + truncation; counters `.minimumScaleFactor(0.6)`.
- [ ] **Step 5: Previews**: `#Preview(as:)` for each family × {own list, friend's list, zero items, signed out, no lists} and one `.redacted(reason: .privacy)` preview per family; at least one preview per `GradientTheme` case.
- [ ] **Step 6: Build** both schemes → `BUILD SUCCEEDED`; run full `-only-testing:WishieTests` → PASS.
- [ ] **Step 7: Manual QA on device** (spec "Testing → Manual"): all four sizes vs canvas; edit a list then background the app → widget updates; set clock past midnight → counter drops by one; lock device → Lock Screen shows "Wishie · 12d", unlock → full; log out → signed-out state; log in as another account → never shows the previous account's lists. Take screenshots for the PR.
- [ ] **Step 8: Commit** `feat: add wish moodboard widget layouts and lock screen privacy`

---

## After all tasks

- [ ] Full `xcodebuild test -scheme Wishie … -only-testing:WishieTests` → all PASS; build both schemes.
- [ ] Open PR into `develop` (when the user asks): what/why/how tested + widget screenshots (each size, locked and unlocked).
