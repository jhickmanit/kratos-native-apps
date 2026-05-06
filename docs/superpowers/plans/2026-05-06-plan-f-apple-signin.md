# Plan F — Apple sign-in (iOS native + Android web-redirect doc)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Add Sign in with Apple to the iOS sample using `AuthenticationServices` (`ASAuthorizationAppleIDProvider`), mirroring the Plan D Google pattern. Document the Android web-redirect approach in `docs/native/social-apple.mdx` with no Android sample code (per the milestone-3 roadmap — Apple ships no native Android SDK).

**Architecture:** Reuse `RawNonce`, `OIDCStepResult`, `RecordingOryClient`, `OryClient` from Plans D + E. Add `AppleSignInClient` (auth-layer, no UI) with an injectable `AppleTokenProvider` interface. Add a `SignInWithAppleButton` SwiftUI view backed by Apple's official `ASAuthorizationAppleIDButton`. Extend the existing `Settings` linked-detection heuristic to recognize an Apple provider id alongside Google.

**Tech Stack:** Swift 6.1, SwiftUI, `AuthenticationServices` (system framework — no SPM dep needed), CryptoKit (existing). XCTest. No new third-party deps.

---

## Apple-specific gotchas baked in

These are the specifics that bite people. Each corresponds to a callout in `social-apple.mdx`.

1. **Name comes ONLY on first authorization.** `ASAuthorizationAppleIDCredential.fullName` is non-nil only the first time the user signs in. Subsequent auths return nil. So:
   - The Jsonnet mapper handles missing `name` claims gracefully (defaults to empty strings).
   - The schema makes `name` optional (already true — only `email` is required).
   - We do NOT try to persist the name client-side and re-submit it on later sign-ins. If you really need the name on every sign-in, ask Kratos to surface it via a missing-trait recovery flow on the second auth (out of scope for this sample).

2. **Email may be a private relay address.** Apple proxies user emails via `<random>@privaterelay.appleid.com`. Kratos receives the relay address as `email`. Don't try to send mail to the literal address — Apple proxies it.

3. **No client_secret in the iOS native flow.** Apple verifies the request signature using the bundle ID + Apple's keys; Kratos verifies the JWT against Apple's JWKS. So the Ory provider config requires:
   - `client_id`: the Apple **Service ID** (e.g. `com.ory.kratosnativesamples.SampleApp.signin`)
   - `private_key`: contents of a `.p8` signing key (used by Kratos to mint the *server-side* client secret JWT)
   - `private_key_id`: the Key ID for that `.p8`
   - `team_id`: your Apple Team ID

   The Jsonnet mapper, `additional_id_token_audiences`, etc. work the same as Google.

4. **Bundle ID is the audience for native iOS.** Unlike Google iOS where the OAuth client ID is the audience, Apple's native iOS sign-in uses the **bundle ID** as the JWT's `aud` claim. The provider's `client_id` (Service ID) and the bundle ID may differ — Apple specifically allows them to differ. Kratos must accept the bundle ID either as the `client_id` or in `additional_id_token_audiences`.

5. **Revocation is silent.** A user can revoke Sign in with Apple via Settings → Apple ID → Password & Security → Apps Using Apple ID. The next sign-in attempt fails with `ASAuthorizationError.notHandled` or `.canceled`. Treat as "user signed out" — don't show a confusing error.

6. **Simulator works without a paid Apple Developer account, but with limitations.** Sign in with Apple on simulator uses the Apple ID signed into the host Mac. The sign-in works; provider-side verification (Kratos round-trip) requires the Apple provider to be configured in Ory, which requires the `.p8` key from a paid developer account. So:
   - Without paid account: tap "Sign in with Apple" works, you see the Apple sheet, you get an `identityToken` back. The Kratos submit fails with audience/signature error (no Apple provider configured).
   - With paid account: full end-to-end works after the manual Ory provider setup.

---

## Manual setup the engineer must do once before Tasks 4–6 can be exercised end-to-end

These steps require a **paid Apple Developer account** ($99/year). Without it, the iOS code still compiles + the wire-format tests pass; only the live integration test against Ory is blocked.

1. **Apple Developer Portal: create a Service ID.** developer.apple.com → Certificates, IDs & Profiles → Identifiers → New → Services IDs. Description: `Kratos native sample`. Identifier: `com.ory.kratosnativesamples.SampleApp.signin` (whatever you pick, copy it; this is the `client_id` in Ory). Enable **Sign In with Apple**. Configure with:
   - Primary App ID: pick your app's bundle ID (`com.ory.kratosnativesamples.SampleApp`)
   - Domains and Subdomains: your Ory project's SDK URL host (e.g. `kind-mcclintock-qx0pdhsq4v.projects.oryapis.com`)
   - Return URLs: your Ory project's OIDC callback (e.g. `https://kind-mcclintock-qx0pdhsq4v.projects.oryapis.com/self-service/methods/oidc/callback/apple-<suffix>`) — you'll fill the `<suffix>` in step 5 after Ory generates it.

2. **Apple Developer Portal: create a Sign In with Apple key.** Keys → New → enable Sign In with Apple. Configure → pick the same Primary App ID. Save. Download the `.p8` file (you can ONLY download once). Note the **Key ID**.

3. **Find your Apple Team ID.** Top-right of Apple Developer Portal pages, under your name.

4. **Update `.env`:**
   ```
   APPLE_SERVICE_ID=com.ory.kratosnativesamples.SampleApp.signin
   APPLE_TEAM_ID=ABCD1234EF
   APPLE_KEY_ID=XYZW5678GH
   APPLE_PRIVATE_KEY_PATH=/absolute/path/to/AuthKey_XYZW5678GH.p8
   ```
   Do NOT commit the `.p8` file. `.gitignore` should already cover it; if not, add `*.p8` to it.

