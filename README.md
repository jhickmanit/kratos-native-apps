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

- **Login** (password + identifier-first) — [docs/native/login.mdx](./docs/native/login.mdx)
- **Registration** (password) — [docs/native/registration.mdx](./docs/native/registration.mdx)
- **Settings** (password change, profile update, AAL bump, OIDC link/unlink) — [docs/native/settings.mdx](./docs/native/settings.mdx)
- **Social sign-in with Google** (native SDKs: GoogleSignIn-iOS on Apple, Credential Manager on Android) + Jsonnet claim mapping + account linking — [docs/native/social-google.mdx](./docs/native/social-google.mdx)
- **Social sign-in with Apple** (`AuthenticationServices` on iOS native; Custom Tabs web-redirect on Android since Apple ships no native Android SDK) — [docs/native/social-apple.mdx](./docs/native/social-apple.mdx)
- **Session token exchange** for native flows
- **Session storage** in platform keystores (iOS Keychain, Android EncryptedSharedPreferences)

Passkeys on mobile are covered in
[Ory's existing passkey mobile guide](https://www.ory.com/docs/kratos/passwordless/passkeys-mobile)
and are not duplicated here.

## Getting started

### Prerequisites

- An Ory Network project (free tier is fine). `scripts/bootstrap-dev-project.sh`
  provisions one if you have the [Ory CLI](https://www.ory.sh/docs/guides/cli/installation) installed.
- **iOS**: Xcode 15 or newer (Swift 6.1 toolchain), `xcodegen` (`brew install xcodegen`).
- **Android**: Android Studio Ladybug or newer, Android SDK 34+, an emulator or device with Google Play services for social sign-in tests.
- **Optional, for social sign-in**: GCP OAuth clients (iOS + Web for Google; Apple Service ID + Apple developer account for Apple sign-in). Per-flow setup is documented in `scripts/setup-google-provider.md` and `scripts/setup-apple-provider.md`.

### Configure

1. **Copy and fill `.env`:**
   ```bash
   cp .env.example .env
   ```
   At minimum, `ORY_SDK_URL` and `ORY_PROJECT_API_KEY` are needed for the password flows. Social-sign-in fields can stay empty until you set up those providers.

2. **Provision (or reuse) an Ory project:**
   ```bash
   ./scripts/bootstrap-dev-project.sh
   ```
   First run creates a new project and prints `ORY_SDK_URL` + `ORY_PROJECT_ID` for you to paste into `.env`. Subsequent runs are idempotent and reuse the existing project.

3. **Generate per-platform secrets (also regenerates the Xcode project):**
   ```bash
   ./scripts/generate-secrets.sh
   ```
   Writes `ios/SampleApp/SampleApp/Secrets.swift` and `android/SampleApp/local.properties` from `.env`, then runs `xcodegen generate` so iOS picks up any new build settings (e.g. URL scheme for Google sign-in). Both generated files are gitignored. Re-run this script any time `.env` changes.

### Run

- **iOS**: `open ios/SampleApp/SampleApp.xcodeproj` in Xcode → Cmd-R.
- **Android**: open `android/SampleApp` in Android Studio → Run.

## How the samples and docs stay in sync

Every code block in the MDX docs under `docs/` is backed by real source in
`ios/` or `android/`, referenced via `CodeFromRemote`. That means:

- If a sample stops compiling, the docs break — and CI fails.
- If we want to add a new code snippet to the docs, we add it to the
  sample app first, get it compiling and tested, then reference it.
- No inline doc code that isn't also in a source file.

The `docs/` tree is the staging area; an eventual PR to [ory/docs](https://github.com/ory/docs) will lift the per-flow MDX pages into their proper sidebar locations.

## Testing the flows

Each platform has integration tests that run flows against the real Ory project
configured in `.env`. These are not unit tests with mocks — they exercise the
HTTP API end-to-end. Run them whenever you bump a sample or change a flow.

- **iOS** (build-for-testing + test-without-building works around an iOS 26.4 destination quirk):
  ```bash
  cd ios/SampleApp
  UDID=$(xcrun simctl list devices available | grep -E 'iPhone 1[5-7]' | head -1 | grep -oE '[0-9A-F-]{36}')
  xcodebuild -project SampleApp.xcodeproj -scheme SampleApp -sdk iphonesimulator \
    -destination "platform=iOS Simulator,id=$UDID" build-for-testing
  XCTESTRUN=$(find ~/Library/Developer/Xcode/DerivedData/SampleApp-*/Build/Products \
    -name "SampleApp_iphonesimulator*-arm64.xctestrun" -not -name "*x86_64*" | head -1)
  xcodebuild -xctestrun "$XCTESTRUN" \
    -destination "platform=iOS Simulator,id=$UDID" \
    -only-testing:SampleAppTests test-without-building
  ```
- **Android** (requires a running emulator):
  ```bash
  cd android/SampleApp && ./gradlew :app:connectedDebugAndroidTest
  ```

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
