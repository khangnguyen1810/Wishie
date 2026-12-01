# Create Wishlist redesign ("Moodboard Steps")

Status: **final — option A (Moodboard Steps) chosen by the owner on 2026-12-01**, with one change:
the step-3 preview card is straight (rotation 0), not tilted. Ready to implement.
Preview (3 options in 390×844 phone frames): https://claude.ai/artifact/CZdufoLvWvuByUPgtcj9B7
Follows: `2026-11-26-home-moodboard-redesign-design.md` (Home option K). Design system: "Warm Refined" in `CLAUDE.md`.

## Options considered

| | A · Moodboard Steps (recommended) | B · Live Card Builder | C · One-page Sheet |
|---|---|---|---|
| Structure | 3 steps: Basics → Gifts → Vibe (theme + preview) | 2 steps: Basics + theme (compact card preview on top) → Gifts | One `.large` sheet, sections Basics / Gifts / Colour |
| Pros | Same mental model and VM; step 3 is a real review showing the exact Home card; reuses Home components | Instant feedback while typing; one step fewer | Fastest; only name + date required |
| Cons | Still 3 "Next" taps; needs a new item editor sheet | Step 1 crowded when the keyboard is open; preview has no gift photos yet | Looks like a stock form, least playful; sheet-in-sheet for gifts; no preview moment |

**Chosen: A.** Lowest code risk, fixes every listed problem, and the theme step becomes the payoff
("this is how it shows on your Home"). Borrow from B: preselect a theme so Create is never blocked.

The rest of this spec describes option A.

## Shared chrome (all three steps)

- Background: flat `obScreenBg`. No `BaseWishieScreen` yellow `TopAppBar`.
- Nav row, height 52, horizontal padding 20:
  - Leading: 44pt white circle back button, `obInk` chevron (SF Symbol `chevron.left`, 18pt bold), soft shadow
    `obInk.opacity(0.08)` r6 y2. VoiceOver: "Back" (step 1: "Close"). Step 1 back = dismiss; steps 2–3 = previous step.
  - Trailing: "Step N of 3", `Font.wishies(.extraBold, 13)`, `HomePalette.mutedText`.
- Progress: 3 equal capsules, height 6, spacing 6, below the nav (top 6, bottom 18).
  Done/current = `GradientTheme.coral.primary` (`HomePalette.accent`), upcoming = `HomePalette.track`.
  Animate fill with `.spring(response: 0.35)`. Accessibility: one element, "Step 2 of 3, Gifts".
  Not tappable (replaces the 3 pink/yellow circles; back navigation goes through the back button).
- Headline: `Font.wishiesDisplay(.extraBold, 30)`, `obInk`, left-aligned, `.lineLimit(2)`, `minimumScaleFactor(0.8)`.
  Subtitle: `Font.wishies(.semiBold, 15)`, `HomePalette.mutedText`, 4pt below the headline, 20pt before content.
  - Step 1: "What's the occasion?" / "Give your wishlist a name and a date."
  - Step 2: "Add gift ideas" / "Photos and prices help friends pick." (empty: "Start with the one you want most.")
  - Step 3: "Pick a vibe" / "This is how it shows on your Home."
- Bottom dock (fixes "Next step" covering content): a `.safeAreaInset(edge: .bottom)` on the step's ScrollView, so
  content always scrolls above it. Padding 20 horizontal, 18 top, bottom = safe area + 12. Background: `obScreenBg`
  with a 24pt fade (`LinearGradient(obScreenBg.opacity(0) → obScreenBg)`) above it.
  - Primary button: capsule, height 56, fill `obInk`, title `obScreenBg`, `Font.wishies(.extraBold, 17)`.
    Disabled: fill `HomePalette.track`, title `HomePalette.placeholderIcon`. Same style as the Home empty-state CTA
    (`HomeEmptyState` dark capsule) → extract to `WishiePrimaryButton` (or a `.capsulePrimary` style on `WishieButton`).
  - Copy: "Next: add gifts" / "Next: pick a vibe" / "Create wishlist".
