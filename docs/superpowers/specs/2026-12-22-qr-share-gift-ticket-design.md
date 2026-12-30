# QR share screen: "Gift ticket" (option A)

Status: approved on 2026-12-22 (option A).
Screen: `Screens/Qr/WishlistQRCodeView.swift`.
Mockups (3 options, 5 themes): https://claude.ai/artifact/DpQZt2NfUamhoLgCUyHX2P

## Goal

The screen ignores the wishlist's theme and looks unfinished next to Home and Create. Show the QR code on a gift
ticket in the wishlist's theme colour, with the share actions in thumb reach.

Out of scope: the scanner, the invite API, the join link format, options B and C.

## Approaches

| Option | Trade-off |
|---|---|
| **A. Gift ticket (chosen)** | Closest to Home and Create, and the ticket itself works as the shared image. Less showy than B. |
| B. Gift box | Most playful, but hard to scale to small phones, iPad and long names. |
| C. Theme poster | Boldest colour, but long names must shrink. |

## Layout

`obScreenBg` background. The actions sit under the ticket. Where everything does not fit (small phones, large text),
the actions scroll with the ticket, so they never cover the QR code.

1. **Back**: `CircleIconButton`, "Back". Replaces `TopAppBar`; the top-right share button goes away.
2. **Heading**, centred: "Share your wishlist" (Baloo 2 ExtraBold 30, `obInk`), "Friends scan it to pick a gift"
   (Nunito Bold 15, `HomePalette.mutedText`).
3. **Ticket**, radius 26:
   - Top: `theme.primary` fill. List name in Baloo 2 ExtraBold 26, `theme.ink`, up to 2 lines. Two pills
     (`theme.tile` fill, `theme.ink` text): due date and gift count ("1 gift idea" / "8 gift ideas").
   - Dashed `theme.tile` line where the two parts meet.
   - Bottom: white, with the QR code at 256pt in `theme.ink`.
4. **Actions**: "Share QR code" (`WishiePrimaryButton`), then "Copy link" and "Save image" side by side
   (`theme.soft` fill, `theme.ink` text, 52pt high).

### Ticket notches

The half circles at the tear line must be **the same colour as the screen behind them** (owner's feedback on the
first mockup).

- Cut them out of a `TicketShape`. Do not draw background-coloured circles on top.
- Do not put `.shadow` on the ticket: it bleeds into the notches and darkens them. Cast the shadow from a separate
  rounded rectangle behind the ticket, inset 24pt on each side, so it shows only below the bottom edge.
- The notch position follows the height of the top part, which grows with a long name or large text.

## Behaviour

- **Share QR code**: opens the share sheet with an image of the ticket on `obScreenBg`, so friends see which list it is.
- **Copy link**: copies the join URL. The label becomes "Copied" for 2 seconds and VoiceOver announces it.
- **Save image**: saves the same image to Photos with add-only permission. "Saved" feedback as above. If access is
  denied or saving fails, show a dialog that says so.
- **Loading**: the ticket shows at once with the name, pills and a `theme.tile` placeholder of the QR's size,
  with the `giftloading` animation on it while the code loads.
  The three actions are disabled until the code is ready.
- **Errors**: today's messages stay. The dialog is unchanged.
- **Members**: tapping share on the wishlist detail shows the owner-only dialog there; this screen doesn't open.

## Data

The screen only receives `wishlistId` today, so it cannot know the theme. Pass the `WishlistModel` instead:

- `Route.qrCodeScreen(wishlist:)`, pushed from `CreateWishlistSuccessScreen` and resolved in `HomeView`.
- `WishlistDetailView`'s `fullScreenCover` passes `viewModel.wishlistInfo`.

No extra request. `WishlistModel.theme` already falls back to coral.

`WishlistQRCodeViewModel` also publishes the join URL. `QRCodeGenerator` returns the code's modules (level M)
instead of a black and white bitmap, and `QRCodeShape` draws them in the theme colour with rounded corner eyes.

"Save image" needs `NSPhotoLibraryAddUsageDescription`, added in `Wishie/Info.plist` (not `project.pbxproj`).

## iPad and accessibility

- iPad: same layout, centred both ways, ticket and actions at most 420pt wide.
- Small phones and large text: the screen scrolls, and the QR shrinks to fit the width but not below 200pt. The two
  secondary buttons stack at accessibility text sizes.
- VoiceOver: Back, heading, ticket ("Birthday wishes, due 23 January 2027, 8 gift ideas"), QR ("QR code to join this
  wishlist"), then the actions. Notches and the dashed line are hidden.
- Contrast: `theme.ink` on `theme.primary` is 4.1:1 on green, so only the large list name sits directly on it. Small
  text sits on `theme.tile` (9.9:1 or better). The QR is at least 11.8:1 on white.

## Testing

- `WishlistQRCodeViewModelTests` with `MockWishlistService`: success publishes the image and URL, 403 and other
  errors give the right message, a second load does not refetch.
- `QRCodeGenerator`: the generated code decodes back to the same URL with Core Image for all five themes.
- By hand: scan each theme from a second phone, save and share the image, long name, iPhone SE, iPad.
