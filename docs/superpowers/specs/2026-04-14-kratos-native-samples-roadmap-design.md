# Kratos native mobile samples — roadmap design

**Date:** 2026-04-14
**Status:** Design approved; ready for implementation planning (milestone 1)
**Scope:** Roadmap covering four milestones with milestone 1 specified in depth.

## Goal

Produce reference Swift (iOS) and Kotlin (Android) sample apps plus MDX
documentation that fully covers native integrations with Ory Kratos
self-service flows. Every doc code block is backed by compilable sample
code; every sample flow is backed by an integration test or a manual
test checklist.

## Audience

Mix of: (a) mobile developers new to Ory, (b) developers familiar with
OAuth/OIDC evaluating Ory, (c) existing Ory customers adding native
apps. Per-page balance: short concept preamble, then code-forward
reference material. Matches the existing style of
`06_passkeys-mobile.mdx`.

## Non-goals

- Production-ready starter template (UI is deliberately bare).
- Cross-platform frameworks (Flutter, React Native — covered elsewhere).
- Navigation libraries, DI frameworks, design systems, localization,
  analytics, crash reporting, feature flags, retry/backoff layers.
- Passkeys (already covered by `06_passkeys-mobile.mdx`).
- Shared cross-platform code between iOS and Android.

## Roadmap

Each milestone ships as: sample code change + MDX section(s) +
tests (automated where feasible, manual checklist otherwise). No stacked
scope — each milestone merges independently.

| # | Milestone | Platforms | Tests |
|---|-----------|-----------|-------|
| 1 | Basic login / register / settings (password) incl. session storage + AAL bump | iOS + Android | Automated auth-layer + one UI smoke per platform |
| 2 | Google native social sign-in + Jsonnet data mapping + account linking | iOS + Android | Manual checklist |
| 3 | Apple native social sign-in | iOS (Android: pointer to web redirect only) | Manual checklist |
| 4 | Verification + recovery (code strategy) | iOS + Android | Automated |

Session token exchange and keystore storage are folded into milestone 1
where the pattern first appears.

## Documentation shape

Hybrid layout:

- **Thin platform landing pages** under `docs/getting-started/`
  (`swift-ios.mdx`, `kotlin-android.mdx`) — concepts, setup, links into
  flow pages. Mirrors `35_react-native.mdx`.
- **Per-flow pages** under `docs/native/` with iOS/Android tabs
  side-by-side. Mirrors `06_passkeys-mobile.mdx`.

`docs/native/` is a transitional location; a future docs-repo PR will
place pages under the appropriate existing sections (`docs/kratos/...`).

## Sample app shape

One app per platform. Each flow has its own screen (SwiftUI / Compose)
that is pure demo scaffolding, plus a UI-free auth client class that
contains the interesting code. Doc `CodeFromRemote` blocks reference the
auth client and the UI DSL renderer — never the screen layer.

### Directory layout

```
kratos-native-apps/
├── CLAUDE.md, README.md, .env.example
├── ios/SampleApp/
│   ├── SampleApp.xcodeproj
│   ├── SampleApp/
│   │   ├── App.swift, ContentView.swift               # scaffolding
│   │   ├── Screens/                                   # one per flow
│   │   │   ├── LoginView.swift, RegisterView.swift, SettingsView.swift
│   │   │   ├── GoogleSignInView.swift, AppleSignInView.swift
│   │   │   └── VerificationView.swift
│   │   ├── Flows/                                     # UI-free; docs reference these
│   │   │   ├── OryClient.swift
│   │   │   ├── LoginClient.swift, RegisterClient.swift, SettingsClient.swift
│   │   │   ├── GoogleSignInClient.swift, AppleSignInClient.swift
│   │   │   └── VerificationClient.swift
│   │   ├── UI/UINodeRenderer.swift                    # group-aware DSL renderer
│   │   ├── Session/KeychainSession.swift
│   │   └── Secrets.swift.generated
│   ├── SampleAppTests/                                # XCTest auth-layer tests
│   └── SampleAppUITests/                              # one XCUITest smoke
├── android/SampleApp/
│   ├── app/src/main/java/com/ory/sample/
│   │   ├── MainActivity.kt
│   │   ├── screens/
│   │   ├── flows/
│   │   ├── ui/UiNodeRenderer.kt
│   │   └── session/KeystoreSession.kt
│   ├── app/src/androidTest/                           # auth-layer + Espresso smoke
│   └── local.properties.example
├── docs/
│   ├── getting-started/
│   │   ├── swift-ios.mdx
│   │   └── kotlin-android.mdx
│   └── native/
│       ├── login.mdx, registration.mdx, settings.mdx
│       ├── social-google.mdx, social-apple.mdx
│       └── verification.mdx
└── scripts/
    ├── bootstrap-dev-project.sh
    ├── generate-secrets.sh
    └── sync-docs.sh
```