5. **Configure the Apple provider in the Ory Console.** https://console.ory.sh/projects/$ORY_PROJECT_ID/social-signin → **Add Social Sign-In Provider** → **Apple**. Set:
   - Client ID: your `APPLE_SERVICE_ID`
   - Team ID: your `APPLE_TEAM_ID`
   - Private Key ID: your `APPLE_KEY_ID`
   - Private Key: paste the entire contents of the `.p8` file
   - Mapper: paste `scripts/oidc-mapper-apple.jsonnet` (Task 4 creates this file)
   - Additional id_token audiences: add the bundle ID `com.ory.kratosnativesamples.SampleApp` so native iOS submits work
   Save. Copy the auto-generated provider id (will look like `apple-<suffix>`) and paste it as the `Return URLs` value in step 1 above.

The plan does NOT script this — Apple's Developer Portal has no public API, and the `.p8` key cannot be re-downloaded if you misplace the file.

---

## File Structure

**New files:**

- `ios/SampleApp/SampleApp/Flows/AppleSignInClient.swift` — auth-layer client, mirrors `GoogleSignInClient` shape.
- `ios/SampleApp/SampleApp/Flows/AppleTokenProvider.swift` — protocol + `ASAuthorizationAppleIDProvider`-backed impl.
- `ios/SampleApp/SampleApp/Screens/SignInWithAppleButton.swift` — SwiftUI wrapper around Apple's official `ASAuthorizationAppleIDButton`.
- `ios/SampleApp/SampleAppTests/AppleSignInClientTests.swift` — wire-format tests (no live test; see "no live test" rationale below).
- `scripts/oidc-mapper-apple.jsonnet` — claims → traits mapper. `email` (defaults to ''), conditional `name.first` / `name.last` from `given_name` / `family_name` if present.
- `scripts/setup-apple-provider.md` — manual setup checklist.
- `docs/native/social-apple.mdx` — iOS native + Android web-redirect tabs.
- `docs/native/social-apple-manual-test.md` — manual test checklist.

**Modified files:**

- `ios/SampleApp/SampleApp/Flows/SettingsClient.swift` — no new methods (link/unlink already provider-agnostic from Plan D); just usage example in tests.
- `ios/SampleApp/SampleApp/Screens/LoginView.swift` — render `SignInWithAppleButton` below `GoogleSignInButton`.
- `ios/SampleApp/SampleApp/Screens/RegisterView.swift` — same.
- `ios/SampleApp/SampleApp/Screens/SettingsView.swift` — extend `linked` detection + add Link/Unlink Apple buttons.
- `ios/SampleApp/SampleApp/Secrets.swift` (generated) — add `appleServiceId` from `.env`.
- `scripts/generate-secrets.sh` — emit `appleServiceId`.
- `.env.example` — add `APPLE_SERVICE_ID`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY_PATH`.
- `.gitignore` — add `*.p8`.
- `docs/getting-started/swift-ios.mdx` — Next-steps link to social-apple.mdx.
- `docs/getting-started/kotlin-android.mdx` — Next-steps link to social-apple.mdx (web-redirect note).

**No live test rationale:** Plan D's iOS live test sends a bogus JWT and asserts Kratos rejects from inside the OIDC strategy. For Apple, the same test would only pass once the user has done the manual setup (provider configured in Ory). Since most Plan F executions will NOT have a paid Apple developer account, we omit the live test rather than make it skipping-by-default. Wire-format tests are sufficient to prove the request shape is correct. Manual test checklist covers the end-to-end path.

---

## Kratos API shapes used

Same as Google (`UpdateLoginFlowWithOidcMethod`, `UpdateRegistrationFlowWithOidcMethod`):

```json
{ "method": "oidc", "provider": "apple", "id_token": "<jwt>", "id_token_nonce": "<sha256-of-uuid>" }
```

For first-time registration where Apple provided a name, the mapper writes `traits.name.{first,last}` from `claims.given_name` / `claims.family_name`. For subsequent sign-ins where Apple doesn't return the name, traits stay whatever the identity already has.

---

### Task 1: AppleTokenProvider protocol + ASAuthorization-backed impl

Mirrors Plan D Task 2 for Apple. No SPM dep — `AuthenticationServices` is a system framework.

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/AppleTokenProvider.swift`
- Modify: `scripts/generate-secrets.sh` (emit `appleServiceId`)
- Modify: `.env.example` (add APPLE_SERVICE_ID, APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY_PATH)
- Modify: `.gitignore` (add `*.p8`)

- [ ] **Step 1: Update generate-secrets.sh**

Add to the `Secrets.swift` heredoc (next to `googleProviderId`):

```bash
    static let appleServiceId = "${APPLE_SERVICE_ID:-}"
```

(`appleClientId` already exists from Plan A bootstrap — leave it as-is for back-compat; `appleServiceId` is the canonical Plan F name.)

- [ ] **Step 2: Update .env.example**

Replace the existing `APPLE_CLIENT_ID=` block with:

```
# Sign in with Apple (Plan F)
# Service ID, Team ID, Key ID, and .p8 path from your Apple Developer account.
# See scripts/setup-apple-provider.md for the click-through.
APPLE_SERVICE_ID=
APPLE_TEAM_ID=
APPLE_KEY_ID=
APPLE_PRIVATE_KEY_PATH=
```

- [ ] **Step 3: Update .gitignore**

Add `*.p8` to the secrets section so an accidentally-checked-in private key is ignored.

```bash
# Append to the .env / secrets section:
*.p8
```

- [ ] **Step 4: Write AppleTokenProvider.swift**

