# Home on iPad: Adaptive Layout

Status: in progress. Tasks 1 to 4 of the plan are done. Tasks 5 to 9 remain. See "Progress" in
`docs/superpowers/plans/2026-12-14-home-ipad-layout.md`.

## Context

The auth screens already adapt to iPad (`2026-12-14-auth-ipad-layout-design.md`).
Home is next. Today it is a phone layout stretched to the window:

- One column of cards, as wide as the screen.
- Opening a list pushes Detail over Home, so a landscape iPad never shows the
  two together.
- Detail always uses two item columns.

The target is the "Home + Detail (split view)" and "Home grid" frames of the
[iPad layout canvas](https://claude.ai/artifact/5YjonEWmhg9rKKNtxyTEyp).

## Goal

Home looks designed for iPad in both orientations, and the iPhone app does not
change.

Success means:

- iPad portrait shows wishlists as a two-column grid.
- iPad landscape shows the lists and the selected wishlist side by side.
- Rotating or resizing keeps the open wishlist, its open sheet and any typed
  text.
- On iPhone, Home and Detail look and navigate as they do today.

## Scope

In scope:

- Home in all its states: loading, failed, empty, list and first-run tutorial.
- The few Detail changes a side-by-side layout needs: back button, column count
  and content width.

Out of scope:

- The Detail redesign in the canvas: new header with stat tiles, Edit and Share
  QR buttons, friends card, new item cards. It gets its own spec.
- iPad layouts for Create, Scan QR, Edit info, Archived and Profile. They still
  open full-window as they do today.
- Copy changes. The tabs stay "My list" and "Friend's list", although the canvas
  writes "My lists" and "Friends' lists".
- API changes and dark mode.

## Approaches considered

| Approach | Trade-off |
|----------|-----------|
| A. `NavigationSplitView` | The standard component, and the one the canvas note names. It collapses by size class, not at 1000pt, so iPad portrait would also get a sidebar. It brings system sidebar styling, which the app avoids, and moves between two navigation structures when it collapses. |
| **B. Our own sidebar beside one `NavigationStack` (chosen)** | Same pattern as the auth screens. Full control of width and look, and the stack survives rotation. We have to write the selection logic ourselves. |
| C. Card grid in landscape too, no sidebar | Smallest change, but it does not match the canvas and would be redone later. |

Khang chose the scope: the sidebar plus minimal Detail changes. B over A is a
technical call made in this spec.

## Layout modes

The thresholds are the ones auth uses, based only on window width.

| Mode | Window width | Home |
|------|--------------|------|
| `phone` | under 600pt | Today's layout |
| `column` | 600 to 999pt | Two-column grid. Detail is pushed over it. |
| `split` | 1000pt and up | Sidebar and Detail side by side |

A 13-inch iPad is at least 1024pt wide in portrait, so it uses `split` there
too, as it does for auth.

### `column`

```
┌────────────────────────────────────────┐
│   Hey, Khang!                  [+] (K) │
│   2 wishlists coming up                │
│   [  My list  |  Friend's list ]       │
│                                        │
│   ┌───────────────┐ ┌───────────────┐  │
│   │ ▢▢▢▢▢▢  ▢▢▢   │ │ ▢▢▢▢▢▢  ▢▢▢   │  │
│   │ ▢▢▢▢▢▢  ▢▢▢   │ │ ▢▢▢▢▢▢  ▢▢▢   │  │
│   │ Noel 2027   11│ │ My Birthday 30│  │
│   │ Fri, 25 Dec   │ │ Party         │  │
│   └───────────────┘ └───────────────┘  │
└────────────────────────────────────────┘
     720pt at most, centred, 32pt gutters
```

- The 720pt includes the gutters, so the content is at most 656pt wide. The
  header, tabs and grid share its left edge.
- Every wishlist uses `HomeFeaturedCard`. The nearest upcoming list comes first
  and the rest keep their order, as on iPhone.
- Two equal columns, 24pt apart both ways. At accessibility text sizes the grid
  becomes one column.
- Names reserve two lines, so long names fit and cards in a row have equal
  height. iPhone and the Create screens keep one line.
- Cards tilt by -1°, 1°, 0.8° and -0.8°, repeating. The scroll view must not
  clip the tilted corners.
- The greeting is 40pt, the + and profile buttons are 52pt, and the tab selector
  is 420pt wide, aligned left.

### `split`

```
┌──────────────────┬──────────────────────────────────┐
│ Hey, Khang! [+](K)│                          (share)│
│ 2 coming up      │  Noel 2027                       │
│ [My list|Friend's]│  by Khang Nguyễn                │
│                  │ ╭──────────────────────────────╮ │
│ ┏━━━━━━━━━━━━━━┓ │ │ 10 items          25 Dec     │ │
│ ┃▢▢ Noel 2027 11┃ │ ╰──────────────────────────────╯ │
│ ┗━━━━━━━━━━━━━━┛ │  Most Desired                    │
│ ┌──────────────┐ │  [ top pick card               ] │
│ │▢▢ Birthday 30│ │  All Wishes · 10                 │
│ └──────────────┘ │  ┌────┐ ┌────┐ ┌────┐ ┌────┐     │
│                  │  │    │ │    │ │    │ │    │     │
│ ▤ Archived       │  └────┘ └────┘ └────┘ └────┘ (+) │
└──────────────────┴──────────────────────────────────┘
       340pt                  the remaining width
```

**Sidebar**

- 340pt wide with 20pt side padding. Its background is slightly darker than
  `obScreenBg`, with a 1pt divider on the right. Both colours come from new
  asset catalog entries, `sidebarBg` (#F7EDD9) and `sidebarDivider` (#EADFC9).
- From top to bottom: greeting, tabs, list, Archived link. The greeting keeps
  its 32pt size and the buttons their current size. Only the list scrolls.
- Every wishlist uses `HomeCompactCard`, 12pt apart, in the same order as the
  grid.
- The selected card is filled with the theme's primary colour, with white text
  and a 3pt `obInk` outline. The other cards look like today's compact cards.
- Long-press menus (Change info, Archive, Delete, Leave) and pull-to-refresh
  work as on iPhone.
- "Archived wishlists" opens the existing Archived screen.

**Detail pane**

- Shows the selected wishlist using the current Detail screen with no back
  button. The share button stays.
- The item grid has four columns.

## Selection in `split`

- **Arriving with nothing open**: the first card of the current tab (the nearest
  upcoming list) opens automatically once the lists have loaded.
- **Tapping a card**: replaces the open wishlist without a push animation.
  Tapping the selected card does nothing.
- **Switching tabs**: the open wishlist stays. No card is highlighted if it
  belongs to the other tab.
- **Nothing to select** (the tab is empty or loading failed): the sidebar shows
  the existing empty or failed state. The pane shows a quiet placeholder on
  `obScreenBg`: the gift illustration and "Pick a wishlist to see it here."
  While loading, the pane is blank.
- **Deleting, archiving or leaving the open wishlist**: once it succeeds, the
  pane closes it and selects again by the first rule. If the action fails, the
  wishlist stays open.
- **"You're no longer in this list"**: OK closes the wishlist, reloads the lists
  and selects again. The wishlist must not be picked again from stale data.
- **After creating a wishlist**: "Back to Home" selects the new list, not the
  nearest one.
- **Widget links and joined lists**: the linked or joined wishlist opens in the
  pane, even when it is not in the loaded lists yet.

### Full-window screens

Create, Scan QR, join preview, Create success, Edit info and Archived hide the
sidebar while they are on top, and it returns when they close. This matches the
canvas, where Create uses the whole window. It also means nobody can lose a
half-written wishlist by tapping another one in the sidebar.

## Rotation and resizing

| From | To | Result |
|------|----|--------|
| `column`, grid showing | `split` | Sidebar, with the nearest list opened |
| `column`, Detail open | `split` | The same Detail in the pane, its card highlighted |
| `split` | `column` or `phone` | The same Detail, full-window, with its back button. Back leads to Home. |
| A full-window screen | any | Stays open with its content |

Open sheets and typed text survive all of these. The selected tab does too.

## Keeping Home and Detail in step

On iPhone, Home reloads each time the user returns to it. In `split` Home never
leaves the screen, so three things need handling:

1. **Detail updates the sidebar.** When Detail's wishlist changes (an item
   added, edited, deleted or picked), it passes the new `WishlistModel` to Home,
   which replaces its copy. No extra request. The widget snapshot is rewritten
   only if something changed.
2. **Added items must appear in Detail.** `addNewWishlistItem` does not reload
   the list after a successful add, and nothing else does either, so the new item
   appears only when Detail is opened again. Detail should reload after an add,
   as `addSuggestedItem` already does. This also fixes iPhone, and is the only
   intended iPhone change.
3. **No full-screen loading over an open wishlist.** In `split`, the loading
   overlay is for the first load only. Later reloads are silent. `phone` and
   `column` keep today's behaviour.

## Detail changes

- The back button becomes optional and is hidden in `split`. The header keeps its
  height and the share button its position.
- Item columns: 2 in `phone`, 3 in `column`, 4 in `split`. At accessibility text
  sizes, `column` and `split` use 2.
- In `column`, the content under the header is at most 720pt wide and centred.
  The coloured header still spans the window. In `split` the content fills the
  pane.
- In a resizable window, the back button stays clear of the iPadOS window
  controls.

Closing Detail can no longer rely on `dismiss()` alone, because in `split` there
is nothing beneath it to return to. Home passes in what "close" means.

## Technical design

### One stack

```swift
GeometryReader { proxy in
    let mode = WindowLayout.mode(for: proxy.size.width)
    HStack(spacing: 0) {
        if showsSidebar(mode: mode, path: path) {
            HomeSidebar(…).frame(width: 340)
        }
        NavigationStack(path: $path) {
            homeRoot(mode: mode)   // list, grid, or placeholder in split
                .navigationDestination(for: Route.self) { … }
        }
    }
}
```

The open wishlist is an entry in `path` in every mode. Rotation changes what is
around the stack and what its root shows, but not the path, so Detail keeps its
identity and state. As in auth, the stack must have exactly one call site.

This needs two changes to how Home navigates today:

- **`path` becomes `[Route]`** instead of `NavigationPath`, so Home can read which
  wishlist is open. The five screens that take the binding use only `append`,
  `removeLast` and `count`, so for them only the type changes.
- **Cards push `Route.wishListDetailScreen`** instead of using a `NavigationLink`
  with an inline destination, which never appears in `path`. The destination
  looks up the loaded wishlist and owner by id and passes them to Detail, so it
  still opens with content already in place.

In `split`, choosing a card sets `path = [.wishListDetailScreen(…)]` with
animations disabled. The destination carries `.id(wishlistId)`, so one
wishlist's state never leaks into another.

### Back gestures and the zoom transition

iPhone keeps the zoom transition from card to Detail. On iPad, Detail uses the
standard push, because the zoom transition adds a pinch and drag to dismiss that
would close the pane in `split`. The choice depends on the device, not the mode,
so it never changes while Detail is open.

If a gesture still empties the path in `split`, the first selection rule applies
and the pane is never stuck empty.

### Work that must not depend on the stack's root

Home attaches several tasks to the stack's root view. In `split` a wishlist
normally covers that root, so these move outside the stack:

- the first list load
- the retry of a failed profile load
- session expiry
- pending widget links
- the reload after items arrive from the share extension

The reload when returning to Home stays with the list view. On iPhone it must
still happen once per return, and not twice on launch.

### Files

| File | Change |
|------|--------|
| `Utils/WindowLayout.swift` | New. The mode enum, thresholds and environment value, moved out of `AuthLayout` so both features share them. `AuthLayout` keeps its auth-only sizes. |
| `Screens/Home/HomeSelection.swift` | New. Pure functions: open wishlist id from a path, whether the sidebar shows, which list to open automatically. |
| `Screens/Home/SubHomeView/HomeSidebar.swift` | New, with a `#Preview`. |
| `Screens/Home/SubHomeView/HomeWishlistGrid.swift` | New. The `column` grid, with a `#Preview`. |
| `Screens/Home/SubHomeView/HomeDetailPlaceholder.swift` | New, with a `#Preview`. |
| `Screens/Home/HomeView.swift` | Measures the window, owns `[Route]`, places the sidebar and the stack. The phone list moves to its own file so this one does not grow. |
| `Screens/Home/HomeViewModel.swift` | Applies a wishlist updated by Detail, and silent reloads. |
| `SubHomeView/HomeTopBar.swift`, `HomeTabSelector.swift`, `WishlistRow.swift`, `HomeAddSheet.swift` | Sizes per mode, value-based navigation, sheet sizing. |
| `SubHomeView/HomeMoodboardCards.swift` | `HomeFeaturedCard` can reserve two name lines. `HomeCompactCard` gets a selected style. Defaults match today. |
| `Screens/Detail/WishlistDetailView.swift`, `StickyHeaderView.swift` | The Detail changes above, plus the close and change callbacks. |
| `Screens/Detail/WishlistDetailViewController.swift` | Reload after adding an item. |
| `CustomView/CoachMarkOverlayView.swift` | Tooltip width and position on iPad. |
| Create, Create success, Scan QR and join preview screens | `path` type only. Create success also reports the new wishlist's id. |

### Smaller pieces

- **Add sheet**: on iPad it fits its content, 400pt wide, using
  `.presentationSizing(.fitted)` as the birthday picker does. iPhone keeps its
  detent.
- **Tutorial**: highlights the same three elements in every mode. On iPad the
  tooltip is at most 360pt wide and sits next to the highlighted element, not in
  the middle of the window. In `split`, no wishlist opens automatically until the
  tutorial is finished.
- **Dialogs**: Home's dialogs cover the whole window. Detail's cover only its
  pane, and choosing another wishlist dismisses them.
- **Entrance animation**: plays when Home first appears. It does not replay on
  rotation or when the sidebar returns.

## Accessibility

- The selected sidebar card has the selected trait, and the outline means colour
  is not the only cue.
- VoiceOver reads the sidebar first, then the pane.
- Choosing a wishlist moves VoiceOver focus to its title.
- All new controls are at least 44pt, including the Archived link.
- With Reduce Motion on, cards appear without the rise-in. The static tilt stays.

## Testing

**Unit tests** (written first):

- `WindowLayoutTests`: the existing `AuthLayoutTests` mode cases, moved.
- `HomeSelectionTests`:
  - the open id for an empty path, Detail alone, and Detail under Edit info
  - the sidebar shows for an empty path or Detail on top in `split`, and never in
    other modes or under a full-window screen
  - automatic selection picks the nearest upcoming list, and picks nothing while
    loading, during the tutorial, with an empty tab, or with a wishlist open
  - a newly created list wins over the nearest one
- `HomeViewModel` tests:
  - an updated wishlist replaces its copy in either tab
  - an unknown id changes nothing
  - an unchanged wishlist does not rewrite the widget snapshot
  - a silent reload never sets `isGettingList`
- `WishlistDetailViewController` test: a successful add reloads the list, and a
  failed one does not.

All existing suites pass, with edits only where types moved.

**UI tests**: none. Home needs a signed-in session, and the UI tests have no
stubbed one. Adding that is separate work.

**Manual check with screenshots**:

- iPhone 17 Pro, compared with today: open a list and go back (zoom, swipe back),
  create, join by QR, context menus, widget link, pull to refresh, tutorial.
- iPad mini, 11-inch and 13-inch, in both orientations, with 0, 1, 2 and 10
  lists, on both tabs.
- Rotate with the add-item sheet open and text typed in it, with an item sheet
  open, and during Create.
- A resizable window dragged across both thresholds with a wishlist open.
- In `split`: pick and add an item and watch the sidebar, delete, archive and
  leave the open list, and tap quickly through several lists.
- In `split`: try edge swipe, pinch and drag on the pane. None should close it.
- The sidebar hiding and returning around Create, without visible jumps.
- The largest text size in both iPad modes.

## Risks

- **Replacing the path entry.** SwiftUI may still animate or reuse state when the
  only path entry is swapped. Check this first, with a small prototype, because
  the selection design depends on it.
- **Sidebar and push animating together.** If hiding the sidebar looks rough
  while Create is pushed, hide it without animation.

## Calls made while writing

Please check these during review:

1. Our own sidebar instead of `NavigationSplitView`, for the reasons above.
2. Create, Scan QR, Edit info and Archived hide the sidebar.
3. The nearest list opens by itself in landscape, so the pane is not empty.
   After rotating to portrait, that list stays open and Back leads to the grid.
4. The zoom transition becomes a standard push on iPad, in portrait too.
5. Adding an item reloads Detail, which changes iPhone as well.
6. Tab names keep today's wording instead of the canvas wording.
