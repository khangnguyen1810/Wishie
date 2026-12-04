# Wishlist join preview — "Friendly Invite" (option B)

Status: final, option B chosen by the owner on 2026-12-04. Ready to implement.
Screen: `Screens/Information/WishListInformationView.swift` (shown after scanning a wishlist QR, before Join).
Mockups of the 3 options: https://claude.ai/artifact/3FnKBc1Pi7uDZvGFoBQm2k
Follows: `2026-11-26-home-moodboard-redesign-design.md`, `2026-12-01-create-wishlist-redesign-design.md`. Design system: "Warm Refined" in `CLAUDE.md`.

## Goal

Make the join preview look like Home and Create. Put the person who sent the invite at the centre of the screen,
and make Join the one clear action. The screen still renders only what `WishlistJoinPreview` carries:
`name`, `description`, `dueDate`, `themeColor` (→ `theme`, already falls back to `.coral`), `itemCount`, `ownerName?`.
No item images, members or picks: the viewer is not a member yet and the screen must not re-fetch.

## Layout (top to bottom)

Flat `obScreenBg`, horizontal padding 20. Content in a `ScrollView`; the Join button lives in `CreateBottomDock`
via `.safeAreaInset(edge: .bottom)` so content always scrolls clear of it. No `BaseWishieScreen`/`TopAppBar`.

1. **Nav row**, height 52: leading `CircleIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") { dismiss() }`.
   No centred title (the hero below names the screen).
2. **Hero** (centred, top 6, bottom 20):
   - Avatar 72pt: white circle, owner's initial in `Font.wishiesDisplay(.extraBold, 30)` coloured `theme.ink`,
     double ring: 3pt `obScreenBg` gap + 2pt `theme.primary`. Decorative (`accessibilityHidden`).
   - Headline "{ownerName} invited you" (full name, e.g. "Khang Nguyễn invited you"): `Font.wishiesDisplay(.extraBold, 30)`, `obInk`, `.multilineTextAlignment(.center)`,
     `.lineLimit(2)`, `.minimumScaleFactor(0.8)`, 10pt under the avatar.
   - Subtitle "to help pick a gift": `Font.wishies(.bold, 15)`, `HomePalette.mutedText`, 4pt under the headline.
3. **Wishlist card**: identity only (see "No repeated numbers"), 22 radius, fill `theme.soft`, text `theme.ink`,
   padding `EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 14)`, spacing 12. Same shape and type as `HomeCompactCard`:
   - Leading 76pt 2×2 mosaic (tiles 36pt, gap 4, radius 10): the first `min(itemCount, 4)` tiles are white with an
     SF `gift` glyph (16pt, `obInk`); remaining tiles are `theme.tile`. `itemCount == 0` → four `theme.tile` tiles.
   - Text column: owner line "{ownerName}'s wishlist" (`Font.wishies(.bold, 12)`, 20pt mini avatar) when the owner is known,
     then the list name `Font.wishiesDisplay(.extraBold, 19)`, `.lineLimit(2)`.
   - No trailing countdown, no date line.
4. **Stat tiles**, top 14: 3 equal columns, spacing 8. Each is white, radius 18, padding 10×8, centred:
   value `Font.wishiesDisplay(.extraBold, 22)` `obInk`; caption `Font.wishies(.bold, 12)` `HomePalette.mutedText`.
   | Tile | Value | Caption |
   |---|---|---|
   | Gifts | `itemCount` | "gift idea" / "gift ideas"; 0 → value "0", caption "no gifts yet" |
   | Countdown | `Countdown.value` (`52` / `Today!` / `Past`) | `Countdown.caption` ("days left"/"day left"); empty for Today/Past → "event day" / "already passed" |
   | Due date | "25 Jan" (`d MMM`) | weekday + year: "Mon · 2027" |
5. **Description**, top 14, only when `description` is not empty after trimming: `HomePalette.track` fill, radius 18,
   padding 14×16, `Font.wishies(.semiBold, 15)`, `obInk`, wrapped in curly quotes. `.lineLimit(4)`; when truncated, a
   "Read more" / "Show less" text button (`Font.wishies(.bold, 14)`, `obInk`, 44pt hit area) toggles the full text.
6. **Bottom spacer** so the last block clears the dock (handled by the safe-area inset).
7. **Dock**: `CreateBottomDock { WishiePrimaryButton(title: "Join wishlist", isEnabled: !viewModel.isLoading) { … } }`.
   Keep the current `join(code:wishlistId:)` call, `showFullScreenDialog($viewModel.isLoading)`, the "Can not join"
   dialog and the navigation to `Route.wishListDetailScreen(..., isFromInfo: true)` unchanged.

## No repeated numbers

