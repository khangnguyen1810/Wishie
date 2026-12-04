# CLAUDE.md

Guidance for Claude Code (and humans) working in this repo. Keep it short and current. If a rule here turns out wrong, fix this file in the same PR.

## 1. Project overview

**Wishie** is an iOS app for making and sharing wishlists. A user creates a list (name, due date, color theme, items with link/price/image), shares it by QR code or invite link, and friends join and **pick** items so nobody buys the same gift twice. It also has AI gift suggestions (Gemini) based on the owner's interests, age and country, plus archiving of old lists.

Audience: everyday consumers (birthdays, holidays). Light mode only, with a warm, playful look.

**Tech stack**
- **iOS app**: Swift (currently Swift 5 mode, moving to Swift 6), mostly SwiftUI with a few UIKit screens, MVVM, async/await. Deployment target **iOS 18.5**.
- **SPM dependencies**: Alamofire (networking), Firebase iOS SDK (Core/Auth/Firestore, legacy), GoogleSignIn, supabase-swift, SDWebImageSwiftUI, dotLottie.
- **Backend**: a separate NestJS server (repo `wishie-server`, not in this repo) on Cloud Run, base URL in `Wishie/Networking/APIConfig.swift`. It sits in front of Supabase (Postgres via Prisma, Auth, Storage). **The app talks to the REST API. It does not talk to the database directly.**
- **`functions/`**: legacy Firebase Cloud Function `suggestGifts` (TypeScript, Node 24, Gemini). The app now calls `POST /gift-suggestions` on the NestJS server instead. Keep this code only as a reference unless told otherwise.

## 2. Directory structure

```
Wishie/                    App target (Xcode synchronized folder: new files are picked up automatically)
  WishieApp.swift          Entry point: Firebase + Google Sign-In setup, root environment objects
  Coordinator/             RootNavigationCoordinator: app state (splash/welcome/auth/main) and NavigationStack path
  Screens/<Feature>/       One folder per feature: XxxView.swift + XxxViewModel.swift
                           (Auth, Home, CreateList, Detail, Qr, GiftSuggestions, Profile, Archived, ...)
  CustomView/              Reusable UI components (WishieButton, WishieTextField, DialogView, ...)
  Services/                Business logic behind protocols (WishlistService, AuthenticateService, GiftSuggestionService, ...)
  Networking/              Alamofire APIClient/APIService, APIRoute (all endpoints), auth (SessionStore actor,
                           AuthSession, WishieRequestInterceptor), WishieError
  Models/                  Codable models, request/response DTOs, Route (navigation destinations)
  Manager/                 Singletons: KeychainManager, LocationManager, SupabaseManager, UserProfileCache
  Utils/, Helper/          Extensions, metadata extractors (LinkPresentation/WebView), QR generator, PreferenceKeys
  Resources/               Assets.xcassets (colors + images), Fonts (Baloo 2, Nunito), .lottie files
  Constants/               WishieConstants
WishieTests/               Unit tests (Swift Testing) + shared mocks/stubs
WishieUITests/             XCUITests for the auth screens
functions/                 Legacy Firebase Cloud Function (see above)
docs/superpowers/specs/    Design specs per feature (read before redesigning a screen)
docs/superpowers/plans/    Implementation plans that go with the specs
docs/refactor/             Refactor backlogs (e.g. Swift 6 strict concurrency)
.claude/agents/            Project subagents (ios-senior-dev)
```

## 3. Common commands

```bash
# Open in Xcode (no workspace or CocoaPods; SPM resolves on open)
open Wishie.xcodeproj

# Build
xcodebuild build -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro'

# All unit tests
xcodebuild test -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WishieTests

# One suite (faster, use this while iterating)
xcodebuild test -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WishieTests/<SuiteName>

# UI tests
xcodebuild test -scheme Wishie -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -only-testing:WishieUITests

# Cloud Functions (legacy)
cd functions && npm install && npm run lint && npm test
```

Pipe long `xcodebuild` output through `| tail -50` or `grep -E "error|warning:|Test.*(passed|failed)"` to keep the output readable. There is no SwiftLint/SwiftFormat config. Match the surrounding style.

## 4. Coding conventions