- Steps change with `.transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))`; respect Reduce Motion (opacity only).

## Step 1 — Basics

- Field label above each field: `Font.wishies(.extraBold, 14)`, `obInk`; optional fields show trailing "Optional" in `mutedText`.
- Text field container (replaces yellow fields; new `WishieFormField` or restyle `WishieTextField`):
  white fill, radius 18 continuous, min height 56, padding 16, text `Font.wishies(.semiBold, 17)`, placeholder
  `HomePalette.placeholderIcon`. Focused: 2pt `obInk` border. Error: 2pt `obError` border + message below in
  `Font.wishies(.bold, 13)` `obError`. Spacing between fields 18.
- Name: required, `.submitLabel(.next)` → description. Autocapitalization `.sentences` (current `.never` makes names look odd).
- Description: `WishieTextView` restyled to the same container, min height 96, grows to 5 lines. Counter "52/200"
  inside the field, bottom-right, `Font.wishies(.bold, 12)` `mutedText`; at ≥180 it turns `obError`. Hard cap 200.
- Due date (replaces the 3 boxes of `DateInputView`): one 64pt-high white row, radius 18:
  - Leading 40pt calendar tile: `HomePalette.emptyTile` fill, radius 12, month "DEC" (`Font.wishies(.extraBold, 8)`, mutedText)
    over day "25" (`Font.wishiesDisplay(.extraBold, 15)`, coral).
  - Title "Fri, 25 Dec 2026" `Font.wishies(.bold, 16)`; caption "24 days away" `Font.wishies(.bold, 13)` mutedText
    (reuse `HomeCardSummary.Countdown` for the wording).
  - Trailing chevron. Tap → sheet `.presentationDetents([.medium])` with `DatePicker(..., in: Date()..., displayedComponents: .date).datePickerStyle(.graphical).tint(HomePalette.accent)` and a "Done" primary button.
  - Quick chips under the row (height 36 → hit area padded to 44): "In 1 week", "In 1 month", "Pick a date".
    Selected chip: `obInk` fill, `obScreenBg` text; others `HomePalette.track` fill, `HomePalette.bodyText` text.
  - Default due date: today + 7 days (today makes "Today!" lists by accident).
- Keyboard: keep the "Done" keyboard toolbar; ScrollView with `.scrollDismissesKeyboard(.interactively)`.
- Next enabled when the trimmed name is not empty.

## Step 2 — Gifts (with items)

- Add actions row: 2-column grid, spacing 10, cards radius 20, min height 92, padding 14:
  - "Paste a link" / "Photo, name, price auto": fill `HomePalette.accent`, white text (title `Font.wishies(.extraBold, 15)`,
    caption `Font.wishies(.semiBold, 12)`), icon tile 32pt `white.opacity(0.25)` with `link`.
    Opens `PasteLinkSheet` directly (skips `AddItemOptionSheet` for this path).
  - "Add manually" / "Type it in": white fill, icon tile `HomePalette.emptyTile` with coral `plus`. Opens the item editor sheet.
- Section header: "Your gifts" (`.extraBold 14`) + trailing "3 · tap ★ for top wish" (`.bold 13`, mutedText).
- Item row (replaces the big inline-editing `WishlistItemCard`): white, radius 20, padding 10, spacing 10 between rows.
  - 64pt thumbnail radius 14 (`WishieProductImage` / `WishieWebImage`; no image → `GradientTheme.tile` of the selected/default theme with a `gift` glyph).
  - Name `Font.wishies(.extraBold, 15)` one line; caption "đ1,390,000 · herogame.vn" or "No price yet" `Font.wishies(.bold, 13)` mutedText.
  - Trailing 44pt star toggle: off = `star` in `HomePalette.barStrong`; on = `star.fill` `obInk` on a `HomePalette.topWish` circle.
    Only one item can be on (`MostDesiredRule`). VoiceOver: "Mark as top wish" / "Top wish, selected".
  - The top-wish row also shows the Home "Top wish" capsule (`HomePalette.topWish`, `.extraBold 11`) at its top-left edge, offset −8pt.
  - Tap row → `ItemEditorSheet` (new): the current card fields (photo, name, about, link, price) in the step-1 field style,
    `.presentationDetents([.large])`, "Save" primary + "Delete gift" destructive text button (`obError`).
  - Swipe to delete stays; also add `.contextMenu { Edit, Mark as top wish, Delete }`.