The mockup showed date and gift count both on the card and in the tiles. Rule: **each fact appears once.**
- The card says *which list and whose*: mosaic, owner line, name.
- The tiles say *how many / how long / when*: gift count, countdown, due date.
- The mosaic hints at the gift count visually (white tiles), but shows no digits and no "+N".
- The headline names the owner, and the card's owner line repeats it in small text. That is the one repeat we accept,
  because it labels the card the same way Home's friend cards do. When the owner is unknown, both are hidden.

## Edge cases

- **`ownerName` nil or blank**:
  - Avatar → 72pt circle filled `theme.tile` with SF `gift.fill` 28pt in `theme.primary`.
  - Headline "You're invited", subtitle "to help pick a gift for this wishlist".
  - Card has no owner line (name moves up).
  - VoiceOver hero label: "You're invited to help pick a gift".
- **Owner name (decided 2026-12-04)**: show the **full** `ownerName`, trimmed of surrounding whitespace, in the
  headline, the card's owner line and VoiceOver labels ("Khang Nguyễn invited you", "Khang Nguyễn's wishlist").
  Never cut it to a first or last word: name order differs between cultures and the full name is unambiguous.
  The headline wraps to 2 lines (3 at accessibility sizes) and scales down to 0.8 before truncating.
  The avatar initial is the first character of the full name.
- **`themeColor` nil or unknown**: `preview.theme` already falls back to `.coral`; use it everywhere, never `themeColor` directly.
- **Long list name**: card name wraps to 2 lines then truncates; the hero never shows the list name.
- **`dueDate` in the past**: countdown tile shows "Past" / "already passed"; Join stays enabled (the backend decides).
- **`itemCount` = 1**: caption "gift idea" (singular).

## Tokens

- Colours: `obScreenBg`, `obInk`, `HomePalette.mutedText`, `HomePalette.track`, `GradientTheme.primary / soft / tile / ink`,
  `Color.wishieWhite` for white surfaces (as `CircleIconButton` does). Remove `lightYellow`, `lightYellow1`, `darkGrey` and
  `.black` from this screen. No new hex values.
- Type: Baloo 2 ExtraBold 30 (headline, avatar initial), 22 (tile value), 19 (card name); Nunito Bold 15 / 14 / 12,
  SemiBold 15. Nunito SemiBold is not bundled, so the description uses Nunito Medium 15. Use `relativeTo:` text styles (`.largeTitle`, `.title2`, `.headline`, `.body`, `.caption`) so Dynamic Type scales.
- Spacing: screen 20; hero 6 top / 20 bottom; avatar → headline 10; headline → subtitle 4; card → tiles 14; tiles gap 8;
  tiles → description 14.
- Radius: card 22, tiles 18, description 18, mosaic tiles 10, button capsule.

## Reused components

| Need | Use |
|---|---|
| Back button | `CircleIconButton` (CreateStepChrome) |
| Bottom dock + Join | `CreateBottomDock` + `WishiePrimaryButton` |
| Countdown wording | `HomeCardSummary.Countdown` (`value`, `caption`); expose `daysBetween` / a `countdown(for: Date)` helper that takes a date instead of a `WishlistModel` |
| Mini avatar on the card | `HomeOwnerAvatar`, with a new init `(avatarUrl: String?, fallbackName: String, size:)` because the preview has no `UserModel` |
| Card look | Extract `HomeCompactCard`'s chrome (soft fill, 22 radius, ink text, 76pt mosaic tile style) into a `WishlistCompactCardShell`, then build `JoinPreviewCard(preview:)` on it. Do **not** fake a `WishlistModel` to reuse `HomeCompactCard` directly: it would show the date/status line and countdown this screen removes. |

New, screen-local: `JoinInviteHero`, `JoinPreviewCard`, `JoinStatTile`, `JoinDescriptionBlock`.

## Accessibility

- Hit targets ≥ 44pt: back, "Read more", Join (56).
- VoiceOver order: Back → hero ("Khang Nguyễn invited you to help pick a gift") → card ("Test new home screen, Khang Nguyễn's wishlist")
  → tiles, each one combined element ("5 gift ideas", "52 days left", "Due Monday, 25 January 2027") → description → Join.
  Avatar and mosaic are `accessibilityHidden`.
- Dynamic Type: at `.accessibility1` and up, tiles become a vertical stack of full-width rows (value and caption on one line,
  leading aligned), via `ViewThatFits` or `@Environment(\.dynamicTypeSize)`. Headline line limit lifts to 3.
- Contrast: `theme.ink` on `theme.soft` and `obInk` on white/`track` all pass 4.5:1. No white text on theme colours here.
- Reduce Motion: no entrance animation beyond a fade.

## Optional polish

A soft appear: the hero avatar scales 0.9 → 1 with `.spring(response: 0.4, dampingFraction: 0.7)` and the card fades up 8pt,
once, skipped under Reduce Motion. No card rotation (the owner prefers upright cards).

## Out of scope

The join API, error copy, navigation after joining and the QR scanner are unchanged.
