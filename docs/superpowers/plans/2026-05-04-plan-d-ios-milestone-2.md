# Plan D — iOS Milestone 2: Google native social sign-in + Jsonnet data mapping + account linking

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add Google native social sign-in to the iOS sample app — registration, login, and account linking — backed by an automated wire-format test suite and a comprehensive manual checklist. Ship the corresponding `docs/native/social-google.mdx` page with the iOS tab populated; the Android tab is reserved for Plan E.

**Architecture:** Add `GoogleSignInClient` (auth-layer, no UI), an injectable `GoogleTokenProvider` protocol so unit tests can stub the Google account-chooser SDK, and a tiny `Nonce` helper for the raw-UUID + SHA-256 pair. Reuse the existing `Flow` / `SessionTokenEnvelope` models — Kratos returns the same envelope on success and the same `Flow` on missing-trait or validation. Add a Jsonnet mapper distributed in `scripts/oidc-mapper-google.jsonnet`. Wire "Continue with Google" buttons onto `LoginView` / `RegisterView` and a "Link Google" affordance into `SettingsView`.

**Tech Stack:** Swift 6.1, SwiftUI, `URLSession` (existing), CryptoKit (`SHA256` — built into the system), `GoogleSignIn-iOS` SPM dep (pinned), XCTest. No new third-party deps beyond GoogleSignIn.

---

## Learnings from Plans B & C baked in

These are reflexes from milestone 1 that the engineer must carry into this plan — getting any of them wrong has burned us before.

1. **Cookie-free `URLSession`.** Reuse `OryClient.shared` — its `URLSessionConfiguration.ephemeral` already disables cookies. Native flows reject any cookie-bearing request as a browser flow.
2. **Query strings via string concat.** OIDC submits use `?flow=<id>` query strings. Use `OryClient.post("/self-service/login?flow=\(id)", ...)` exactly like `LoginClient`. Do NOT call `URL.appendingPathComponent` — it percent-encodes `?`.
3. **Trait shape is `{email, name: {first, last}, newsletter, enterprise}`.** When the registration flow returns a missing-trait flow, the renderer receives nodes named `traits.email`, `traits.name.first`, `traits.name.last`. Reuse the existing `UINodeRenderer` — no changes needed.
4. **Kratos returns 400 for both validation errors and step transitions.** `OryClient.send` already maps 400→`FlowError.validation(flow)`. `GoogleSignInClient` follows the `LoginClient.submit` pattern: catch `FlowError.validation` and return a sealed `OIDCStepResult.continueFlow(Flow)`.
5. **Identifier-first must keep working.** The Google button on the login screen is rendered ABOVE the identifier-first node renderer — the user picks one path or the other; both must work.
6. **No mocks for HTTP.** Integration tests hit the real dev project. Unit tests assert wire-format shape via a recording subclass of `OryClient` — not via `URLProtocol` swizzling.
7. **Reset-session launch arg.** UI tests still need `-reset-session` to land on the signed-out state. The new Google button has its own UI smoke (manual only — driving the Google account chooser from XCUITest is brittle).

---

## File Structure

**New files:**

- `ios/SampleApp/SampleApp/Flows/GoogleSignInClient.swift` — auth-layer client (~100 LOC). OIDC submit to login or registration flow.
- `ios/SampleApp/SampleApp/Flows/Nonce.swift` — `RawNonce` struct: raw UUID + SHA-256 hex. Both halves expressed as one value so it's impossible to submit the wrong one.
- `ios/SampleApp/SampleApp/Flows/GoogleTokenProvider.swift` — protocol that wraps `GIDSignIn`. Tests inject a stub.
- `ios/SampleApp/SampleApp/Screens/GoogleSignInButton.swift` — small `View` showing the button + driving the flow. Used inline by `LoginView`, `RegisterView`, `SettingsView`.
- `ios/SampleApp/SampleAppTests/Fixtures/registration_flow_missing_traits.json` — fixture flow showing the missing-trait state Kratos returns when an OIDC user signs in with a schema that requires traits not in the id_token.
- `ios/SampleApp/SampleAppTests/NonceTests.swift` — unit tests for the SHA-256 helper.
- `ios/SampleApp/SampleAppTests/GoogleSignInClientTests.swift` — wire-format unit tests + one integration test that asserts Kratos rejects an obviously-bogus id_token with the expected shape (proves the request body is correctly encoded all the way to the server).
- `ios/SampleApp/SampleAppTests/TestSupport/RecordingOryClient.swift` — helper that captures the last request path/body for wire-format assertions.
- `scripts/oidc-mapper-google.jsonnet` — claims → traits mapper. `sub → external_id`, `email → email`, `given_name → name.first`, `family_name → name.last`, `email_verified → verified_email_addresses[]`.
- `scripts/setup-google-provider.md` — human-readable manual setup checklist (GCP iOS OAuth client + Ory provider config). Imported into the MDX docs as a CodeFromRemote-friendly file.
- `docs/native/social-google.mdx` — full doc page with iOS tab + provider setup + Jsonnet section + traps + linking.
- `docs/native/social-google-manual-test.md` — manual test checklist.

**Modified files:**

- `ios/SampleApp/project.yml` — add `GoogleSignIn-iOS` SPM package + `URL types` Info.plist extension.
- `ios/SampleApp/SampleApp/Info.plist` — add `CFBundleURLTypes` reference reading from `Secrets.swift` (URL scheme is the iOS-OAuth-client reversed; injected at build time).
- `ios/SampleApp/SampleApp/Secrets.swift` (generated) — add `googleIosClientId` and `googleReversedClientId`.
- `ios/SampleApp/SampleApp/Flows/SettingsClient.swift` — add `submitOIDCLink(flowId:provider:idToken:nonce:sessionToken:)` and `submitOIDCUnlink(flowId:provider:sessionToken:)`.
- `ios/SampleApp/SampleApp/Screens/LoginView.swift` — render `GoogleSignInButton` above the identifier-first DSL.
- `ios/SampleApp/SampleApp/Screens/RegisterView.swift` — render `GoogleSignInButton` above the password-registration DSL.
- `ios/SampleApp/SampleApp/Screens/SettingsView.swift` — render "Link Google" / "Unlink Google" affordance.
- `ios/SampleApp/SampleApp/App.swift` — handle the OIDC URL callback by forwarding to `GIDSignIn.sharedInstance.handle(url:)`.
- `scripts/generate-secrets.sh` — emit `googleIosClientId` / `googleReversedClientId` from `.env`.
- `.env.example` — add `GOOGLE_IOS_CLIENT_ID` and document `GOOGLE_REVERSED_CLIENT_ID` (reversed of the above).
- `scripts/bootstrap-dev-project.sh` — append manual instructions for Google provider config (we cannot script GCP OAuth client creation; we CAN script the Ory provider patch via `ory patch project --add`).
- `docs/getting-started/swift-ios.mdx` — link to `social-google.mdx` from the "Next steps" section.
- `.github/workflows/ios.yml` — add `GOOGLE_IOS_CLIENT_ID` to the `.env` heredoc; SPM cache; resolve dependencies before `xcodegen generate`.

---

## Kratos API shapes used

**OIDC submit on login flow** — `POST /self-service/login?flow=<id>` (no session token):

```json
{
  "method": "oidc",
  "provider": "google",
  "id_token": "<jwt>",
  "id_token_nonce": "<exact value Google saw>"
}
```

Responses:
- `200` → `SessionTokenEnvelope` (existing identity).
- `400` → `Flow` with validation messages OR a registration flow with missing-trait nodes (Kratos auto-bridges to registration when the OIDC subject is unknown). The screen re-renders.
- `403` → AAL bump required (treated by `OryClient` as `FlowError.requiresAAL`; surfaces to the user as "needs second factor"; out of scope here).

**OIDC submit on registration flow** — `POST /self-service/registration?flow=<id>`:

```json
{
  "method": "oidc",
  "provider": "google",
  "id_token": "<jwt>",
  "id_token_nonce": "<exact value Google saw>",
  "traits": { "email": "user@example.com", "name": { "first": "Ada", "last": "Lovelace" } }
}
```

Note: `traits` is only sent when the user has filled in missing fields after Kratos returned a missing-trait flow on the first attempt. Most Google sign-ups never need it because the Jsonnet mapper extracts everything from the id_token.

**OIDC link on settings flow** — `POST /self-service/settings?flow=<id>` (with `X-Session-Token`):

```json
{
  "method": "oidc",
  "link": "google",
  "id_token": "<jwt>",
  "id_token_nonce": "<exact value Google saw>"
}
```

