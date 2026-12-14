# Auth iPad Layout Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The landing, Login, Sign up, Create password and Reset password screens adapt to iPad width, with one centred column in portrait and two panes in landscape, while iPhone stays as it is.

**Architecture:** `LoginOrSignUpScreen` measures the window width, turns it into an `AuthLayoutMode`, and passes it down through the environment. In `split` it places a still `AuthBrandPane` beside the one `NavigationStack`. `AuthScaffold` reads the mode, so the four form screens adapt without edits.

**Tech Stack:** SwiftUI (iOS 18.5+), Swift Testing for unit tests, XCTest for UI tests.

**Spec:** `docs/superpowers/specs/2026-12-14-auth-ipad-layout-design.md`

## Global Constraints

- Modes by window **width only**: `phone` under 600pt, `column` 600 to 999pt, `split` from 1000pt. Never use height, orientation or size class to pick the mode.
- Content column on iPad: at most **420pt**. Fan card: at most **240pt** on phone, **300pt** on iPad.
- `phone` mode keeps today's layout exactly, including pinned footers.
- One `NavigationStack` and one `content()` call site for all modes. Never put either inside an `if/else` or `switch` on the mode: it would reset the pushed screen and typed text on rotation.
- `LoginView`, `SignUpView`, `PasswordSignUpView`, `ForgotPasswordView` and `AuthViewModel` are not edited.
- Colors from the asset catalog, `Font.wishies` / `Font.wishiesDisplay` only. Type and control sizes are the same as on iPhone.
- Existing accessibility identifiers do not change. Copy does not change.
- New code compiles cleanly under strict concurrency. No new `DispatchQueue`, and no `UIScreen.main` in code you touch.
- `project.pbxproj` is not edited. If Xcode reorders it, restore it before committing.

## Review Focus

1. **Rotating while typing**: the screen, the text and the focused field survive. → Task 3, `testRotatingKeepsScreenTextAndFocus`.
2. **Keyboard opening in landscape**: the brand pane does not move or shrink. → Task 2, `testBrandPaneStaysPutWhenKeyboardOpens`.
3. **Sign up with the keyboard open in landscape** (the longest form in the least height): Continue can still be reached. → Task 3, `testSignUpContinueIsReachableInBothOrientations`.
4. **Largest text size on iPad**: Login and Sign up can still be tapped in both orientations. → Task 2, `testLandingStaysUsableAtLargestTextSize`.
5. **Rotating on the landing, then logging in**: the buttons still push the right screen. → Task 2, `testLandingStillNavigatesAfterRotation`.

## Setup

- [ ] Branch from the latest `develop`, which already contains `feat/share-extension`:

```bash
git fetch origin
git switch -c feat/auth-ipad-layout origin/develop
```

The spec and this plan are untracked files and carry over. Commit them first: `docs: add auth ipad layout spec and plan`.

- [ ] Set these for the commands below. Keep build output out of the repo:

```bash
PHONE='platform=iOS Simulator,name=iPhone 17 Pro'
PAD='platform=iOS Simulator,name=iPad Pro 11-inch (M5)'
```

Always pass `-parallel-testing-enabled NO` to UI tests. Simulator clones are slow and fail to launch on this project.

- [ ] Build and install the app on the iPad simulator, then grant location. Otherwise the first-launch alert covers the screen:

```bash
xcrun simctl privacy 'iPad Pro 11-inch (M5)' grant location com.khangnguyen.personal.Wishie
```

- [ ] Baseline on iPhone: `AuthFormScreensUITests` and `LoginOrSignUpScreenUITests` pass. Write down any test that already fails.
- [ ] Save "before" iPhone screenshots of all five screens outside the repo, for Task 5.

---

### Task 1: Layout mode and fan size

**Files:**
- Create: `Wishie/Screens/Auth/AuthLayout.swift`
- Modify: `Wishie/Screens/Auth/WishlistFanView.swift`
- Test: `WishieTests/AuthLayoutTests.swift` (new), `WishieTests/WishlistFanLayoutTests.swift`

**Interfaces:**
- Produces:

```swift
enum AuthLayoutMode: Equatable, Sendable { case phone, column, split }

enum AuthLayout {
    static let columnMinWidth: CGFloat = 600
    static let splitMinWidth: CGFloat = 1000
    static let contentMaxWidth: CGFloat = 420
    static let padFanCardWidth: CGFloat = 300
    static func mode(for width: CGFloat) -> AuthLayoutMode
}

extension EnvironmentValues { @Entry var authLayoutMode: AuthLayoutMode = .phone }

// WishlistFanLayout: the new parameter defaults to the existing `maxCardWidth` (240)
static func cardWidth(for container: CGSize, maxCardWidth: CGFloat = WishlistFanLayout.maxCardWidth) -> CGFloat
static func scale(for container: CGSize, maxCardWidth: CGFloat = WishlistFanLayout.maxCardWidth) -> CGFloat
static func maxFanWidth(forCardWidth cardWidth: CGFloat) -> CGFloat   // cardWidth / cardWidthRatio

// WishlistFanView
init(maxCardWidth: CGFloat = WishlistFanLayout.maxCardWidth)
```

