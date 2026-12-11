# Share Extension: "Add to Wishie"

## Intent

Adding a product to a wishlist today means: copy the product link in Safari / Shopee / Tiki / Amazon,
open Wishie, open the list, open "add item", paste. That's the slowest part of building a list, and the
moment where people give up and just send a screenshot to a friend instead.

The Share Extension cuts it down to: **Share → Wishie → pick a list → Add**, without leaving the shop
app. The item lands in the list the next time Wishie runs, with name, image and price filled in.

## Goals

- A Share Extension target `WishieShare` that appears in the iOS share sheet for **web URLs** (Safari,
  in-app browsers, shop apps that share a link, plain text containing one link).
- A compact sheet that looks like Wishie (Baloo 2 / Nunito, asset-catalog colours): product preview,
  editable name, a picker of the user's **own, non-archived** lists, and an "Add" button.
- The extension **never calls the API and never reads auth tokens.** It writes a pending item into a
  shared inbox in the App Group; the app uploads it.
- The app drains the inbox when it becomes active (and in the existing background refresh), fetches
  full metadata, uploads the image, calls `POST /wishlists/{id}/items`, and tells the user what was
  added.
- Works end-to-end in the **iOS Simulator** with a free Apple account (Personal Team).

## Non-goals

- Adding to a **friend's** list. Only owners add items (`WishlistDetailView` gates "add" on
  `isOwner()`); members pick.
- Creating a new list from the extension. With no own list, the sheet says to create one in Wishie.
- Sharing images, files or several URLs at once. One URL per share.
- Instant upload / friends seeing the item before Wishie is opened (that is approach B below, rejected).
- Running on a physical device with a free account. App Groups need a paid team on device, same as
  the widget; nothing in this design works around that.
- A share-sheet **Action** extension or Siri / App Intents "Add to Wishie". Possible follow-ups.

## Anti-goals (failure even if it "works")

- The extension reading or refreshing tokens (Supabase rotates refresh tokens; two processes refreshing
  can log the user out). Same rule as the widget spec.
- An item silently disappearing: a pending item is removed only after the server accepted it, or after
  a **permanent** error the user was told about.
- The same product added twice because the inbox was drained twice (two foregrounds in a row, or
  foreground racing the background task).
- Pending items of account A being uploaded into account B after a logout / account switch.
- A sheet that looks like a stock system compose sheet (system font, system colours, `SLComposeServiceViewController`).

## Constraints (from the repo)

- iOS 18.5 deployment target. Share extension memory limit is ~120 MB: **no `WKWebView`** in the
  extension, so the extension can't run `WebViewMetadataExtractor`. `LinkPresentation` is fine.
- App Group `group.com.khangnguyen.Wishie` already exists on the app and widget targets
  (`WidgetStorage.appGroupId`). The extension joins the same group.
- Debug / Release bundle ids differ (`com.khangnguyen.personal.Wishie` / `com.khangnguyen.Wishie`); the
  extension's ids are `<app id>.WishieShare` in both, like `WishieWidget`.
- The widget snapshot (`widget/snapshot.json`, `WidgetSnapshot`) already lists every non-archived
  list with `isOwn`, name, theme and the signed-in `userId`, plus `widget/account.json`. The extension
  reads these with `WidgetSnapshotReader`; it needs no network to show the picker.
- `KeychainManager` stores tokens with no access group; the extension can't read them and must not.
- New target means editing `project.pbxproj` (target, embed phase, entitlements, fonts). Allowed
  "have to" case in CLAUDE.md; create it with Xcode's **Share Extension** template, then verify the diff.
- Fonts / colours: Baloo 2 + Nunito font files and `UIAppFonts` in the extension's Info.plist (copy the
  widget's setup), the colour assets it uses shared with the extension. No system font, no hex literals.
- `SWIFT_STRICT_CONCURRENCY = complete` on the new target from day one.

## Approaches considered

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | **Extension writes a pending item to an App Group inbox; the app uploads it** when it becomes active or in background refresh. | No tokens in the extension, reuses the widget's App Group and snapshot, small extension. The item reaches the server only once Wishie runs again. |
| B | Move tokens to a shared Keychain access group; the extension calls `POST /items` directly. | Item is on the server immediately, but two processes can race on refresh-token rotation and log the user out, and existing tokens need migrating. The widget spec already rejected this. |
| C | Extension opens the app with a `wishie://add?url=…` link. | Share extensions have no supported way to open their host app (`openURL` is unavailable; responder-chain hacks risk App Store rejection), and it pulls the user out of the shop app. |

The user picked **A**: it's fine for the item to land when Wishie is next opened.

## Design

### 1. Target and shared code

- New target `WishieShare` (Share Extension), folder `WishieShare/`, App Group entitlement
  `group.com.khangnguyen.Wishie`.
