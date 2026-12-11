# Share Extension "Add to Wishie" Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A `WishieShare` share extension that saves a product link into an App Group inbox, and an app-side processor that uploads those pending items to the user's wishlist.

**Architecture:** The extension never calls the API or reads tokens. It reads the widget snapshot to show the user's own lists, then writes one `PendingShareItem` JSON (plus an optional JPEG) per share into `<App Group>/share/inbox/`. The app drains the inbox when it becomes active and in the widget's background refresh, through a single-flight `ShareInboxProcessor` actor that fetches full metadata, uploads, calls `addWishlistItem`, and reports the result as a toast or dialog.

**Tech Stack:** Swift 5 mode with `SWIFT_STRICT_CONCURRENCY = complete` on new code, SwiftUI hosted in a share extension `UIViewController`, LinkPresentation, App Groups, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-10-share-extension-add-to-wishie-design.md`

## Prerequisite

This plan builds on widget PR #70 (`feat/home-screen-widget`): App Group `group.com.khangnguyen.Wishie`, `Wishie/Shared/` (`WidgetSnapshot`, `WidgetSnapshotReader`, `WidgetStorage`, `WishlistRules`), `WidgetSnapshotWriting`, `WidgetRefresher`, `WidgetBackgroundRefresh`, `SessionStore`'s `enqueueWidgetUpdate`.

Done 2026-12-10: #70 is merged and `feat/share-extension` is rebased on `origin/develop` (`9842775`).
- [ ] Baseline: `xcodebuild test -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WishieTests 2>&1 | tail -30` → `** TEST SUCCEEDED **`.

## Global Constraints

- Extension never reads Keychain, never calls the API, never refreshes tokens.
- App Group id: `group.com.khangnguyen.Wishie` (`WidgetStorage.appGroupId`). Extension bundle ids: `com.khangnguyen.personal.Wishie.WishieShare` (Debug), `com.khangnguyen.Wishie.WishieShare` (Release).
- Inbox: `<container>/share/inbox/<id>.json` + optional `<id>.jpg`; image max 600 px long side, JPEG quality 0.8; JSON written atomically and **after** the image.
- Inbox cap **20** items; an item becomes permanent failure after **5** transient attempts.
- Extension preview: LinkPresentation only, **5 s** timeout; no `WKWebView` in the extension (~120 MB memory limit).
- Only own, non-archived lists (`WidgetWishlist.isOwn == true`) appear in the picker.
- Last used list stored in `UserDefaults(suiteName: "group.com.khangnguyen.Wishie")` key `share.lastWishlistId`.
- Fonts Baloo 2 (`Font.wishiesDisplay`) / Nunito (`Font.wishies`) only; colours from the asset catalog only; no system font or hex literals.
- `SWIFT_STRICT_CONCURRENCY = complete` on the `WishieShare` target. Don't change `SWIFT_VERSION`.
- Tests never touch the real App Group, network, Firebase or Supabase: use temp directories and existing mocks (`MockWishlistService`, `MockProductMetadataService`, `InMemoryKeychain`).
- Copy (English, matches the rest of the app):
  - No link: "Wishie couldn't find a link to save."
  - Signed out: "Open Wishie and sign in first."
  - No own lists: "Create a list in Wishie first."
  - Inbox full: "Open Wishie to finish adding your saved items first."
  - Saved: "Saved! It'll appear in {list} when you open Wishie."
  - Name placeholder: "Wishie will fill this in"
  - Toast: "Added 1 item to {list}" / "Added {n} items to {list}" / "Added {n} items to {m} lists"

## Review Focus

1. **Shop apps share text, not a URL** ("Giảm 50% Nike Air Max… https://s.shopee.vn/abc"): the link inside the text must be found. → Task 1 test `extractsURLFromSharedText`.
2. **Wishie opened while offline**: items stay, nothing is reported as failed, attempt count goes up once per drain, not once per item. → Task 3 test `offlineKeepsItemsAndStopsDrain`.
3. **List deleted or archived between share and upload** (404/403): the item is dropped and the user is told which list. → Task 3 test `missingListIsPermanentAndReported`.
4. **Foreground drain racing the background drain**: each item uploads once. → Task 3 test `concurrentDrainsUploadOnce`.
5. **Logout (or refresh-token rejection) with pending items**: the inbox is wiped, and the next account never uploads them. → Task 4 test `clear_clearsShareInbox` and Task 3 test `otherAccountItemsAreLeftAlone`.

---

### Task 1: URL normaliser and extraction

**Files:**
- Create: `Wishie/Shared/ShareURLNormalizer.swift`
- Test: `WishieTests/ShareURLNormalizerTests.swift`

**Interfaces:**
- Produces: `enum ShareURLNormalizer { static func normalize(_ url: URL) -> URL?; static func firstURL(in text: String) -> URL? }`. Foundation only (compiled into the extension in Task 6).

- [ ] **Step 1: Write the failing tests** (`struct ShareURLNormalizerTests`)

```swift
@Test func stripsTrackingAndFragment() {
    let url = URL(string: "https://shopee.vn/p-i.1.2?utm_source=x&spm=a&sp_atk=b&fbclid=c&gclid=d&xptdk=e&smtt=f&share_from=g&id=42#top")!
    #expect(ShareURLNormalizer.normalize(url)?.absoluteString == "https://shopee.vn/p-i.1.2?id=42")
}
@Test func keepsProductQuery() {
    let url = URL(string: "https://tiki.vn/p/123.html?spid=999")!
    #expect(ShareURLNormalizer.normalize(url) == url)
}
@Test func dropsEmptyQueryAfterStripping() {
    #expect(ShareURLNormalizer.normalize(URL(string: "https://a.com/x?utm_medium=y")!)?.absoluteString == "https://a.com/x")
}
@Test func rejectsNonHTTP() {
    #expect(ShareURLNormalizer.normalize(URL(string: "ftp://a.com/x")!) == nil)
    #expect(ShareURLNormalizer.normalize(URL(string: "wishie://wishlist/1")!) == nil)
}
@Test func extractsURLFromSharedText() {
    let text = "Giảm 50% Nike Air Max 90 chỉ hôm nay! https://s.shopee.vn/abc123 mua ngay"
    #expect(ShareURLNormalizer.firstURL(in: text)?.absoluteString == "https://s.shopee.vn/abc123")
}
@Test func noURLInText() {
    #expect(ShareURLNormalizer.firstURL(in: "chỉ là chữ thôi") == nil)
}
```

- [ ] **Step 2: Run** `xcodebuild test -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WishieTests/ShareURLNormalizerTests 2>&1 | grep -E "error|Test.*(passed|failed)"` → fails: `cannot find 'ShareURLNormalizer'`.

- [ ] **Step 3: Implement** in `Wishie/Shared/ShareURLNormalizer.swift`. Tracking rule: drop query items whose lowercased name is in `["spm", "sp_atk", "xptdk", "smtt", "fbclid", "gclid"]` or has prefix `utm_` or `share_`; drop the fragment; set `queryItems = nil` when none are left. `firstURL(in:)` uses `NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)` and returns the first match that `normalize` accepts.

- [ ] **Step 4: Run** the same command → all 6 pass.

- [ ] **Step 5: Commit** `git add Wishie/Shared/ShareURLNormalizer.swift WishieTests/ShareURLNormalizerTests.swift && git commit -m "feat: add share url normalizer"`

---

### Task 2: Pending item model and inbox store

**Files:**
- Create: `Wishie/Shared/ShareInbox.swift`
- Test: `WishieTests/ShareInboxStoreTests.swift`

**Interfaces:**
- Consumes: `WidgetStorage.makeEncoder()` / `makeDecoder()`, `WidgetStorage.appGroupId`.
- Produces:
  - `struct PendingShareItem: Codable, Sendable, Equatable, Identifiable` with exactly the spec's fields: `version`, `id`, `userId`, `wishlistId`, `wishlistName`, `url`, `name`, `imageFile: String?`, `createdAt: Date`, `var attemptCount: Int`; `static let currentVersion = 1`.
  - `enum ShareInboxError: Error, Equatable { case full, unavailable, writeFailed }`
  - `protocol ShareInboxStoring: Sendable { func pendingItems() async -> [PendingShareItem]; func add(_ item: PendingShareItem, imageJPEG: Data?) async throws(ShareInboxError); func update(_ item: PendingShareItem) async; func remove(id: String) async; func imageData(for item: PendingShareItem) async -> Data?; func removeAll() async }`
  - `actor ShareInboxStore: ShareInboxStoring` with `init(root: URL)` (root = the `share/inbox` folder), `static let maxItems = 20`, and `static func appGroupRoot() -> URL?` (`<container>/share/inbox`, nil when the App Group isn't available).

- [ ] **Step 1: Write the failing tests** (`struct ShareInboxStoreTests`, each test makes its own `FileManager.default.temporaryDirectory/UUID` root and removes it after)
  - `addThenListReturnsItemsOldestFirst`: add items with `createdAt` t+10 then t → `pendingItems().map(\.id) == [older, newer]`.
  - `addWritesImageBesideJSON`: add with `Data([1,2,3])` → `imageData(for:) == Data([1,2,3])` and stored `imageFile == "<id>.jpg"`.
  - `jsonWithoutFinishedImageIsStillReadable`: add with `imageJPEG: nil` → item listed, `imageData == nil`.
  - `unknownVersionIsSkipped`: write a JSON file by hand with `"version": 99` → `pendingItems()` is empty and the file still exists.
  - `corruptFileIsSkipped`: write `"not json"` as `x.json` → `pendingItems()` is empty.
  - `capRejectsTwentyFirst`: add 20 → the 21st throws `ShareInboxError.full`.
  - `updatePersistsAttemptCount`: add, set `attemptCount = 3`, `update` → reread shows 3.
  - `removeDeletesJSONAndImage` and `removeAllEmptiesFolder`: no files left in root.

- [ ] **Step 2: Run** `-only-testing:WishieTests/ShareInboxStoreTests` → fails to compile.

- [ ] **Step 3: Implement** `Wishie/Shared/ShareInbox.swift`. `add` writes `<id>.jpg` first (when data is given), then the JSON via `Data.write(to:options: .atomic)`, creating the folder with intermediates. `add` sets `imageFile` to `"<id>.jpg"` itself when image data is present, overriding what the caller passed. Count `.json` files for the cap. Foundation only.

- [ ] **Step 4: Run** → all pass.

- [ ] **Step 5: Commit** `git commit -m "feat: add share inbox store"` (both files).

---

### Task 3: Inbox processor (app side)

**Files:**
- Create: `Wishie/Services/ShareInboxProcessor.swift`
- Test: `WishieTests/ShareInboxProcessorTests.swift`, `WishieTests/MockShareInboxStore.swift`

**Interfaces:**
- Consumes: `ShareInboxStoring`, `PendingShareItem` (Task 2), `ShareURLNormalizer.normalize` (Task 1), `WishlistServiceProtocol.getWishlist(by:)`, `.upload(wishlistId:image:)`, `.addWishlistItem(wishlistId:item:)`, `ProductMetadataServiceProtocol.fetchMetadata(from:)`.
- Produces:
  - `struct ShareDrainReport: Equatable, Sendable { var added: [AddedItem]; var failed: [FailedItem]; var isEmpty: Bool }` with `struct AddedItem: Equatable, Sendable { let wishlistId: String; let wishlistName: String; let wasDuplicate: Bool }` and `struct FailedItem: Equatable, Sendable { let name: String; let wishlistName: String; let reason: String }`.
  - `actor ShareInboxProcessor { init(inbox: any ShareInboxStoring, service: any WishlistServiceProtocol, metadata: any ProductMetadataServiceProtocol, currentUserId: @escaping @Sendable () async -> String?); func drain() async -> ShareDrainReport; static let maxAttempts = 5 }` and `static let shared` wired to `ShareInboxStore.appGroupRoot()` (a no-op store when nil), `WishlistService()`, `ProductMetadataService()`, `{ await SessionStore.shared.current()?.userId }`.

- [ ] **Step 1: Write `MockShareInboxStore`** (actor, in-memory dictionary, records `removedIds` and `updated` items, `images: [String: Data]`).

- [ ] **Step 2: Write the failing tests** (`struct ShareInboxProcessorTests`; helper `pending(id:url:name:list:user:)` with user `"u1"`, current user `"u1"`)
  - `successUploadsAndRemoves`: metadata for the URL succeeds → `addedItems.count == 1`, `addedItems[0].id == pending.id`, `itemLink` is the URL, price `"$10"`; inbox `removedIds == [pending.id]`; report `added == [AddedItem(wishlistId: "w1", wishlistName: "Birthday", wasDuplicate: false)]`.
  - `editedNameWins`: pending name `"Giày sinh nhật"` → added item name `"Giày sinh nhật"`, not the metadata title.
  - `emptyNameFallsBackToTitleThenHost`: name `""` with metadata → `"Title <url>"`; name `""` and metadata failure → `"shopee.vn"`.
  - `metadataFailureStillAdds`: no metadata result → one item added with `image == nil`.
  - `inboxImageIsUploadedFirst`: inbox image data present → `uploadCallCount == 1` and added item `image == "https://uploaded.example.com/img.jpg"`.
  - `remoteImageUsedWhenNoLocal`: no inbox image, metadata `imageUrl` set, `localImage` nil → `uploadCallCount == 0`, `image == "https://img/<url>.jpg"`.
  - `duplicateLinkIsSkipped`: `getWishlist` returns a list whose item link is the URL with `?utm_source=x` → nothing added, item removed, `wasDuplicate == true`.
  - `detailFetchedOncePerList`: two items for `w1` → `getWishlist` called once.
  - `missingListIsPermanentAndReported`: `addWishlistItem` fails with `.server(statusCode: 404, message: "Not found")` → item removed, `failed == [FailedItem(name: …, wishlistName: "Birthday", reason: "The list Birthday was deleted or archived.")]`. Same for 403 with reason "You can no longer add to Birthday.", and 400 with the server message.
  - `offlineKeepsItemsAndStopsDrain`: two items, first `addWishlistItem` fails with `.transport("offline")` → second never attempted, first updated with `attemptCount == 1`, nothing removed, `report.failed.isEmpty`.
  - `fifthTransientFailureIsPermanent`: pending `attemptCount == 4`, 503 → removed and reported with reason "Couldn't reach Wishie. Try adding it again."
  - `duplicateIdConflictCountsAsAdded`: `addWishlistItem` fails with 409 → removed, `wasDuplicate == true`.
  - `otherAccountItemsAreLeftAlone`: pending `userId "u2"` → no service calls, not removed, not updated.
  - `signedOutDoesNothing`: `currentUserId` returns nil → no calls.
  - `concurrentDrainsUploadOnce`: start `async let a = processor.drain(); async let b = processor.drain()` with one item and an `AsyncGate` holding `addWishlistItem` → after release, `addedItems.count == 1`.

- [ ] **Step 3: Run** `-only-testing:WishieTests/ShareInboxProcessorTests` → fails to compile.

- [ ] **Step 4: Implement.** Error classification (only for failures from `getWishlist` / `upload` / `addWishlistItem`; metadata errors are ignored):

| `WishieError` | Outcome |
|---|---|
| `.server` 409 | done, `wasDuplicate: true` |
| `.server` 400, 403, 404, 422 | permanent |
| `.server` ≥ 500, `.transport`, `.unauthorized`, `.sessionExpired`, `.invalidResponse`, `.unknown` | transient (permanent when `attemptCount + 1 >= maxAttempts`) |

  Single flight: keep `private var running: Task<ShareDrainReport, Never>?`; `drain()` returns `await running.value` if set, otherwise creates it and clears it when done. A transient failure ends the loop. Items are processed in `createdAt` order. `getWishlist` failure for a list → apply the same table to every item of that list. Duplicate match compares `ShareURLNormalizer.normalize` of both links. Before calling the server, confirm in `wishie-server` what `POST /wishlists/:id/items` returns for an existing `id`, and add that status to the "done" row if it isn't 409; note the finding in the PR.

- [ ] **Step 5: Run** → all pass. Also run `-only-testing:WishieTests/WidgetRefresherTests` (same service mock) → pass.

- [ ] **Step 6: Commit** `git commit -m "feat: drain share inbox into wishlists"`

---

### Task 4: Wipe the inbox when the session ends

**Files:**
- Modify: `Wishie/Networking/SessionStore.swift` (`init`, `clear()`)
- Test: `WishieTests/SessionStoreTests.swift`

**Interfaces:**
- Consumes: `ShareInboxStoring.removeAll()` (Task 2), `MockShareInboxStore` (Task 3).
- Produces: `SessionStore.init(keychain:widgetAccount:shareInbox: (any ShareInboxStoring)? = ShareInboxStore.appGroupRoot().map(ShareInboxStore.init(root:)))`.

- [ ] **Step 1: Write the failing tests** next to `clear_clearsWidget` / `rejectedRefresh_clearsWidget` and in the same style: `clear_clearsShareInbox`: store with `InMemoryKeychain`, `widgetAccount: nil`, `shareInbox: mock` holding one item; `save` a session, `clear()`, wait the way `clear_clearsWidget` does → mock is empty. `rejectedRefresh_clearsShareInbox`: refresher throws `.server(statusCode: 401, …, code: "AUTH_REFRESH_TOKEN_INVALID")` → mock is empty.
- [ ] **Step 2: Run** `-only-testing:WishieTests/SessionStoreTests` → fails (extra argument).
- [ ] **Step 3: Implement**: in `clear()`, queue `removeAll()` on the same chain as `clearAll()` so it can't overtake a following login. Existing test call sites pass `shareInbox: nil`.
- [ ] **Step 4: Run** `SessionStoreTests` and `LaunchSessionRefreshTests` → pass.
- [ ] **Step 5: Commit** `git commit -m "feat: clear share inbox on sign-out"`

---

### Task 5: Run the drain in the app and show the result

**Files:**
- Create: `Wishie/CustomView/WishieToast.swift`, `Wishie/Services/ShareDrainMessage.swift`
- Modify: `Wishie/WishieApp.swift` (scene phase), `Wishie/Widget/WidgetBackgroundRefresh.swift` (`handle`), `Wishie/Screens/Auth/AuthViewModel.swift` (after a successful sign-in), the view that hosts root overlays (`Wishie/Screens/MainView.swift`)
- Test: `WishieTests/ShareDrainMessageTests.swift`

**Interfaces:**
- Consumes: `ShareInboxProcessor.shared.drain()`, `ShareDrainReport` (Task 3), `coordinator.open(.wishlist(id:))`, `DialogView`, `WidgetRefresher.shared.refresh()`.
- Modify also: `Wishie/Screens/Home/HomeView.swift` (reload on `itemsAddedCount` change)
- Produces: `enum ShareDrainMessage { static func toast(for report: ShareDrainReport) -> (text: String, wishlistId: String?)?; static func failureText(for report: ShareDrainReport) -> String? }`; `@MainActor final class ShareDrainPresenter: ObservableObject` with `@Published var toast`, `@Published var failureText`, `@Published private(set) var itemsAddedCount: Int` (bumped after a drain that added anything), `func drainAndPresent() async`, owned by `WishieApp` as an environment object.

- [ ] **Step 1: Write the failing tests** (`struct ShareDrainMessageTests`)
  - one item, one list → `("Added 1 item to Birthday", "w1")`; three items, one list → `("Added 3 items to Birthday", "w1")`; three items, two lists → `("Added 3 items to 2 lists", nil)`.
  - duplicates count as added in the text.
  - empty `added` → `toast == nil`; empty `failed` → `failureText == nil`.
  - two failures → `failureText` contains both reasons, one per line, prefixed by the item name.
- [ ] **Step 2: Run** `-only-testing:WishieTests/ShareDrainMessageTests` → fails.
- [ ] **Step 3: Implement** `ShareDrainMessage` and `ShareDrainPresenter`. `drainAndPresent()`: drain; if the report has any `added`, `await WidgetRefresher.shared.refresh()` and bump `itemsAddedCount`; set `toast` / `failureText`. There is no app-wide reload signal today: `HomeView` adds `.onChange(of: presenter.itemsAddedCount) { Task { await homeViewModel.getListWishlist(showLoading: false) } }`.
- [ ] **Step 4: Implement `WishieToast`**: a capsule with `obInk` background, `lightYellow` text in `Font.wishies(…)`, slides in from the top, auto-hides after 3 s, tap calls a closure (opens the list when `wishlistId` is non-nil). VoiceOver: posts an announcement with the text. Add a `#Preview`.
- [ ] **Step 5: Wire**: `.onChange(of: scenePhase)` `.active` while `authViewModel.isLoggedIn` → `Task { await presenter.drainAndPresent() }`; after login success → same; `WidgetBackgroundRefresh.handle` → `await ShareInboxProcessor.shared.drain()` after `refresh()`, report discarded (background drains stay silent). Overlay `WishieToast` and `DialogView` for `failureText` in `MainView`.
- [ ] **Step 6: Run** `ShareDrainMessageTests` + `WidgetBackgroundRefreshTests` → pass; build `xcodebuild build -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' 2>&1 | grep -E "error|BUILD"` → `** BUILD SUCCEEDED **`.
- [ ] **Step 7: Commit** `git commit -m "feat: upload shared items when wishie becomes active"`