- [ ] **Step 1: Write the failing tests**

```swift
struct AuthLayoutTests {
    @Test(arguments: [
        (0, AuthLayoutMode.phone), (402, .phone), (599, .phone),
        (600, .column), (834, .column), (999, .column),
        (1000, .split), (1194, .split),
    ] as [(CGFloat, AuthLayoutMode)])
    func modeDependsOnWidth(width: CGFloat, expected: AuthLayoutMode) {
        #expect(AuthLayout.mode(for: width) == expected)
    }
}

// Add to WishlistFanLayoutTests
@Test func cardWidthUsesTheGivenCap() {
    let box = CGSize(width: 1000, height: 1000)
    #expect(WishlistFanLayout.cardWidth(for: box, maxCardWidth: 300) == 300)
}

@Test func cardsReachACustomCapAtItsFanWidth() {
    let box = CGSize(width: WishlistFanLayout.maxFanWidth(forCardWidth: 300), height: 1000)
    #expect(abs(WishlistFanLayout.cardWidth(for: box, maxCardWidth: 300) - 300) < 0.001)
}
```

- [ ] **Step 2: Run them and see them fail** (the symbols do not exist yet)

```bash
xcodebuild test -scheme Wishie -destination "$PHONE" -only-testing:WishieTests/AuthLayoutTests -only-testing:WishieTests/WishlistFanLayoutTests 2>&1 | grep -E "error:|Test.*(passed|failed)"
```

- [ ] **Step 3: Implement the interfaces above.** Keep the static `maxFanWidth`, because existing tests use it. `WishlistFanView` uses its `maxCardWidth` for both the scale and its maximum frame width.
- [ ] **Step 4: Run the same command.** Expected: all pass, with existing fan tests unedited.
- [ ] **Step 5: Commit** `feat: add auth layout modes and a configurable fan size`

---

### Task 2: Landing screen and brand pane

**Files:**
- Create: `Wishie/Screens/Auth/AuthBrandPane.swift`
- Modify: `Wishie/Screens/Auth/LoginOrSignUpScreen.swift`
- Test: `WishieUITests/AuthIPadLayoutUITests.swift` (new)

**Interfaces:**
- Consumes: everything from Task 1.
- Produces: `struct AuthBrandPane: View` with no parameters; `struct AuthTagline: View` with `let alignment: HorizontalAlignment`; `authLayoutMode` set for every auth screen; the accessibility identifier `auth.brand.tagline`.

- [ ] **Step 1: Write the failing UI tests** in `final class AuthIPadLayoutUITests: XCTestCase`.

Shared parts:
- `setUpWithError`: `continueAfterFailure = false`, then `try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)`.
- Copy the `launchUnauthenticated`, `openLogin`, `openSignUp` and `type` helpers from `AuthFormScreensUITests`.
- `rotate(_ orientation: UIDeviceOrientation)`: sets `XCUIDevice.shared.orientation`, then waits until the window's wide or tall shape matches.
- Each test starts with `rotate` after launch. `tearDown` returns to portrait.

| Test | Assertions |
|------|------------|
| `testLandingButtonsAreCappedInPortrait` | Portrait: `auth.loginButton` width ≤ 420.5 and its `midX` is within 1pt of the window's. `auth.brand.tagline` does not exist. |
| `testLandingIsSplitInLandscape` | Landscape: login button width ≤ 420.5 and `minX` ≥ window `midX`. `auth.brand.tagline` exists with `maxX` ≤ window `midX`. |
| `testLandingStillNavigatesAfterRotation` | Landscape, portrait, then landscape: tapping Login shows `auth.login.title`; Back, then Sign up shows `auth.signup.title`. |
| `testBrandPaneStaysPutWhenKeyboardOpens` | Landscape, open Login, record the tagline frame, tap email, wait for `app.keyboards.firstMatch` (`XCTSkipUnless` it appears), sleep 1s: the frame is unchanged. |
| `testLandingStaysUsableAtLargestTextSize` | With `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`, in both orientations: `auth.loginButton` and `auth.signUpLink` are hittable. |

- [ ] **Step 2: Run on iPad and see them fail**

```bash
xcodebuild test -scheme Wishie -destination "$PAD" -parallel-testing-enabled NO -only-testing:WishieUITests/AuthIPadLayoutUITests 2>&1 | grep -E "error:|Test Case.*(passed|failed|skipped)"
```

