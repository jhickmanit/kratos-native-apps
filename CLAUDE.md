# Ory Kratos native samples

Sample Swift (iOS) and Kotlin (Android) apps that back the native-mobile
integration docs in [ory/docs](https://github.com/ory/docs). The samples and
the MDX pages they're referenced from live side by side so that every code
block on a doc page is backed by code that actually compiles and runs.

Platforms in scope: **native Swift (iOS)** and **native Kotlin (Android)**.
Flutter, React Native, and cross-platform JS frameworks are deliberately
out of scope — they're covered elsewhere in the Ory docs.

## Context to load when working in this repo

This repo does not vendor Kratos source or the docs tree. When working
locally, start Claude Code with read access to both:

```
claude --add-dir ~/Code/ory/cloud --add-dir ~/Code/ory/docs
```

Then treat the paths below as authoritative references.

### Kratos source — `~/Code/ory/cloud/kratos/kratos-oss`

The canonical source of truth for API shapes, flow states, and strategy
behavior. When in doubt, read the code, not a doc page.

- `spec/api.json` — OpenAPI spec. Use for request/response field names,
  types, and required fields.
- `selfservice/strategy/oidc/strategy.go` — OIDC strategy. Read
  `ProcessIDToken` for the rules on `id_token` + `id_token_nonce` — the
  nonce in the submitted `id_token_nonce` must match the `nonce` claim in
  the JWT byte-for-byte.
- `selfservice/strategy/oidc/strategy_registration.go` — registration
  submit path for native id_token flows.
- `selfservice/strategy/code/strategy_verification.go` — verification-code
  flow state machine. Read `Verify` for the state guard at the top.
- `selfservice/flow/*/handler.go` — flow lifecycle (init, update, fetch).
- `identity/handler.go` and `identity/handler_import.go` — admin-API
  identity management including passkey import (v26.2.4+).
- `test/e2e/` — reference flow sequences. The verification and OIDC tests
  here are the closest thing to a runnable spec for native flows.

### Docs repo — `~/Code/ory/docs`

The destination repo for the MDX files authored here. Match its
conventions exactly.

- `docs/kratos/passwordless/06_passkeys-mobile.mdx` — the gold-standard
  template. iOS/Android tabs, real code, explicit Base64URL handling,
  realistic error paths. New native pages should match its quality bar.
- `docs/getting-started/integrate-auth/35_react-native.mdx` — the
  platform-landing-page layout. Follow this structure for
  `swift-ios.mdx` and `kotlin-android.mdx`.
- `docusaurus.config.ts` — sidebar configuration. New pages need to be
  registered here.
- `code-examples/` — where referenced source files live once merged into
  `ory/docs`. Our `CodeFromRemote` blocks will point into this tree after
  the docs PR lands; while iterating, they point into this repo.

### Kratos SDKs

Do not hand-roll HTTP calls. Use the generated SDKs so the sample code
matches what a customer would realistically write.

- Swift: `github.com/ory/sdk` publishes a Swift client. Pin the version.
- Kotlin: `github.com/ory/sdk` publishes a Kotlin client. Pin the version.

Bump the pinned SDK version whenever Kratos ships a relevant change;
that's a natural trip-wire for catching regressions early.

## Conventions this repo follows

- **Every doc code block must be backed by compilable code** in `ios/` or
  `android/` and referenced via `CodeFromRemote`. No inline snippets that
  aren't also in a source file.
- **Sample apps are minimal.** One screen per flow, no navigation
  libraries, no design system. The audience wants to copy the auth code,
  not the UI.
- **Integration tests hit a real Ory Network dev project** (see
  `scripts/bootstrap-dev-project.sh`). No mocks. If a flow requires a
  courier or OIDC provider, we wire it up against real endpoints.
- **No third-party auth dependencies** beyond what a production app would
  realistically use:
  - Swift: `GoogleSignIn`, `AuthenticationServices`, `LocalAuthentication`
  - Kotlin: `androidx.credentials`, Google Identity Services
- **Session tokens are stored in platform keystores** — iOS Keychain,
  Android Keystore. The `Session/` module shows the canonical pattern.
- **Commit messages** follow Conventional Commits.
  - `feat(ios): add google native social sign-in sample`
  - `docs(swift): draft swift-ios.mdx sections 1-3`

## Working order

The samples are built in the order of highest customer-impact first, not
in a-to-z flow order:

1. Google native social sign-in (iOS) — densest single flow, validates the
   whole pipeline (flow init, nonce hashing, provider selection, id_token
   submit, session token exchange, Keychain storage).
2. Google native social sign-in (Android) — mirror of step 1.
3. Basic login / registration / settings on both platforms.
4. Apple native social sign-in (iOS).
5. Passkeys (if not already covered by the existing
   `06_passkeys-mobile.mdx`).

Each milestone is a landed sample app change + a corresponding MDX section
+ an integration test. Don't stack scope.

## Anti-patterns we've already hit

These are failure modes seen on real customer support threads. The samples
should demonstrate the correct pattern and the docs should call out the
trap explicitly.

- **Nonce hash inconsistency.** Swift customers pass `nonce.sha256` to
  `GIDSignIn.signIn` (so the JWT's `nonce` claim is `sha256(uuid)`), then
  submit the raw UUID as `id_token_nonce`. Kratos compares literally and
  returns a 502 (should be 400 — separate Kratos bug). The submitted
  `id_token_nonce` must be the exact value Google saw.
- **Wrong provider id.** Submitting to a "web" Google provider config
  with a token issued for the iOS OAuth client ID. Either the iOS client
  must be the provider's `client_id`, or it must be in the provider's
  `additional_id_token_audiences`.
- **Bundle ID as audience.** Google iOS SDK issues tokens with
  `aud = <iOS OAuth client id>`, never the bundle id. Adding the bundle
  id to `additional_id_token_audiences` does nothing but looks like it
  should.
- **Treating verification "email" field as literally email.** When the
  identity schema has SMS enabled, the `email` node in verification
  accepts phone numbers — the field name is historical.
