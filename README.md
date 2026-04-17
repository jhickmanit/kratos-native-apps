# Ory Kratos native mobile samples

Reference Swift (iOS) and Kotlin (Android) apps demonstrating how to
integrate Ory Kratos self-service flows into native mobile apps. These
samples back the native-mobile pages in the
[Ory documentation](https://www.ory.com/docs).

## What's in here

| Path | What it is |
|---|---|
| `ios/SampleApp/` | Swift + SwiftUI sample app. Xcode project. |
| `android/SampleApp/` | Kotlin + Jetpack Compose sample app. Gradle project. |
| `docs/` | MDX source for the `swift-ios` and `kotlin-android` integration pages. Synced into [ory/docs](https://github.com/ory/docs) when ready. |
| `scripts/` | Helpers for provisioning a dev project and syncing docs. |

## Flows covered

- Basic login (password)
- Basic registration (password)
- Basic settings (password change, trait update, AAL bump)
- Social sign-in with native SDKs (Google, Apple)
- Session token exchange for native flows
- Session storage in platform keystores (iOS Keychain, Android Keystore)

Passkeys on mobile are covered in
[Ory's existing passkey mobile guide](https://www.ory.com/docs/kratos/passwordless/passkeys-mobile)
and are not duplicated here.

## Getting started

### Prerequisites

- An Ory Network project (free tier is fine). The `scripts/bootstrap-dev-project.sh`
  helper will provision one if you have the Ory CLI installed.
- **iOS**: Xcode 15 or newer, a real device or simulator, and — for social
  sign-in — a Google OAuth iOS client id.
- **Android**: Android Studio Hedgehog or newer, Android SDK 34+, and —
  for social sign-in — a Google Identity Services client id.

### Configure

1. Copy `.env.example` to `.env` and fill in the values you have so far
   (only `ORY_SDK_URL` is needed for the password flows).
2. Run `./scripts/bootstrap-dev-project.sh` once to provision an Ory dev
   project (or reuse an existing `ORY_PROJECT_ID`). Copy the printed
   `ORY_SDK_URL` and `ORY_PROJECT_ID` into `.env`.
3. Run `./scripts/generate-secrets.sh` — this writes
   `ios/SampleApp/SampleApp/Secrets.swift.generated` and
   `android/SampleApp/local.properties`. Both files are gitignored. The
   iOS Xcode build phase and Gradle config also call this script
   automatically, so a fresh checkout works after step 2.
4. Generate the Xcode project: `cd ios/SampleApp && xcodegen generate`.

### Run

- iOS: open `ios/SampleApp/SampleApp.xcodeproj` in Xcode and press Run.
- Android: open `android/SampleApp` in Android Studio and press Run.

## How the samples and docs stay in sync

Every code block in the MDX docs under `docs/` is backed by real source in
`ios/` or `android/`, referenced via `CodeFromRemote`. That means:

- If a sample stops compiling, the docs are broken — and CI fails.
- If we want to add a new code snippet to the docs, we add it to the
  sample app first, get it compiling and tested, then reference it.
- No inline doc code that isn't also in a source file.

`scripts/sync-docs.sh` is used to mirror `docs/` into the Ory docs repo
tree layout when a page is ready for a docs PR.

## Testing the flows

Each platform has an integration-test target that runs the flows against
the dev project configured in `.env`. These are not unit tests with mocks
— they exercise the real API end-to-end. Run them whenever you bump a
sample or the pinned SDK version.

- iOS: `xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleAppTests`
- Android: `./gradlew :app:connectedAndroidTest`

## What this repo is not

- Not a production-ready starter template. The UI is deliberately bare.
- Not a cross-platform framework. Flutter and React Native are covered in
  separate docs.
- Not an Ory-supported SDK. It uses the official generated SDKs; the code
  here is glue and documentation, not a library.

## Contributing

Conventions live in [`CLAUDE.md`](./CLAUDE.md). Short version:

- Conventional Commits.
- Samples first, docs second — a doc change without a backing sample is
  rejected in review.
- Integration tests required for any new flow.

## Related repos

- [ory/kratos](https://github.com/ory/kratos) — the server we integrate with.
- [ory/sdk](https://github.com/ory/sdk) — generated Swift and Kotlin clients.
- [ory/docs](https://github.com/ory/docs) — where MDX pages from `docs/` eventually land.

## License

Apache 2.0.
