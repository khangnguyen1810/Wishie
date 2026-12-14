# Auth Screens on iPad: Adaptive Layout

Status: approved 2026-12-14.

## Context

The app runs natively on iPad in all four orientations, but the auth screens
were only designed for a portrait iPhone (see
`2026-10-01-login-signup-wishlist-fan-design.md` and
`2026-10-05-auth-screens-yellow-stage-design.md`). Nothing in them reacts to
the window width.

On an 11-inch iPad in portrait, the landing screen shows:

- The Login button is about 770pt wide, because `WishieButton` fills its
  container.
- The logo, headline and copy sit against the left edge, while the fan and the
  Sign up link are centred.
- The fan stops at its 240pt card width and looks small in the yellow stage.
- Large empty areas separate the fan, the copy and the buttons.

From the code, the form screens have the same problem: fields and buttons run
the full width, and on Create password and Reset password the pinned button
sits at the bottom of the screen, far from its only field. Landscape is worse,
because the stage takes a large share of a short screen.

## Goal

The auth screens look designed for iPad in both orientations, and the iPhone
screens do not change.

Success means:

- No field, button or paragraph is wider than 420pt on iPad.
- A landscape iPad shows the illustration and the form side by side.
- Rotating or resizing never loses typed text, focus or the current screen.
- On iPhone, the screens look and behave as they do today.

## Scope

In scope: `LoginOrSignUpScreen` (landing), `LoginView` and `SignUpView`.
`PasswordSignUpView` and `ForgotPasswordView` share `AuthScaffold`, so they get
the new layout too.

Out of scope:

- Welcome, onboarding, Interests and every screen after login.
- Copy, validation, navigation order, `AuthViewModel` and API calls.
- iPhone landscape (the iPhone app is portrait only) and dark mode.

## Approaches considered

| Approach | Trade-off |
|----------|-----------|
| A. Cap the width and centre one column everywhere | Smallest change. Landscape still stacks the stage above the form, so Sign up needs a lot of scrolling and the sides stay empty. |
| **B. Two panes when wide, one centred column otherwise (chosen)** | Uses landscape well and keeps the illustration visible. Needs a layout mode and a change to where the navigation stack sits. |
| C. Show the form as a sheet over the landing | Feels native, but changes the navigation flow, and the sheet competes with the keyboard in landscape. |