- Suggestions entry under the list: 48pt row, `HomePalette.track` fill, radius 16, coral sparkle + "Need ideas? Get suggestions" → `GiftSuggestionsSheet`.
- Paste-link loading: insert a skeleton row (shimmer between `HomePalette.track` and `HomePalette.emptyTile`) while `isFetchingMetadata`.
- Next is always enabled (gifts are optional).

## Step 2 — Empty state

- Placeholder card = the Home empty card (`HomeEmptyState`'s placeholder: `HomePalette.track`, radius 26, padding 8) at 150pt mosaic height:
  white 2×2 tile with the 48pt coral "+" circle and "Your first wish", two `HomePalette.emptyTile` side tiles, two `barStrong`/`barSoft` bars.
  Tapping it = "Paste a product link". Extract the placeholder into `WishPlaceholderCard` so Home and Create share it.
- Three 60pt action rows (white, radius 18, icon tile 36pt):
  1. "Paste a product link" / "We grab the photo, name and price" — coral fill, white text (primary).
  2. "Add manually" / "Name, photo, price".
  3. "Get gift suggestions" / "Based on your interests".
- Dock: text button "Skip, I'll add gifts later" (44pt, `obInk`, `.bold 15`) instead of a filled Next.
- `AddItemOptionSheet` is no longer needed in the create flow (its three choices are now on screen); keep it for Detail if used there.

## Step 3 — Pick a vibe (theme + preview)

- Preview: the real `HomeFeaturedCard` fed a draft `WishlistModel` built from the view model (name, due date, items,
  `themeColor`), `isOwnList: true`. **No rotation** (`rotationEffect` 0°, upright, full width inside the 20pt screen padding,
same as on Home), `.allowsHitTesting(false)`, `.accessibilityElement(children: .combine)`
  with label "Preview: Khang's farewell, mint, 25 December". With no items the mosaic shows theme `tile` placeholders (already handled by the card).
  Footer line on the draft reads "Fri, 25 Dec · 3 gifts" (nobody has picked yet) — add a `isDraft` flag or a small `summaryLine` override.
- Swatches: 5 circles 52pt in an evenly spaced row, 22pt below the card. Fill `GradientTheme.primary`.
  Selected: `checkmark` 18pt heavy white + double ring (3pt `obScreenBg` gap, 3pt `obInk`), scale 1.0 vs 0.92 for others.
  Below, centered, the theme name ("Mint") `Font.wishies(.extraBold, 14)` `HomePalette.bodyText`.
  VoiceOver: each swatch "Coral theme", selected trait. Rewrite `ThemeColorPicker` to this style (drop the gray offset shadow and square tiles);
  `EditWishlistInfo` gets the same picker for free.
- Change theme → card background cross-fades with `.animation(.spring(response: 0.4, dampingFraction: 0.8))` and a light haptic (`.sensoryFeedback(.selection, ...)`).
- Default: `selectedTheme` preselected (`.coral`, or a random one) so `themeColor` is never nil and Create is always enabled.
- Create → existing full-screen loading dialog and error dialog; on success push `Route.createSuccess`.

## Success screen

- `obScreenBg`, close button top-right (44pt white circle, "Close" label) = back to Home.
- The same `HomeFeaturedCard` (now with the saved wishlist) drops in from above and lands at +3° rotation
  (`.spring(response: 0.5, dampingFraction: 0.6)`), with the existing `Done` Lottie replaced/overlaid by a confetti Lottie behind it (play once, not loop).
- Headline "It's live!" `Font.wishiesDisplay(.extraBold, 34)`; body "Share it so friends can start picking." `Font.wishies(.semiBold, 15)` mutedText. Centered, 30pt below the card.
- Dock: primary "Share with friends" (→ `Route.qrCodeScreen`) + text button "Back to Home" (`path.removeLast(path.count)`).

## Tokens used

Colors: `obScreenBg`, `obInk`, `obError`, `GradientTheme.primary/soft/tile/ink`, `HomePalette.accent/mutedText/bodyText/track/emptyTile/barStrong/barSoft/placeholderIcon/topWish`.
No new hex values: `lightYellow` and `wishiePink` drop out of this flow. White surfaces use `Color.white` as Home already does.

Type: Baloo 2 ExtraBold 34 / 30 / 24 (card name, from Home); Nunito ExtraBold 17 / 15 / 14 / 13 / 12, Bold 16 / 13, SemiBold 17 / 15.
Map to Dynamic Type with `relativeTo:` (`.largeTitle`, `.title`, `.headline`, `.body`, `.footnote`, `.caption`) so large text scales.

Spacing: screen padding 20; field gap 18; label→field 8; row gap 10; section gap 16–20; dock top 18.
Radius: field 18, row 20, add card 20, featured card 26 (Home), thumbnail 14, chips/buttons capsule.
Hit targets: back, star, swatches, chips and rows ≥ 44pt.

## Accessibility notes

- White text on `mint` (#3FC7A8) and `gold` is below 4.5:1. Home already uses white on the featured card; the large
  name/counter pass 3:1 for large text, but small footer text does not. For Create's preview and success card, consider
  `GradientTheme.ink` for the small footer line on mint/gold (also worth fixing on Home).
- Progress, preview card and swatches have explicit VoiceOver labels (above).
- At accessibility text sizes: add-actions grid becomes 1 column; date row wraps caption under title; swatches wrap to 2 rows.

## Components

Reuse as-is from Home: `HomeFeaturedCard` (+ draft summary line), `HomeCardSummary.Countdown`, `HomePalette`, "Top wish" badge style.
Extract and share with Home: `WishPlaceholderCard` (from `HomeEmptyState`), `WishiePrimaryButton` (dark capsule).
Restyle in CustomView: `WishieTextField` / `WishieTextView` (white field style), `ThemeColorPicker` (round swatches), `DateInputView` → `DueDateRow` + sheet.
New: `CreateStepHeader` (nav + progress + headline), `GiftRow`, `ItemEditorSheet` (from `WishlistItemCard` fields), `AddGiftActions`.
Kept: `PasteLinkSheet`, `GiftSuggestionsSheet`, `CreateWishlistViewModel` (add a draft `WishlistModel` builder and the default theme/date).

## Implementation order

1. Shared pieces: `WishiePrimaryButton`, `WishPlaceholderCard` (refactor `HomeEmptyState` to use it), white field style for `WishieTextField` / `WishieTextView`, round `ThemeColorPicker`.
2. `CreateStepHeader` + bottom dock in `CreateWishListScreen` (remove circle stepper and yellow `TopAppBar`); VM defaults (theme preselected, due date today + 7) and draft `WishlistModel` builder.
3. Step 1: `DueDateRow` + graphical date sheet + quick chips (replaces `DateInputView` here).
4. Step 2: `AddGiftActions`, `GiftRow` with top-wish star (`MostDesiredRule`), `ItemEditorSheet`, empty state, paste-link skeleton row.
5. Step 3: upright `HomeFeaturedCard` preview (rotation 0) + draft footer line + swatches.
6. Success screen: card drop-in (+3° tilt kept here as the celebratory sticker moment), confetti Lottie, Share / Back to Home.