---

### Task 6: `WishieShare` target and list options

**Files:**
- Create (Xcode → File → New → Target → **Share Extension**, name `WishieShare`, embed in `Wishie`): `WishieShare/ShareViewController.swift`, `WishieShare/Info.plist`, `WishieShare/WishieShare.entitlements`
- Create: `Wishie/Shared/ShareListOptions.swift`
- Modify: `Wishie.xcodeproj/project.pbxproj` (through Xcode only; review the diff)
- Test: `WishieTests/ShareListOptionsTests.swift`

**Interfaces:**
- Consumes: `WidgetSnapshotReader`, `WidgetSnapshot`, `WishlistRules` countdown (#70).
- Produces: `struct ShareListOption: Identifiable, Equatable, Sendable { let id: String; let name: String; let theme: String; let daysLeftText: String }` and `enum ShareListState: Equatable { case signedOut, noLists, ready(options: [ShareListOption], preselectedId: String) }` with `static func make(snapshot: WidgetSnapshot?, accountUserId: String?, lastUsedId: String?, now: Date, calendar: Calendar) -> ShareListState`.

- [ ] **Step 1: Write the failing tests** (`struct ShareListOptionsTests`)
  - nil snapshot or nil account or `snapshot.userId != accountUserId` → `.signedOut`.
  - snapshot with only friends' lists → `.noLists`.
  - own lists due in 53, 12 and -3 days → order `[12d, 53d, past]`, preselected = the 12-day list; `daysLeftText` equals `WishlistRules.countdown(to:today:calendar:).short` (`"12d"`, `"53d"`, `"Past"`).
  - `lastUsedId` among the options → preselected; `lastUsedId` not among them → falls back to the first.
- [ ] **Step 2: Run** `-only-testing:WishieTests/ShareListOptionsTests` → fails.
- [ ] **Step 3: Implement** `ShareListState.make` using `WishlistRules` for ordering and countdown text, so it matches Home and the widget.
- [ ] **Step 4: Configure the target**:
  - Deployment target iOS 18.5, `SWIFT_STRICT_CONCURRENCY = complete`, bundle ids per Global Constraints, `INFOPLIST_KEY_CFBundleDisplayName = Wishie`.
  - Entitlement `com.apple.security.application-groups = [group.com.khangnguyen.Wishie]`.
  - Info.plist `NSExtensionAttributes.NSExtensionActivationRule`: `NSExtensionActivationSupportsWebURLWithMaxCount = 1`, `NSExtensionActivationSupportsText = true`; `NSExtensionPrincipalClass = $(PRODUCT_MODULE_NAME).ShareViewController`; delete the template storyboard and `NSExtensionMainStoryboard`.
  - `UIAppFonts` + font files and the colour assets the sheet uses: copy the `WishieWidget` setup.
  - Add to the target's membership: `Wishie/Shared/*` used here (`ShareInbox`, `ShareURLNormalizer`, `ShareListOptions`, `WidgetSnapshot`, `WidgetSnapshotReader`, `WishlistRules`), `ColorExtension`, `WishieCustomFont`, `GradientWishlishTheme` (or the widget's theme lookup), `Wishie/Widget/ImageDownsampler.swift`, `LinkPresentationMetadataExtractor`, `LinkPresentationMetadataMapper`, `MetadataExtracting`, `ProductMetadata`.
  - `ShareViewController`: a `UIViewController` that embeds a placeholder `UIHostingController(rootView: Text("Wishie"))` for now.