```swift
import Foundation
import UIKit
import AuthenticationServices

/// What we get back from a successful Apple sign-in.
///
/// `name` is non-nil ONLY on the FIRST authorization for a given user.
/// Subsequent sign-ins return nil. The Jsonnet mapper handles this
/// gracefully — first-time registrations get `name`, repeat logins don't.
struct AppleIDToken: Sendable, Equatable {
    let jwt: String
    let nonce: RawNonce
    let userIdentifier: String  // stable Apple user ID; Kratos key on `sub`
    let givenName: String?
    let familyName: String?
    let email: String?  // may be a private relay address
}

/// Production code paths use `ASAuthorizationAppleIDProvider`. Tests inject
/// a stub so the system Sign In with Apple sheet doesn't appear.
protocol AppleTokenProvider: Sendable {
    @MainActor
    func requestIDToken(presenter: ASPresentationAnchor?, nonce: RawNonce) async throws -> AppleIDToken
}

/// Real provider. Calls `ASAuthorizationController.performRequests(...)` with
/// `nonce.sha256Hex` as the request nonce — Apple embeds this into the JWT's
/// `nonce` claim.
final class ASAuthorizationTokenProvider: NSObject, AppleTokenProvider, @unchecked Sendable {
    private var continuation: CheckedContinuation<AppleIDToken, Error>?
    private var nonce: RawNonce?
    private var presentationAnchor: ASPresentationAnchor?

    @MainActor
    func requestIDToken(presenter: ASPresentationAnchor?, nonce: RawNonce) async throws -> AppleIDToken {
        try await withCheckedThrowingContinuation { (cc: CheckedContinuation<AppleIDToken, Error>) in
            self.continuation = cc
            self.nonce = nonce
            self.presentationAnchor = presenter

            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = nonce.sha256Hex

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }
}

extension ASAuthorizationTokenProvider: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let identityTokenData = credential.identityToken,
              let jwt = String(data: identityTokenData, encoding: .utf8),
              let nonce = self.nonce else {
            continuation?.resume(throwing: NSError(domain: "AppleTokenProvider", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Apple sign-in returned no identity token"]))
            cleanup()
            return
        }
        let token = AppleIDToken(
            jwt: jwt,
            nonce: nonce,
            userIdentifier: credential.user,
            givenName: credential.fullName?.givenName,
            familyName: credential.fullName?.familyName,
            email: credential.email
        )
        continuation?.resume(returning: token)
        cleanup()
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        continuation?.resume(throwing: error)
        cleanup()
    }

    private func cleanup() {
        continuation = nil
        nonce = nil
        presentationAnchor = nil
    }
}

extension ASAuthorizationTokenProvider: ASAuthorizationControllerPresentationContextProviding {
    @MainActor
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        presentationAnchor ?? UIWindow()
    }
}
```

- [ ] **Step 5: Regenerate secrets and build**

```bash
cd /Users/jeff.hickman/Code/scratchpad/kratos-native-apps-apple
./scripts/generate-secrets.sh
UDID=$(xcrun simctl list devices available | grep -E 'iPhone 1[5-7]' | head -1 | grep -oE '[0-9A-F-]{36}')
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp \
  -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" build
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 6: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/AppleTokenProvider.swift \
        scripts/generate-secrets.sh .env.example .gitignore
git commit -m "feat(ios): add AppleTokenProvider + ASAuthorization impl"
```

---

### Task 2: AppleSignInClient + wire-format tests

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/AppleSignInClient.swift`
- Create: `ios/SampleApp/SampleAppTests/AppleSignInClientTests.swift`

- [ ] **Step 1: Write the failing tests**

Create `ios/SampleApp/SampleAppTests/AppleSignInClientTests.swift`:

```swift
import XCTest
@testable import SampleApp

/// Test stub for the Apple token provider. Reuse pattern from
/// StubGoogleTokenProvider.
final class StubAppleTokenProvider: AppleTokenProvider, @unchecked Sendable {
    let result: Result<AppleIDToken, Error>
    init(result: Result<AppleIDToken, Error>) { self.result = result }
    @MainActor
    func requestIDToken(presenter: ASPresentationAnchor?, nonce: RawNonce) async throws -> AppleIDToken {
        try result.get()
    }
}

final class AppleSignInClientWireFormatTests: XCTestCase {
    func test_submitToLogin_sendsCorrectBody() async throws {
        let recorder = RecordingOryClient()
        recorder.enqueueSuccess([
            "session_token": "stk-apple",
            "session": [
                "id": "sess-1", "active": true,
                "identity": ["id": "id-1",
                             "traits": ["email": "abc@privaterelay.appleid.com",
                                        "name": ["first": "Ada", "last": "Lovelace"]]]
            ]
        ])
        let client = AppleSignInClient(
            client: recorder,
            tokenProvider: StubAppleTokenProvider(result: .success(AppleIDToken(
                jwt: "JWT", nonce: RawNonce(raw: "RAW"),
                userIdentifier: "001234.abc", givenName: "Ada", familyName: "Lovelace",
                email: "abc@privaterelay.appleid.com"
            ))),
            providerId: "apple"
        )
        let result = try await client.submitToLogin(flowId: "FLOW", presenter: nil)
        guard case .signedIn(let envelope) = result else {
            return XCTFail("expected signedIn, got \(result)")
        }
        XCTAssertEqual(envelope.sessionToken, "stk-apple")
        XCTAssertEqual(recorder.lastPath, "/self-service/login?flow=FLOW")
        let body = recorder.lastBodyJSON ?? [:]
        XCTAssertEqual(body["method"] as? String, "oidc")
        XCTAssertEqual(body["provider"] as? String, "apple")
        XCTAssertEqual(body["id_token"] as? String, "JWT")
        // Critical invariant: the submitted nonce equals what Apple saw —
        // RawNonce.sha256Hex (NOT the raw UUID).
        let nonce = RawNonce(raw: "RAW")
        XCTAssertEqual(body["id_token_nonce"] as? String, nonce.sha256Hex)
    }

