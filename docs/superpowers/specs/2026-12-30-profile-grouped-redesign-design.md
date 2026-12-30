# Profile screen: "Tidy groups" (option C)

Status: approved on 2026-12-30 (option C).
Screen: the stacked layout (iPhone, iPad portrait) in `Screens/Profile/ProfileView.swift`.
Mockups (4 options): https://claude.ai/artifact/QJkzhmFivsghA6UP2hVN2S

## Goal

Today every row looks the same, so nothing shows that Interests and Archived can be tapped. "Archived wishlists"
always reads "-", and Log out is the loudest thing on screen. Group the rows by purpose, make the tappable ones look
tappable, and quiet Log out.

Out of scope: Edit profile, Interests and Archived screens, the iPad split layout (except the Log out confirmation),
new API calls, options A, B and D.

## Approaches

| Option | Trade-off |
|---|---|
| A. Birthday gift tag | More character, but long names and emails are hard to fit on a tilted card. |
| B. Moodboard tiles | Closest to Home, but new entries are hard to add. |
| **C. Tidy groups (chosen)** | Easiest to read and extend. Least showy. |
| D. Party stage | Most festive, but the decoration takes space from the content. |

## Layout

`obScreenBg` background, 20pt side insets, content capped at `ProfileLayout.contentMaxWidth`, everything in one `ScrollView`, Log out included.

1. **Back**: `CircleIconButton`, "Back". Replaces `TopAppBar`; the "Profile" title and pencil go away.
2. **Header**: `ProfileAvatar` at 76pt, name (Baloo 2 ExtraBold 28, `obInk`, up to 2 lines), email (Nunito 14,
   `darkGrey`, one line, truncated in the middle), and an "Edit" capsule (`obInk` fill, white text).
3. **Error**, only when `userInfoError` is set: Nunito 15 in `obError`. Replaces pink, which is too pale to read.
4. **About you**: Date of birth, Phone. Plain rows, no chevron. An empty phone or an unset birthday shows "-".
5. **Your wishes**: two buttons with a chevron and a second line.
   - Interests: "Reading, Photography, Traveling +1".
   - Archived wishlists: "Lists you have put away". No count, since the profile doesn't load one.
6. **Log out**: a white card with `obError` text.

Cards are white with a 22pt radius. Rows are at least 60pt high (72pt with a second line), with an icon on a small
tinted square and a thin divider between rows.

## Behaviour

- **Edit**, **Interests**, **Archived**: open the same routes as today.
- **Log out**: asks first, with the existing dialog: "Log out?" / "You can sign back in any time.", Cancel and OK.
  The iPad sidebar on this screen asks too, since both share the action.
- **Interests line**: the first three names in catalog order, then "+N" for the rest. With none picked:
  "Pick some to get better gift ideas". Ids the catalog no longer has are left out, count included.
- **Accessibility**: real buttons with 44pt targets, icons hidden from VoiceOver, section titles marked as headings,
  fonts that scale with Dynamic Type. The header stacks vertically from the xxLarge text size, and
  the plain rows at accessibility sizes.

- **Unset birthday**: Edit shows "Not set" and leaves it out of the request until the user picks one, so saving
  another field never stores today as the birthday.
- **Failed profile load**: Interests shows "-" instead of the invitation, since picking again would replace the saved
  ones.

## Code

- New `ProfileStackedView.swift` with the layout above and a `#Preview`. It takes the user, the error text and
  closures; `ProfileView` keeps navigation, dialogs and the split layout.
- `ProfileLayout.interestsSummary(for:in:)` builds the Interests line.
- Icons are SF Symbols, as on Home. Colours come from the asset catalog and existing palettes.

## Testing

- Unit tests for `interestsSummary`: none, one, three, four or more, and retired ids. Written first.
- Build, then check on iPhone and iPad portrait: long name and email, no photo, error text, largest text size,
  and rotation to the split layout with a pushed screen.
