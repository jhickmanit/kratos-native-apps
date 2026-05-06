# Contributing

Thanks for your interest in improving the Ory Kratos native mobile samples.

## Conventions

The full set of repo conventions and architectural decisions lives in
[`CLAUDE.md`](./CLAUDE.md). The short version:

- **Conventional Commits.** `feat(ios): ...`, `feat(android): ...`,
  `docs(native): ...`, `fix(scripts): ...`, `ci(android): ...`, etc.
- **Samples first, docs second.** Every code block in a `docs/*.mdx`
  page must be backed by compilable code in `ios/` or `android/` and
  referenced via `CodeFromRemote`. PRs that add doc snippets without a
  backing sample are rejected.
- **Integration tests required for any new flow.** Tests run against the
  real Ory Network dev project — no mocks for HTTP.
- **Minimal sample apps.** One screen per flow, no navigation libraries,
  no design system. The audience copies the auth code, not the UI.
- **No third-party auth dependencies** beyond what a production app
  would realistically use:
  - iOS: `GoogleSignIn`, `AuthenticationServices`, `LocalAuthentication`
  - Android: `androidx.credentials`, Google Identity Services
- **Session tokens in platform keystores** — iOS Keychain, Android
  EncryptedSharedPreferences. The `Session/` modules show the canonical
  pattern.

## Pull request flow

1. Branch from `main` (e.g. `feat/ios-verification`).
2. Implementation + tests + MDX update in the same PR.
3. CI (iOS + Android + docs) must pass.
4. One reviewer approval, squash-or-merge per the project's setting at
   the time.

## Adding a new flow

The standard sequence (mirrors what was done for login, registration,
settings, Google sign-in, Apple sign-in):

1. Read the relevant Kratos source under
   `~/Code/ory/cloud/kratos/kratos-oss/selfservice/strategy/<name>/`
   to lock down the wire format.
2. Add models if needed under `Flows/Models/` (iOS) or
   `flows/models/` (Android).
3. Write the flow client with a wire-format unit test using
   `RecordingOryClient` + a live integration test against the real Ory
   project.
4. Wire the flow into the appropriate Compose / SwiftUI screen via the
   group-aware `UINodeRenderer`.
5. Add a `docs/native/<flow>.mdx` page with iOS and Android tabs using
   `CodeFromRemote`.
6. Add a manual-test checklist if the flow involves a third-party
   provider chooser (Google, Apple) that's hard to drive from a UI test.
7. Update CI workflow secrets if the flow needs new credentials.

## Setup help

See [`README.md`](./README.md) for the developer-onboarding flow:
copy `.env`, run `bootstrap-dev-project.sh`, run `generate-secrets.sh`,
open in Xcode / Android Studio.

Provider-specific setup steps:
- Google: [`scripts/setup-google-provider.md`](./scripts/setup-google-provider.md)
- Apple: [`scripts/setup-apple-provider.md`](./scripts/setup-apple-provider.md)

## Reporting bugs

Open an issue on this repo or on [ory/kratos](https://github.com/ory/kratos)
if the bug is in the Kratos server.
