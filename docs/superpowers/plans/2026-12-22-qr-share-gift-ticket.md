# QR Share Gift Ticket Implementation Plan

**Goal:** The QR share screen shows the invite code on a gift ticket in the wishlist's theme, with Share, Copy link and Save image.

**Architecture:** The screen receives a `WishlistModel` instead of an id. The view model loads the invite code and publishes a `QRCodeMatrix` plus the join URL. `GiftTicketView` draws everything as vector shapes, so the same view is shown on screen and rendered to the shared image.

**Tech Stack:** SwiftUI (iOS 18.5+), Core Image, PhotoKit (add-only), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-22-qr-share-gift-ticket-design.md`

## Global Constraints

- Notches are cut out of the shape, and the ticket has no `.shadow`: they must match `obScreenBg` exactly.
- Small text sits on `theme.tile` or `theme.soft`, never on `theme.primary`.
- `project.pbxproj` is not edited. No Firestore, no direct network calls.
- Changes stay uncommitted until the owner asks.

## Review Focus

1. **Themed QR not scannable**: every theme decodes to the join URL. → Task 1
2. **Photos access denied**: a dialog explains it, no false "Saved". → Task 2
3. **Actions before the code loads or after it fails**: nothing is copied. → Task 2
4. **Copy, then Save quickly**: the first timer must not clear the second confirmation. → Task 2
5. **Notch colour differs from the background**: checked by pixel in the rendered ticket. → Task 3

## Task 1: QR matrix and shape

**Files:** `Utils/QRCodeGenerator.swift`, `Screens/Qr/QRCodeShape.swift`, `WishieTests/QRCodeGeneratorTests.swift`

- [x] `QRCodeGenerator.matrix(from: String) -> QRCodeMatrix?` replaces `generate(from:)` (level M, quiet zone stripped).
- [x] `QRCodeShape(matrix:displayScale:)`: square modules snapped to pixels, rounded corner eyes.

## Task 2: View model

**Files:** `WishlistQRCodeViewModel.swift`, `Services/PhotoSaver.swift`, `Wishie/Info.plist`, `WishieTests/WishlistQRCodeViewModelTests.swift`

- [x] Publishes `qrCode`, `joinURL`, `confirmation: QRShareConfirmation?`, and one error dialog (title and message).
- [x] `copyLink()`, `saveImage(_:)`, with `PhotoSaving` and the pasteboard injected.
- [x] `NSPhotoLibraryAddUsageDescription`.

## Task 3: Ticket and screen

**Files:** `Screens/Qr/GiftTicketView.swift`, `Screens/Qr/GiftTicketContent.swift`, `WishlistQRCodeView.swift`, `WishieTests/GiftTicketTests.swift`

- [x] `GiftTicketContent(wishlist:calendar:)`: name, date, gift count and VoiceOver wording.
- [x] `GiftTicketView`, `GiftTicketImage.render(content:code:) -> UIImage?`.
- [x] Screen layout from the spec, including iPad width and large text.

## Task 4: Pass the wishlist in

**Files:** `Models/Route.swift`, `HomeView.swift`, `CreateWishlistSuccessScreen.swift`, `WishlistDetailView.swift`

- [x] `Route.qrCodeScreen(wishlist: WishlistModel)` and both entry points.
- [x] Full `WishieTests`, then look at iPhone, large text and iPad.