B is the direction shown in the "Login (two-pane)" frame of the
[iPad layout canvas](https://claude.ai/artifact/5YjonEWmhg9rKKNtxyTEyp).

## Layout modes

The mode depends only on the width of the window.

| Mode | Window width | Typical case |
|------|--------------|--------------|
| `phone` | under 600pt | iPhone, narrow iPad windows |
| `column` | 600 to 999pt | iPad portrait (744 to 834pt) |
| `split` | 1000pt and up | iPad landscape (1024pt and up) |

Why width and not orientation or size class: an iPad window can be any size,
and `horizontalSizeClass` is `regular` in both iPad orientations. Height is left
out on purpose, because the keyboard changes it and could switch the layout
while someone is typing.

One consequence: a 12.9 or 13-inch iPad is 1024 to 1032pt wide in portrait, so
it uses `split` there as well. Each pane is then about 512pt, which still fits
the 420pt column.

### `phone`

Exactly today's layout, including the pinned footers.

### `column`

```
Landing                          Login / Sign up
┌──────────────────────────┐     ┌──────────────────────────┐
│▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒│     │▒(←)▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒│
│▒▒▒▒▒▒▒  fan, up to ▒▒▒▒▒▒│     │▒▒▒▒▒Welcome back.▒▒▒▒┌───│
│▒▒▒▒▒▒▒  300pt card ▒▒▒▒▒▒│     │▒▒▒▒▒Log in to see…▒▒▒│car│
│▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒│     ╰──────────────────────────╯
╰──────────────────────────╯     │     Email                │
│     (w) Wishie           │     │     [______________]     │
│     Make a list.         │     │     Password             │
│     Share one link.      │     │     [______________]     │
│     Friends reserve…     │     │          Forgot password?│
│     [     Login      ]   │     │     [    Log in    ]     │
│     No account? Sign up  │     │     [   G  Google  ]     │
└──────────────────────────┘     └──────────────────────────┘
       420pt, centred                   420pt, centred
```

- The yellow stage still spans the full width, with its 44pt bottom corners.
- On the landing, the stage is about half the window height, with the fan
  centred in it. The copy and the buttons form one 420pt group, centred in the
  space below. The gap between copy and buttons is 32pt.
- On the form screens, the title and subtitle line up with the left edge of the
  420pt column. The decorative card stays in the bottom-right corner at its
  current size.
- The back button stays at the top left of the window.

### `split`

```
┌────────────────────────────┬────────────────────────────┐
│▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒╮ (←)                        │
│▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒│     Welcome back.          │
│▒▒▒▒▒▒▒ fan, up to ▒▒▒▒▒▒▒▒▒│     Log in to see…         │
│▒▒▒▒▒▒▒ 300pt card ▒▒▒▒▒▒▒▒▒│     Email                  │
│▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒│     [________________]     │
│▒▒▒▒▒▒▒▒Make a list.▒▒▒▒▒▒▒▒│     Password               │
│▒▒▒▒▒▒▒Share one link.▒▒▒▒▒▒│     [________________]     │
│▒▒▒▒▒▒Friends reserve…▒▒▒▒▒▒│     [     Log in     ]     │
│▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒▒╯     [    G Google    ]     │
└────────────────────────────┴────────────────────────────┘
        brand pane, 50%              form pane, 50%
```

- **Brand pane**: `lightYellow`, 44pt rounded corners on its right side, running
  to the top, bottom and left screen edges. It holds the fan, the "Make a list.
  Share one link." headline and the "Friends reserve a gift…" line, centred. It
  stays in place while the form pane moves between screens.
- **Form pane**: `obScreenBg`, one 420pt column, centred horizontally. It is
  centred vertically when it fits and scrolls when it does not.
- **Landing in the form pane**: logo and "Wishie", then Login and the Sign up
  link. The headline and copy are not repeated, because the brand pane shows
  them.
- **Form screens in the form pane**: no yellow stage and no decorative card.
  The title and subtitle sit at the top of the column. The back strip is cream
  instead of yellow, and the white back button gets the same outline as the
  Google button (`obInk` at 14%, 1.5pt) so it stands out from the cream.

## Rules for `column` and `split`

- **Footer**: on Create password and Reset password, the button follows the
  field in the column instead of being pinned to the bottom.
- **Type and control sizes**: same as iPhone. Only widths and positions change.
- **Keyboard**: the brand pane does not move or resize when the keyboard opens.
  Vertical centring uses the pane height without the keyboard, so the form does
  not jump. The existing scroll-to-field behaviour keeps the focused field
  visible.
- **Entrance**: the brand pane uses the same fade and scale as today's stage.
  The splash still collapses into the logo, which sits in the form pane in
  `split`.

## Components

| File | Change |
|------|--------|
| `Screens/Auth/AuthLayout.swift` | New. The mode enum, a pure `mode(for width:)` function, the 600 and 1000 thresholds, the 420 column width, and an environment value for the current mode (default `phone`). |
| `Screens/Auth/AuthBrandPane.swift` | New. The yellow pane used in `split`, with a `#Preview`. |
| `Screens/Auth/LoginOrSignUpScreen.swift` | Measures the window, sets the mode, places the brand pane beside the navigation stack, and lays out the landing per mode. |
| `Screens/Auth/AuthScaffold.swift` | Reads the mode to choose the stage, column width, back strip and footer position. |
| `Screens/Auth/WishlistFanView.swift` | The maximum card width becomes a parameter. The default stays 240, and iPad passes 300. |
| `CustomView/WishieBirthdayField.swift` | The date picker sheet fits its content on iPad, because detents do not apply to centred iPad sheets. |
| `CustomView/DialogView.swift` | The dialog is at most 420pt wide. The loading box is a fixed 100pt square instead of a quarter of the screen width. |

`LoginView`, `SignUpView`, `PasswordSignUpView` and `ForgotPasswordView` should
not need changes.

`DialogView.swift` is shared with the rest of the app. The dialog cap does not
affect iPhone. The loading box changes by at most about 10pt on iPhone, where a
quarter of the screen is 94 to 110pt, and is much smaller on iPad, where it is
about 300pt in landscape today.

### Keeping state across rotation

`LoginOrSignUpScreen` must keep **one** `NavigationStack` for all modes:

```swift
HStack(spacing: 0) {
    if mode == .split {
        AuthBrandPane()
    }
    NavigationStack(path: $path) { … }
}
```

Two separate stacks in an `if/else` would give the stack a new identity on
rotation and drop the pushed screen and everything typed. The same applies in
`AuthScaffold`: the mode may add or remove the stage and change modifier values,
but `content()` must stay at one place in the view tree.

## Calls made while writing (approved)

These were settled while writing the spec and approved with it:

1. A 13-inch iPad uses two panes in portrait too.
2. In `split`, the landing is also two-pane, and the brand pane stays still
   while the form pane navigates. The canvas only showed Login.
3. Dialogs and the loading overlay cover the form pane only. The brand pane has
   no controls, so nothing is left tappable behind them.
4. The column is 420pt in both modes, matching the canvas, rather than wider in
   portrait.

## Accessibility

- At accessibility text sizes, the name fields still stack and the form scrolls.
  In the brand pane, the fan shrinks before the text is cut off.
- VoiceOver reads the brand pane copy first, then the form. The fan stays
  hidden from VoiceOver.
- Existing accessibility identifiers do not change.
- The back button stays at least 44pt and must not sit under the iPadOS window
  controls when the app runs in a resizable window.

## Testing

**Unit tests** (written first):

- `AuthLayoutTests`: 402, 599, 600, 834, 999, 1000 and 1194pt map to the right
  mode, and a width of 0 maps to `phone`.
- `WishlistFanLayoutTests`: existing cases pass unchanged; a new case covers a
  300pt maximum.

**UI tests** on an 11-inch iPad simulator, skipped on iPhone:

- In landscape, the Log in button is at most 420pt wide and sits in the right
  half of the window.
- Type an email on Login, rotate, and the same screen and text are still there.
- In both orientations, the Continue button on Sign up can be reached.

**Existing tests**: `AuthFormScreensUITests` and `LoginOrSignUpScreenUITests`
pass on iPhone without edits.

**Manual check with screenshots**, for the landing, Login, Sign up, Create
password and Reset password:

- iPhone 17 Pro, compared with today's screens.
- iPad mini, 11-inch and 13-inch, in both orientations.
- A resizable iPad window dragged across both thresholds with text in a field.
- Landscape with the on-screen keyboard open on the last Sign up field.
- The splash landing on the logo in each mode.
- The fan at 300pt, checking that its text stays sharp when scaled up.
- The error dialog, loading box and birthday picker.