**Architecture**
- MVVM. ViewModels are `@MainActor final class XxxViewModel: ObservableObject` with `@Published` state, owned by views through `@StateObject`. **Do not migrate to `@Observable`** unless asked.
- Inject dependencies through a protocol in `init` with a default value, e.g. `init(service: WishlistServiceProtocol = WishlistService())`, so tests can pass mocks.
- Views do not call the network. To add an endpoint: add a case to `APIRoute` (method, path, body), call it from a Service, and expose it to the ViewModel. Never call `URLSession`/`AF` directly from a ViewModel.
- Navigation goes through `RootNavigationCoordinator` and the `Route` enum.
- Services usually return `Result<T, WishieError>`. Map errors with `WishieError(error)` and show them in the UI. Don't swallow them.

**Swift style**
- Swift API Design Guidelines naming. Booleans read as assertions (`isLoading`, `hasJoined`).
- `let` over `var`, `private` by default, `final class`, value types for models.
- No `!`, `try!` or `as!` in production code except for true invariants, and add a comment saying why.
- Use `guard` early returns and small functions. No commented-out code and no leftover `print`. Use `Logger` (OSLog) for logging you want to keep.
- Comments explain *why*, not *what*. Code, identifiers and comments are in English.

**Concurrency (Swift 6 direction)**
- New and touched code must compile cleanly with `SWIFT_STRICT_CONCURRENCY = complete`. Use `Sendable` models, `@MainActor` UI types, and actors for shared mutable state (see `SessionStore`).
- Don't silence diagnostics with `@unchecked Sendable` / `nonisolated(unsafe)` / `@preconcurrency` without a comment explaining why it's safe.
- Use `async/await` and `.task {}` in SwiftUI. Bridge callback APIs with `withCheckedThrowingContinuation`. No new `DispatchQueue` code.

**UI and design language ("Warm Refined")**
- Colors only from the asset catalog: `obScreenBg` (background), `obInk` (text and primary buttons), `obError`, `lightYellow`, `wishiePink`, `darkGrey`, `lightGrey`, and per-list `GradientTheme` colors. **No hex literals and no system colors like `.yellow`.**
- Fonts: `Font.wishiesDisplay(...)` (Baloo 2) for headlines, `Font.wishies(...)` (Nunito) for everything else. **Never the system font.**
- Reuse or extend `CustomView/` components before building new ones. Load remote images with `WishieWebImage` / SDWebImageSwiftUI.
- Keep views small. Pull subviews out into `struct`s. Add a `#Preview` with mock data for new views.
- Accessibility: VoiceOver labels on icon-only buttons, hit targets of at least 44pt, layouts that work with large Dynamic Type.
- Don't add Liquid Glass or stock system styling. Gate APIs newer than iOS 18.5 behind `if #available` with a fallback.

**Testing**
- Use Swift Testing (`import Testing`, `@Test`, `#expect`, `#require`). Test files go in `WishieTests/` and are named `<Subject>Tests.swift`.
- TDD for logic (ViewModels, Services, Networking, parsing and mapping). For a bug fix, first write a test that reproduces it. Pure SwiftUI layout doesn't need tests.
- Reuse the existing doubles: `MockWishlistService`, `MockAuthenticateService`, `MockProductMetadataService`, `StubAPIClient`, `StubAPIService`, `MockURLProtocol`, `InMemoryKeychain`. **Tests never hit the real network, Firebase or Supabase.**

## 5. Workflow

- **Base branch: `develop`** (also the PR target). Don't commit directly to `develop`.
- Branch names: `feat/<kebab-name>`, `fix/<kebab-name>`, `refactor/<kebab-name>`, `docs/<kebab-name>`.
- Commits follow Conventional Commits: `feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`, with a short imperative summary in lowercase (e.g. `fix: home pull-to-refresh cancelled request and missing indicator`). Avoid vague messages like `update` or `big update`.
- Before you commit or open a PR: the build passes and the affected test suites pass (the full `WishieTests` for cross-cutting changes). Never say something builds or passes unless you ran it.
- PR: one focused change per PR into `develop`, with a short description of what changed, why, and how it was tested (screenshots for UI changes).
- Bigger features: write a spec in `docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md` and a plan in `docs/superpowers/plans/` first, then implement.
- **Claude: only commit or push when the user asks.**

## 6. Things to avoid / gotchas