- [ ] **Step 5: Verify**: tests from Step 1 pass; `xcodebuild build -scheme Wishie …` → `** BUILD SUCCEEDED **` with no new warnings from `WishieShare` (`grep -E "WishieShare.*warning"` is empty); `git diff --stat Wishie.xcodeproj/project.pbxproj` shows only target additions.
- [ ] **Step 6: Commit** `git commit -m "feat: add wishieshare extension target and list options"`

---

### Task 7: The share sheet

**Files:**
- Create: `WishieShare/ShareViewModel.swift`, `WishieShare/ShareRootView.swift`, `WishieShare/ShareListRow.swift`
- Modify: `WishieShare/ShareViewController.swift`

**Interfaces:**
- Consumes: `ShareURLNormalizer` (Task 1), `ShareInboxStore` / `PendingShareItem` (Task 2), `ShareListState` (Task 6), `LinkPresentationMetadataExtractor`.
- Produces: `@MainActor final class ShareViewModel: ObservableObject` with `enum Phase { case loading, error(String), ready, saved(String) }`, `@Published var name`, `@Published var selectedListId`, `@Published var previewImage: UIImage?`, `func load(items: [NSExtensionItem]) async`, `func add() async -> Bool`. The controller passes `onDone` / `onCancel` closures that call `extensionContext?.completeRequest` / `cancelRequest(withError:)`.