- [ ] **Step 3: Build `AuthBrandPane` and `AuthTagline`**

`AuthTagline` is the existing "Make a list." / "Share one link." headline and the "Friends reserve a gift…" line, moved out of the landing's `copy` with its current fonts, spacing and limits. The landing uses it with `.leading`; the pane uses `.center` and puts `auth.brand.tagline` on it, combined into one accessibility element.

`AuthBrandPane`:
- `WishlistFanView(maxCardWidth: AuthLayout.padFanCardWidth)` above the tagline, centred, 32pt apart, 32pt horizontal padding. The tagline has the higher layout priority, so the fan shrinks first.
- `Color.lightYellow` background with 44pt top-trailing and bottom-trailing corners, running to the top, bottom and leading edges.
- `.ignoresSafeArea(.keyboard)` on the whole pane.
- The same reveal animation as the landing's `stage`, driven by `splashPhase`.
- `.dynamicTypeSize(...DynamicTypeSize.accessibility1)`, as on the landing, and a `#Preview`.

- [ ] **Step 4: Restructure `LoginOrSignUpScreen.body`**

This shape is fixed, because it is what keeps state across rotation:

```swift
GeometryReader { proxy in
    let mode = AuthLayout.mode(for: proxy.size.width)
    HStack(spacing: 0) {
        if mode == .split {
            AuthBrandPane()
                .frame(width: proxy.size.width / 2)
        }
        NavigationStack(path: $path) {
            landing(mode: mode, height: proxy.size.height)
                // existing modifiers and navigationDestination
        }
    }
    .environment(\.authLayoutMode, mode)
}
```

`GeometryReader` gives the width in the first layout pass, so the splash gets the right logo position. Do not swap it for state that starts at zero.

Landing content per mode:

| Mode | Layout |
|------|--------|
| `phone` | Today's `VStack`, spacers, priorities and paddings, unchanged. |
| `column` | Stage across the full width with a 300pt fan and a maximum height of half of `height`. Below it, logo row, tagline and actions in one leading-aligned group, at most 420pt wide, centred in the remaining space. 32pt between tagline and actions. |
| `split` | No stage and no tagline. Logo row and actions, 32pt apart, at most 420pt wide, centred both ways. |

The logo row keeps `.splashLogoTarget()`, and the entrance animations stay as they are.

- [ ] **Step 5: Run the iPad tests.** Expected: all pass.
- [ ] **Step 6: Run `LoginOrSignUpScreenUITests` on iPhone,** and compare the landing with its "before" screenshot. Expected: tests pass and the layout is identical.
- [ ] **Step 7: Commit** `feat: adapt the auth landing screen to ipad`

---

### Task 3: Form screens

**Files:**
- Modify: `Wishie/Screens/Auth/AuthScaffold.swift`
- Test: `WishieUITests/AuthIPadLayoutUITests.swift`

**Interfaces:**
- Consumes: `authLayoutMode` from the environment, `AuthLayout.contentMaxWidth`.
- Produces: no API change. Both `AuthScaffold` initialisers keep their signatures.

- [ ] **Step 1: Write the failing UI tests**

| Test | Assertions |
|------|------------|
| `testLoginFormIsCappedAndCentredInPortrait` | `auth.primaryButton` width ≤ 420.5, `midX` within 1pt of the window's. `auth.login.title` `minX` within 1pt of the button's. |
| `testLoginFormSitsInTheRightPaneInLandscape` | `auth.primaryButton` width ≤ 420.5 and `minX` ≥ window `midX`. `auth.backButton` is hittable with `minX` ≥ window `midX`. |
| `testRotatingKeepsScreenTextAndFocus` | On Login in portrait, type `linh@example.co` in email. Rotate to landscape, then `app.typeText("m")` without tapping: the email value is `linh@example.com` and `auth.login.title` exists. Rotate back: both still hold. |
| `testSignUpContinueIsReachableInBothOrientations` | In each orientation, fill email and phone, leave the keyboard open, swipe up at most 3 times: `auth.primaryButton` is hittable and enabled. |
| `testFooterButtonFollowsTheField` | Open Forgot password in portrait: the gap from the email field's `maxY` to `auth.primaryButton`'s `minY` is ≤ 60. |

- [ ] **Step 2: Run on iPad** with the Task 2 command. Expected: the new width, position and footer tests fail.

- [ ] **Step 3: Make `AuthScaffold` read `authLayoutMode`**