    func test_submitToLogin_continueFlowOn400() async throws {
        let recorder = RecordingOryClient()
        let fixture = try loadFixture("registration_flow_missing_traits", as: Flow.self)
        recorder.enqueueFailure(FlowError.validation(fixture))
        let client = AppleSignInClient(
            client: recorder,
            tokenProvider: StubAppleTokenProvider(result: .success(AppleIDToken(
                jwt: "JWT", nonce: RawNonce(raw: "RAW"),
                userIdentifier: "001234.abc", givenName: nil, familyName: nil,
                email: nil
            ))),
            providerId: "apple"
        )
        let result = try await client.submitToLogin(flowId: "FLOW", presenter: nil)
        guard case .continueFlow = result else {
            return XCTFail("expected continueFlow, got \(result)")
        }
    }

    func test_submitToRegistration_includesTraitsWhenProvided() async throws {
        let recorder = RecordingOryClient()
        recorder.enqueueSuccess([
            "session_token": "stk-2",
            "session": [
                "id": "s2", "active": true,
                "identity": ["id": "i2", "traits": [
                    "email": "x@y.com", "name": ["first": "A", "last": "B"]
                ]]
            ]
        ])
        let traits = IdentityTraits(
            email: "x@y.com", name: .init(first: "A", last: "B"),
            newsletter: nil, enterprise: nil
        )
        let client = AppleSignInClient(
            client: recorder,
            tokenProvider: StubAppleTokenProvider(result: .success(AppleIDToken(
                jwt: "JWT", nonce: RawNonce(raw: "RAW"),
                userIdentifier: "001234.abc", givenName: "A", familyName: "B",
                email: "x@y.com"
            ))),
            providerId: "apple"
        )
        let result = try await client.submitToRegistration(flowId: "RFLOW", traits: traits, presenter: nil)
        guard case .signedIn = result else { return XCTFail() }
        let body = recorder.lastBodyJSON ?? [:]
        XCTAssertEqual(body["method"] as? String, "oidc")
        XCTAssertEqual(recorder.lastPath, "/self-service/registration?flow=RFLOW")
        let traitsJSON = body["traits"] as? [String: Any] ?? [:]
        XCTAssertEqual(traitsJSON["email"] as? String, "x@y.com")
    }

    private func loadFixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw XCTSkip("fixture \(name).json missing")
        }
        return try JSONDecoder.kratos.decode(T.self, from: try Data(contentsOf: url))
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
UDID=$(xcrun simctl list devices available | grep -E 'iPhone 1[5-7]' | head -1 | grep -oE '[0-9A-F-]{36}')
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp \
  -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" build-for-testing
XCTESTRUN=$(find ~/Library/Developer/Xcode/DerivedData/SampleApp-*/Build/Products \
  -name "SampleApp_iphonesimulator*-arm64.xctestrun" -not -name "*x86_64*" | head -1)
xcodebuild -xctestrun "$XCTESTRUN" \
  -destination "platform=iOS Simulator,id=$UDID" \
  -only-testing:SampleAppTests/AppleSignInClientWireFormatTests test-without-building
```
Expected: FAIL — `AppleSignInClient` undefined.

- [ ] **Step 3: Write the implementation**

Create `ios/SampleApp/SampleApp/Flows/AppleSignInClient.swift`:

```swift
import Foundation
import AuthenticationServices

final class AppleSignInClient: Sendable {
    let client: OryClient
    let tokenProvider: AppleTokenProvider
    let providerId: String

    init(
        client: OryClient = .shared,
        tokenProvider: AppleTokenProvider = ASAuthorizationTokenProvider(),
        providerId: String = "apple"
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.providerId = providerId
    }

