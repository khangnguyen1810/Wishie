# Home screen widget: "Wish Moodboard"

Source of truth for the look: design canvas "Wishie Widget — 3 UI Options", **Option B — Wish Moodboard**
(https://claude.ai/artifact/SYk2RLXa7df1qc7K5BdNAx).

## Intent

Wishie has no widget today. A user only remembers a wishlist when they open the app. The widget puts
one wishlist on the Home Screen / Lock Screen as a miniature of the Home **featured card** (item
mosaic in the list's theme colour, days left, pick status), so the upcoming day and the wishes stay in
view and a tap brings the user straight into that list.

It must feel like the app: same moodboard card, same theme colours, same fonts, same wording.

## Goals

- WidgetKit extension with **systemSmall, systemMedium, systemLarge** and **accessoryRectangular**.
- The user configures each widget instance: **"Next up" (automatic, default)** or **one specific
  wishlist**, their own or a friend's they have joined. Several widgets can show different lists.
- Days-left counter is always correct, including across midnight, without network.
- Tapping the widget opens that wishlist's detail screen.
- Data comes from a snapshot the **app** writes; a background refresh keeps it reasonably fresh.

## Non-goals

- Real-time pick status. The user accepted that "N of M picked" can lag (typically a few hours) until
  the app runs again (foreground or background refresh). Server silent push is a possible follow-up,
  not part of this work.
- Interactive widget buttons (pick / add item from the widget).
- Option A / C layouts, accessoryCircular / accessoryInline, StandBy-specific tuning, iPad sizes beyond
  what the system families give for free.
- Dark mode / tinted Home Screen styling beyond what's listed under "Rendering modes" (the app is
  light-only).

## Anti-goals (failure even if it "works")

- The widget process refreshing auth tokens. Supabase rotates refresh tokens; two processes refreshing
  at once can invalidate each other and log the user out. **The extension never calls the API and
  never reads tokens.**
- Showing another user's data after logout, or a previous account's lists after switching accounts.
- Revealing who picked what to an owner (existing product rule: owners only see counts).
- A widget that looks like a stock system widget (system font, system colours).

## Constraints (from the repo)

- iOS 18.5 deployment target, so App Intents configuration (`AppIntentConfiguration`) is available.
- `KeychainManager` writes items without an access group; the extension can't read them, and by the
  anti-goal above it must not need to.
- No deep-link handling exists: `WishieApp.onOpenURL` only forwards to Google Sign-In.
- Xcode synchronized folders: a new extension target means **editing `project.pbxproj`** (new target,
  embed phase, App Group entitlements on both targets, font files shared with the extension). This is
  one of the allowed "have to" cases in CLAUDE.md. Prefer doing it through Xcode's "Widget Extension"
  template, then verify the diff.
- Colours only from the asset catalog / `GradientTheme`; fonts only Baloo 2 and Nunito; no system font.
  Font files must be bundled in the extension and listed in its `UIAppFonts`.
- Strict concurrency: new code compiles cleanly under `SWIFT_STRICT_CONCURRENCY = complete` (set on
  the new target from day one).
- Widget extension memory limit is ~30 MB; it cannot load remote images during rendering.

## Approaches considered

| | Approach | Trade-off |
|---|---|---|
| A | App writes a snapshot to the App Group on Home load and after edits; widget only reads it. | Least work, but pick status freezes for as long as the app isn't opened. |
| **B (chosen)** | **A + `BGAppRefreshTask`** so iOS periodically wakes the app to refetch `/wishlists` and rewrite the snapshot. | Slightly more code and the Background fetch capability. Runs inside the app process, so it reuses `SessionStore`'s single-flight refresh: no token race. Data usually lags by hours at most. |
| C | Move tokens to a shared Keychain access group; widget calls the API itself. | Freshest data, but cross-process refresh-token races can log users out, and existing tokens need migrating. Rejected. |

The user picked **B**. For list choice they picked **user-configurable with "Next up" default** over a
fixed automatic list.

## Design

### 1. Targets and sharing

- New target `WishieWidget` (Widget Extension), folder `WishieWidget/`.
- App Group `group.<app bundle id>.shared` (exact id: builder's call, must match both bundle ids in use;
  note Debug and Release currently have different bundle ids `com.khangnguyen.personal.Wishie` /
  `com.khangnguyen.Wishie`, so the group id must be valid for both, e.g. a single
  `group.com.khangnguyen.Wishie`).
- Code shared by both targets lives in a new folder `Shared/` (added to both targets): the snapshot
  model, the snapshot store, the countdown logic, theme colour lookup, the deep-link URL builder.
  Do **not** pull `WishlistModel` / `HomeCardSummary` into the extension (they import Firebase /
  UIKit and read `UserDefaults.standard`). Instead extract the pure parts:
  - `Countdown` + `daysBetween` + "featured" selection from `HomeCardSummary` move to `Shared/` and
    `HomeCardSummary` calls them, so Home and widget can never disagree.
  - Status text rules (`"N of M picked"` for own lists, `"N of M still free"` for friends',
    `"No gifts yet"`) move with them.
  - Also shared: `Color(hex:)` (`Wishie/Helper/ColorExtension.swift`), the font helpers
    (`Wishie/Resources/WishieCustomFont.swift`) and the Baloo 2 / Nunito font files, since
    `GradientTheme` colours are hex strings and the widget must use the app's fonts.

### 2. Snapshot (written by the app)

```swift
struct WidgetSnapshot: Codable, Sendable {
    let version: Int            // bump on breaking change; widget ignores unknown versions
    let userId: String          // account the snapshot belongs to
    let generatedAt: Date
    let wishlists: [WidgetWishlist]   // non-archived, own + joined
}

struct WidgetWishlist: Codable, Sendable, Identifiable {
    let id: String
    let name: String
    let dueDate: Date            // stored as the server's calendar day, see "Dates"
    let theme: String            // GradientTheme raw value
    let isOwn: Bool
    let ownerFirstName: String?  // friend's lists only
    let itemCount: Int
    let pickedCount: Int
    let items: [WidgetItem]      // top wish first, then list order; at most 5
}

struct WidgetItem: Codable, Sendable {
    let id: String
    let name: String
    let isMostDesired: Bool
    let imageFile: String?       // file name inside the App Group images folder
}
```

- Stored as `widget/snapshot.json` in the App Group container; images in `widget/images/`.
- **Images**: for each item kept in the snapshot, the app downloads its `imageUrl` (SDWebImage
  cache first), downsamples to max 200 px on the long side, JPEG ~0.8, file name derived from item id +
  a hash of the URL so a changed image gets a new file. Files not referenced by the new snapshot are
  deleted after it is written. Items with no image or a failed download get `imageFile = nil` and render
  as a pale `theme.tile` tile with a gift glyph (same as Home).
- Writing is atomic (write temp file, then replace), from a dedicated `actor WidgetSnapshotStore`
  shared by foreground and background paths, followed by
  `WidgetCenter.shared.reloadAllTimelines()`.
- Writer is injected behind a protocol (`WidgetSnapshotWriting`) so `HomeViewModel` tests use a mock.

### 3. When the snapshot is written

| Trigger | Where |
|---|---|
| Home lists loaded successfully | `HomeViewModel.getListWishlist` after `myWishlists` / `myFriendWishlists` are set (owner names come from the same pairs) |
| Successful create, edit info, archive / unarchive, delete, leave, add / edit / delete item, set most desired, pick / unpick | Builder's call where to hook: simplest is "mark dirty and rebuild from a fresh `getUserWishlists()` on next Home appearance", plus an immediate rebuild for edits made from Detail if Home isn't reloaded on return. Must not add network calls to every edit. |
| Background refresh | `BGAppRefreshTask` id `<bundle id>.widget-refresh`: fetch `getUserWishlists()` + owner profiles, write snapshot, schedule next request `earliestBeginDate` ≈ 4 h. Scheduled on app background and after each run. Cancelled if the session is missing. |
| Session ends, for any reason | Delete snapshot and images, then reload timelines (widget shows signed-out state). Hooked **once, centrally, in `SessionStore.clear()`** (through an injected `WidgetSnapshotWriting`), so explicit logout (`AuthViewModel.clearSessionAndLogOut`), `AuthenticateService`'s clear, and `SessionStore` dropping a rejected refresh token all clear the widget. *(Builder-check call.)* |

A background refresh that fails for a **transient** reason (offline, 5xx, timeout) keeps the old
snapshot. If it fails because the refresh token was rejected, `SessionStore.clear()` already ran and the
snapshot is gone; the background task adds no extra handling.

**Account switch guard** *(builder-check call)*: alongside the snapshot the app writes
`widget/account.json` (`{ "userId": … }`) whenever a session is saved (`SessionStore.save`) and deletes
it in `clear()`. The widget shows a snapshot only when `snapshot.userId == account.userId`; otherwise it
shows the signed-out / loading state. So account A's lists never show under account B, even before B's
first Home load.

### 4. Configuration (App Intents)

- `SelectWishlistIntent: WidgetConfigurationIntent` with one parameter `wishlist: WishlistEntity?`.
  `nil` means **Next up**, shown as "Next up" in the edit sheet (default).
- `WishlistEntity: AppEntity` built **from the snapshot** (`EntityQuery` reads the App Group file);
  display: list name, subtitle "Your list" or "{Owner}'s list". Suggested entities: upcoming lists first
  by due date, then past.
- Resolution in the timeline provider:
  - Next up = same rule as Home's featured card (nearest list due today or later; if none, the first
    list), over **all** lists in the snapshot, own and joined. *(Claude's call: Home picks per tab;
    the widget has no tab, so it uses both.)*
  - A chosen list that's no longer in the snapshot (deleted, archived, left): fall back to Next up and
    show it normally. No error state.