- Activation rule in its Info.plist: `NSExtensionActivationSupportsWebURLWithMaxCount = 1` and
  `NSExtensionActivationSupportsText = true` (shops often share "Product name https://…" as text).
  Builder's call whether to use the dictionary form or a predicate string.
- Principal class: a small `UIViewController` that hosts a SwiftUI `ShareRootView` in a
  `UIHostingController` (no storyboard, no `SLComposeServiceViewController`).
- New shared files in `Wishie/Shared/` (already compiled into app + widget; add to the extension too):
  - `ShareInbox.swift`: `PendingShareItem` model and `ShareInboxStore` (read / write / delete files).
  - Reused as-is: `WidgetSnapshot`, `WidgetSnapshotReader`, `WidgetStorage`, theme colour lookup and font helpers.
- Shared from `Wishie/Utils/`: `LinkPresentationMetadataExtractor`, `LinkPresentationMetadataMapper`,
  `MetadataExtracting`, and `ProductMetadata` from `Models/`. Not `WebViewMetadataExtractor`, and not
  `ProductMetadataService` (it falls back to WebView). Note `ProductMetadata` imports UIKit for
  `localImage`; that's fine in a share extension.

### 2. Pending item (the inbox)

```swift
struct PendingShareItem: Codable, Sendable, Equatable, Identifiable {
    static let currentVersion = 1
    let version: Int
    let id: String            // UUID; also sent as the item id to the server (see §5 idempotency)
    let userId: String        // account the item was shared under (from widget/account.json)
    let wishlistId: String
    let wishlistName: String  // for the result message, the list may be renamed later
    let url: String           // normalised product URL
    let name: String          // what the user saw / edited in the sheet; may be empty
    let imageFile: String?    // downsampled JPEG in the inbox folder, from LinkPresentation
    let createdAt: Date
    var attemptCount: Int     // app-side retries, see §5
}
```

- Storage: `<container>/share/inbox/<id>.json`, image as `<container>/share/inbox/<id>.jpg`
  (max 600 px long side, JPEG 0.8). **One file per item** so the extension and app never write the
  same file. JSON is written atomically (temp file + replace) and **the JSON is written last**, so the app
  never sees an item whose image is still being written.
- Encoder / decoder: `WidgetStorage.makeEncoder()` / `makeDecoder()` (ISO-8601 dates).
- Unknown `version` → the app leaves the file alone (a newer extension wrote it), logs it with `Logger`.
- Cap: if the inbox already has **20** items **of the account sharing** (the `userId` from
  `widget/account.json`), the extension refuses with "Open Wishie to finish adding your saved items
  first." Keeps the folder bounded if the app is never opened. Items another account left behind, and
  unreadable files, don't count: they are never sent for this account, so they must not block it.

### 3. The extension sheet

```
┌──────────────────────────────────────┐
│  Cancel        Add to Wishie         │  Baloo 2 title, obScreenBg sheet
│ ┌──────┐  Nike Air Max 90 – Trắng    │  image (LP) or gift glyph tile
│ │ img  │  shopee.vn                  │  host in darkGrey
│ └──────┘                             │
│  Name  [ Nike Air Max 90 – Trắng   ] │  WishieTextField-style, editable
│                                      │
│  Add to list                         │
│  ◉ 🟡 Birthday Bash        12d       │  own lists, theme dot + days left,
│  ○ 🔵 Tết 2027             53d       │  "Next up" list preselected
│  ○ 🌸 Wedding              180d      │
│                                      │
│  [            Add            ]       │  obInk primary button
└──────────────────────────────────────┘
```

Flow:

1. **Extract the URL** from the `NSExtensionItem` attachments: prefer a `public.url` attachment; else
   take the first `http(s)` URL found in `public.plain-text` with `NSDataDetector`. No URL → "Wishie
   couldn't find a link to save." with a Close button.
2. **Check the account**: read `widget/account.json` and `widget/snapshot.json` with
   `WidgetSnapshotReader`. No account marker, or snapshot missing / `userId` mismatch → "Open Wishie and
   sign in first." Own non-archived lists empty → "Create a list in Wishie first."
3. **Preview**: run `LinkPresentationMetadataExtractor` with a **~5 s timeout**; while it runs, show the
   host name and a shimmer. Fill name and image if it returns; on failure / timeout keep the host name as
   the preview and an empty name field (placeholder "Wishie will fill this in"). The user can tap Add at
   any time; Add doesn't wait for the preview.
4. **List picker**: own lists from the snapshot, sorted like Home's featured rule (nearest upcoming
   first, past lists last). Preselect the **last list the extension added to** if it's still there
   (stored in the App Group `UserDefaults(suiteName:)` key `share.lastWishlistId`), else the first row.
   Days-left uses the shared `WishlistRules` countdown.
