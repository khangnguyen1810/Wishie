# Auth and Profile Calls Through APIRoute

Status: draft 2026-12-17. Not started; to be picked up as its own `refactor:` PR.

## Context

The app has two networking stacks:

| | `APIService` + `APIRoute` (Alamofire) | `APIClient` + `Endpoint` (URLSession) |
|---|---|---|
| Used by | `WishlistService`, `GiftSuggestionService` and the rest | `AuthenticateService` only |
| Paths | Cases of the `APIRoute` enum | Strings written inline, e.g. `.post("/auth/login", …)` |
| Token and 401 refresh | `WishieRequestInterceptor` | `APIClient.executeWithRefresh` |

CLAUDE.md says every endpoint is an `APIRoute` case called from a Service.
`AuthenticateService` breaks that rule with 11 inline paths
(`Wishie/Services/AuthenticateService.swift`), and `APIClient` writes one more
for its own token refresh (`Wishie/Networking/APIClient.swift`):

| Call | In `APIRoute` today |
|---|---|
| `POST /auth/signup` | `.signup`, unused |
| `POST /auth/login` | `.login`, unused |
| `POST /auth/refresh` (APIClient's refresher) | `.refresh`, used by the interceptor |
| `GET /profiles/{id}` | `.getProfile`, used by `WishlistService` |
| `POST /auth/google` | missing |
| `POST /auth/reset-password` | missing |
| `POST /auth/logout` | missing |
| `GET /profiles/me` | missing |
| `PATCH /profiles/me` | missing |
| `PATCH /profiles/me/interests` | missing |
| `POST /profiles/me/avatar` (multipart) | missing |

Problems this causes:

- Login, signup, refresh and get-profile are defined twice and can drift apart.
- Two pieces of code attach tokens and refresh on 401. Both go through
  `SessionStore`, so they agree today, but every auth fix has to be made twice.
- New auth endpoints have no obvious home.

The Share extension and the widget make no API calls, so `AuthenticateService`
is the only caller to move.

## Goal

Every REST call goes through `APIService` and an `APIRoute` case.
`APIClient` and `Endpoint` are deleted. The behaviour users see stays the same.

## Approaches considered

1. **Move `AuthenticateService` onto `APIService` and delete `APIClient`
   (chosen).** This leaves one stack, one refresh path and one place for routes,
   which is what CLAUDE.md asks for.
2. **Keep `APIClient` but build each `Endpoint` from an `APIRoute`.** This
   removes the inline strings with less test churn, but two stacks and two
   refresh paths remain.
3. **Leave it as it is.** It works today, but the duplication stays.

## Design

### `APIRoute`

- Add `loginWithGoogle(code:platform:firstName:lastName:)`,
  `resetPassword(email:)`, `logout(accessToken:)`, `getMyProfile`,
  `updateMyProfile(UpdateProfileRequest)`, `updateMyInterests([String])` and
  `uploadAvatar(imageData:fileName:)`.
- Reuse `.login`, `.signup`, `.refresh` and `.getProfile`. Check that their
  bodies match what `AuthenticateService` sends today. `.signup` must send
  `dateOfBirth` as a day string via `WishieDateFormatting.dayString`, as now.
- `requiresAuth`: `false` for login, signup, refresh, Google and reset-password.
  `false` for logout too, which carries the token in its body so a logout can
  still reach the server after the session has gone. `true` for every
  `/profiles/*` route.
- `uploadAvatar` is multipart. Its field is `file`, its file name is
  `<userId>.jpg` and its MIME type is `image/jpeg`. It joins the existing
  multipart branch in `multipartFormData` and in `asURLRequest()`.
- Move the request bodies, which are local `Encodable` structs inside
  `AuthenticateService` today, into `Models/APIRequest.swift` as `Sendable`
  models.

### `APIService`

- Add `sendNoContent(_ route: APIRoute) async throws` to `APIServiceProtocol`
  for logout, which ignores the response body. Errors map the same way as in
  `send`.
- Timeouts are already the same in both stacks (20s), so logout's blocking
  overlay behaves as before.

### `AuthenticateService`

- Change `init(apiClient: APIClientProtocol = APIClient(), …)` to
  `init(apiService: APIServiceProtocol = APIService(), …)`.
- Each method calls its `APIRoute` case. Nothing else changes: the session is
  still saved after login, signup and Google, and logout still swallows the
  network error before `sessionStore.signOut()`.

### Delete

- `Networking/APIClient.swift` and `Networking/Endpoint.swift`.
- `WishieTests/APIClientTests.swift`, `EndpointTests.swift` and
  `StubAPIClient.swift`, once the cases they cover are tested on the
  `APIService` side.

## Behaviour to keep (check each one)

- A 401 on an auth-required route refreshes once and retries once. Only a
  rejected refresh token (400/401/403) clears the session; offline and 5xx keep
  it. This is the interceptor's existing behaviour and should already match
  `APIClient`.
- `getUserInfo()` throws `WishieError.sessionExpired` when the refresh is
  rejected, so `AuthViewModel.checkToken()` and `getUserInfo()` still log out.
- Offline at launch stays `WishieError.transport` and does not log out. See
  `LaunchSessionRefreshTests`.
- The debug cURL log still hides the `Authorization` header.

## Testing

- TDD. Write the `APIRouteTests` cases (method, path, body, auth header,
  multipart) for each new route before adding it.
- Rewrite `AuthenticateServiceTests` (12 tests) on `StubAPIService`, keeping
  every assertion.
- Port `LaunchSessionRefreshTests` (3 tests) to `APIService` with
  `MockURLProtocol`.
- Move any `APIClientTests` case with no `APIService` equivalent before
  deleting the file. For example, an expired JWT is refreshed before the
  request goes out.
- Run the full `WishieTests` suite, since this change is cross-cutting.
  Manually check email login, Google login, sign-up, logout, editing the
  profile, the avatar upload and the interests save.

## Rollout

Branch `refactor/auth-service-api-route` from `develop` into one PR. No server
change is needed, because the paths and bodies stay the same.