| Part | `phone` | `column` | `split` |
|------|---------|----------|---------|
| Yellow stage | as today | full width; title block at most 420pt, centred, 30pt side padding in place of the card's 120pt; card unchanged | removed |
| Title and subtitle | in the stage | in the stage | first items of the column |
| Column width | fills, 30pt padding | at most 420pt plus 30pt padding | same as `column` |
| Vertical position | top | top | centred when it fits, with 68pt top and bottom padding to clear the back button |
| Back strip | yellow | yellow | `obScreenBg` |
| Back button | as today | as today | adds a 1.5pt `obInk` 14% circle outline |
| Footer | pinned | in the column, after `content()` | same as `column` |

Rules that are easy to get wrong:
- `content()` is called once. Place the optional split title before it and the optional inline footer after it in the same `VStack`, and change widths through modifier values such as `.frame(maxWidth: mode == .phone ? .infinity : AuthLayout.contentMaxWidth)`.
- The split title reuses `titleView` with its accessibility representation, so exactly one `auth.<screenID>.title` exists in every mode.
- For vertical centring, measure the pane height without the keyboard and use it as the column's `minHeight`. Put `onGeometryChange` inside, before the modifier that ignores the keyboard:

```swift
.background {
    Color.clear
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paneHeight = $0 }
        .ignoresSafeArea(.keyboard)
}
```

- Add `#Preview`s that set `\.authLayoutMode` to `.column` and `.split`.

- [ ] **Step 4: Run the iPad tests.** Expected: all pass, including Task 2's.
- [ ] **Step 5: Run `AuthFormScreensUITests` on iPhone.** Expected: all pass without edits.
- [ ] **Step 6: Commit** `feat: adapt the auth form screens to ipad`

---

### Task 4: Dialog, loading box and birthday picker

**Files:**
- Modify: `Wishie/CustomView/DialogView.swift`, `Wishie/CustomView/WishieBirthdayField.swift`
- Test: `WishieUITests/AuthIPadLayoutUITests.swift`

**Interfaces:** no API changes. `DialogView.swift` is used across the app, so change only what is listed.

- [ ] **Step 1: Write the failing UI test** `testBirthdayPickerFitsItsContent`: in landscape on Sign up, tap `auth.field.birthday`; `auth.birthdayDoneButton` is hittable and at most 420.5pt wide. Tapping it closes the sheet.
- [ ] **Step 2: Run it on iPad.** Expected: fails on width. If it already passes, keep it as a regression test and check the sheet's empty space by screenshot.
- [ ] **Step 3: Implement**
  - Birthday sheet: add `.presentationSizing(.fitted)`. When the field's `horizontalSizeClass` is `.regular`, give the sheet content an ideal width of 360pt and 24pt bottom padding. Keep the 340pt detent for iPhone.
  - `DialogView`: cap the white box at 420pt. Keep its 40pt side padding.
  - `FullScreenLoading`: a fixed 100×100pt box in place of `UIScreen.main.bounds.width / 4`.
- [ ] **Step 4: Run the iPad test.** Expected: passes.
- [ ] **Step 5: Check by screenshot** on iPhone and iPad: the birthday sheet, the loading box, and the error dialog. For the dialog, use a SwiftUI preview or a failed login with a made-up `example.com` address.
- [ ] **Step 6: Commit** `fix: size auth dialogs and the birthday picker for ipad`

---

### Task 5: Full verification

- [ ] **Step 1: Run the full unit suite on iPhone**

```bash
xcodebuild test -scheme Wishie -destination "$PHONE" -only-testing:WishieTests 2>&1 | tail -30
```

- [ ] **Step 2: Run the three auth UI suites**: `AuthFormScreensUITests` and `LoginOrSignUpScreenUITests` on iPhone, and `AuthIPadLayoutUITests` on iPad. Expected: all pass.
- [ ] **Step 3: Compare iPhone** "before" and "after" screenshots of all five screens. Expected: no visible difference.
- [ ] **Step 4: Screenshot all five screens on iPad mini, 11-inch and 13-inch, in both orientations.** Check against the spec's diagrams, and check that the fan's text is sharp at 300pt. Remember that 13-inch portrait is `split`.
- [ ] **Step 5: Check by hand** on iPad:
  - The splash lands on the logo in portrait and in landscape.
  - Drag a resizable window across 600pt and 1000pt with text in a field: the text stays.
  - Open Sign up in landscape with the on-screen keyboard and focus Phone: the field stays visible.
  - In a resizable window, the window controls do not cover the back button. If they do, add `.containerCornerOffset(.leading, sizeToFit: true)` to the back strip's content behind `if #available(iOS 26.0, *)`, and repeat Step 2.
- [ ] **Step 6: Check `git status`**: no change to `project.pbxproj`, `build-output.log` or `GoogleService-Info.plist`.
- [ ] **Step 7: Open a PR into `develop`** with before and after screenshots, only once the user asks for it.
