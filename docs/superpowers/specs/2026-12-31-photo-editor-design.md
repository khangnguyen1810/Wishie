# Photo editor: fit a photo after picking it

Status: approved on 2026-12-31.
Mockups: https://claude.ai/artifact/KMKL1sWjuAyhxbdydVaHAu (boards marked "Đã chọn")

## Goal

A picked photo is used as is, and every screen then center-crops it, so faces and gifts get cut off with no way to
fix it. Add a step between picking and using the photo where the user can move, zoom, rotate and flip it.

Avatar and gift photos get **two different screens**, because the jobs differ: center a face in a circle, or keep a
gift visible in several crops.

Out of scope: free crop handles, choosing a ratio, fine straightening, filters, and any backend change.

## Approaches

| Option | Trade-off |
|---|---|
| A. Full toolkit (crop handles, ratios, angle ruler) | Most control, most buttons, most work. Tall photos would still be cropped again by the app. |
| **B. Sticker card, fixed frame (chosen)** | Fast and on brand. No ratio choice or fine angle. |
| C. Live previews | Shows the final crops, but fills the screen and is pointless for an avatar. |

Chosen: B with a round frame for the avatar, and B plus C's preview row for gift photos.

## Where it appears

| Picker | Editor |
|---|---|
| `EditProfileView` | Avatar |
| `ItemEditorSheet` (creating a list) | Gift |
| `WishItemDetailView` (adding or editing an item in a list) | Gift |
| `ScanQRScreen` | None. The QR photo must reach the scanner untouched. |

## Choosing a photo

Added on 2026-12-31 at the user's request. Tapping an avatar or gift photo opens a small sheet:

| | Edit current photo | Choose from library | Take a photo |
|---|---|---|---|
| There is a photo | Yes | Yes | Yes |
| There is no photo | No | Yes | Yes |

- "Edit current photo" also covers uploaded photos and photos from a product link.
- A photo edited since the form opened reopens whole, with its adjustments. An uploaded photo only has its cropped
  version left, so the editor can't bring back what was cut off before.
- "Take a photo" is hidden on devices without a camera. With camera access denied, a dialog offers to open Settings.
- A badge on the photo shows while it loads.
- QR scanning skips the sheet and opens the library directly.

## Shared behavior

- Opens as a full-screen cover once the photo has loaded.
- The photo always fills the frame. Dragging and zooming can't reveal an empty edge.
- Drag to move, pinch or use the slider and its -/+ buttons to zoom, from 1x (just fills) to 3x.
- Rotate turns 90 degrees counterclockwise per tap. Flip mirrors horizontally as seen on screen.
- Reset returns to the starting position: centered, 1x, not rotated or flipped.
- A thirds grid shows only during a gesture.
- **Close (x)** discards the new photo and keeps the previous one. Picking the same photo again must reopen the
  editor, so the picker selection is cleared after each load.
- **Looks good** crops the photo and hands back a `UIImage`. Upload still happens on the parent's Save, as today.
- If the photo can't be loaded, show an error. Today it fails silently.

## Avatar screen

Title "Profile photo". Circular frame with a white ring over an offset `lightYellow` disc. No previews.
Output: a square image, at most 1024 px. The circle is only a mask; the file has no transparent corners.

## Gift screen

Title "Fit your photo". A 4:3 frame on a white card tilted -1.5 degrees over a `wishiePink` card. Under the photo is
the gift's name, or "Your gift" while it is empty.

Below, "How it will look" shows three live previews, center-cropped the way the app does it:

| Preview | Matches |
|---|---|
| Gift list, 1:1 | `GiftThumbnail` |
| Gift card, 4:3 | `WishItemCard` |
| Details, about 2.2:1 | The 160pt photo area in the item forms |

Output: 4:3, at most 1600 x 1200 px.

Neither output is upscaled beyond the pixels in the original.

## Look and accessibility

- `obScreenBg` background, Baloo 2 titles, Nunito elsewhere. Reuse `CircleIconButton` and `WishiePrimaryButton`.
- Small phones: the frame shrinks first, and the buttons stay on screen. iPad: content is centered with a capped width.
- Large Dynamic Type: the area above the buttons scrolls, without taking over drags that start on the photo.
- Everything but moving works without gestures. For moving, VoiceOver gets move up/down/left/right actions.
- Icon buttons have labels, targets are at least 44pt, and the slider reads its zoom as a percentage.
- Reduce Motion: rotate and flip change without animation.

## Code shape

- `ImagePickerBox` gets an optional editor style (avatar, or gift with a name), default none, so `ScanQRScreen`
  doesn't change.
- `PhotoCropState`: a pure value type with the zoom, offset, quarter turns and flip, plus the clamping math. The frame,
  the previews and the export all read it, so what you see is what is saved.
- `PhotoCropRenderer`: draws the final image off the main actor.
- Two thin screens over a shared crop canvas and control bar. No new dependency.
- Large photos are downsampled when loaded (3072 px on the long side), respecting EXIF orientation, to limit memory.

## Testing

Swift Testing, written first:
- `PhotoCropState`: always covers the frame for landscape, portrait and square photos in every quarter turn; clamps
  offset and zoom; four rotations return to the start; flip twice returns to the start; reset.
- `PhotoCropRenderer`: output ratio and size cap, no upscaling, correct corner colors after rotate and flip, and
  EXIF-rotated input.

By hand: cancel then pick the same photo, all three entry points, QR scanning from the library, iPhone SE, iPad, and
the cover opening right after the system picker closes, including from inside a sheet.

## Calls made without asking

The 3x zoom limit, the output sizes, 4:3 for gifts, and "Your gift" as the fallback name.