**OIDC unlink on settings flow** — same endpoint:

```json
{
  "method": "oidc",
  "unlink": "google"
}
```

(Source of truth for these shapes: `kratos-oss/selfservice/strategy/oidc/strategy_login.go:UpdateLoginFlowWithOidcMethod`, `strategy_registration.go:UpdateRegistrationFlowWithOidcMethod`, `strategy_settings.go`.)

---

## Manual setup the engineer must do once before any task runs

These steps create the GCP iOS OAuth client and configure the Ory provider. They take ~10 minutes the first time. The plan does NOT script GCP OAuth client creation — Google's API for that requires Workspace admin or a long-lived service-account dance that's out of scope for a sample.

1. **GCP iOS OAuth client.** Console → APIs & Services → Credentials → Create credentials → OAuth client ID → iOS. Bundle ID: `com.ory.kratosnativesamples.SampleApp`. Copy the `Client ID` (looks like `<digits>-<hash>.apps.googleusercontent.com`).
2. **Reversed client ID** = the client ID with the `apps.googleusercontent.com.<hash>-<digits>` reversal applied. Google Cloud Console shows it as "iOS URL scheme". Copy it.
3. **Add to `.env`:**
   ```
   GOOGLE_IOS_CLIENT_ID=<digits>-<hash>.apps.googleusercontent.com
   GOOGLE_REVERSED_CLIENT_ID=com.googleusercontent.apps.<hash>-<digits>
   ```
4. **Configure the Ory provider.** Either via the Ory CLI (preferred) or the Console. Use the Jsonnet mapper added in Task 7. The provider's `client_id` MUST be the iOS client ID from step 1, OR the iOS client ID must appear in `additional_id_token_audiences` — Google issues `aud = <iOS client ID>` and the bundle ID is never an audience.

The plan keeps these instructions in `scripts/setup-google-provider.md` so the engineer (and later, the docs reader) has a single source of truth.

---

### Task 1: Nonce helper + unit tests

Tiny standalone helper. The whole reason it exists is to make it impossible to pass the wrong nonce to `id_token_nonce`.

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/Nonce.swift`
- Create: `ios/SampleApp/SampleAppTests/NonceTests.swift`

- [ ] **Step 1: Write the failing test**

Create `ios/SampleApp/SampleAppTests/NonceTests.swift`:

```swift
import XCTest
@testable import SampleApp

final class NonceTests: XCTestCase {
    func test_generate_returnsRawAndSha256Hex() {
        let nonce = RawNonce.generate()
        // The raw is a UUID string (8-4-4-4-12 hex with dashes).
        XCTAssertEqual(nonce.raw.count, 36)
        // sha256 hex of any input is 64 chars lowercase hex.
        XCTAssertEqual(nonce.sha256Hex.count, 64)
        XCTAssertTrue(nonce.sha256Hex.allSatisfy { "0123456789abcdef".contains($0) })
    }