### 5. Timeline

- One entry at `now`, then one entry at each of the next 7 local midnights, so the counter rolls over
  without the app. Policy `.atEnd`.
- Entry = resolved `WidgetWishlist` (or empty / signed-out state) + `date`.
- Placeholder (`placeholder(in:)`) and gallery snapshot use a built-in sample list (coral, "Birthday
  Bash", 12 days, 2 of 9 picked) with glyph tiles, no images.

### 6. Layouts (match Option B on the canvas)

All sizes: background = `theme.soft`, text `theme.ink` (passes contrast on `soft`), tiles white with
radius 12, "+N" tile `theme.tile`. Name in Baloo 2 (`Font.wishiesDisplay`), everything else Nunito
(`Font.wishies`). Container background via `.containerBackground(for: .widget)`.

- **Small**: 2×2 mosaic (top wish, next two items, "+N" or fourth item), footer row: list name
  (1 line, truncates) and short countdown ("12d" / "Today" / "Past").
- **Medium**: left 3×2 mosaic with top wish spanning 2×2 (with "Top wish" badge when `isMostDesired`),
  one small item tile, one "+N" tile. Right column: big counter + "days left" caption (or "Today!" /
  "Past"), list name (up to 2 lines), "Fri, 25 Dec · 2 of 9 picked" (friend's list: "{Owner}'s list" line
  above the name and "N of M still free").
- **Large**: the medium card on top with a 4×2 mosaic, then up to **two compact rows** for the next
  upcoming lists (other than the shown one) in their own `soft`/`tile` colours: mini 2×2 mosaic, name,
  "6 Feb · 0 of 5 picked", trailing "54d". If fewer exist, the card grows / rows are omitted. Compact
  rows deep-link to their own list (`Link`).
- **Lock Screen (accessoryRectangular)**: name + short countdown on line 1, progress bar of
  picked/total, "2 of 9 picked" (friend: "4 still free"). Monochrome; uses system vibrancy, fonts still
  Nunito / Baloo.
- Mosaic with fewer items than tiles: empty tiles in `theme.tile`. List with **zero items**: big tile
  shows the gift glyph and "No gifts yet".

### 6b. Privacy while the device is locked (user decision)

Gifts are usually a surprise, and the person a list is for may be the one looking at a locked phone.
So **while the device is locked, the widget hides what the lists are about**:

- Mark the list name, owner line, item names, status text ("2 of 9 picked" / "4 still free") and the
  mosaic images `.privacySensitive()`. The countdown ("12d") and the Wishie mark stay visible.
- Locked Lock Screen (`accessoryRectangular`) reads **"Wishie · 12d"** on line 1, with the progress
  bar and status line redacted. After unlock it shows the full content.
- The same modifiers apply to Home Screen families, so StandBy and any other locked context redact
  them too. On an unlocked Home Screen nothing changes.
- Redacted look: the system's default redaction (rounded placeholder bars) in `theme.ink` at reduced
  opacity for Home Screen families; on the Lock Screen, hide the lines rather than show bars, so it
  reads as a clean "Wishie · 12d".
- The widget must still read its data while locked: snapshot and image files use file protection
  `.completeUntilFirstUserAuthentication` (the default for App Group containers; set it explicitly
  on write).
- Accessibility label while redacted: "Wishie, 12 days left".

### 7. States

| State | What shows | Tap |
|---|---|---|
| Signed out / no snapshot | Cream (`obScreenBg`) card, Wishie logo glyph, "Sign in to see your wishlists" | Opens app |
| Signed in, no lists | Empty moodboard placeholder like Home's empty state: "Make your first wishlist" | Opens Create (`wishie://create`) |
| Normal | Layouts above | `wishie://wishlist/{id}` |

### 8. Deep links

- Register URL scheme `wishie` in `Info.plist` (alongside the Google scheme).
- `WishieApp.onOpenURL`: give Google Sign-In first refusal (`GIDSignIn.handle` returns `Bool`), else
  parse with a new `WidgetLink` enum in `Shared/` (`.wishlist(id)`, `.create`) and hand it to
  `RootNavigationCoordinator`.
- Coordinator: if the user isn't logged in, ignore. Otherwise, when app state reaches `.authenticated`, reset to
  Home and push `.wishListDetailScreen(wishlistId:isFromInfo: false)` / `.createNew`. A link arriving
  before Home is ready is held and applied once (cold launch from the widget).
- `widgetURL` on the whole small widget; on medium/large the main card uses `widgetURL`, compact rows
  use `Link`.

### 9. Dates

Due dates are calendar days from the server (see recent UTC+7 / UTC-8 fixes and
`WishieDateFormatting`). The snapshot stores the same `Date` the app already uses for Home, and the
widget computes countdown with the same shared function and `Calendar.current`, so Home and widget
always show the same number in any time zone. Tests cover UTC+7 and UTC-8 like the existing suites.

### 10. Accessibility

- Each widget gets one combined accessibility label, e.g. "Birthday Bash, 12 days left, 2 of 9
  picked" (friend: "Minh's list, Birthday Bash, 12 days left, 4 of 10 still free").
- Mosaic images are decorative (`accessibilityHidden`).
- Text uses fixed widget-appropriate sizes but must not clip at the largest Dynamic Type the widget
  system allows; names truncate with ellipsis, counters use `.minimumScaleFactor`.

## Testing

Swift Testing, `WishieTests/`, no network:

- `WidgetSnapshotBuilderTests`: model → snapshot mapping (own vs friend, archived excluded, top wish
  first, max 5 items, picked counts, owner name).
- `WidgetSnapshotStoreTests`: write/read round-trip in a temp directory, atomic replace, orphan image
  cleanup, logout deletes everything, unknown `version` reads as empty.
- `WidgetEntryResolverTests`: Next up rule, chosen list present / missing (fallback), timeline has
  `now` + 7 midnights, countdown across midnight in UTC+7 and UTC-8.
- `WidgetLinkTests`: URL build/parse round-trip, Google URLs not consumed.
- `RootNavigationCoordinator` test: pending deep link applied once after reaching `.authenticated`; ignored
  when logged out.
- `HomeViewModelTests`: successful load calls the snapshot writer once with both owned and joined
  lists; failed / cancelled load doesn't.
- Widget views: `#Preview(as: .systemSmall/.systemMedium/.systemLarge/.accessoryRectangular)` with
  sample entries for every state and each theme, plus a redacted (`.redacted(reason: .privacy)`)
  preview per family. No snapshot tests.

Manual: add each size on a device, edit a list in the app and see the widget update; set device clock
past midnight; trigger the background task from the debugger
(`e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"…"]`);
log out and confirm the widget clears; lock the device and confirm the Lock Screen widget reads
"Wishie · 12d" with names and counts hidden, then unlock and see full content.

## Left to the builder

- Exact App Group id and BG task id strings (consistent with both bundle ids).
- Where exactly to hook snapshot rebuilds after edits (section 3), as long as no extra network call is
  added per edit and Home load stays the main trigger.
- Image downsampling implementation (ImageIO preferred).
- Sizes, paddings and corner radii in points, taken from the canvas.

## Follow-ups (not now)

- Server silent push on pick to refresh the snapshot sooner.
- accessoryCircular / inline, Option C "Friends' countdown" as a second widget kind.