### UI DSL renderer

Group-aware renderer (option B from brainstorming). Handles:

- `input` nodes (text/password/hidden/submit) dispatched by
  `attributes.type`.
- `a` nodes rendered as links.
- `csrf_token` hidden nodes collected into submit payload, not rendered.
- Disabled nodes rendered read-only.
- Validation messages rendered inline below each field.
- Other node types logged and skipped.

Takes `[UiNode]` + a group filter (e.g., `.password`, `.profile`).
Emits a submit callback with the collected field map. Screens own the
callback wiring to the auth clients.

This keeps the renderer swappable for a future deeper UI framework
(mobile equivalent of Ory Elements) without rewriting flow logic.

### Session storage

- **iOS `KeychainSession`:** Keychain, service = bundle id,
  accessibility = `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
- **Android `KeystoreSession`:** `EncryptedSharedPreferences` with
  `MasterKey` (AES256_GCM).
- Both expose a small `SessionStore` protocol/interface the auth
  clients depend on; tests inject an in-memory implementation.

## Identity schema

Project-wide schema: default email/password + `first_name` +
`last_name` traits. Provisioned by `bootstrap-dev-project.sh` from
`scripts/identity-schema.json`. Gives milestone 1 registration something
meaningful to render via the `profile` group, and gives milestone 2's
Jsonnet mapping real work to do.

## Milestone 1 (in depth)

### Auth layer contract

Three classes, each ~50–100 LOC, zero UI imports.

**`LoginClient`**
- `init()` → `LoginFlow` via `createNativeLoginFlow`.
- `submit(identifier, password)` → `Session` or structured `FlowError`
  (carrying updated flow for re-rendering with validation messages).

**`RegisterClient`**
- `init()` → `RegistrationFlow` via `createNativeRegistrationFlow`.
- `submit(traits, password)` → `Session` or `FlowError`.

**`SettingsClient`**
- `init(sessionToken)` → `SettingsFlow`.
- `submitPasswordChange(password)`, `submitTraitUpdate(traits)`.
- Handles AAL bump: on 403, surfaces a typed error carrying the
  required AAL; the screen re-authenticates via `LoginClient` and
  retries. Full loop demonstrated in code.

Errors: expected validation failures are values (not thrown); exceptions
are reserved for network/unexpected errors.

### Tests

- `LoginClientTests`, `RegisterClientTests`, `SettingsClientTests` —
  hit the real Ory Network dev project. Each test creates and deletes
  a throwaway identity via the admin API (key from
  `ORY_WORKSPACE_API_KEY` in `.env`).
- `UINodeRendererTests` — pure unit tests against fixture flow JSON.
  Assert group filtering and node → widget mapping.
- **One UI smoke test per platform** (XCUITest / Espresso): launch
  app, password login, assert signed-in screen appears.

### MDX pages

- `docs/native/login.mdx`, `registration.mdx`, `settings.mdx` — iOS
  and Android tabs, step-by-step `CodeFromRemote` blocks.
- `docs/getting-started/swift-ios.mdx`,
  `docs/getting-started/kotlin-android.mdx` — thin landing pages.

## Milestone 2 (Google social sign-in — outline)

### iOS `GoogleSignInClient`

Six-step sequence, each a named function referenced by `CodeFromRemote`:

1. Create native registration/login flow via SDK.
2. Generate raw `nonce = UUID()`, compute `sha256(nonce)` hex.
3. `GIDSignIn.signIn(..., nonce: sha256(nonce))`. Google issues an
   `id_token` whose `nonce` claim is `sha256(rawUUID)`.
4. Submit to Kratos with `method=oidc`, `provider=<kratos provider id>`,
   `id_token=<jwt>`, **`id_token_nonce = sha256(nonce)`** — the exact
   value Google saw, not the raw UUID.
5. Branch on response: session (success), flow-with-nodes (missing
   required trait — render those nodes and submit), error.
6. Persist token via `KeychainSession`.

### Android `GoogleSignInClient`

Same sequence using `androidx.credentials.CredentialManager` +
`GetGoogleIdOption`. Nonce handling identical. Submit path identical.

### Docs (`docs/native/social-google.mdx`)

1. Provider setup in Ory + GCP, explicit about `client_id` vs
   `additional_id_token_audiences`.
2. Flow overview diagram (contrast with web redirect flow).
3. iOS/Android tabs with step-by-step code.
4. **Jsonnet data mapping** — working example mapping `sub → external_id`,
   `email → email`, `given_name → first_name`, `family_name → last_name`.
   Before/after claims→traits, file format, where it plugs in, and the
   two most common failure modes (missing required trait, shape
   mismatch).
5. **Common traps** (callouts from CLAUDE.md):
   - Nonce hash inconsistency (raw vs sha256 mismatch).
   - Wrong provider id (submitting to web config with iOS token).
   - Bundle id as audience (doesn't work).
   - First-time registration with missing traits surfaces as
     flow-with-nodes, not an error.
6. **Account linking** — link Google to an existing password identity
   from settings.

### Tests

Manual test checklist at `docs/native/social-google-manual-test.md`.
Covers: fresh-install registration with new Google account, sign-out +
re-login, account linking from settings, missing-trait recovery path.

## Milestone 3 (Apple social sign-in — outline)

- `AppleSignInClient.swift` using `AuthenticationServices` +
  `ASAuthorizationAppleIDProvider`. Same six-step pattern; nonce
  handling identical to Google.
- **Apple specifics:** name returned only on first authorization (app
  persists on first callback; Jsonnet mapper cannot rely on name being
  present), private relay email addresses, "Hide My Email", revocation
  behavior.
- Android: pointer to web redirect OIDC only; no sample code.
- Manual test checklist only (no paid Apple developer account). Steps
  that require a paid account are called out as such.

## Milestone 4 (Verification + recovery — outline)

- `VerificationClient` and `RecoveryClient` using `code` strategy.
- Two-step state machine: `choose_method` → `sent_email_or_sms` →
  submit code.
- **Call out the "email field accepts phone" trap** when the schema has
  SMS enabled — the node name is historical.
- Automated integration tests — delivery mechanism (admin API vs.
  mailhog-style fixture) decided at implementation time based on what
  the dev project supports.
- Settings-AAL re-auth from milestone 1 is referenced, not duplicated.

## Cross-cutting

### `scripts/bootstrap-dev-project.sh`

Idempotent. Uses Ory CLI to: create (or reuse) a dev project, install
the extended identity schema, enable `oidc`/`password`/`code`/`profile`
methods, register the Google provider with Jsonnet mapper. Apple
provider registration is documented but not automated (paid account
required). Emits `.env` lines to stdout.

### `scripts/generate-secrets.sh`

Reads `.env`; writes `Secrets.swift.generated` and `local.properties`.
Invoked from Xcode build phase and Gradle `preBuild`. Both outputs are
gitignored.

### `scripts/sync-docs.sh`

Takes `--docs-repo <path>`. Copies `docs/` MDX into the Ory docs repo
layout and rewrites `CodeFromRemote` URLs to pinned GitHub raw URLs.
Dry-run by default; `--write` applies.

### CI (GitHub Actions)

- `ios.yml` — macOS runner; `xcodebuild build` + `xcodebuild test`
  (auth-layer + UI smoke). Secrets from GitHub Actions secrets.
- `android.yml` — Ubuntu runner; `./gradlew build test`. Espresso smoke
  on `main` only (emulator runtime cost).
- `docs.yml` — validates every `CodeFromRemote` URL in `docs/` resolves
  to a real file + line range in this repo.

### SDK pinning

Exact pins (`.exact(...)` / `strictly("x.y.z")`) for both platforms.
Renovate config opens a PR on each new release; CI runs integration
tests against the new version; humans review before merging. Makes
every bump a visible trip-wire for doc drift.

### Secret hygiene

`.env`, generated secret files, Xcode/Gradle build artifacts all
gitignored. Pre-commit `scripts/check-no-secrets.sh` greps staged files
for common secret patterns.

## Open items deferred to implementation planning

- Exact Ory Swift/Kotlin SDK versions (pinned at milestone-1 PR time).
- Verification email delivery mechanism for milestone 4 tests.
- Whether `bootstrap-dev-project.sh` uses `ory patch` or raw Cloud
  Console API calls for provider configuration (Ory CLI coverage may
  vary).
