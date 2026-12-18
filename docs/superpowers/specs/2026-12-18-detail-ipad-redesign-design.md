# Wishlist Detail on iPad: Redesign

Status: implemented. Manual device checks are still pending. See "Progress" in `docs/superpowers/plans/2026-12-18-detail-ipad-redesign.md`.

## Context

Home on iPad is done (`2026-12-14-home-ipad-layout-design.md`). That spec
changed Detail only as far as the split layout needed: an optional back button,
3 or 4 item columns, and a 720pt content width in `column`. It left the Detail
redesign shown in the canvas for a later spec. This is that spec.

The target is the right-hand pane of the "Landscape · Home + Detail (split view)"
frame in the [iPad layout canvas](https://claude.ai/artifact/5YjonEWmhg9rKKNtxyTEyp).

Today on iPad, Detail is the iPhone screen made wider. It has a collapsing header
with round back and share buttons, a centred "Wishlist detail" title, a 25pt
Nunito name, a yellow info card, a Most Desired card, and item cards with 64pt
image strips. The canvas design looks different.

## Goal

On iPad (`column` and `split`), Detail looks like the canvas. iPhone (`phone`)
does not change at all.

Success means:

- `split` matches the canvas pane: themed header with Edit and Share QR buttons,
  large title, three stat tiles, a content sheet overlapping the header, Top pick
  and a friends card side by side, a grid of image-led item cards, and a large
  dark add button.
- `column` uses the same design, with content limited to 720pt.
- Rotating or resizing between `phone` and the iPad modes keeps open sheets,
  typed text and dialogs, as it does today.
- The iPhone screen looks and behaves exactly as before.

## Scope

In scope:

- The Detail screen body in `column` and `split`: header, stat tiles, friends
  card, Top pick placement, item cards, add button and empty state.
- An Edit button that opens the existing Edit info screen.

Out of scope:

- All sheets: item detail, add option, add manual, paste link, gift suggestions,
  edit item. The canvas turns them into 760pt form sheets. That needs its own
  spec. They keep today's look on iPad.
- Any change to iPhone, including removing Liquid Glass from its add button
  (done separately).
- Home, the sidebar, and selection rules.
- API changes, copy changes outside Detail, and dark mode.

## Approaches considered

| Approach | Trade-off |
|----------|-----------|
| **1. One `WishlistDetailView` that swaps its body by `layoutMode` (chosen)** | `phone` keeps `StickyHeaderView` and today's body. `column`/`split` get a new body built from new subviews. Sheets, dialogs, `.task` and the view model stay attached once, so rotation keeps state. |
| 2. Add options to `StickyHeaderView` | Fewer files, but the two headers share almost nothing: buttons, type, stats and scrolling all differ. One view with both would be full of branches and put iPhone at risk. |
| 3. A separate `WishlistDetailWideView` | A clean body, but the roughly 200 lines of sheets and dialogs would have to be copied or extracted. Switching views on rotation would also lose sheet state, which the Home spec promised to keep. |

Khang chose approach 1 and scope (a): Detail only, sheets later, iPhone
unchanged.

## Layout

The modes are `WindowLayout`'s: `phone` under 600pt, `column` 600 to 999pt,
`split` 1000pt and up.

```
split (pane only; the sidebar is Home's)
┌──────────────────────────────────────────────────────┐
│ (‹)                              [✎ Edit] [▦ Share QR]│  header: theme colour
│                                                      │
│ Noel 2027                         ┌────┐┌────┐┌──────┐│
│ by Khang Nguyễn · Noel celebration│ 10 ││0/10││25 Dec││
│                                   │items││picked││due ││
│                                   └────┘└────┘└──────┘│
│╭────────────────────────────────────────────────────╮│  content sheet: obScreenBg,
││ ╱▢ TOP PICK          ╲   (K)(T) 2 friends joined   ││  28pt top corners, overlaps
││ ╲  Blush Duo         ╱   Nobody has picked yet     ││  the header by 32pt
││ All wishes · 10                                    ││
││ ┌──────┐ ┌──────┐ ┌──────┐ ┌──────┐                ││
││ │ img  │ │ img  │ │ img  │ │ img  │                ││
││ │ name │ │ name │ │ name │ │ name │                ││
││ │ price│ │ price│ │ price│ │ price│            (+) ││  64pt obInk button
│└────────────────────────────────────────────────────┘│
└──────────────────────────────────────────────────────┘
```

### Header

- Background: the theme's primary colour, lightened the same way the iPhone
  header does (`Color(hex: theme.primary).lightened(by: 0.45)`). It spans the
  full pane width and extends under the top safe area. Padding is 22pt top,
  32pt sides and 56pt bottom, so the content sheet can overlap it.
- Top row, right-aligned, 10pt apart:
  - **Edit** (owner only): 44pt high pill, 18pt side padding, white at 70%
    opacity, pencil icon and "Edit" in `obInk`. Opens Edit info (see below).
  - **Share QR**: 44pt high pill, `obInk` fill, white QR icon (`qr_icon`) and
    "Share QR". Opens the existing `WishlistQRCodeView` full-screen cover, as the
    share button does today.
- Left of that row, when `showsBackButton` is true (`column`): the existing
  round back button, kept clear of the iPadOS window controls. In `split` there
  is no back button and nothing reserves its space.
- Below the buttons, title and stats share one row, aligned to the bottom, 24pt
  apart:
  - Left: the name in `Font.wishiesDisplay(.extraBold, 40)`, at most 2 lines,
    with "by {owner} · {description}" under it in Nunito medium 15. The
    description is cut to one line. With no description, only "by {owner}"
    shows. The title keeps the VoiceOver focus binding it has today.
  - **Expanding the description** (Khang's decision): when the description is
    cut, tapping the byline shows it in full (no line limit) and tapping again
    cuts it back. The expanded state is local view state, reset when another
    list opens. The byline is a button with the hint "Shows the full
    description" / "Shows less". When the text fits on one line it is not
    tappable.
  - Right: three stat tiles, 10pt apart (see below).
- At accessibility text sizes, or when the row has no room (the pane is too
  narrow for the title next to the tiles), the tiles wrap below the title. Use
  `ViewThatFits`.
- The header scrolls away with the content. It is not sticky on iPad.

### Stat tiles

Each tile: `obScreenBg` fill, 16pt corners, 10pt × 16pt padding, at least 88pt
wide. A Baloo 2 extra-bold 22 value over a Nunito bold 12 label in `darkGrey`.

| Tile | Value | Label |
|------|-------|-------|
| Items | item count | "item" / "items" |
| Picked | "{picked}/{total}" | "picked" |
| Due | "d MMM" (e.g. "25 Dec"), adding the year when it is not the current year ("25 Dec 2027") | "due date" |

The owner sees the picked count as they do today ("0/10 gifts selected"). It is
a count only, never who picked.

The three tiles together are one VoiceOver element: "10 items, 0 of 10 picked,
due 25 December".

### Content sheet

- `obScreenBg` background, 28pt top corners, pulled up 32pt over the header.
- 24pt top padding and 32pt side padding, 16pt between sections.
- In `column` the content is at most 720pt wide and centred. The sheet
  background still spans the window.

### Top pick and friends row

- In a row, 16pt apart: Top pick takes 1.4 parts of the width and the friends
  card takes 1.
- **Top pick**: the existing `TopPickCard` with its animations, unchanged. The
  canvas tilts it by -1.2°, and the card already tilts by -1°, close enough to
  keep. The "Most Desired" label above it is dropped on iPad because the card
  has its own "TOP PICK" badge.
- **Friends card**: white, 22pt corners, 14pt × 18pt padding. Up to three
  overlapping 36pt initials circles (in the theme's secondary colour, with a 2pt
  white border), then "+N" for any more. Next to them, two lines:

  | Situation | Line 1 | Line 2 |
  |-----------|--------|--------|
  | Owner, no friends | "No friends yet" | "Share the QR to invite them" |
  | Member, nobody else joined | "Only you so far" | see below |
  | 1 friend | "1 friend joined" | see below |
  | N friends | "N friends joined" | see below |

  Line 2, except for the owner with no friends: "Nobody has picked a gift yet"
  when 0 items are picked, "1 gift picked" for 1, "N gifts picked" for more.

  A "friend" is a member whose role is `member` **and who is not the signed-in
  user** (Khang's decision): the card means "other people who joined". The
  owner is never counted, and a member viewing the list does not count
  themselves. The circles come from `memberUsers` for those friends. With no
  circles to show, the card shows the gift illustration in their place.
- With no most desired item, the friends card takes the full row width.
- At accessibility text sizes the two cards stack.

### Items

- The heading "All wishes · N" in Nunito bold 17, `obInk`.
- The grid keeps today's column counts: 3 in `column`, 4 in `split`, and 2 at
  accessibility sizes. Spacing is 14pt both ways.
- **Item card** (`WishItemCard`, a new view used only on iPad):
  - white fill, 18pt corners, 10pt padding, 1pt border in the theme-neutral cream
    border colour used today (`#F1E4C4`, to move into the asset catalog, see below)
  - image at 4:3 with 12pt corners, `scaledToFill` and clipped, loaded with
    `WebImage`. The placeholder is today's: the theme primary lightened, with
    the gift Lottie.
  - name: Nunito bold 14, two lines reserved so a row stays even
  - price: Nunito bold 13 in the price brown, hidden when empty
  - picked items keep today's cue: the "🎁 Picked" pill on the image and the
    accent border
  - tap opens the same item sheet as today
  - VoiceOver: "{name}, {price}, picked" as one button
- **No items**: the grid is replaced by a quiet message on the sheet: the gift
  illustration (`gift_img`) and, for the owner, "No wishes yet. Tap + to add the
  first one." For a member: "No wishes yet."

### Add button

- Owner only, as today. A 64pt circle in `obInk` with a white plus, 32pt from
  the pane's right edge and 28pt from the bottom, with the canvas shadow.
- It does not use Liquid Glass on any iOS version. It keeps the matched
  transition source the add-option sheet zooms from.
- VoiceOver label: "Add a wish".

## Edit button

Edit opens the existing Edit info screen (`Route.editWishlistInfo`). Detail does
not own the navigation path, so it gets a new callback, `onEditInfo`, alongside
`onClose`. Home appends the route.

`editWishlistInfo` needs the owner's `UserModel`. Home passes the `owner` it
already has from its loaded lists. When Detail was reached by a route (deep link,
QR join) and Home has no entry for it, Home uses `authViewModel.userInfo`: only
owners see Edit, so the owner is always the signed-in user.

In `split`, Edit info is a full-window screen that hides the sidebar, as the Home
spec already defines. After saving, Detail must show the new name, description,
date and theme when it returns. It reloads on appear when coming back from Edit
info.

On iPhone nothing changes: the button does not exist there.

## Colours

The canvas uses a few colours that are not in the asset catalog. Following
CLAUDE.md, add them as named colours and do not use hex literals in new code:

| Name | Value | Used for |
|------|-------|----------|
| `detailCardBorder` | #F1E4C4 | item card border |
| `detailPriceInk` | #8A5A2B | item price |

The header and avatar colours come from the list's `GradientTheme`. Everything
else uses `obInk`, `obScreenBg`, `darkGrey` and white.

## Technical design

### Body switch

```swift
var body: some View {
    content
        .sheet(...)   // all existing sheets, dialogs, .task, .onChange: unchanged, attached once
}

@ViewBuilder private var content: some View {
    if layoutMode == .phone {
        phoneBody          // today's ZStack with StickyHeaderView, moved as is
    } else {
        WishlistDetailWideBody(...)
    }
}
```

The switch is inside one view, and the view model is a `@StateObject` of
`WishlistDetailView`, so sheets, dialogs and the loaded list survive rotation.
The matched transition namespace `ns` is passed into both bodies.

### Pure logic (tested)

`WishlistDetailSummary`, a value built from `WishlistModel` and the current
date:

- `itemCount`, `pickedCount`, `picked` text "0/10"
- `dueText`: "d MMM", with the year when it differs from the current year
- `friendCount`: members with role `member`, excluding `currentUserId`
- `friendsTitle` and `friendsSubtitle`: the table above
- `bylineText`: "by {owner} · {description}" or "by {owner}"
- `accessibilitySummary`: the VoiceOver string for the tiles

It takes `currentUserId: String?`, `now: Date` and a `Calendar`, so the viewer
rule and the year rule can be tested.

### Files

| File | Change |
|------|--------|
| `Screens/Detail/WishlistDetailSummary.swift` | New. The pure logic above. |
| `Screens/Detail/Wide/WishlistDetailWideBody.swift` | New. Scroll view, header, content sheet, add button. `#Preview` in `split` and `column`. |
| `Screens/Detail/Wide/WishlistDetailWideHeader.swift` | New. Buttons, title, byline, stat tiles. `#Preview`. |
| `Screens/Detail/Wide/WishlistStatTile.swift` | New. `#Preview`. |
| `Screens/Detail/Wide/WishlistFriendsCard.swift` | New. `#Preview` with 0, 1, 2 and 5 friends. |
| `Screens/Detail/Wide/WishItemCard.swift` | New. `#Preview` with picked, unpicked, no price, long name. |
| `Screens/Detail/WishlistDetailView.swift` | Body switch, `onEditInfo`, reload after Edit info. The iPhone body moves into `phoneBody` unchanged. |
| `Screens/Home/HomeView.swift` | Passes `onEditInfo`. |
| `Resources/Assets.xcassets` | `detailCardBorder`, `detailPriceInk`. |

`WishlistDetailView.swift` is already 834 lines. Moving the phone body out is
fine if it keeps this file readable, as long as the phone layout does not change.

## Accessibility

- Every button is at least 44pt. Edit and Share QR have text labels, and the add
  button has "Add a wish".
- Large Dynamic Type: the tiles wrap under the title, the Top pick and friends
  cards stack, and the grid drops to 2 columns.
- VoiceOver order: back (if shown), title, byline, stats, Edit, Share QR, Top
  pick, friends, items, add.
- The title keeps receiving focus when a list opens in `split`.
- With Reduce Motion, `TopPickCard` already handles its own animation.

## Testing

**Unit tests, written first** (`WishlistDetailSummaryTests`):

- counts and the "picked" text for 0 items, none picked, some picked, all picked
- due date this year without the year, next year with it
- the friends lines for 0, 1 and 3 friends, with 0, 1 and 2 picks, seen by the
  owner and by a member
- neither the owner nor the viewing member is counted as a friend
- a member alone on a list gets "Only you so far"
- the byline with and without a description
- the VoiceOver summary

**Existing suites**: all `WishieTests` pass.

**Manual check with screenshots**:

- iPhone 17 Pro, before and after: Detail looks the same, owner and member.
- iPad 11-inch and 13-inch, landscape (`split`) and portrait (`column`), as owner
  and as member: 0 items, 1 item, 10 items, with and without a most desired item,
  0 and 5 friends, a long name, a long description.
- Edit from `split`: change name, theme and date, then come back and check the
  header and the sidebar card.
- Share QR from both modes.
- Rotate `split` → `phone`-width window → `split` with the item sheet open and
  with the add-manual sheet half filled in. Nothing is lost.
- Largest text size in both iPad modes.

## Left to the builder

- How the reload after returning from Edit info is triggered.
- How the 1.4 : 1 Top pick / friends ratio works with `TopPickCard`'s own sizing.
- While a deep-linked list is still loading, keep today's loading overlay; the
  wide body may show empty tiles under it.
- Whether the expand/collapse of the description animates.

## Calls made while writing

Please check these during review:

1. The header scrolls away on iPad and is not sticky.
2. Edit shows only to the owner and opens the existing Edit info screen.
3. The friends card shows counts only and does not count the owner.
4. The "Most Desired" label is dropped on iPad because Top pick has its own
   badge. `TopPickCard` keeps its -1° tilt instead of the canvas's -1.2°.
5. Empty-list message wording, and "Only you so far" for a lone member.
6. The due tile adds the year only when it is not the current year.
7. Two new asset colours instead of hex literals.