- [ ] **Step 1: Implement `load`**: URL from the first `public.url` attachment, else `ShareURLNormalizer.firstURL(in:)` over `public.plain-text`; nil → `.error("Wishie couldn't find a link to save.")`. List state from `WidgetSnapshotReader(root: WidgetStorage.rootDirectory())` + `ShareListState.make`, `.signedOut` / `.noLists` → the copy from Global Constraints. Start the LinkPresentation preview in a child task raced against `Task.sleep(for: .seconds(5))`; fill `name` only if the user hasn't typed.
- [ ] **Step 2: Implement `add`**: downsample the preview to 600 px / JPEG 0.8 with `ImageDownsampler` (`Wishie/Widget/`, added to the extension target in Task 6), build `PendingShareItem(id: UUID().uuidString, userId: account, …, attemptCount: 0)`, `try await store.add`; on `.full` show the inbox-full copy; on success save `share.lastWishlistId`, set `.saved("Saved! It'll appear in \(listName) when you open Wishie.")`, light haptic, call `onDone` after 1 s.
- [ ] **Step 3: Build the view** per the spec's sketch: `obScreenBg` sheet, Baloo 2 title "Add to Wishie", Cancel (≥ 44 pt, label "Cancel"), preview tile (image or gift glyph on `lightGrey`) + host in `darkGrey`, `WishieTextField`-style name field with placeholder "Wishie will fill this in", "Add to list" rows (theme dot, name, `daysLeftText`, accessibility label "Birthday Bash, 12 days left, selected"), primary "Add" button in `obInk`, enabled whenever a list is selected. `ScrollView` so large Dynamic Type works. `#Preview` with a sample state.
- [ ] **Step 4: Build** `xcodebuild build -scheme Wishie …` → `** BUILD SUCCEEDED **`.
- [ ] **Step 5: Manual test in Simulator** (iPhone 17 Pro), with screenshots for the PR:
  1. Run Wishie, sign in, open Home once (writes the snapshot).
  2. Safari → a Shopee/Tiki product page → Share → Wishie: preview, own lists only, next-up preselected.
  3. Edit the name, pick a list, Add → "Saved!" then the sheet closes.
  4. Share text containing a link from Notes → the link is found.
  5. Switch to Wishie → toast "Added 1 item to …", the item shows in the list with image and price; tapping the toast opens the list.
  6. Turn off the Mac's network, share again, open Wishie → no toast, item still in the inbox; network back, background then foreground the app → toast.
  7. Log out with a pending item, share sheet → "Open Wishie and sign in first."; log back in → nothing uploaded.
- [ ] **Step 6: Full suite** `-only-testing:WishieTests` → `** TEST SUCCEEDED **`.
- [ ] **Step 7: Commit** `git commit -m "feat: add to wishie share sheet"`