- **Secrets**: never commit `.env`, certificates or new keys. Store tokens in the Keychain (`KeychainManager` / `SessionStore`), never in `UserDefaults`. `GoogleService-Info.plist` is gitignored but already tracked, so **don't commit changes to it**.
- `build-output.log` (about 3 MB) is tracked by mistake. Don't regenerate or commit it. Write build logs to a scratch location.
- **Don't edit `Wishie.xcodeproj/project.pbxproj` by hand** unless you have to. Folders are synchronized, so new `.swift` files under `Wishie/` and `WishieTests/` join their target automatically. Build to confirm.
- **Don't add new Firestore usage.** Firestore is legacy and is being removed: what's left is `WishlistService.observeUserWishlistIds`, the listener in `WishlistDetailViewController`, and the user-document bridge in `AuthenticateService`. New data access goes through the REST API.
- **Don't call Supabase directly** for data, auth or storage. The NestJS server proxies all of it. `SupabaseManager` is legacy.
- Don't change the `functions/` Gemini prompt expecting the app to change. The live prompt is in `wishie-server`.
- Don't run `-strict-concurrency=complete` from the command line. It also applies to SPM packages and FirebaseAuth fails to compile. Set it per target instead (see `docs/refactor/2026-11-27-swift6-strict-concurrency.md`).
- Don't flip `SWIFT_VERSION` to 6 as a side effect of other work. The migration is its own series of `refactor:` PRs.
- The asset catalog has known warnings (`forest` image set is missing files; `forest` and `purpleDream` have unassigned children). They're unrelated, so fix them separately.

## 7. Domain knowledge and context

**Terms**
- **Wishlist**: a list owned by one user, with `name`, `description`, `dueDate`, `colorTheme` (`GradientTheme`) and `isArchived`.
- **Member**: a user who joined someone else's wishlist (role `owner` or `member`). Members can **pick** items. Owners can't see who picked what.
- **Pick**: a member claims an item (`isPicked`, `pickedBy`) so others don't buy it too.
- **Most desired / Top pick**: items the owner flags with `isMostDesired`. Rules are in `MostDesiredRule`, and they show as `TopPickCard`.
- **Join code / invite code**: a short code shared via QR or link (`/wishlists/join/{code}`). `WishlistJoinPreview` shows the list before the user joins.
- **Archived**: lists past their purpose, hidden from Home and shown in `Archived/`.
- **Interests / hobbies**: categories chosen during onboarding (`HobbyCategory`). They feed gift suggestions together with age and country (from `LocationManager`).
- **Gift suggestions**: AI ideas from `POST /gift-suggestions` (Gemini on the server). The user can add them to a list as items.
- **Product metadata**: title, image and price pulled from a pasted product link (`LinkPresentation` first, `WKWebView` as fallback).
- **Coach marks**: the first-run Home tutorial overlay (`CoachMarkStep`, `HomeTutorialOverlayView`).

**Key architectural decisions**
- **NestJS server in front of Supabase** (instead of clients using Supabase directly with RLS): business logic and authorization live in application code in one place, shared with the planned web app, and no Supabase credentials ship in clients. See `docs/superpowers/specs/2026-07-25-nestjs-backend-migration-design.md`.
- **Firebase to REST migration is ongoing**: auth, wishlist list, creation, detail and items have already moved (specs from `2026-08-*`). Remaining Firestore code is temporary.
- **Auth**: email/password and Google Sign-In through the server, which returns Supabase JWTs. `SessionStore` (an actor) owns tokens and single-flight refresh. Both clients (`APIClient`, and `APIService` via `WishieRequestInterceptor`) get the token from `SessionStore.validSession`, which refreshes first when the JWT `exp` is within 60s, then retry once on 401. Only a rejected refresh token (400/401/403) clears the session; offline/5xx keeps it. `APIRoute` marks auth-required routes with the `X-Wishie-Requires-Auth` header.
- **Swift 6 strict concurrency** is the target. The backlog with about 120 warnings and the order to fix them is in `docs/refactor/2026-11-27-swift6-strict-concurrency.md`.
- **Design language** is deliberate (cream/yellow, sticker-style rotated cards, Lottie celebrations). Check the latest Home spec (`2026-11-26-home-moodboard-redesign-design.md`) before changing UI.

For any Swift/iOS task, the `ios-senior-dev` subagent (`.claude/agents/ios-senior-dev.md`) has more detailed guidance. This file wins if the two conflict.
