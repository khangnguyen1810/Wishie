# Photo Editor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Let users move, zoom, rotate and flip a picked photo before it becomes an avatar or a gift photo.

**Architecture:** `PhotoCropState` (pure value type) holds the edit in frame-width units. The canvas, the previews and
`PhotoCropRenderer` all read it. `ImagePickerBox` presents the editor when given a `PhotoEditorStyle`.

**Tech Stack:** SwiftUI, PhotosUI, ImageIO, Swift Testing. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-31-photo-editor-design.md`

## Global Constraints

- iOS 18.5, clean under complete concurrency checking, asset-catalog colors, Baloo 2 / Nunito only.
- Zoom 1x to 3x. Avatar 1:1, at most 1024 px. Gift 4:3, at most 1600 x 1200 px. No upscaling. Decode cap 3072 px.
- Commit only when the user asks, so tasks have no commit step.

## Review Focus

- Rotating while flipped must still turn counterclockwise on screen (Task 1).
- Zooming out near an edge must pull the photo back over the frame (Task 1).
- Transparent PNGs get a white background, not black, once saved as JPEG (Task 2).
- Unreadable image data shows an error instead of doing nothing (Task 2 decode test, Task 4 dialog).
- Picking the same photo after closing reopens the editor (Task 4, by hand).

### Task 1: Crop state

**Files:** create `Wishie/Screens/PhotoEditor/PhotoCropState.swift`, `WishieTests/PhotoCropStateTests.swift`

**Produces:** `PhotoCropState(imageSize: CGSize, frameRatio: CGFloat)` with `zoom`, `offset` (frame widths),
`quarterTurns`, `isFlipped`, `scale`, `mutating setZoom(_:)`, `move(by:)`, `rotate()`, `flip()`, `reset()`, and
`PhotoEditorStyle` (`.avatar`, `.gift(name:)`; `frameRatio`, `maxOutputWidth`).

- [x] Tests: covers the frame for every shape and turn; clamps zoom and offset; four turns, double flip and reset
  return to the start; rotation direction while flipped. Run, see them fail, implement, see them pass.

### Task 2: Decode and render

**Files:** modify `Wishie/Widget/ImageDownsampler.swift` (add `image(from:maxPixel:) -> CGImage?`); create
`Wishie/Screens/PhotoEditor/PhotoCropRenderer.swift`, `WishieTests/PhotoCropRendererTests.swift`

**Produces:** `PhotoCropRenderer.decode(_ data: Data) async -> UIImage?` and
`PhotoCropRenderer.render(_ image: UIImage, state: PhotoCropState, maxWidth: CGFloat) async -> UIImage`.

- [x] Tests: size and cap, no upscaling, corner colors after rotate and flip, EXIF input, transparency, bad data.

### Task 3: Screens

**Files:** create `PhotoCropCanvas.swift`, `PhotoEditorView.swift` in `Wishie/Screens/PhotoEditor/`

**Produces:** `PhotoEditorView(image: UIImage, style: PhotoEditorStyle, onUse: (UIImage) -> Void)`

- [x] Build both screens with previews. Compare screenshots on iPhone and iPad with the mockups.

### Task 4: Wire up the pickers

**Files:** modify `ImagePickerBox.swift`, `EditProfileView.swift`, `ItemEditorSheet.swift`, `WishItemDetailView.swift`

- [x] `ImagePickerBox` gains `editorStyle: PhotoEditorStyle? = nil`, clears its selection after each pick and shows an
  error when loading fails. `ScanQRScreen` stays unchanged.
- [x] Check the picker-to-editor flow in the simulator, inside a sheet too. Run the full `WishieTests`.

### Task 5: Choose between editing, library and camera

**Files:** create `PhotoSource.swift`, `PhotoSourceSheet.swift`, `CameraPicker.swift` in `Wishie/Screens/PhotoEditor/`
and `WishieTests/PhotoSourceTests.swift`; modify `ImagePickerBox.swift`, `PhotoCropRenderer.swift`,
`PhotoEditorView.swift`, the three forms, and the camera permission text in `project.pbxproj`.

- [x] Tests: options with and without a photo or camera; camera orientation, size cap and scale.
- [x] Check empty, re-edit and uploaded-photo flows in the simulator.
- [ ] Take a photo on a real device (the simulator has no camera feed).