    /// Submit an Apple id_token to a login flow.
    func submitToLogin(flowId: String, presenter: ASPresentationAnchor?) async throws -> OIDCStepResult {
        struct Body: Encodable {
            let method = "oidc"
            let provider: String
            let id_token: String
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

    /// Submit an Apple id_token to a registration flow.
    /// Optionally include `traits` for the missing-trait recovery path.
    func submitToRegistration(flowId: String, traits: IdentityTraits?, presenter: ASPresentationAnchor?) async throws -> OIDCStepResult {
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

- [ ] **Step 4: Run tests to verify they pass**

Same xcodebuild command as Step 2.
Expected: PASS — three wire-format tests green.

- [ ] **Step 5: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/AppleSignInClient.swift \
        ios/SampleApp/SampleAppTests/AppleSignInClientTests.swift
git commit -m "feat(ios): add AppleSignInClient + wire-format tests"
```

---

### Task 3: SignInWithAppleButton + Login/Register integration

Apple ships an official `ASAuthorizationAppleIDButton` (UIKit) — wrap it for SwiftUI.

**Files:**
- Create: `ios/SampleApp/SampleApp/Screens/SignInWithAppleButton.swift`
- Modify: `ios/SampleApp/SampleApp/Screens/LoginView.swift` — add the button below `GoogleSignInButton`.
- Modify: `ios/SampleApp/SampleApp/Screens/RegisterView.swift` — same.

- [ ] **Step 1: Write SignInWithAppleButton.swift**

```swift
import SwiftUI
import AuthenticationServices
import UIKit

/// "Sign in with Apple" button — wraps Apple's official
/// `ASAuthorizationAppleIDButton` so the visual treatment matches Apple's
/// guidelines exactly. Drives the same OIDC flow as `GoogleSignInButton`.
struct SignInWithAppleButton: View {
    enum Mode { case login(flowId: String); case register(flowId: String) }
    let mode: Mode
    let onSignedIn: (String) -> Void
    let onContinue: (Flow) -> Void

    @State private var inFlight = false
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 4) {
            AppleButtonRepresentable(inFlight: inFlight) {
                Task { await go() }
            }
            .frame(height: 44)

            if let errorText {
                Text(errorText).font(.caption).foregroundStyle(.red)
            }
        }
    }

    @MainActor
    private func go() async {
        inFlight = true; defer { inFlight = false }
        let presenter = UIApplication.shared.topMostViewController()?.view.window
        let client = AppleSignInClient()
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

private struct AppleButtonRepresentable: UIViewRepresentable {
    let inFlight: Bool
    let action: () -> Void

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .signIn, style: .black)
        button.addTarget(context.coordinator,
                         action: #selector(Coordinator.tap),
                         for: .touchUpInside)
        button.accessibilityIdentifier = "signInWithApple"
        return button
    }

    func updateUIView(_ uiView: ASAuthorizationAppleIDButton, context: Context) {
        uiView.isEnabled = !inFlight
        context.coordinator.action = action
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    final class Coordinator {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func tap() { action() }
    }
}
```

- [ ] **Step 2: Wire into LoginView**

Edit `LoginView.swift`. Inside the existing VStack that wraps `GoogleSignInButton` + `Divider` + `UINodeRenderer`, add `SignInWithAppleButton` immediately after `GoogleSignInButton`:

```swift
GoogleSignInButton(
    mode: .login(flowId: flow.id),
    onSignedIn: { token in state.onSignedIn(token: token) },
    onContinue: { updated in self.flow = updated }
)
SignInWithAppleButton(
    mode: .login(flowId: flow.id),
    onSignedIn: { token in state.onSignedIn(token: token) },
    onContinue: { updated in self.flow = updated }
)
Divider()
UINodeRenderer( /* unchanged */ )
```

- [ ] **Step 3: Wire into RegisterView**

Same pattern — `SignInWithAppleButton(mode: .register(flowId: flow.id), ...)` after the Google one.

- [ ] **Step 4: Build to verify it compiles**

```bash
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp \
  -sdk iphonesimulator -destination "platform=iOS Simulator,id=$UDID" build
```
Expected: BUILD SUCCEEDED.

- [ ] **Step 5: Run all unit tests — confirm no regression**

```bash
xcodebuild -xctestrun "$XCTESTRUN" \
  -destination "platform=iOS Simulator,id=$UDID" \
  -only-testing:SampleAppTests test-without-building
```
Expected: All ~30 tests still pass (now 3 more for Apple).

- [ ] **Step 6: Commit**

```bash
git add ios/SampleApp/SampleApp/Screens/SignInWithAppleButton.swift \
        ios/SampleApp/SampleApp/Screens/LoginView.swift \
        ios/SampleApp/SampleApp/Screens/RegisterView.swift
git commit -m "feat(ios): wire Sign in with Apple into login + register screens"
```

---

### Task 4: Settings link/unlink for Apple + Jsonnet mapper

**Files:**
- Modify: `ios/SampleApp/SampleApp/Screens/SettingsView.swift` — extend `linked` heuristic to take a provider name; add per-provider Link/Unlink buttons.
- Create: `scripts/oidc-mapper-apple.jsonnet` — claims → traits mapper.

- [ ] **Step 1: Refactor SettingsView's linked detection to take a provider name**

The current `linked` computed property (Plan D) hardcodes Google. Refactor:

```swift
/// Heuristic: if the flow contains an unlink button for the given provider
/// id, the account is currently linked. Kratos exposes `unlink` / `link`
/// button nodes in the OIDC group.
private func isLinked(provider: String) -> Bool {
    guard let flow else { return false }
    return flow.ui.nodes.contains { node in
        guard node.group == .oidc, case let .input(attrs) = node.attributes else { return false }
        return attrs.name == "unlink" && attrs.value?.stringValue == provider
    }
}
```

Replace usages of `linked` with `isLinked(provider: GoogleSignInClient.defaultProviderId)` for the Google button.

Add a new property + button for Apple:

```swift
private let appleProviderId = "apple"

// In the body, below the Google section:
Button(isLinked(provider: appleProviderId) ? "Unlink Apple" : "Link Apple") {
    Task { await toggleApple(flowId: flow.id) }
}
.buttonStyle(.bordered)
.accessibilityIdentifier(isLinked(provider: appleProviderId) ? "unlinkApple" : "linkApple")
```

- [ ] **Step 2: Add toggleApple helper**

```swift
private func toggleApple(flowId: String) async {
    let token = state.sessionStore.load() ?? ""
    let settings = SettingsClient()
    do {
        if isLinked(provider: appleProviderId) {
            let updated = try await settings.submitOIDCUnlink(
                flowId: flowId, provider: appleProviderId, sessionToken: token
            )
            self.flow = updated
            self.oidcMessage = "Apple unlinked."
        } else {
            let nonce = RawNonce.generate()
            let presenter = UIApplication.shared.topMostViewController()?.view.window
            let appleToken = try await ASAuthorizationTokenProvider().requestIDToken(presenter: presenter, nonce: nonce)
            let updated = try await settings.submitOIDCLink(
                flowId: flowId, provider: appleProviderId,
                idToken: appleToken.jwt, nonce: appleToken.nonce,
                sessionToken: token
            )
            self.flow = updated
            self.oidcMessage = "Apple linked."
        }
    } catch {
        self.oidcMessage = "Failed: \(error)"
    }
}
```

- [ ] **Step 3: Write the Jsonnet mapper**

Create `scripts/oidc-mapper-apple.jsonnet`:

```jsonnet
local claims = std.extVar('claims');
{
  identity: {
    traits: {
      // Apple always provides email (or a private relay).
      email: std.get(claims, 'email', ''),
      // Name comes ONLY on first authorization. Map gracefully when absent.
      name: {
        first: std.get(claims, 'given_name', ''),
        last: std.get(claims, 'family_name', ''),
      },
    },
  } + (
    // Apple's email_verified is always true (Apple controls the email/relay).
    if std.get(claims, 'email', '') != '' then {
      verifiable_addresses: [
        { value: claims.email, via: 'email', verified: true, status: 'completed' },
      ],
    } else {}
  ),
}
```

- [ ] **Step 4: Build + run tests**

```bash
xcodebuild ... build
xcodebuild ... -only-testing:SampleAppTests test-without-building
```
Expected: BUILD SUCCEEDED, all tests still pass.

- [ ] **Step 5: Commit**

```bash
git add ios/SampleApp/SampleApp/Screens/SettingsView.swift scripts/oidc-mapper-apple.jsonnet
git commit -m "feat(ios): add Apple link/unlink to SettingsView + Jsonnet mapper"
```

---

### Task 5: setup-apple-provider.md

**Files:**
- Create: `scripts/setup-apple-provider.md`

- [ ] **Step 1: Write the manual setup checklist**

```markdown
# Sign in with Apple — manual setup

These steps require a paid Apple Developer account ($99/year). Without
it, the iOS code still compiles + the wire-format tests pass; only the
live integration test against Ory is blocked.

Total time: ~20 minutes.

## 1. Create an Apple Service ID

1. Open https://developer.apple.com/account/resources/identifiers/list
2. **+** → **Services IDs** → Continue.
3. Description: `Kratos native sample`
4. Identifier: `com.ory.kratosnativesamples.SampleApp.signin`
   (or any reverse-domain string; copy this — it's the `client_id` in Ory)
5. Continue → Register.
6. Click into the new Service ID → enable **Sign In with Apple** → Configure:
   - **Primary App ID**: pick `com.ory.kratosnativesamples.SampleApp`
     (must match the iOS app's bundle ID).
   - **Domains and Subdomains**: your Ory project's SDK URL host, e.g.
     `kind-mcclintock-qx0pdhsq4v.projects.oryapis.com`
   - **Return URLs**: leave blank for now — fill in step 5.
7. Save.

## 2. Create a Sign In with Apple key

1. https://developer.apple.com/account/resources/authkeys/list
2. **+** → name `Kratos native sample SiwA` → enable **Sign In with Apple** →
   Configure → pick the same Primary App ID.
3. Continue → Register → **Download** the `.p8` file. **You can only
   download once.** Note the **Key ID**.

## 3. Find your Apple Team ID

Top-right of any Apple Developer Portal page, under your name. It's a
10-character alphanumeric like `ABCD1234EF`.

## 4. Update `.env`

```
APPLE_SERVICE_ID=com.ory.kratosnativesamples.SampleApp.signin
APPLE_TEAM_ID=ABCD1234EF
APPLE_KEY_ID=XYZW5678GH
APPLE_PRIVATE_KEY_PATH=/absolute/path/to/AuthKey_XYZW5678GH.p8
```

`*.p8` is gitignored. Keep the file outside the repo.

Run `./scripts/generate-secrets.sh` so iOS picks up the Service ID.

## 5. Configure the Apple provider in Ory

1. Open https://console.ory.sh/projects/$ORY_PROJECT_ID/social-signin
2. **Add Social Sign-In Provider** → **Apple**.
3. Set:
   - **Provider ID**: `apple` (override the auto-generated suffix; this
     matches what the iOS code submits).
   - **Client ID**: paste your `APPLE_SERVICE_ID`.
   - **Team ID**: paste your `APPLE_TEAM_ID`.
   - **Private Key ID**: paste your `APPLE_KEY_ID`.
   - **Private Key**: paste the entire `.p8` contents (`-----BEGIN PRIVATE KEY-----` ... `-----END PRIVATE KEY-----`).
   - **Mapper**: paste `scripts/oidc-mapper-apple.jsonnet`.
   - **Scope**: leave default (`name email`).
   - **Additional id_token audiences**: add the iOS bundle ID
     `com.ory.kratosnativesamples.SampleApp` so native iOS submits work.
4. Save. Copy the auto-generated provider id from the URL bar (often
   `apple-<suffix>`). If the Console didn't let you set it to plain `apple`,
   set `APPLE_PROVIDER_ID=apple-<suffix>` in `.env` and re-run
   `./scripts/generate-secrets.sh`.

## 6. Set the Return URL in Apple Developer Portal

1. Back at https://developer.apple.com/account/resources/identifiers/list
2. Click your Service ID → Configure Sign In with Apple → **Return URLs**
3. Add: `https://<ory-sdk-host>/self-service/methods/oidc/callback/apple`
   (substitute the actual provider id if it has a suffix).
4. Save.

## 7. Audience invariant

Apple's native iOS sign-in issues an id_token with `aud = <bundle ID>`
(NOT the Service ID). Either:
- the provider's `client_id` is the bundle ID, or
- the bundle ID appears in `additional_id_token_audiences`.

The setup above adds the bundle ID to `additional_id_token_audiences`,
which is the recommended pattern (the Service ID stays as `client_id`
for the OAuth flow that Android web-redirect uses).
```

- [ ] **Step 2: Commit**

```bash
git add scripts/setup-apple-provider.md
git commit -m "docs(scripts): add Apple Service ID + .p8 key setup checklist"
```

---

### Task 6: social-apple.mdx with iOS native + Android web-redirect tabs

**Files:**
- Create: `docs/native/social-apple.mdx`
- Create: `docs/native/social-apple-manual-test.md`
- Modify: `docs/getting-started/swift-ios.mdx` — Next-steps link
- Modify: `docs/getting-started/kotlin-android.mdx` — Next-steps link

- [ ] **Step 1: Write social-apple-manual-test.md**

```markdown
# Sign in with Apple — manual test checklist

## Prerequisites

- All of `scripts/setup-apple-provider.md` complete.
- A paid Apple Developer account (required to configure the Apple provider in Ory).
- An Apple ID for testing (use your real one or a sandbox account from App Store Connect).

## iOS

### 1. Fresh signup

1. Launch the app on the simulator (or device).
2. On the Sign in screen, tap **Sign in with Apple** (the official Apple-styled button below "Continue with Google").
3. Apple's system sheet appears. Authenticate with the test Apple ID.
4. Choose what to share: **Use my email** OR **Hide My Email** (private relay).
5. Expect: signed-in home screen showing the email (real or relay).

**Verify in Ory Console:** the new identity has `traits.email`, optionally `traits.name.first` / `traits.name.last`. Credentials list shows `oidc:apple-<suffix>:<sub>`.

### 2. Sign-out + sign-in

Sign out, tap **Sign in with Apple** again. Expect: signed back in. Note that the name fields are NOT included in the second response — Apple only sends the name on the first authorization.

### 3. Hide-my-email path

(If step 1 used real email, do this with a fresh Apple ID or after revoking the app under Settings → Apple ID.)

Tap Sign in with Apple → choose **Hide My Email**. Expect: signed in. Identity's email is `<random>@privaterelay.appleid.com`.

### 4. Link Apple from a password account

1. Register a password identity. Sign in. Open Settings.
2. Tap **Link Apple** → authenticate.
3. Sign out. Tap **Sign in with Apple**. Expect: signed in as the original password identity.

### 5. Unlink Apple

In Settings, tap **Unlink Apple**. Sign out. Tap Sign in with Apple. Expect: a NEW identity is created.

### 6. Revoke from Apple ID Settings (negative)

1. Settings (iOS) → Apple ID → Password & Security → Apps Using Apple ID → revoke this app.
2. Re-launch the app, tap Sign in with Apple. Expect: Apple's sheet treats it as first-time authorization (asks for name/email sharing again). The previous Ory identity is orphaned (still exists with its credentials).

## Android

Apple ships no native Android SDK. The sample app does NOT have a Sign-in-with-Apple button on Android. The recommended pattern is a Custom Tabs web-redirect:

1. App opens `https://<ory-sdk>/self-service/methods/oidc/auth/<flow-id>?provider=apple-<suffix>` in Custom Tabs.
2. Apple's web sheet runs.
3. Apple POSTs back to Ory's callback URL.
4. Ory completes the flow and redirects to your app's deep link (e.g. `<scheme>://callback?flow=<id>`).
5. App parses the deep link and fetches the final session via the flow id.

This is documented in `docs/native/social-apple.mdx` Android tab. No code in the sample because the Custom Tabs flow is generic OAuth — it'd duplicate Ory's existing browser-based docs without adding Apple-specific value.
```

- [ ] **Step 2: Write social-apple.mdx**

```mdx
---
id: native-social-apple
title: Sign in with Apple
sidebar_label: Sign in with Apple
---

import Tabs from '@theme/Tabs';
import TabItem from '@theme/TabItem';
import CodeFromRemote from '@theme/CodeFromRemote';

Apple's `AuthenticationServices` framework returns a signed `id_token` JWT after
the user signs in with their Apple ID. Submit that JWT to Kratos's OIDC strategy
on the login or registration flow and Kratos verifies the signature against
Apple's JWKS, maps the claims to your identity schema via Jsonnet, and returns
a session token.

Android has no native Apple SDK. The recommended pattern there is a web-redirect
OAuth flow opened in Custom Tabs — see the Android tab below.

Source: <a href="https://github.com/ory/kratos-native-apps">ory/kratos-native-apps</a>.

## Setup

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/scripts/setup-apple-provider.md"
/>

## Sign in flow

<Tabs groupId="platform">
<TabItem value="ios" label="Swift (iOS)">

The auth-layer client wraps `ASAuthorizationAppleIDProvider` behind a
stub-able protocol so unit tests don't drive the system Sign In with Apple
sheet:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/AppleTokenProvider.swift"
/>

The nonce uses the same single-value design as Google — Apple sees the SHA-256
hex; Kratos's `id_token_nonce` field receives the same value:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/Nonce.swift"
/>

The `AppleSignInClient` puts it together:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/AppleSignInClient.swift"
/>

The Sign In with Apple button uses Apple's official `ASAuthorizationAppleIDButton`
wrapped for SwiftUI:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Screens/SignInWithAppleButton.swift"
/>

Drop it below the Google button on both your login and registration screens.

</TabItem>
<TabItem value="android" label="Kotlin (Android) — web-redirect">

Apple ships no native Android SDK. The correct Android pattern is a
web-redirect flow opened in Custom Tabs:

```kotlin
// 1. Initialize a Kratos login flow:
val flow = LoginClient().initLoginFlow()

// 2. Open Custom Tabs at Kratos's OIDC initiator URL with provider=apple:
val intent = CustomTabsIntent.Builder().build()
val url = "${BuildConfig.ORY_SDK_URL}/self-service/methods/oidc/auth/${flow.id}?provider=apple"
intent.launchUrl(this, Uri.parse(url))

// 3. The app must register a deep link to receive the final callback.
//    AndroidManifest.xml:
//
//    <intent-filter android:autoVerify="true">
//      <action android:name="android.intent.action.VIEW"/>
//      <category android:name="android.intent.category.DEFAULT"/>
//      <category android:name="android.intent.category.BROWSABLE"/>
//      <data android:scheme="orysample" android:host="callback"/>
//    </intent-filter>
//
//    Configure the deep link as the "Allowed Return URL" in the Ory project.

// 4. In the Activity that handles the deep link, fetch the session via the
//    flow id and store the session token.
```

This sample app does NOT implement the Custom Tabs flow because it's generic
OAuth boilerplate that would duplicate Ory's browser-based integration docs
without adding Apple-specific value. If you need a working Android Apple
sample, follow the [Ory browser-redirect quickstart](https://www.ory.sh/docs/getting-started/integrate-auth/android).

</TabItem>
</Tabs>

## Account linking

<Tabs groupId="platform">
<TabItem value="ios" label="Swift (iOS)">

Once a user is signed in, `SettingsClient.submitOIDCLink` and `submitOIDCUnlink`
work for Apple the same way they do for Google. The `Link Apple` / `Unlink
Apple` button in `SettingsView` reuses `ASAuthorizationTokenProvider`
directly to obtain a fresh id_token before calling `submitOIDCLink`.

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/SettingsClient.swift"
/>

</TabItem>
<TabItem value="android" label="Kotlin (Android)">

Same web-redirect pattern as sign-in, but pointed at
`/self-service/settings/methods/oidc/<flow-id>?link=apple-<suffix>` (with the
session token set as a cookie or `X-Session-Token` header for the redirect
context).

</TabItem>
</Tabs>

## Common traps

1. **Name comes only on first authorization.** Apple returns `fullName`
   only the first time a user signs in. Subsequent sign-ins return nil.
   The Jsonnet mapper handles this gracefully (defaults to empty strings);
   the schema makes `name` optional. If you absolutely need the name on
   every sign-in, persist it client-side on first auth and resubmit via
   the registration flow's missing-trait recovery path on the second.

2. **Email may be a private relay.** Apple proxies user emails via
   `<random>@privaterelay.appleid.com`. Don't try to send mail to the
   literal address — use Apple's mail relay service via your verified
   sending domain.

3. **Bundle ID is the audience for native iOS.** Unlike Google's iOS
   client where the OAuth client ID is the audience, Apple's native iOS
   sign-in uses the **bundle ID** as `aud`. Add the bundle ID to the
   provider's `additional_id_token_audiences` (or use it as `client_id`).

4. **Service ID is for the OAuth dance, not for native iOS.** The Apple
   Service ID (`client_id` in the Ory config) is what Apple uses to
   identify your "app" during the OAuth flow. For native iOS, the JWT's
   `aud` is the bundle ID, NOT the Service ID. Conflating these is a
   common cause of "audience mismatch" errors.

5. **Revocation is silent.** When a user revokes Sign in with Apple
   under Settings → Apple ID, the next sign-in starts as a fresh
   first-time authorization. The previous Ory identity is orphaned.
   Treat this as a sign-out event.

6. **Simulator limitations.** Sign in with Apple works on the iOS
   simulator using the Mac's signed-in Apple ID, but the JWT it issues
   may have a different `aud` than a real-device JWT. Test on a real
   device before shipping if you can.

## Manual test checklist

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/docs/native/social-apple-manual-test.md"
/>
```

- [ ] **Step 3: Update landing pages**

`docs/getting-started/swift-ios.mdx` — append to Next-steps:

```mdx
- [Sign in with Apple](../native/social-apple.mdx) — native id_token submit via AuthenticationServices.
```

`docs/getting-started/kotlin-android.mdx` — append to Next-steps:

```mdx
- [Sign in with Apple](../native/social-apple.mdx) — Android web-redirect pattern (no native SDK).
```

- [ ] **Step 4: Commit**

```bash
git add docs/native/social-apple.mdx docs/native/social-apple-manual-test.md \
        docs/getting-started/swift-ios.mdx docs/getting-started/kotlin-android.mdx
git commit -m "docs(native): add social-apple.mdx (iOS native + Android web-redirect)"
```

---

### Task 7: Update README to reference Apple

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Verify Apple line in Flows-covered**

The handoff-prep commit (f5a4200) already added the Apple line to README:

```markdown
- **Social sign-in with Apple** (`AuthenticationServices` on iOS native; Custom Tabs web-redirect on Android since Apple ships no native Android SDK) — [docs/native/social-apple.mdx](./docs/native/social-apple.mdx)
```

Verify the link works (the file now exists from Task 6). No edit needed if so.

- [ ] **Step 2: Verify and commit if needed**

```bash
git diff --quiet -- README.md && echo "no changes" || git commit -am "docs(readme): no-op verify after Apple page lands"
```

---

## Self-review notes

**Spec coverage check:**
- ✅ iOS Apple sign-in via AuthenticationServices — Tasks 1, 2, 3.
- ✅ Apple-specific gotchas (name-once, private relay, bundle-id audience, revocation, simulator limits) — documented in Plan F header AND callouts in social-apple.mdx.
- ✅ Account linking — Task 4.
- ✅ Jsonnet mapper for Apple claims — Task 4.
- ✅ Setup doc — Task 5.
- ✅ MDX page with iOS + Android tabs — Task 6.
- ✅ Manual test checklist — Task 6 (social-apple-manual-test.md).
- ✅ Android: doc-only as roadmap specified (no sample code).

**Deliberately not in scope:**
- Live test against real Apple provider — requires paid Apple developer account; manual checklist covers the path.
- Android Apple sample code — roadmap explicitly said pointer-to-web-redirect-only.
- Apple-specific `additional_id_token_audiences` patches via script — Apple Developer Portal has no public API.

**Risks:**
- The Apple Service ID flow is brittle if the user mismatches the provider id between Apple Developer Portal Return URLs and the Ory provider id. The setup doc (Task 5) includes a verification step.
- `ASAuthorizationAppleIDButton` styling is Apple's responsibility but if the host app's color scheme changes, the button may need `style: .whiteOutline` instead of `.black`. Sample uses black; users can change it.
- Revocation handling is documented but not code — there's no token-refresh path in the sample. If a user revokes Apple, the existing session token still works until expiry, then sign-in fails. Acceptable for the sample.

**Type-consistency check:**
- `AppleIDToken` (Task 1) → consumed by `AppleSignInClient` (Task 2), `SettingsView` (Task 4). All access `.jwt`, `.nonce.sha256Hex`, `.givenName`, `.familyName`, `.email`, `.userIdentifier` consistently.
- `AppleSignInClient.providerId` defaults to `"apple"` — matches the manual setup-apple-provider.md instruction to override the Console's auto-suffix.
- `OIDCStepResult` (Plan D) reused — `.signedIn(envelope)` and `.continueFlow(flow)` cases unchanged.
- `RawNonce` (Plan D) reused — `.sha256Hex` is the value submitted to both Apple's `request.nonce` and Kratos's `id_token_nonce`.