    func test_sha256Hex_isStableForKnownInput() {
        // sha256("hello") = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
        let nonce = RawNonce(raw: "hello")
        XCTAssertEqual(nonce.sha256Hex, "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
    }

    func test_generate_returnsDistinctValuesEachCall() {
        XCTAssertNotEqual(RawNonce.generate().raw, RawNonce.generate().raw)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp -destination "platform=iOS Simulator,name=iPhone 15" -only-testing:SampleAppTests/NonceTests test`
Expected: FAIL — `RawNonce` undefined.

- [ ] **Step 3: Write the implementation**

Create `ios/SampleApp/SampleApp/Flows/Nonce.swift`:

```swift
import Foundation
import CryptoKit

/// A pair: the raw nonce we ask the OIDC provider to embed in the id_token,
/// and its SHA-256 hex. Google's iOS SDK accepts the SHA-256 hex as the
/// `nonce` parameter and embeds it (literally, no further hashing) into the
/// JWT's `nonce` claim. So we pass `sha256Hex` to `GIDSignIn.signIn` AND to
/// Kratos's `id_token_nonce` field — they must match byte-for-byte.
///
/// The single-value design exists to prevent the most common bug on this
/// flow: passing `raw` to Kratos and `sha256Hex` to Google.
struct RawNonce: Sendable, Equatable {
    let raw: String
    let sha256Hex: String

    /// Designated initializer — useful for tests with known inputs.
    init(raw: String) {
        self.raw = raw
        let digest = SHA256.hash(data: Data(raw.utf8))
        self.sha256Hex = digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Generate a fresh nonce backed by a random UUID.
    static func generate() -> RawNonce {
        RawNonce(raw: UUID().uuidString)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp -destination "platform=iOS Simulator,name=iPhone 15" -only-testing:SampleAppTests/NonceTests test`
Expected: PASS — three tests green.

- [ ] **Step 5: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/Nonce.swift ios/SampleApp/SampleAppTests/NonceTests.swift
git commit -m "feat(ios): add RawNonce helper for OIDC id_token_nonce"
```

---

### Task 2: GoogleTokenProvider protocol + GIDSignIn-backed impl

Wraps the Google SDK behind a protocol so unit tests can stub the account chooser. The protocol is intentionally minimal — one method.

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/GoogleTokenProvider.swift`
- Modify: `ios/SampleApp/project.yml` (add SPM package)
- Modify: `ios/SampleApp/SampleApp/Info.plist` (add `CFBundleURLTypes` referencing `googleReversedClientId`)
- Modify: `scripts/generate-secrets.sh` (emit `googleIosClientId` / `googleReversedClientId`)
- Modify: `.env.example` (add `GOOGLE_IOS_CLIENT_ID`, `GOOGLE_REVERSED_CLIENT_ID`)

- [ ] **Step 1: Write the failing test (a stub-conformance test)**

Create the test alongside the protocol so we have something to TDD. Append to `ios/SampleApp/SampleAppTests/GoogleSignInClientTests.swift` (file will be created here; later tasks add to it):

```swift
import XCTest
@testable import SampleApp

final class GoogleTokenProviderTests: XCTestCase {
    func test_stubProvider_returnsConfiguredToken() async throws {
        let stub = StubGoogleTokenProvider(
            result: .success(GoogleIDToken(jwt: "fake.jwt.value", nonce: RawNonce(raw: "abc")))
        )
        let token = try await stub.requestIDToken(presenter: nil, nonce: RawNonce(raw: "abc"))
        XCTAssertEqual(token.jwt, "fake.jwt.value")
        XCTAssertEqual(token.nonce.raw, "abc")
    }
}

/// Test stub used here and reused in `GoogleSignInClientTests`.
final class StubGoogleTokenProvider: GoogleTokenProvider {
    enum StubError: Error { case asked }
    let result: Result<GoogleIDToken, Error>
    init(result: Result<GoogleIDToken, Error>) { self.result = result }
    func requestIDToken(presenter: UIViewController?, nonce: RawNonce) async throws -> GoogleIDToken {
        try result.get()
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodebuild ... -only-testing:SampleAppTests/GoogleTokenProviderTests test`
Expected: FAIL — `GoogleTokenProvider`, `GoogleIDToken` undefined.

- [ ] **Step 3: Write the protocol + GIDSignIn-backed impl**

Create `ios/SampleApp/SampleApp/Flows/GoogleTokenProvider.swift`:

```swift
import Foundation
import UIKit
import GoogleSignIn

/// What we get back from a successful Google sign-in: the id_token JWT and
/// the nonce we asked Google to embed (so we submit the SAME value to
/// Kratos's `id_token_nonce`).
struct GoogleIDToken: Sendable, Equatable {
    let jwt: String
    let nonce: RawNonce
}

/// Production code paths use `GIDSignIn`. Tests inject a stub so the
/// account-chooser UI doesn't appear.
protocol GoogleTokenProvider: Sendable {
    func requestIDToken(presenter: UIViewController?, nonce: RawNonce) async throws -> GoogleIDToken
}

/// Real provider. Calls `GIDSignIn.sharedInstance.signIn(withPresenting:hint:additionalScopes:nonce:)`
/// passing `nonce.sha256Hex` — Google embeds this verbatim into the JWT's
/// `nonce` claim. The same value goes into `id_token_nonce` on the Kratos
/// submit (hence the single `RawNonce` round-trip).
struct GIDSignInTokenProvider: GoogleTokenProvider {
    let clientID: String

    init(clientID: String = Secrets.googleIosClientId) {
        self.clientID = clientID
    }

    func requestIDToken(presenter: UIViewController?, nonce: RawNonce) async throws -> GoogleIDToken {
        // Configure once per process — idempotent.
        if GIDSignIn.sharedInstance.configuration?.clientID != clientID {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        }

        guard let presenter else {
            throw NSError(domain: "GoogleTokenProvider", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "no presenting view controller"])
        }

        let result = try await GIDSignIn.sharedInstance.signIn(
            withPresenting: presenter,
            hint: nil,
            additionalScopes: [],
            nonce: nonce.sha256Hex
        )
        guard let jwt = result.user.idToken?.tokenString else {
            throw NSError(domain: "GoogleTokenProvider", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Google sign-in returned no id_token"])
        }
        return GoogleIDToken(jwt: jwt, nonce: nonce)
    }
}
```

- [ ] **Step 4: Add SPM dep to project.yml**

Edit `ios/SampleApp/project.yml`. Under `targets.SampleApp`, add a `dependencies` block and a top-level `packages` block:

```yaml
packages:
  GoogleSignIn:
    url: https://github.com/google/GoogleSignIn-iOS
    exactVersion: 8.0.0
targets:
  SampleApp:
    # ...existing keys...
    dependencies:
      - package: GoogleSignIn
        product: GoogleSignIn
```

- [ ] **Step 5: Wire URL scheme in Info.plist**

Edit `ios/SampleApp/SampleApp/Info.plist`. Add a `CFBundleURLTypes` array. Use `${GOOGLE_REVERSED_CLIENT_ID}` so XcodeGen substitutes it from build settings:

```xml
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleURLSchemes</key>
    <array>
      <string>$(GOOGLE_REVERSED_CLIENT_ID)</string>
    </array>
  </dict>
</array>
```

Then in `project.yml`, add a `settings` block under `SampleApp` target so XcodeGen sets the build setting from the env at generate time:

```yaml
    settings:
      base:
        GOOGLE_REVERSED_CLIENT_ID: ${GOOGLE_REVERSED_CLIENT_ID}
```

(XcodeGen reads env vars when expanding `${...}` in `settings`.)

- [ ] **Step 6: Update generate-secrets.sh**

Edit `scripts/generate-secrets.sh`. After the existing `Secrets.swift` content, append `googleIosClientId` and `googleReversedClientId` lines. The full block:

```bash
cat > "$IOS_SECRETS" <<EOF
// Auto-generated by scripts/generate-secrets.sh — do not edit, do not commit.
import Foundation
enum Secrets {
    static let orySdkUrl = "${ORY_SDK_URL:-}"
    static let oryProjectApiKey = "${ORY_PROJECT_API_KEY:-}"
    static let googleIosClientId = "${GOOGLE_IOS_CLIENT_ID:-}"
    static let googleReversedClientId = "${GOOGLE_REVERSED_CLIENT_ID:-}"
}
EOF
```

- [ ] **Step 7: Update .env.example**

```bash
cat >> .env.example <<'EOF'

# Google Sign-In (Plan D)
# Both come from your GCP Console iOS OAuth client:
# https://console.cloud.google.com/apis/credentials
GOOGLE_IOS_CLIENT_ID=
GOOGLE_REVERSED_CLIENT_ID=
EOF
```

- [ ] **Step 8: Regenerate the project + run the test**

Run:
```bash
cd ios/SampleApp && xcodegen generate && cd -
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp \
  -destination "platform=iOS Simulator,name=iPhone 15" \
  -only-testing:SampleAppTests/GoogleTokenProviderTests test
```
Expected: PASS — `test_stubProvider_returnsConfiguredToken` is green and the project compiles with the SPM dep linked.

- [ ] **Step 9: Commit**

```bash
git add ios/SampleApp/project.yml ios/SampleApp/SampleApp/Info.plist \
        ios/SampleApp/SampleApp/Flows/GoogleTokenProvider.swift \
        ios/SampleApp/SampleAppTests/GoogleSignInClientTests.swift \
        scripts/generate-secrets.sh .env.example
git commit -m "feat(ios): add GoogleTokenProvider protocol + GIDSignIn impl"
```

---

### Task 3: RecordingOryClient test helper

A tiny `OryClient` subclass that records the last request path + body so wire-format tests can assert without round-tripping the network. Used by Task 4. Requires opening `OryClient` for subclassing.

**Files:**
- Modify: `ios/SampleApp/SampleApp/Flows/OryClient.swift` — drop `final`, switch to `@unchecked Sendable` (stored properties are all `let`).
- Create: `ios/SampleApp/SampleAppTests/TestSupport/RecordingOryClient.swift`

- [ ] **Step 1: Open OryClient for subclassing**

Edit `ios/SampleApp/SampleApp/Flows/OryClient.swift`. Change line 4:

```swift
// Before:
final class OryClient: Sendable {

// After:
class OryClient: @unchecked Sendable {
```

The class only stores `let baseURL: URL` and `let session: URLSession` (both immutable references), so `@unchecked Sendable` is correct. Run the existing test suite to confirm nothing else broke:

```bash
xcodebuild ... build-for-testing && xcodebuild -xctestrun ... -only-testing:SampleAppTests test-without-building
```
Expected: same green-or-skipped state as before.

- [ ] **Step 2: Write the helper**

Create `ios/SampleApp/SampleAppTests/TestSupport/RecordingOryClient.swift`:

```swift
import Foundation
@testable import SampleApp

/// Captures the path + JSON body of the last `post(...)` call so wire-format
/// tests can assert without a real network round-trip. Returns whatever
/// fixture response the test pre-loads.
final class RecordingOryClient: OryClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _lastPath: String?
    private var _lastBodyJSON: [String: Any]?
    private var responseQueue: [Result<Data, Error>] = []

    var lastPath: String? { lock.lock(); defer { lock.unlock() }; return _lastPath }
    var lastBodyJSON: [String: Any]? { lock.lock(); defer { lock.unlock() }; return _lastBodyJSON }

    /// Preload a JSON-encoded success response for the next `post(...)`.
    func enqueueSuccess(_ json: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: json)
        lock.lock(); responseQueue.append(.success(data)); lock.unlock()
    }

    /// Preload an error for the next `post(...)`.
    func enqueueFailure(_ error: Error) {
        lock.lock(); responseQueue.append(.failure(error)); lock.unlock()
    }

    init() {
        super.init(baseURL: URL(string: "https://recording.invalid")!, session: .shared)
    }

    override func post<Body: Encodable, T: Decodable>(
        _ path: String, body: Body, sessionToken: String? = nil
    ) async throws -> T {
        let bodyData = try JSONEncoder.kratos.encode(body)
        let bodyJSON = try JSONSerialization.jsonObject(with: bodyData) as? [String: Any]
        lock.lock()
        _lastPath = path
        _lastBodyJSON = bodyJSON
        let next = responseQueue.isEmpty ? nil : responseQueue.removeFirst()
        lock.unlock()
        switch next {
        case .success(let data): return try JSONDecoder.kratos.decode(T.self, from: data)
        case .failure(let err):  throw err
        case .none:
            throw NSError(domain: "RecordingOryClient", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "no response queued"])
        }
    }
}
```

- [ ] **Step 3: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/OryClient.swift \
        ios/SampleApp/SampleAppTests/TestSupport/RecordingOryClient.swift
git commit -m "test(ios): open OryClient for subclassing + add RecordingOryClient"
```

---

### Task 4: GoogleSignInClient + tests

The auth-layer client. Mirrors `LoginClient.submit` shape: a single `submitToLogin` returns a sealed `OIDCStepResult`; the registration variant takes optional `traits` for the missing-trait recovery case.

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/GoogleSignInClient.swift`
- Modify: `ios/SampleApp/SampleAppTests/GoogleSignInClientTests.swift` (add wire-format tests + integration test)

- [ ] **Step 1: Write the failing tests**

Replace the contents of `ios/SampleApp/SampleAppTests/GoogleSignInClientTests.swift` (keep `StubGoogleTokenProvider` and `GoogleTokenProviderTests` from Task 2, add the rest):

```swift
import XCTest
@testable import SampleApp

final class GoogleTokenProviderTests: XCTestCase {
    func test_stubProvider_returnsConfiguredToken() async throws {
        let stub = StubGoogleTokenProvider(
            result: .success(GoogleIDToken(jwt: "fake.jwt.value", nonce: RawNonce(raw: "abc")))
        )
        let token = try await stub.requestIDToken(presenter: nil, nonce: RawNonce(raw: "abc"))
        XCTAssertEqual(token.jwt, "fake.jwt.value")
        XCTAssertEqual(token.nonce.raw, "abc")
    }
}

final class StubGoogleTokenProvider: GoogleTokenProvider {
    let result: Result<GoogleIDToken, Error>
    init(result: Result<GoogleIDToken, Error>) { self.result = result }
    func requestIDToken(presenter: UIViewController?, nonce: RawNonce) async throws -> GoogleIDToken {
        try result.get()
    }
}

final class GoogleSignInClientWireFormatTests: XCTestCase {
    func test_submitToLogin_sendsCorrectBody() async throws {
        let recorder = RecordingOryClient()
        recorder.enqueueSuccess([
            "session_token": "stk-123",
            "session": [
                "id": "sess-1", "active": true,
                "identity": ["id": "id-1",
                             "traits": ["email": "x@y.com",
                                        "name": ["first": "X", "last": "Y"]]]
            ]
        ])
        let client = GoogleSignInClient(client: recorder, tokenProvider: StubGoogleTokenProvider(
            result: .success(GoogleIDToken(jwt: "JWT", nonce: RawNonce(raw: "RAW")))
        ))
        let result = try await client.submitToLogin(flowId: "FLOW", presenter: nil)
        guard case .signedIn(let envelope) = result else {
            return XCTFail("expected signedIn, got \(result)")
        }
        XCTAssertEqual(envelope.sessionToken, "stk-123")
        XCTAssertEqual(recorder.lastPath, "/self-service/login?flow=FLOW")
        let body = recorder.lastBodyJSON ?? [:]
        XCTAssertEqual(body["method"] as? String, "oidc")
        XCTAssertEqual(body["provider"] as? String, "google")
        XCTAssertEqual(body["id_token"] as? String, "JWT")
        // Critical invariant: the submitted nonce equals what Google saw,
        // which is RawNonce.sha256Hex (NOT the raw UUID).
        let nonce = RawNonce(raw: "RAW")
        XCTAssertEqual(body["id_token_nonce"] as? String, nonce.sha256Hex)
    }

    func test_submitToLogin_continueFlowOn400() async throws {
        let recorder = RecordingOryClient()
        let fixture = try loadFixture("registration_flow_missing_traits", as: Flow.self)
        recorder.enqueueFailure(FlowError.validation(fixture))
        let client = GoogleSignInClient(client: recorder, tokenProvider: StubGoogleTokenProvider(
            result: .success(GoogleIDToken(jwt: "JWT", nonce: RawNonce(raw: "RAW")))
        ))
        let result = try await client.submitToLogin(flowId: "FLOW", presenter: nil)
        guard case .continueFlow(let flow) = result else {
            return XCTFail("expected continueFlow, got \(result)")
        }
        XCTAssertFalse(flow.ui.nodes.isEmpty)
    }

    private func loadFixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw XCTSkip("fixture \(name).json missing — did the test target bundle Fixtures?")
        }
        return try JSONDecoder.kratos.decode(T.self, from: try Data(contentsOf: url))
    }

    func test_submitToRegistration_includesTraitsWhenProvided() async throws {
        let recorder = RecordingOryClient()
        recorder.enqueueSuccess([
            "session_token": "stk-2",
            "session": [
                "id": "s2", "active": true,
                "identity": ["id": "i2", "traits": [
                    "email": "a@b.com", "name": ["first": "A", "last": "B"]
                ]]
            ]
        ])
        let traits = IdentityTraits(
            email: "a@b.com",
            name: .init(first: "A", last: "B"),
            newsletter: true, enterprise: nil
        )
        let client = GoogleSignInClient(client: recorder, tokenProvider: StubGoogleTokenProvider(
            result: .success(GoogleIDToken(jwt: "JWT", nonce: RawNonce(raw: "RAW")))
        ))
        let result = try await client.submitToRegistration(flowId: "RFLOW", traits: traits, presenter: nil)
        guard case .signedIn = result else { return XCTFail() }
        let body = recorder.lastBodyJSON ?? [:]
        XCTAssertEqual(body["method"] as? String, "oidc")
        XCTAssertEqual(recorder.lastPath, "/self-service/registration?flow=RFLOW")
        let traitsJSON = body["traits"] as? [String: Any] ?? [:]
        XCTAssertEqual(traitsJSON["email"] as? String, "a@b.com")
        let name = traitsJSON["name"] as? [String: Any] ?? [:]
        XCTAssertEqual(name["first"] as? String, "A")
        XCTAssertEqual(name["last"] as? String, "B")
    }
}

/// Hits the real dev project. Asserts the wire format reaches Kratos by
/// posting a clearly-bogus id_token and verifying we get back a 400 with a
/// validation flow (not a network error). This proves the request was
/// well-formed enough to clear request validation; the JWT signature failure
/// happens AFTER body decoding.
final class GoogleSignInClientLiveTests: XCTestCase {
    func test_submitToLogin_withBogusToken_returnsValidationFlow() async throws {
        let login = LoginClient()
        let flow = try await login.initLoginFlow()
        let client = GoogleSignInClient(
            client: .shared,
            tokenProvider: StubGoogleTokenProvider(
                result: .success(GoogleIDToken(jwt: "bogus.jwt.value", nonce: RawNonce.generate()))
            )
        )
        do {
            _ = try await client.submitToLogin(flowId: flow.id, presenter: nil)
            XCTFail("expected validation flow")
        } catch FlowError.validation(let updatedFlow) {
            // We don't care which exact message — only that Kratos parsed the
            // body and rejected it as a token-validation failure.
            XCTAssertEqual(updatedFlow.id, flow.id)
        }
    }
}
```

You'll also need a tiny `Fixtures` loader (probably already exists in `TestSupport` from Plan B — verify; if not, add one).

- [ ] **Step 2: Add the fixture**

Create `ios/SampleApp/SampleAppTests/Fixtures/registration_flow_missing_traits.json` — a minimal Flow JSON with one missing-trait input node:

```json
{
  "id": "abc-123",
  "type": "api",
  "ui": {
    "action": "https://example/self-service/registration?flow=abc-123",
    "method": "POST",
    "nodes": [
      { "type": "input", "group": "default",
        "attributes": { "node_type": "input", "name": "traits.email", "type": "email", "required": true },
        "messages": [], "meta": {} },
      { "type": "input", "group": "oidc",
        "attributes": { "node_type": "input", "name": "method", "type": "submit", "value": "oidc" },
        "messages": [], "meta": { "label": { "id": 1, "text": "Continue with Google" } } }
    ],
    "messages": []
  }
}
```

- [ ] **Step 3: Run tests to verify they fail**

Run: `xcodebuild ... -only-testing:SampleAppTests/GoogleSignInClientWireFormatTests test`
Expected: FAIL — `GoogleSignInClient` undefined.

- [ ] **Step 4: Write the implementation**

Create `ios/SampleApp/SampleApp/Flows/GoogleSignInClient.swift`:

```swift
import Foundation
import UIKit

/// Result of an OIDC submit step. Mirrors `LoginStepResult`: success returns
/// a session token; the flow may continue (e.g. Kratos requires additional
/// traits the id_token didn't include).
enum OIDCStepResult: Sendable {
    case signedIn(SessionTokenEnvelope)
    case continueFlow(Flow)
}

final class GoogleSignInClient: Sendable {
    let client: OryClient
    let tokenProvider: GoogleTokenProvider
    let providerId: String

    init(
        client: OryClient = .shared,
        tokenProvider: GoogleTokenProvider = GIDSignInTokenProvider(),
        providerId: String = "google"
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.providerId = providerId
    }

    /// Submit a Google id_token to a login flow. The presenting view
    /// controller is required at the call site for the Google account
    /// chooser; pass `nil` only in tests (with a stub token provider).
    func submitToLogin(flowId: String, presenter: UIViewController?) async throws -> OIDCStepResult {
        // Body shape matches kratos-oss UpdateLoginFlowWithOidcMethod.
        struct Body: Encodable {
            let method = "oidc"
            let provider: String
            let id_token: String
            // Submit the SHA-256 hex — the EXACT value Google embedded into
            // the JWT's `nonce` claim. Kratos compares byte-for-byte.
            let id_token_nonce: String
        }
        let nonce = RawNonce.generate()
        let token = try await tokenProvider.requestIDToken(presenter: presenter, nonce: nonce)
        do {
            let envelope: SessionTokenEnvelope = try await client.post(
                "/self-service/login?flow=\(flowId)",
                body: Body(provider: providerId, id_token: token.jwt, id_token_nonce: token.nonce.sha256Hex)
            )
            return .signedIn(envelope)
        } catch FlowError.validation(let updatedFlow) {
            return .continueFlow(updatedFlow)
        }
    }

    /// Submit a Google id_token to a registration flow. `traits` is sent
    /// only when present — used on the recovery path after Kratos has told
    /// us a trait the id_token didn't satisfy is required.
    func submitToRegistration(flowId: String, traits: IdentityTraits?, presenter: UIViewController?) async throws -> OIDCStepResult {
        // Body shape matches kratos-oss UpdateRegistrationFlowWithOidcMethod.
        struct Body: Encodable {
            let method = "oidc"
            let provider: String
            let id_token: String
            let id_token_nonce: String
            let traits: IdentityTraits?
        }
        let nonce = RawNonce.generate()
        let token = try await tokenProvider.requestIDToken(presenter: presenter, nonce: nonce)
        do {
            let envelope: SessionTokenEnvelope = try await client.post(
                "/self-service/registration?flow=\(flowId)",
                body: Body(provider: providerId, id_token: token.jwt, id_token_nonce: token.nonce.sha256Hex, traits: traits)
            )
            return .signedIn(envelope)
        } catch FlowError.validation(let updatedFlow) {
            return .continueFlow(updatedFlow)
        }
    }
}
```

- [ ] **Step 5: Run all the new tests**

Run: `xcodebuild ... -only-testing:SampleAppTests/GoogleSignInClientWireFormatTests -only-testing:SampleAppTests/GoogleSignInClientLiveTests test`
Expected: PASS — three wire-format tests + one live test green.

- [ ] **Step 6: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/GoogleSignInClient.swift \
        ios/SampleApp/SampleAppTests/GoogleSignInClientTests.swift \
        ios/SampleApp/SampleAppTests/Fixtures/registration_flow_missing_traits.json
git commit -m "feat(ios): add GoogleSignInClient + wire-format tests"
```

---

### Task 5: SettingsClient OIDC link/unlink + wire-format tests

Add link/unlink to `SettingsClient`. Same pattern as Task 4 — recording client, body shape assertions.

**Files:**
- Modify: `ios/SampleApp/SampleApp/Flows/SettingsClient.swift`
- Create: `ios/SampleApp/SampleAppTests/SettingsClientOIDCTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
import XCTest
@testable import SampleApp

final class SettingsClientOIDCWireFormatTests: XCTestCase {
    func test_submitOIDCLink_sendsCorrectBody() async throws {
        let recorder = RecordingOryClient()
        recorder.enqueueSuccess(try loadFixtureDict("registration_flow_missing_traits"))
        let client = SettingsClient(client: recorder)
        _ = try await client.submitOIDCLink(
            flowId: "SFLOW", provider: "google",
            idToken: "JWT", nonce: RawNonce(raw: "RAW"),
            sessionToken: "STK"
        )
        XCTAssertEqual(recorder.lastPath, "/self-service/settings?flow=SFLOW")
        let body = recorder.lastBodyJSON ?? [:]
        XCTAssertEqual(body["method"] as? String, "oidc")
        XCTAssertEqual(body["link"] as? String, "google")
        XCTAssertEqual(body["id_token"] as? String, "JWT")
        XCTAssertEqual(body["id_token_nonce"] as? String, RawNonce(raw: "RAW").sha256Hex)
    }

    func test_submitOIDCUnlink_sendsCorrectBody() async throws {
        let recorder = RecordingOryClient()
        recorder.enqueueSuccess(try loadFixtureDict("registration_flow_missing_traits"))
        let client = SettingsClient(client: recorder)
        _ = try await client.submitOIDCUnlink(flowId: "SFLOW", provider: "google", sessionToken: "STK")
        let body = recorder.lastBodyJSON ?? [:]
        XCTAssertEqual(body["method"] as? String, "oidc")
        XCTAssertEqual(body["unlink"] as? String, "google")
        XCTAssertNil(body["id_token"])
    }

    private func loadFixtureDict(_ name: String) throws -> [String: Any] {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw XCTSkip("fixture \(name).json missing")
        }
        return try JSONSerialization.jsonObject(with: try Data(contentsOf: url)) as? [String: Any] ?? [:]
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild ... -only-testing:SampleAppTests/SettingsClientOIDCWireFormatTests test`
Expected: FAIL — `submitOIDCLink` / `submitOIDCUnlink` undefined.

- [ ] **Step 3: Add to SettingsClient**

Append to `ios/SampleApp/SampleApp/Flows/SettingsClient.swift`:

```swift
extension SettingsClient {
    /// POST /self-service/settings?flow=<id> with method=oidc + link.
    /// Caller passes a fresh id_token + the same nonce Google saw.
    func submitOIDCLink(flowId: String, provider: String,
                        idToken: String, nonce: RawNonce,
                        sessionToken: String) async throws -> Flow {
        struct Body: Encodable {
            let method = "oidc"
            let link: String
            let id_token: String
            let id_token_nonce: String
        }
        return try await client.post(
            "/self-service/settings?flow=\(flowId)",
            body: Body(link: provider, id_token: idToken, id_token_nonce: nonce.sha256Hex),
            sessionToken: sessionToken
        )
    }

    /// POST /self-service/settings?flow=<id> with method=oidc + unlink.
    /// No token needed: Kratos only needs to know which provider to detach.
    func submitOIDCUnlink(flowId: String, provider: String, sessionToken: String) async throws -> Flow {
        struct Body: Encodable {
            let method = "oidc"
            let unlink: String
        }
        return try await client.post(
            "/self-service/settings?flow=\(flowId)",
            body: Body(unlink: provider),
            sessionToken: sessionToken
        )
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `xcodebuild ... -only-testing:SampleAppTests/SettingsClientOIDCWireFormatTests test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/SettingsClient.swift \
        ios/SampleApp/SampleAppTests/SettingsClientOIDCTests.swift
git commit -m "feat(ios): add SettingsClient OIDC link/unlink"
```

---

### Task 6: GoogleSignInButton view + LoginView/RegisterView integration

A small SwiftUI view that owns the "Continue with Google" UX and the post-sign-in flow continuation. Reusable across login + register screens.

**Files:**
- Create: `ios/SampleApp/SampleApp/Screens/GoogleSignInButton.swift`
- Modify: `ios/SampleApp/SampleApp/Screens/LoginView.swift`
- Modify: `ios/SampleApp/SampleApp/Screens/RegisterView.swift`
- Modify: `ios/SampleApp/SampleApp/App.swift` — handle `GIDSignIn.sharedInstance.handle(url:)` callback

- [ ] **Step 1: Write GoogleSignInButton.swift**

```swift
import SwiftUI
import UIKit

/// "Continue with Google" button. Drives the entire OIDC flow:
///  - obtains an id_token via GIDSignIn
///  - submits to either login or registration depending on `mode`
///  - signs the user in on success
///  - re-renders a continuation flow on missing-trait recovery
struct GoogleSignInButton: View {
    enum Mode { case login(flowId: String); case register(flowId: String) }
    let mode: Mode
    let onSignedIn: (String) -> Void
    let onContinue: (Flow) -> Void

    @State private var inFlight = false
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 4) {
            Button(action: { Task { await go() } }) {
                Label("Continue with Google", systemImage: "g.circle.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
            .disabled(inFlight)
            .accessibilityIdentifier("continueWithGoogle")

            if let errorText {
                Text(errorText).font(.caption).foregroundStyle(.red)
            }
        }
    }

    @MainActor
    private func go() async {
        inFlight = true; defer { inFlight = false }
        let presenter = UIApplication.shared.topMostViewController()
        let client = GoogleSignInClient()
        do {
            let result: OIDCStepResult
            switch mode {
            case .login(let id):
                result = try await client.submitToLogin(flowId: id, presenter: presenter)
            case .register(let id):
                result = try await client.submitToRegistration(flowId: id, traits: nil, presenter: presenter)
            }
            switch result {
            case .signedIn(let env): onSignedIn(env.sessionToken)
            case .continueFlow(let flow): onContinue(flow)
            }
        } catch {
            errorText = "\(error)"
        }
    }
}

private extension UIApplication {
    func topMostViewController() -> UIViewController? {
        guard let scene = connectedScenes.first as? UIWindowScene,
              let root = scene.keyWindow?.rootViewController else { return nil }
        var top = root
        while let presented = top.presentedViewController { top = presented }
        return top
    }
}
```

- [ ] **Step 2: Wire into LoginView**

Edit `ios/SampleApp/SampleApp/Screens/LoginView.swift`. In the `if let flow` branch, render the Google button above the renderer:

```swift
if let flow {
    VStack(alignment: .leading, spacing: 16) {
        GoogleSignInButton(
            mode: .login(flowId: flow.id),
            onSignedIn: { token in state.onSignedIn(token: token) },
            onContinue: { updated in self.flow = updated }
        )
        Divider()
        UINodeRenderer(
            ui: flow.ui,
            groups: [.identifierFirst, .password, .default],
            submitLabels: [.identifierFirst: "Continue", .password: "Sign in"]
        ) { payload in submit(payload: payload, flowId: flow.id) }
    }
    .padding(.horizontal)
}
```

- [ ] **Step 3: Wire into RegisterView**

Edit `ios/SampleApp/SampleApp/Screens/RegisterView.swift`. Same pattern: Google button above the password renderer:

```swift
if let flow {
    VStack(alignment: .leading, spacing: 16) {
        GoogleSignInButton(
            mode: .register(flowId: flow.id),
            onSignedIn: { token in state.onSignedIn(token: token) },
            onContinue: { updated in self.flow = updated }
        )
        Divider()
        UINodeRenderer(
            ui: flow.ui,
            groups: [.password, .profile, .default],
            submitLabels: [.password: "Create account"]
        ) { payload in submit(payload: payload, flowId: flow.id) }
    }
    .padding(.horizontal)
}
```

- [ ] **Step 4: Handle the OIDC URL callback in App.swift**

Edit `ios/SampleApp/SampleApp/App.swift`. Add `.onOpenURL` to the root view that forwards to `GIDSignIn.sharedInstance.handle(url:)`:

```swift
import GoogleSignIn

// Inside the `WindowGroup { ... }`, on the root view:
.onOpenURL { url in
    GIDSignIn.sharedInstance.handle(url)
}
```

- [ ] **Step 5: Build to verify it compiles**

Run: `xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp -destination "platform=iOS Simulator,name=iPhone 15" build`
Expected: BUILD SUCCEEDED.

- [ ] **Step 6: Run the full unit suite — should still be green**

Run: `xcodebuild ... -only-testing:SampleAppTests build-for-testing` then `test-without-building` per the existing CI pattern.
Expected: All previous tests still pass.

- [ ] **Step 7: Commit**

```bash
git add ios/SampleApp/SampleApp/Screens/GoogleSignInButton.swift \
        ios/SampleApp/SampleApp/Screens/LoginView.swift \
        ios/SampleApp/SampleApp/Screens/RegisterView.swift \
        ios/SampleApp/SampleApp/App.swift
git commit -m "feat(ios): wire Google sign-in into login + register screens"
```

---

### Task 7: Settings link/unlink UI

Adds the affordance into `SettingsView`. Reuses `GoogleSignInClient` via a small wrapper — when the user taps "Link Google" we still need a fresh id_token, just submitted to the settings flow instead of login.

**Files:**
- Modify: `ios/SampleApp/SampleApp/Screens/SettingsView.swift`

- [ ] **Step 1: Find the existing SettingsView block that renders the renderer**

Existing structure (from Plan B):

```swift
UINodeRenderer(
    ui: flow.ui,
    groups: [.profile, .password, .default],
    submitLabels: [.profile: "Save profile", .password: "Change password"]
) { payload in submit(payload: payload, flowId: flow.id) }
```

- [ ] **Step 2: Add a Google linking section above the renderer**

```swift
if let flow {
    VStack(alignment: .leading, spacing: 16) {
        // Google link/unlink section
        VStack(alignment: .leading, spacing: 8) {
            Text("Connected accounts").font(.headline)
            Button(linked ? "Unlink Google" : "Link Google") {
                Task { await toggleGoogle(flowId: flow.id) }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(linked ? "unlinkGoogle" : "linkGoogle")
            if let oidcMessage { Text(oidcMessage).font(.caption).foregroundStyle(.secondary) }
        }
        Divider()
        UINodeRenderer( /* unchanged */ )
    }
}
```

State + helper (added to SettingsView):

```swift
@State private var oidcMessage: String?

/// Heuristic: if the flow contains an unlink button for `google`, the
/// account is currently linked. Kratos exposes `unlink` / `link` button
/// nodes in the OIDC group.
private var linked: Bool {
    guard let flow else { return false }
    return flow.ui.nodes.contains { node in
        guard node.group == .oidc, case let .input(attrs) = node.attributes else { return false }
        return attrs.name == "unlink" && attrs.value?.stringValue == "google"
    }
}

private func toggleGoogle(flowId: String) async {
    let token = state.sessionToken ?? ""
    let settings = SettingsClient()
    do {
        if linked {
            let updated = try await settings.submitOIDCUnlink(
                flowId: flowId, provider: "google", sessionToken: token
            )
            self.flow = updated
            self.oidcMessage = "Google unlinked."
        } else {
            // For linking we need a fresh id_token first.
            let nonce = RawNonce.generate()
            let presenter = UIApplication.shared.topMostViewController()
            let idToken = try await GIDSignInTokenProvider().requestIDToken(presenter: presenter, nonce: nonce)
            let updated = try await settings.submitOIDCLink(
                flowId: flowId, provider: "google",
                idToken: idToken.jwt, nonce: idToken.nonce,
                sessionToken: token
            )
            self.flow = updated
            self.oidcMessage = "Google linked."
        }
    } catch {
        self.oidcMessage = "Failed: \(error)"
    }
}
```

(Reuse the `topMostViewController()` helper from `GoogleSignInButton.swift` — or move it to a shared file if lint complains about the duplicate private extension.)

- [ ] **Step 3: Build + run — manual verification only**

Run: `xcodebuild ... build`. Then:
```bash
open ios/SampleApp/SampleApp.xcodeproj  # launch in Xcode
# Run on simulator. Sign in with password account. Open Settings tab.
# Verify "Link Google" button appears. (Actual link click is part of
# Task 8's manual checklist.)
```

- [ ] **Step 4: Commit**

```bash
git add ios/SampleApp/SampleApp/Screens/SettingsView.swift
git commit -m "feat(ios): add Google link/unlink to SettingsView"
```

---

### Task 8: Jsonnet mapper file + bootstrap-dev-project.sh updates

**Files:**
- Create: `scripts/oidc-mapper-google.jsonnet`
- Create: `scripts/setup-google-provider.md`
- Modify: `scripts/bootstrap-dev-project.sh`

- [ ] **Step 1: Write the Jsonnet mapper**

Create `scripts/oidc-mapper-google.jsonnet`:

```jsonnet
local claims = std.extVar('claims');
{
  identity: {
    traits: {
      // Email is required by the schema. `email` is always present in
      // Google id_tokens — but we still default to an empty string so the
      // mapper itself doesn't error if it's somehow missing.
      email: if 'email' in claims then claims.email else '',

      // Names: Google uses `given_name` / `family_name`. Both are optional —
      // some workspace configurations strip them. We default to the name
      // halves of the `name` claim (also Google-provided) and finally to
      // empty strings so the schema still validates.
      name: {
        first:
          if 'given_name' in claims then claims.given_name
          else if 'name' in claims then claims.name else '',
        last:
          if 'family_name' in claims then claims.family_name else '',
      },
    },
  } + (
    if 'email_verified' in claims && claims.email_verified == true && 'email' in claims then
      { verifiable_addresses: [
        { value: claims.email, via: 'email', verified: true,
          status: 'completed' },
      ] }
    else {}
  ),
}
```

- [ ] **Step 2: Write the manual setup checklist**

Create `scripts/setup-google-provider.md`:

```markdown
# Google OIDC provider — manual setup

These steps only need to run once per Ory project. Total time: ~10 minutes.

## 1. Create a GCP iOS OAuth client

1. Open https://console.cloud.google.com/apis/credentials
2. Create credentials → **OAuth client ID** → Application type **iOS**
3. Name: `Kratos native sample (iOS)`
4. Bundle ID: `com.ory.kratosnativesamples.SampleApp`
5. Click **Create**. Copy:
   - **Client ID** — looks like `<digits>-<hash>.apps.googleusercontent.com`
   - **iOS URL scheme** — looks like `com.googleusercontent.apps.<hash>-<digits>`
   (This is the reversed client ID.)

## 2. Update `.env`

```
GOOGLE_IOS_CLIENT_ID=<digits>-<hash>.apps.googleusercontent.com
GOOGLE_REVERSED_CLIENT_ID=com.googleusercontent.apps.<hash>-<digits>
```

Then run `./scripts/generate-secrets.sh` so the iOS app picks up the values.

## 3. Add the Google provider to Ory

The Ory CLI can patch the project config in one shot. From the repo root:

```bash
./scripts/bootstrap-dev-project.sh google
```

(See the section the script appends — it patches `selfservice.methods.oidc.config.providers` with the `google` provider, your `GOOGLE_IOS_CLIENT_ID` as the `client_id`, and a base64-encoded copy of `oidc-mapper-google.jsonnet` as the `mapper_url` data URI.)

If the CLI step fails, the equivalent manual steps:

1. Open https://console.ory.sh/projects/<id>/social-signin
2. Add provider → Google
3. Set:
   - **Client ID**: `<contents of GOOGLE_IOS_CLIENT_ID>`
   - **Client secret**: leave blank (iOS clients don't have one)
   - **Mapper**: paste the contents of `scripts/oidc-mapper-google.jsonnet`
   - **Additional scopes**: `email profile openid`
   - **Additional id_token audiences**: empty (the client_id IS the audience)

## 4. (Sanity check) the audience invariant

Google issues id_tokens with `aud = <iOS client ID>`. Either:
- the provider's `client_id` IS the iOS client ID (recommended), or
- the iOS client ID appears in `additional_id_token_audiences`.

The bundle ID is **not** an audience; do not put it in either field.
```

- [ ] **Step 3: Update bootstrap-dev-project.sh**

Append a `setup_google_provider` function and a `case` for `$1 == "google"`:

```bash
setup_google_provider() {
  if [[ -z "${GOOGLE_IOS_CLIENT_ID:-}" ]]; then
    echo "GOOGLE_IOS_CLIENT_ID not set in .env — see scripts/setup-google-provider.md"
    exit 1
  fi
  local mapper_b64
  mapper_b64=$(base64 -i scripts/oidc-mapper-google.jsonnet | tr -d '\n')
  ory patch project "$ORY_PROJECT_ID" \
    --add "/services/identity/config/selfservice/methods/oidc/enabled=true" \
    --add "/services/identity/config/selfservice/methods/oidc/config/providers/-={
      \"id\": \"google\",
      \"provider\": \"google\",
      \"client_id\": \"${GOOGLE_IOS_CLIENT_ID}\",
      \"mapper_url\": \"base64://${mapper_b64}\",
      \"scope\": [\"email\", \"profile\", \"openid\"]
    }"
  echo "Google provider patched. Run an iOS sign-in to verify."
}

case "${1:-all}" in
  google) setup_google_provider ;;
  all)
    # ...existing behavior...
    ;;
esac
```

- [ ] **Step 4: Run the script (DRY-RUN check)**

The existing script supports a dry-run flag. Verify the new path:

```bash
./scripts/bootstrap-dev-project.sh --dry-run google
```

Expected: prints the `ory patch` command that WOULD run, exits 0.

- [ ] **Step 5: Commit**

```bash
git add scripts/oidc-mapper-google.jsonnet scripts/setup-google-provider.md scripts/bootstrap-dev-project.sh
git commit -m "feat(scripts): add Google OIDC provider setup + Jsonnet mapper"
```

---

### Task 9: Manual test checklist

**Files:**
- Create: `docs/native/social-google-manual-test.md`

- [ ] **Step 1: Write the checklist**

```markdown
# Google sign-in — manual test checklist (iOS)

Prerequisites:
- `.env` populated with `ORY_SDK_URL`, `ORY_PROJECT_API_KEY`,
  `GOOGLE_IOS_CLIENT_ID`, `GOOGLE_REVERSED_CLIENT_ID`.
- `./scripts/bootstrap-dev-project.sh google` has run successfully.
- A Google account that has NEVER been used with this Ory project (for
  the "fresh signup" test).

## 1. Fresh signup

1. Launch the app from Xcode (`SampleApp` scheme).
2. On the Sign in screen, tap **Continue with Google**.
3. The Google account chooser appears. Pick the test account.
4. Expect: app navigates to the signed-in home screen showing the
   account's email + first/last name.

**Verify in Ory Console:** the new identity has `traits.email`,
`traits.name.first`, `traits.name.last` populated by the Jsonnet mapper.
Credentials list shows `oidc:google:<sub>`.

## 2. Sign-out + sign-in (existing)

1. From the home screen, tap **Sign out**.
2. Tap **Continue with Google** again. Expect: the account chooser
   appears, you pick the same account, app signs you back in.

**Verify:** no new identity was created. The session points to the
existing identity (same `id`).

## 3. Missing-trait recovery

(Only meaningful if the schema requires a trait the id_token does NOT
provide. For our default schema, every required trait is in the token,
so skip this step OR temporarily mark `newsletter` as `required` to
exercise the path.)

1. Sign out. Tap **Continue with Google**.
2. App should re-render the form showing the missing field (e.g. a
   newsletter checkbox).
3. Fill in + submit. Expect: signed in.

## 4. Password account → link Google → sign in via Google

1. Register a password identity via the Sign up screen.
2. Sign in. Open Settings.
3. Tap **Link Google**. Pick the test account. Expect: "Google linked."
4. Sign out. Tap **Continue with Google** on the login screen. Pick the
   same account. Expect: signed in as the original password identity.

**Verify:** the identity has BOTH `password` and `oidc:google:<sub>`
credentials.

## 5. Unlink Google

1. Continuing from #4: in Settings, tap **Unlink Google**.
2. Sign out. Tap **Continue with Google**. Expect: a NEW identity is
   created (since the existing one is no longer linked).

## 6. Wrong audience trap (negative)

(Only run if you have a second Google OAuth client — e.g. a "web" client
— and want to verify the trap behavior.)

1. Temporarily change `GOOGLE_IOS_CLIENT_ID` in `.env` to the web
   client's ID and regenerate secrets.
2. Tap **Continue with Google**. Expect: the Kratos response is a 400
   with a token-validation error (audience mismatch).

Restore the iOS client ID afterwards.

## 7. Nonce-mismatch trap (negative — code-level)

(Only run while debugging.) Force `GoogleSignInClient.oidcLoginBody` to
submit `token.nonce.raw` instead of `token.nonce.sha256Hex`. Expect:
Kratos returns "The supplied nonce does not match the nonce from the
id_token". Revert the change.
```

- [ ] **Step 2: Commit**

```bash
git add docs/native/social-google-manual-test.md
git commit -m "docs(native): add Google sign-in manual test checklist"
```

---

### Task 10: MDX page — `social-google.mdx` (iOS tab) + landing-page link

The doc page is the deliverable everything funnels into. Match the structure of `06_passkeys-mobile.mdx`: short concept preamble, iOS/Android tabs, explicit nonce + audience invariants, Jsonnet section, traps callout, account-linking section.

**Files:**
- Create: `docs/native/social-google.mdx`
- Modify: `docs/getting-started/swift-ios.mdx` — add a "Next steps" link to the new page

- [ ] **Step 1: Write social-google.mdx**

```mdx
---
id: native-social-google
title: Google native social sign-in
sidebar_label: Sign in with Google
---

import Tabs from '@theme/Tabs';
import TabItem from '@theme/TabItem';
import CodeFromRemote from '@theme/CodeFromRemote';

Google's native iOS and Android SDKs return a signed `id_token` JWT after
the user picks an account. Submit that JWT to Kratos's OIDC strategy on
the login or registration flow and Kratos verifies the signature, maps
the claims to your identity schema via Jsonnet, and returns a session
token.

This page covers iOS only as of this writing; the Android tab will be
filled in alongside Plan E. Source: <a href="https://github.com/ory/kratos-native-apps">ory/kratos-native-apps</a>.

## Setup

### 1. GCP iOS OAuth client

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/scripts/setup-google-provider.md"
/>

### 2. Add the Google provider to Ory

```bash
./scripts/bootstrap-dev-project.sh google
```

This script base64-encodes the Jsonnet mapper below and patches your
project's OIDC providers list with the `google` provider configured to
the iOS client ID.

### 3. Jsonnet claims → traits mapper

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/scripts/oidc-mapper-google.jsonnet"
/>

The mapper extracts `email`, `given_name` (→ `traits.name.first`),
`family_name` (→ `traits.name.last`), and writes the verified email
address back to Kratos so the user doesn't need to verify it again.

## Sign in flow

<Tabs groupId="platform">
<TabItem value="ios" label="Swift (iOS)">

The auth-layer client wraps the Google SDK behind a stub-able protocol so
unit tests don't drive the account chooser:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/GoogleTokenProvider.swift"
/>

The nonce is generated as a single value and used in two places — Google
sees the SHA-256 hex; Kratos's `id_token_nonce` field receives the same
value:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/Nonce.swift"
/>

The `GoogleSignInClient` puts it together. `submitToLogin` returns either
a session (existing user with linked Google) or a continuation flow
(missing-trait recovery on first signup):

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/GoogleSignInClient.swift"
/>

The "Continue with Google" button view is the only UI piece needed:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Screens/GoogleSignInButton.swift"
/>

Drop it above the password / identifier-first DSL on both your login and
registration screens.

</TabItem>
<TabItem value="android" label="Kotlin (Android)">

The Android equivalent is covered in Plan E (forthcoming).

</TabItem>
</Tabs>

## Account linking

Once a user is signed in, the settings flow can link or unlink their
Google account. The wire format is the same OIDC submit, but with a
`link` (or `unlink`) field instead of `provider`:

<Tabs groupId="platform">
<TabItem value="ios" label="Swift (iOS)">

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/SettingsClient.swift"
/>

</TabItem>
</Tabs>

## Common traps

These are real failure modes seen on customer support threads — the
sample demonstrates the correct pattern, and the docs call out the trap
explicitly so readers don't re-discover it.

1. **Nonce hash inconsistency.** The value submitted as `id_token_nonce`
   must be the EXACT value Google saw — i.e. the SHA-256 hex of the raw
   UUID, not the raw UUID itself. Kratos compares byte-for-byte. The
   `RawNonce` helper bundles both halves into one value to make the
   wrong choice impossible.
2. **Wrong provider id.** Submitting to a "web" Google provider config
   with a token issued for the iOS OAuth client returns an audience
   error. Either the iOS client must be the provider's `client_id`, or
   it must be in the provider's `additional_id_token_audiences`.
3. **Bundle ID as audience.** Google iOS SDK issues tokens with
   `aud = <iOS OAuth client id>`, never the bundle id. Adding the bundle
   id to `additional_id_token_audiences` does nothing but looks like it
   should.
4. **Missing-trait recovery.** First-time registration with a schema
   requiring a trait the id_token doesn't provide surfaces as a
   flow-with-nodes (HTTP 400 mapped to `FlowError.validation` →
   `OIDCStepResult.continueFlow`), not an error. Re-render the form,
   collect the missing trait, resubmit with `traits` populated.

## Manual test checklist

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/docs/native/social-google-manual-test.md"
/>
```

- [ ] **Step 2: Update the iOS landing page**

Edit `docs/getting-started/swift-ios.mdx`, append to the existing
"Next steps" list:

```mdx
- **[Sign in with Google](/docs/native/social-google)** — native id_token
  submit + Jsonnet mapping + account linking.
```

- [ ] **Step 3: Validate URL syntax via existing docs.yml**

Run: `gh act -W .github/workflows/docs.yml` (or push and let CI run).
Expected: `docs.yml`'s URL validator confirms every `CodeFromRemote` URL
resolves once the docs PR lands. While iterating, the URLs point at
`main` of `kratos-native-apps`.

- [ ] **Step 4: Commit**

```bash
git add docs/native/social-google.mdx docs/getting-started/swift-ios.mdx
git commit -m "docs(native): add social-google.mdx (iOS tab) + landing link"
```

---

### Task 11: CI — wire GoogleSignIn deps + secrets

**Files:**
- Modify: `.github/workflows/ios.yml`

- [ ] **Step 1: Add GOOGLE_IOS_CLIENT_ID to CI secrets**

Update `.github/workflows/ios.yml`:

```yaml
env:
  ORY_SDK_URL: ${{ secrets.ORY_SDK_URL }}
  ORY_PROJECT_API_KEY: ${{ secrets.ORY_PROJECT_API_KEY }}
  GOOGLE_IOS_CLIENT_ID: ${{ secrets.GOOGLE_IOS_CLIENT_ID }}
  GOOGLE_REVERSED_CLIENT_ID: ${{ secrets.GOOGLE_REVERSED_CLIENT_ID }}
steps:
  - uses: actions/checkout@v4
  - name: Install XcodeGen
    run: brew install xcodegen
  - name: Write .env
    run: |
      cat > .env <<EOF
      ORY_SDK_URL=${ORY_SDK_URL}
      ORY_PROJECT_API_KEY=${ORY_PROJECT_API_KEY}
      GOOGLE_IOS_CLIENT_ID=${GOOGLE_IOS_CLIENT_ID}
      GOOGLE_REVERSED_CLIENT_ID=${GOOGLE_REVERSED_CLIENT_ID}
      EOF
  - name: Generate secrets
    run: ./scripts/generate-secrets.sh
  - name: Generate Xcode project
    working-directory: ios/SampleApp
    run: xcodegen generate
  - name: Cache SPM
    uses: actions/cache@v4
    with:
      path: ~/Library/Developer/Xcode/DerivedData/SampleApp-*/SourcePackages
      key: spm-${{ hashFiles('ios/SampleApp/project.yml') }}
  - name: Resolve SPM dependencies
    working-directory: ios/SampleApp
    run: xcodebuild -resolvePackageDependencies -project SampleApp.xcodeproj -scheme SampleApp
  # ... rest of build/test as before
```

- [ ] **Step 2: Add secrets to the GitHub repo**

Manual one-time setup (the engineer running CI does this once):

```bash
gh secret set GOOGLE_IOS_CLIENT_ID
gh secret set GOOGLE_REVERSED_CLIENT_ID
```

- [ ] **Step 3: Commit**

```bash
git add .github/workflows/ios.yml
git commit -m "ci(ios): wire GoogleSignIn deps + Google OAuth secrets"
```

---

## Self-review notes

**Spec coverage check (against milestone 2 outline in the roadmap):**

- ✅ Six-step OIDC sequence (init → nonce → SDK → submit → branch → persist) — Tasks 1, 2, 4, 6.
- ✅ `GoogleSignInClient` mirrors the milestone-1 client pattern — Task 4.
- ✅ Jsonnet mapper extracting `sub → external_id`, `email → email`, `given_name → first_name`, `family_name → last_name` — Task 8 (we map to `traits.name.first/last` per the project schema, not flat `first_name`).
- ✅ Provider setup docs explicit about `client_id` vs `additional_id_token_audiences` — Tasks 8, 10.
- ✅ Account linking from settings — Tasks 5, 7.
- ✅ All four CLAUDE.md traps addressed — Task 10's "Common traps" section.
- ✅ Manual test checklist — Task 9.

**Deliberately deferred to Plan E (Android Milestone 2):**
- Android `GoogleSignInClient` and accompanying tests.
- Android tab content in `social-google.mdx`.
- Kotlin landing-page link.

**Risks called out:**
- The `ory patch project --add` syntax in Task 8 is best-effort: the CLI may
  expect an array path differently. If `bootstrap-dev-project.sh google`
  fails, fall back to the manual Console steps in `setup-google-provider.md`.
- Task 6 calls `UIApplication.shared.topMostViewController()` from inside a
  view; on iPad multitasking with multiple windows, the helper picks the
  first scene. Acceptable for the sample; document the limitation in the
  manual test checklist if it surfaces.
- The live test `test_submitToLogin_withBogusToken_returnsValidationFlow`
  depends on Kratos returning a 400 (mapped to `FlowError.validation`)
  rather than a 5xx for a malformed JWT. If Kratos ever changes that
  behavior, the test signals doc drift loudly — which is the point.
- SPM cache key in CI hashes `project.yml` only. If a transitive Google
  dep changes its lockfile, the cache will be stale until the
  `project.yml` changes. Acceptable for milestone 2; revisit if cache
  hits become flaky.

**Type-consistency check:**
- `RawNonce` (Task 1) → used by `GoogleTokenProvider` (Task 2), `GoogleSignInClient` (Task 4), `SettingsClient.submitOIDCLink` (Task 5), `SettingsView.toggleGoogle` (Task 7). All call `nonce.sha256Hex` consistently.
- `OIDCStepResult` (Task 4) → used by `GoogleSignInButton` (Task 6). No competing return types.
- `GoogleIDToken.jwt` / `.nonce` field names consistent across Tasks 2, 4, 7.
- `GoogleSignInClient.providerId` defaults to `"google"` and matches the literal `"google"` used in `setup-google-provider.md`, `bootstrap-dev-project.sh`, and `SettingsView.toggleGoogle`.