5. **Add**: write the image (if any) then the JSON, show a short success state ("Saved! It'll appear in
   Birthday Bash when you open Wishie.") for ~1 s with a light haptic, then `completeRequest`.
   Write failure (App Group unavailable, disk) → error text in the sheet, stays open.
6. **Cancel**: `cancelRequest` with a user-cancel error, nothing written.

Accessibility: Cancel / Add are ≥ 44 pt, list rows read "Birthday Bash, 12 days left, selected",
layout scrolls at large Dynamic Type.

### 4. URL normalisation (shared, pure, tested)

`ShareURLNormalizer.normalize(_:) -> URL?`:
- Accept only `http` / `https`; upgrade nothing, keep the scheme given.
- Strip fragment and common tracking query items (`utm_*`, `fbclid`, `gclid`, `spm`, `sp_atk`, `xptdk`,
  `smtt`, `share_*`). Keep everything else: shops put the product id in the query.
- Used by the extension before writing, and by the app's duplicate check (§5).

### 5. Draining the inbox (app side)

New `ShareInboxProcessor` (actor, in `Wishie/Services/`, injected into the app like
`WidgetRefresher.shared`), depending on protocols: `ShareInboxStoring`, `WishlistServiceProtocol`,
`ProductMetadataServiceProtocol`, and a `SessionStore` accessor for the current `userId`.

**When it runs**
- `scenePhase == .active` while signed in (hook in `WishieApp` next to the existing scene-phase code),
  and right after a successful sign-in.
- Inside the existing widget `BGAppRefreshTask` handler, after the snapshot refresh.
- `drain()` is **single-flight**: a second call while one is running awaits the first. Together with the
  per-item idempotency below this covers foreground racing background.

**Per item, in `createdAt` order**
1. `userId` ≠ current session user → leave it (it belongs to another account; see logout below).
2. Fetch metadata with `ProductMetadataService` (LinkPresentation, then WebView, which the extension
   couldn't run). The WebView fallback runs only while the app is active: in the background a WKWebView
   is slow or hangs, so a background drain uses LinkPresentation only. Merge: the user's edited `name` wins if non-empty, else metadata title, else the URL
   host. Price and description from metadata. Image: the inbox JPEG if present, else metadata
   `localImage`, else metadata `imageUrl`. Metadata failure is **not** an error: add with what we have.
3. **Duplicate check**: `getDetailWishlist` once per wishlist per drain (cached for the drain); if an
   item with the same normalised link exists, treat as done (report "already in list").
4. Upload the image if it's local (`wishlistService.upload(wishlistId:image:)`), then
   `addWishlistItem` with `WishlistItem(id: pending.id, …)`. Reusing the pending id makes a retry after
   an unknown outcome (timeout after the server committed) a duplicate-id error rather than a second
   item. *Builder: confirm in `wishie-server` what `POST /items` does with an existing id (409? 500?)
   and map that response to "done". If the server ignores the client id, the link duplicate check in
   step 3 is the fallback.*
5. Outcome:
   - Success / duplicate → delete JSON + image.
   - **Permanent** failure (404 list gone, 403 no longer owner, 400 validation) → delete, record for
     the result message.
   - **No session** (401 after the interceptor's retry, session expired, or a `CancellationError`
     from a token refresh that a sign-out overtook) → keep, stop draining, no attempt counted, however
     old the item is: it waits for its account's next sign-in (or is deleted when a different account
     signs in, see logout below).
   - **Never reached the server** (offline, timeout, connection lost, a request cut off while the app
     was suspended) → keep, stop draining, no attempt counted. These say nothing about the item, and
     counting them would silently delete shares after a few offline launches. (A background run whose
     time runs out isn't cancelled: the BG handler only stops waiting for it.)
   - **Server answered with a retryable error** (5xx, 408, 429, unreadable response), or the request
     couldn't be built on the device (`APIService` reports Alamofire encoding/adapter failures as
     `.unknown`, not `.transport`) → keep, increment `attemptCount`, **move on to the next item**.
     One such failure is probably that item; **two in a row** stop the drain, since that looks like the
     server and further items would spend attempts too. After **5** attempts the item is permanent.
   - **Too old**: an item that still didn't get in after a try (any of the transient cases above, not
     "no session") and was shared more than **7 days** ago is removed and reported as failed ("Couldn't
     reach Wishie for a week. Try adding it again."), and the drain moves on. Age alone never removes an
     item: one that goes through on its first try after a long offline spell is added. This bounds how
     long an item the network keeps failing (e.g. an upload that always times out) can block the queue.
   - **Image upload keeps failing**: a rejected image (4xx other than 401/408/429) is dropped at once.
     Any other failure is retried, except when it would end the item (its 5th attempt, or past 7 days):
     then the image is given up (the page's image URL, if any, is used) and the item is still added.

**Telling the user** (foreground drains only; background drains stay silent and report next time):
- Success: a toast on the current screen, "Added 2 items to Birthday Bash" (or "…to 2 lists"), with a
  tap target that opens the list (reuse `WidgetLink.wishlist(id:)` / `coordinator.open`). Builder's call
  whether to reuse an existing toast/dialog component in `CustomView/` or add a small `WishieToast`.
- Failures: one `DialogView` listing the items that couldn't be added and why, in plain words ("The list
  Tết 2027 was deleted").
- After any success: refresh Home's data and the widget snapshot (the existing "mark dirty / refresh"
  path from the widget work).

**Logout / account switch**: an explicit logout (`AuthenticateService.logout()` →
`SessionStore.signOut()`) clears the widget files and deletes the whole `share/inbox/` folder. Pending
items are lost on logout, which is acceptable: they were never on the server, and the user chose to
leave. *(Claude's call, see list below.)* A session that **expires** (refresh token rejected, or a
`sessionExpired` profile load → `SessionStore.clear()`) keeps the inbox: the user didn't leave, every
item carries its `userId`, and the processor only sends an item with that same account's token, so
another account signing in can't pick it up.

When a **different** account then signs in, its items are deleted: they could never be sent, never
expire (the 7-day check only runs on items the drain tries), and would leave another person's links and
names on the device. `SessionStore.save` (every sign-in path, email / sign-up / Google, and every token
refresh) queues `ShareInboxStoring.removeItems(notOwnedBy:)` for the saved account only when its `userId`
differs from the previous session's (none after a logout or expiry) and isn't empty, so a token refresh
never touches the queue; the **same** account signing back in finds nothing to delete and its items are sent. App launch with a cached session calls
`SessionStore.removeOtherAccountsShares()`, which catches up on a cleanup that a login started but the
app never finished. The cleanup runs on the same ordered queue as the logout wipe and the widget
account marker, so a logout and the next login can't overtake each other. A drain running for the old
account is safe: it checks the signed-in account before every item, and `update` / `remove` do nothing
for an item that is already gone. Every item has a `userId` (the extension refuses to save without an
account marker); a file without one doesn't decode and is left alone, like any unreadable file.

### 6. Testing

Swift Testing, `WishieTests/`, no network:
- `ShareURLNormalizerTests`: tracking params stripped, product params kept, non-http rejected, URL
  found inside shared text.
- `ShareInboxStoreTests` (temp directory, not the real App Group): write / list / delete, JSON-last
  ordering, unknown version skipped, cap of 20 per account (another account's items don't count),
  `removeItems(notOwnedBy:)` deletes other accounts' JSON and images.
- `SessionStoreTests` / `ShareInboxAccountSwitchTests`: after the session expires, a different account
  signing in deletes the old account's items; the same account signing back in keeps them and the drain
  sends them; a cached-session launch catches up on the cleanup; signed out, nothing is deleted.
- `ShareInboxProcessorTests` with `MockWishlistService` + `MockProductMetadataService`: success deletes;
  user-edited name wins; metadata failure still adds; duplicate link is skipped; 404 → removed and
  reported; offline / no session → kept with no attempt counted and drain stops; a server failure moves
  on to the next item and two in a row stop; 5th server failure → permanent; over 7 days old and still
  failing → reported (but not when the session is lost); an image that keeps failing is given up on the
  item's last chance; background drain skips the WebView fallback; other
  account's item untouched; concurrent `drain()` calls upload once.
- Extension UI: manual test in Simulator (Safari → share a product page → pick list → Add → open Wishie →
  toast + item in list). Screenshots in the PR.

## Free Apple account notes

- Everything runs in the **Simulator**: App Group containers work there without a paid team.
- On a physical device a Personal Team can't sign App Groups, so both the widget and this extension need
  the paid Apple Developer Program before device testing / TestFlight.
- Simulator tip: Safari in the Simulator shows "Wishie" in the share sheet once the app has been run
  once from Xcode with the `WishieShare` scheme (choose Safari as the host app when Xcode asks).

## Calls made by Claude (please check)

1. Only **own** lists in the picker (members can't add items today).
2. The picker reads the **widget snapshot**, so a list created a second ago may be missing until Home
   has loaded once. Accepted; no extra file.
3. Pending items are **deleted on an explicit logout**, kept when the session expires, and deleted
   when a different account signs in after that.
4. Preselected list = **last list used** in the extension, else next upcoming.
5. Inbox cap **20** per account, give up after **5** server failures or **7 days** without getting through.
6. Success feedback as a **toast** in the app; background drains report on next foreground.
7. User can add **before the preview loads**; the app fills in the rest.

## Left to the builder

- Exact activation rule format, toast component, file layout inside `WishieShare/`.
- Mapping the server's duplicate-id response (needs a look at `wishie-server`).
- Which colour assets need sharing with the extension target and how (shared asset catalog vs. copy).
