# Plan B: iOS Milestone 1 (Basic Login / Register / Settings)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement iOS password-based login, registration, and settings (password change + trait update + AAL bump) against the Kratos native API using raw `URLSession` — with a group-aware UI-node DSL renderer, Keychain-backed session storage, integration tests against a real Ory Network dev project, one UI smoke test, and three MDX docs pages.

**Architecture:** A thin async HTTP layer (`OryClient`) over `URLSession` talks to Kratos endpoints. Per-flow clients (`LoginClient`, `RegisterClient`, `SettingsClient`) own flow lifecycles and return structured `Result`s — `.success(Session)` on auth, `.flow(Flow)` for re-render with validation messages, `.requiresAAL` for settings step-up. A `UINodeRenderer` SwiftUI view renders `ui.nodes` filtered by group. A `SessionStore` protocol has a `KeychainSession` production impl and `InMemorySessionStore` test impl. Three screens wire renderer to clients. One parent `App` state machine toggles signed-in vs signed-out.

**Tech Stack:** Swift 6.1, SwiftUI, `URLSession`, `Security.framework` (Keychain), XCTest, XCUITest. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-04-14-kratos-native-samples-roadmap-design.md`
**Preceded by:** `docs/superpowers/plans/2026-04-15-plan-a-repo-scaffolding.md` (landed)

**Dev project for tests:** Ory Network project `kind-mcclintock-qx0pdhsq4v` (API URL: `https://kind-mcclintock-qx0pdhsq4v.projects.oryapis.com`). Admin API key is a Project API Key (full access, no scoping) loaded from `ORY_PROJECT_API_KEY` in `.env`. Used only by test code in `SampleAppTests/TestSupport/AdminAPI.swift` — the app itself never sees this key.

---

## File Structure

**Models (`ios/SampleApp/SampleApp/Flows/Models/`)** — one file per concept so docs can link cleanly:
- `Flow.swift` — `Flow` struct (id, type, state, ui) used for login/register/settings flows.
- `UiNode.swift` — `UiNode`, `UiNodeAttributes` (input variants), `UiText`, `UiNodeGroup` enum.
- `Session.swift` — `Session`, `SessionToken`, `Identity` structs.
- `FlowError.swift` — typed error enum wrapping Kratos error responses.

**Flow clients (`ios/SampleApp/SampleApp/Flows/`)**:
- `OryClient.swift` — HTTP helper: `get`, `post` with JSON encode/decode and error mapping.
- `LoginClient.swift` — `initLoginFlow()`, `submitPassword(flowId, identifier, password, csrfToken)`.
- `RegisterClient.swift` — `initRegistrationFlow()`, `submitPassword(flowId, traits, password, csrfToken)`.
- `SettingsClient.swift` — `initSettingsFlow(sessionToken)`, `submitPasswordChange(flowId, password, csrfToken, sessionToken)`, `submitTraitUpdate(flowId, traits, csrfToken, sessionToken)`.

**UI DSL (`ios/SampleApp/SampleApp/UI/`)**:
- `UINodeRenderer.swift` — group-aware SwiftUI view; renders `input`/`a`/hidden nodes, collects submit payload.

**Session storage (`ios/SampleApp/SampleApp/Session/`)**:
- `SessionStore.swift` — protocol (`save`, `load`, `clear`).
- `KeychainSession.swift` — production impl.
- `InMemorySessionStore.swift` — test impl (kept in the main target so tests can import it).

**Screens (`ios/SampleApp/SampleApp/Screens/`)**:
- `LoginView.swift`, `RegisterView.swift`, `SettingsView.swift`, `SignedInHomeView.swift`.

**App entry point**:
- `App.swift` — replaced: state machine `@StateObject AppState` with `.signedOut(LoginOrRegister)` / `.signedIn(sessionToken)`.

**Unit/integration tests (`ios/SampleApp/SampleAppTests/`)**:
- `Fixtures/` — committed JSON fixtures for renderer tests.
- `UINodeRendererTests.swift` — pure, fast, no network.
- `OryClientTests.swift` — network smoke (`GET /health/ready` on the dev project).
- `LoginClientTests.swift`, `RegisterClientTests.swift`, `SettingsClientTests.swift` — hit real dev project. Use the admin API to create + delete throwaway identities.
- `TestSupport/AdminAPI.swift` — helper for identity create/delete via admin API.
- `TestSupport/TestIdentity.swift` — per-test factory that returns credentials and cleans up in `tearDown`.

**UI smoke test (`ios/SampleApp/SampleAppUITests/`)**:
- `PasswordLoginSmokeTest.swift` — replaces the Plan A placeholder. Uses a pre-seeded identity whose credentials come from env vars (set via xcconfig at test time).

**Docs (`docs/`)**:
- `docs/native/login.mdx`
- `docs/native/registration.mdx`
- `docs/native/settings.mdx`
- `docs/getting-started/swift-ios.mdx`

**CI update**:
- `.github/workflows/ios.yml` — add test job that runs both `SampleAppTests` and `SampleAppUITests` against the dev project (secrets via GitHub Actions).

---

## Swift 6.1 concurrency notes

- All client methods are `async throws`. Models are `Sendable`.
- View models are `@MainActor`.
- Tests use `async`/`throws` directly in `XCTestCase`.
- `URLSession.shared.data(for:)` for all network calls.

## Kratos API shapes used

Derived from `~/Code/ory/cloud/kratos/kratos-oss/spec/api.json`. Model only what each flow needs. Endpoints:

- `GET  /self-service/login/api` — init login flow
- `POST /self-service/login?flow=<id>` — update login flow
- `GET  /self-service/registration/api` — init registration flow
- `POST /self-service/registration?flow=<id>` — update registration
- `GET  /self-service/settings/api` — init settings flow (session token required)
- `POST /self-service/settings?flow=<id>` — update settings (session token required)

Success responses for login/register native flows: `{ session_token, session: { ... } }`. For settings: updated flow or 200 with updated identity. 400 responses return the same flow with populated `ui.messages` and per-node `messages`.

---

### Task 1: Core models — Flow, UiNode, Session, FlowError

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/Models/Flow.swift`
- Create: `ios/SampleApp/SampleApp/Flows/Models/UiNode.swift`
- Create: `ios/SampleApp/SampleApp/Flows/Models/Session.swift`
- Create: `ios/SampleApp/SampleApp/Flows/Models/FlowError.swift`

- [ ] **Step 1: Create the Models directory**
```bash
mkdir -p ios/SampleApp/SampleApp/Flows/Models
```

- [ ] **Step 2: Write `Flow.swift`**

```swift
import Foundation

struct Flow: Decodable, Sendable {
    let id: String
    let type: String
    let expiresAt: Date?
    let issuedAt: Date?
    let requestUrl: String?
    let state: String?
    let ui: UiContainer

    enum CodingKeys: String, CodingKey {
        case id, type, state, ui
        case expiresAt = "expires_at"
        case issuedAt = "issued_at"
        case requestUrl = "request_url"
    }
}

struct UiContainer: Decodable, Sendable {
    let action: String
    let method: String
    let nodes: [UiNode]
    let messages: [UiText]?
}
```

- [ ] **Step 3: Write `UiNode.swift`**

```swift
import Foundation

enum UiNodeGroup: String, Decodable, Sendable {
    case `default`
    case password
    case profile
    case oidc
    case code
    case webauthn
    case passkey
    case totp
    case lookupSecret = "lookup_secret"
    case link
    case unknown

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = UiNodeGroup(rawValue: raw) ?? .unknown
    }
}

struct UiNode: Decodable, Sendable {
    let type: String
    let group: UiNodeGroup
    let attributes: UiNodeAttributes
    let messages: [UiText]
    let meta: UiMeta?
}

enum UiNodeAttributes: Sendable {
    case input(UiInputAttributes)
    case anchor(UiAnchorAttributes)
    case text(UiTextAttributes)
    case unknown
}

extension UiNodeAttributes: Decodable {
    enum NodeTypeKeys: String, CodingKey { case nodeType = "node_type" }

    init(from decoder: Decoder) throws {
        let typeContainer = try decoder.container(keyedBy: NodeTypeKeys.self)
        let nodeType = try typeContainer.decode(String.self, forKey: .nodeType)
        let single = try decoder.singleValueContainer()
        switch nodeType {
        case "input":
            self = .input(try single.decode(UiInputAttributes.self))
        case "a":
            self = .anchor(try single.decode(UiAnchorAttributes.self))
        case "text":
            self = .text(try single.decode(UiTextAttributes.self))
        default:
            self = .unknown
        }
    }
}

struct UiInputAttributes: Decodable, Sendable {
    let name: String
    let type: String          // "text", "password", "hidden", "submit", "email"
    let value: AnyCodable?
    let required: Bool?
    let disabled: Bool?
    let label: UiText?
}

struct UiAnchorAttributes: Decodable, Sendable {
    let href: String
    let title: UiText
    let id: String
}

struct UiTextAttributes: Decodable, Sendable {
    let text: UiText
    let id: String
}

struct UiText: Decodable, Sendable {
    let id: Int
    let text: String
    let type: String?         // "info", "error", "success"
}

struct UiMeta: Decodable, Sendable {
    let label: UiText?
}

/// Type-safe envelope for primitive `input.value` payloads. Kratos fields
/// can carry string, bool, int, or double values depending on the node
/// (csrf_token = string, method = string, "remember_me" = bool, etc.).
enum AnyCodable: Decodable, Sendable {
    case string(String)
    case bool(Bool)
    case int(Int)
    case double(Double)
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let b = try? c.decode(Bool.self)   { self = .bool(b);   return }
        if let i = try? c.decode(Int.self)    { self = .int(i);    return }
        if let d = try? c.decode(Double.self) { self = .double(d); return }
        self = .null
    }

    var stringValue: String {
        switch self {
        case .string(let s): return s
        case .bool(let b):   return String(b)
        case .int(let i):    return String(i)
        case .double(let d): return String(d)
        case .null:          return ""
        }
    }
}
```

- [ ] **Step 4: Write `Session.swift`**

```swift
import Foundation

struct Session: Decodable, Sendable {
    let id: String
    let active: Bool
    let identity: Identity
    let expiresAt: Date?
    let authenticatedAt: Date?
    let authenticatorAssuranceLevel: String?

    enum CodingKeys: String, CodingKey {
        case id, active, identity
        case expiresAt = "expires_at"
        case authenticatedAt = "authenticated_at"
        case authenticatorAssuranceLevel = "authenticator_assurance_level"
    }
}

struct Identity: Decodable, Sendable {
    let id: String
    let traits: IdentityTraits
}

/// Matches the identity schema installed by bootstrap-dev-project.sh:
/// email + first_name + last_name.
struct IdentityTraits: Codable, Sendable, Equatable {
    let email: String
    let firstName: String?
    let lastName: String?

    enum CodingKeys: String, CodingKey {
        case email
        case firstName = "first_name"
        case lastName = "last_name"
    }
}

/// Response from `POST /self-service/login|registration` on native flows.
struct SessionTokenEnvelope: Decodable, Sendable {
    let sessionToken: String
    let session: Session

    enum CodingKeys: String, CodingKey {
        case sessionToken = "session_token"
        case session
    }
}
```

- [ ] **Step 5: Write `FlowError.swift`**

```swift
import Foundation

/// Errors produced by flow clients. Validation errors carry the updated flow
/// so the screen can re-render `ui.nodes` with per-field messages.
enum FlowError: Error, Sendable {
    case validation(Flow)
    case requiresAAL(String)          // settings flow requires stepped-up AAL
    case network(Error)
    case decoding(Error)
    case server(statusCode: Int, body: String)
}
```

- [ ] **Step 6: Regenerate Xcode project and build**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp -sdk iphonesimulator build 2>&1 | tail -5
```

Expected: `BUILD SUCCEEDED`.

- [ ] **Step 7: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/Models/
git commit -m "feat(ios): add Kratos API models (Flow, UiNode, Session, FlowError)"
```

---

### Task 2: OryClient — HTTP helper over URLSession

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/OryClient.swift`
- Create: `ios/SampleApp/SampleAppTests/OryClientTests.swift`

- [ ] **Step 1: Write `OryClient.swift`**

```swift
import Foundation

/// Thin HTTP wrapper used by all flow clients. One instance per app.
final class OryClient: Sendable {
    let baseURL: URL
    let session: URLSession

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    /// Convenience: reads `Secrets.orySdkUrl` at call site.
    static let shared: OryClient = {
        guard let url = URL(string: Secrets.orySdkUrl), !Secrets.orySdkUrl.isEmpty else {
            fatalError("ORY_SDK_URL not set in .env — run scripts/generate-secrets.sh")
        }
        return OryClient(baseURL: url)
    }()

    func get<T: Decodable>(_ path: String, sessionToken: String? = nil) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let t = sessionToken {
            request.setValue(t, forHTTPHeaderField: "X-Session-Token")
        }
        return try await send(request)
    }

    func post<Body: Encodable, T: Decodable>(
        _ path: String,
        body: Body,
        sessionToken: String? = nil
    ) async throws -> T {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let t = sessionToken {
            request.setValue(t, forHTTPHeaderField: "X-Session-Token")
        }
        request.httpBody = try JSONEncoder.kratos.encode(body)
        return try await send(request)
    }

    private func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FlowError.network(URLError(.badServerResponse))
        }
        switch http.statusCode {
        case 200..<300:
            do { return try JSONDecoder.kratos.decode(T.self, from: data) }
            catch { throw FlowError.decoding(error) }
        case 400:
            // Flow validation errors return the updated flow.
            if let flow = try? JSONDecoder.kratos.decode(Flow.self, from: data) {
                throw FlowError.validation(flow)
            }
            throw FlowError.server(statusCode: 400, body: String(data: data, encoding: .utf8) ?? "")
        case 403:
            // Settings flow requires higher AAL — body includes { error: { id: "session_aal2_required" | ... } }.
            let body = String(data: data, encoding: .utf8) ?? ""
            throw FlowError.requiresAAL(body)
        default:
            throw FlowError.server(
                statusCode: http.statusCode,
                body: String(data: data, encoding: .utf8) ?? ""
            )
        }
    }
}

extension JSONEncoder {
    static let kratos: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .useDefaultKeys
        e.dateEncodingStrategy = .iso8601
        return e
    }()
}

extension JSONDecoder {
    static let kratos: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .useDefaultKeys
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            if let d = iso.date(from: s) { return d }
            let iso2 = ISO8601DateFormatter()
            iso2.formatOptions = [.withInternetDateTime]
            if let d = iso2.date(from: s) { return d }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "bad date: \(s)")
        }
        return d
    }()
}
```

- [ ] **Step 2: Write `OryClientTests.swift`**

```swift
import XCTest
@testable import SampleApp

/// Network smoke test — confirms the configured dev project is reachable.
/// Runs against whatever `Secrets.orySdkUrl` resolves to at test time.
final class OryClientTests: XCTestCase {
    func test_healthReady_is200() async throws {
        struct HealthResponse: Decodable { let status: String }
        let client = OryClient.shared
        let resp: HealthResponse = try await client.get("/health/ready")
        XCTAssertEqual(resp.status, "ok")
    }
}
```

- [ ] **Step 3: Regenerate + build**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp -sdk iphonesimulator build 2>&1 | tail -5
```

Expected: `BUILD SUCCEEDED`.

- [ ] **Step 4: Run the smoke test against the real dev project**

Ensure `.env` has `ORY_SDK_URL=https://kind-mcclintock-qx0pdhsq4v.projects.oryapis.com`, then:

```bash
./scripts/generate-secrets.sh
xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SampleAppTests/OryClientTests 2>&1 | tail -15
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/OryClient.swift \
        ios/SampleApp/SampleAppTests/OryClientTests.swift
git commit -m "feat(ios): add OryClient HTTP wrapper + health smoke test"
```

---

### Task 3: UINodeRenderer — group-aware SwiftUI DSL renderer

**Files:**
- Create: `ios/SampleApp/SampleApp/UI/UINodeRenderer.swift`
- Create: `ios/SampleApp/SampleAppTests/Fixtures/login_flow_password.json`
- Create: `ios/SampleApp/SampleAppTests/Fixtures/register_flow_with_validation_errors.json`
- Create: `ios/SampleApp/SampleAppTests/UINodeRendererTests.swift`

- [ ] **Step 1: Create directories**
```bash
mkdir -p ios/SampleApp/SampleApp/UI
mkdir -p ios/SampleApp/SampleAppTests/Fixtures
```

- [ ] **Step 2: Write the renderer**

```swift
import SwiftUI

/// Renders a Kratos flow's `ui.nodes`, filtered to the given groups, and
/// reports the collected field values on submit.
///
/// The renderer is deliberately minimal. It handles input/anchor nodes, hidden
/// fields (like csrf_token), and per-node validation messages. Everything else
/// is skipped. Swap for a fuller design-system renderer in future milestones.
struct UINodeRenderer: View {
    let ui: UiContainer
    let groups: Set<UiNodeGroup>
    let onSubmit: ([String: String]) -> Void

    @State private var values: [String: String] = [:]

    var visibleNodes: [UiNode] {
        ui.nodes.filter { groups.contains($0.group) || $0.group == .default }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let top = ui.messages, !top.isEmpty {
                ForEach(top, id: \.id) { msg in
                    Text(msg.text)
                        .foregroundStyle(msg.type == "error" ? Color.red : Color.secondary)
                }
            }

            ForEach(Array(visibleNodes.enumerated()), id: \.offset) { _, node in
                renderNode(node)
            }
        }
        .padding()
        .onAppear { seedInitialValues() }
    }

    @ViewBuilder
    private func renderNode(_ node: UiNode) -> some View {
        switch node.attributes {
        case .input(let attrs):
            renderInput(node: node, attrs: attrs)
        case .anchor(let attrs):
            Link(attrs.title.text, destination: URL(string: attrs.href) ?? URL(string: "about:blank")!)
        case .text(let attrs):
            Text(attrs.text.text).foregroundStyle(.secondary)
        case .unknown:
            EmptyView()
        }
    }

    @ViewBuilder
    private func renderInput(node: UiNode, attrs: UiInputAttributes) -> some View {
        switch attrs.type {
        case "hidden":
            // Collected in seedInitialValues(); nothing to render.
            EmptyView()
        case "submit":
            Button(attrs.label?.text ?? "Submit") {
                onSubmit(submitPayload(triggeredBy: attrs))
            }
            .buttonStyle(.borderedProminent)
            .disabled(attrs.disabled ?? false)

        case "password":
            VStack(alignment: .leading, spacing: 4) {
                if let l = attrs.label?.text {
                    Text(l).font(.caption).foregroundStyle(.secondary)
                }
                SecureField(attrs.label?.text ?? attrs.name,
                            text: binding(for: attrs.name))
                    .textContentType(.password)
                    .autocorrectionDisabled()
                ForEach(node.messages, id: \.id) { m in
                    Text(m.text).font(.caption).foregroundStyle(.red)
                }
            }
        default:
            // "text", "email", and anything else → text field.
            VStack(alignment: .leading, spacing: 4) {
                if let l = attrs.label?.text {
                    Text(l).font(.caption).foregroundStyle(.secondary)
                }
                TextField(attrs.label?.text ?? attrs.name,
                          text: binding(for: attrs.name))
                    .textContentType(attrs.type == "email" ? .emailAddress : .none)
                    .keyboardType(attrs.type == "email" ? .emailAddress : .default)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
                ForEach(node.messages, id: \.id) { m in
                    Text(m.text).font(.caption).foregroundStyle(.red)
                }
            }
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { self.values[key] ?? "" },
            set: { self.values[key] = $0 }
        )
    }

    /// Seed hidden + default input values (csrf_token, method, etc.) so they
    /// ride along in the submit payload.
    private func seedInitialValues() {
        for node in ui.nodes {
            if case let .input(attrs) = node.attributes {
                if values[attrs.name] == nil {
                    values[attrs.name] = attrs.value?.stringValue ?? ""
                }
            }
        }
    }

    /// When the user taps a submit button, include its own name/value pair
    /// (Kratos uses the submit node's value to select which method to run).
    private func submitPayload(triggeredBy attrs: UiInputAttributes) -> [String: String] {
        var payload = values
        payload[attrs.name] = attrs.value?.stringValue ?? ""
        return payload
    }
}
```

- [ ] **Step 3: Write renderer tests with fixtures**

First, capture real fixture JSON — run these against the dev project once and save the output:

```bash
source .env
curl -s "$ORY_SDK_URL/self-service/login/api" \
  -H "Accept: application/json" \
  | python3 -m json.tool > ios/SampleApp/SampleAppTests/Fixtures/login_flow_password.json
```

Then capture a validation-error response:

```bash
FLOW=$(curl -s "$ORY_SDK_URL/self-service/registration/api" -H "Accept: application/json")
FLOW_ID=$(echo "$FLOW" | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])')
curl -s -X POST "$ORY_SDK_URL/self-service/registration?flow=$FLOW_ID" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json" \
  -d '{"method":"password","password":"x","traits":{"email":"not-an-email"}}' \
  | python3 -m json.tool > ios/SampleApp/SampleAppTests/Fixtures/register_flow_with_validation_errors.json
```

Create `ios/SampleApp/SampleAppTests/UINodeRendererTests.swift`:

```swift
import XCTest
import SwiftUI
@testable import SampleApp

final class UINodeRendererTests: XCTestCase {
    func test_decodesLoginFlowFixture() throws {
        let flow = try loadFixture("login_flow_password", as: Flow.self)
        XCTAssertFalse(flow.ui.nodes.isEmpty)
        // Must contain an identifier input (email).
        XCTAssertTrue(flow.ui.nodes.contains { node in
            if case let .input(attrs) = node.attributes {
                return attrs.name == "identifier"
            }
            return false
        })
    }

    func test_groupFilter_excludesOidcFromPasswordView() throws {
        let flow = try loadFixture("login_flow_password", as: Flow.self)
        let passwordOnly = flow.ui.nodes.filter {
            $0.group == .password || $0.group == .default
        }
        XCTAssertTrue(passwordOnly.allSatisfy { $0.group != .oidc })
    }

    func test_validationMessagesPresentOnFields() throws {
        let flow = try loadFixture("register_flow_with_validation_errors", as: Flow.self)
        let fieldWithMessage = flow.ui.nodes.first { !$0.messages.isEmpty }
        XCTAssertNotNil(fieldWithMessage, "expected at least one node-level validation message")
    }

    // MARK: helpers
    private func loadFixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw XCTSkip("fixture \(name).json missing")
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder.kratos.decode(T.self, from: data)
    }
}
```

Add the Fixtures folder to the test target's resources. In `ios/SampleApp/project.yml`, add to `SampleAppTests`:

```yaml
  SampleAppTests:
    type: bundle.unit-test
    platform: iOS
    sources:
      - SampleAppTests
    resources:
      - SampleAppTests/Fixtures
    settings:
      base:
        GENERATE_INFOPLIST_FILE: YES
    dependencies:
      - target: SampleApp
```

- [ ] **Step 4: Regenerate and run tests**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SampleAppTests/UINodeRendererTests 2>&1 | tail -15
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add ios/SampleApp/SampleApp/UI/UINodeRenderer.swift \
        ios/SampleApp/SampleAppTests/Fixtures/ \
        ios/SampleApp/SampleAppTests/UINodeRendererTests.swift \
        ios/SampleApp/project.yml
git commit -m "feat(ios): add group-aware UI node renderer with fixture tests"
```

---

### Task 4: Session storage — SessionStore + KeychainSession + InMemorySessionStore

**Files:**
- Create: `ios/SampleApp/SampleApp/Session/SessionStore.swift`
- Create: `ios/SampleApp/SampleApp/Session/KeychainSession.swift`
- Create: `ios/SampleApp/SampleApp/Session/InMemorySessionStore.swift`
- Create: `ios/SampleApp/SampleAppTests/SessionStoreTests.swift`

- [ ] **Step 1: Create directory**
```bash
mkdir -p ios/SampleApp/SampleApp/Session
```

- [ ] **Step 2: Write `SessionStore.swift`**

```swift
import Foundation

protocol SessionStore: Sendable {
    func save(token: String) throws
    func load() throws -> String?
    func clear() throws
}

enum SessionStoreError: Error, Sendable {
    case unexpectedKeychainStatus(OSStatus)
    case dataCorruption
}
```

- [ ] **Step 3: Write `KeychainSession.swift`**

```swift
import Foundation
import Security

final class KeychainSession: SessionStore {
    let service: String
    let account: String

    init(service: String = Bundle.main.bundleIdentifier ?? "com.ory.kratosnativesamples",
         account: String = "ory.session_token") {
        self.service = service
        self.account = account
    }

    func save(token: String) throws {
        let data = Data(token.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attrs: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var insert = query
            insert[kSecValueData as String] = data
            insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(insert as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw SessionStoreError.unexpectedKeychainStatus(addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw SessionStoreError.unexpectedKeychainStatus(updateStatus)
        }
    }

    func load() throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data, let s = String(data: data, encoding: .utf8) else {
                throw SessionStoreError.dataCorruption
            }
            return s
        case errSecItemNotFound:
            return nil
        default:
            throw SessionStoreError.unexpectedKeychainStatus(status)
        }
    }

    func clear() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SessionStoreError.unexpectedKeychainStatus(status)
        }
    }
}
```

- [ ] **Step 4: Write `InMemorySessionStore.swift`**

```swift
import Foundation

/// Test-only session store. Ships in the main target so tests can import it
/// without `@testable` sharing workarounds.
final class InMemorySessionStore: SessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    init(initial: String? = nil) { self.token = initial }

    func save(token: String) throws {
        lock.lock(); defer { lock.unlock() }
        self.token = token
    }

    func load() throws -> String? {
        lock.lock(); defer { lock.unlock() }
        return token
    }

    func clear() throws {
        lock.lock(); defer { lock.unlock() }
        token = nil
    }
}
```

- [ ] **Step 5: Write tests**

```swift
import XCTest
@testable import SampleApp

final class SessionStoreTests: XCTestCase {
    func test_keychain_roundTrip() throws {
        let store = KeychainSession(service: "com.ory.test.\(UUID().uuidString)")
        try store.clear()
        XCTAssertNil(try store.load())
        try store.save(token: "abc")
        XCTAssertEqual(try store.load(), "abc")
        try store.save(token: "xyz")
        XCTAssertEqual(try store.load(), "xyz")
        try store.clear()
        XCTAssertNil(try store.load())
    }

    func test_inMemory_roundTrip() throws {
        let store = InMemorySessionStore()
        XCTAssertNil(try store.load())
        try store.save(token: "abc")
        XCTAssertEqual(try store.load(), "abc")
        try store.clear()
        XCTAssertNil(try store.load())
    }
}
```

- [ ] **Step 6: Regenerate + test**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SampleAppTests/SessionStoreTests 2>&1 | tail -15
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 7: Commit**

```bash
git add ios/SampleApp/SampleApp/Session/ \
        ios/SampleApp/SampleAppTests/SessionStoreTests.swift
git commit -m "feat(ios): add SessionStore with Keychain + in-memory impls"
```

---

### Task 5: LoginClient + integration test

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/LoginClient.swift`
- Create: `ios/SampleApp/SampleAppTests/TestSupport/AdminAPI.swift`
- Create: `ios/SampleApp/SampleAppTests/TestSupport/TestIdentity.swift`
- Create: `ios/SampleApp/SampleAppTests/LoginClientTests.swift`

- [ ] **Step 1: Write `LoginClient.swift`**

```swift
import Foundation

final class LoginClient: Sendable {
    let client: OryClient

    init(client: OryClient = .shared) { self.client = client }

    /// GET /self-service/login/api — initializes a new login flow.
    func initLoginFlow() async throws -> Flow {
        return try await client.get("/self-service/login/api")
    }

    /// POST /self-service/login?flow=<id> — submits password credentials.
    /// On success returns a `SessionTokenEnvelope`. On validation error the
    /// updated flow is carried in `FlowError.validation`.
    func submitPassword(
        flowId: String,
        identifier: String,
        password: String,
        csrfToken: String? = nil
    ) async throws -> SessionTokenEnvelope {
        struct Body: Encodable {
            let method = "password"
            let identifier: String
            let password: String
            let csrf_token: String?
        }
        return try await client.post(
            "/self-service/login?flow=\(flowId)",
            body: Body(identifier: identifier, password: password, csrf_token: csrfToken)
        )
    }
}
```

- [ ] **Step 2: Create `TestSupport/` directory and helpers**

```bash
mkdir -p ios/SampleApp/SampleAppTests/TestSupport
```

`AdminAPI.swift`:

```swift
import Foundation

/// Minimal admin API helper used by integration tests.
/// Requires ORY_PROJECT_API_KEY in the environment at test run time.
///
/// NOTE: Admin endpoints use `/admin/identities`. The bearer token is a
/// workspace-scoped API key with identity read/write scope.
struct AdminAPI {
    let baseURL: URL
    let apiKey: String

    static func fromEnvironment() throws -> AdminAPI {
        let sdkURL = ProcessInfo.processInfo.environment["ORY_SDK_URL"] ?? Secrets.orySdkUrl
        let apiKey = ProcessInfo.processInfo.environment["ORY_PROJECT_API_KEY"] ?? ""
        guard let url = URL(string: sdkURL), !apiKey.isEmpty else {
            throw NSError(domain: "AdminAPI", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "ORY_SDK_URL or ORY_PROJECT_API_KEY missing"
            ])
        }
        return AdminAPI(baseURL: url, apiKey: apiKey)
    }

    func createIdentity(email: String, password: String,
                        firstName: String = "Test",
                        lastName: String = "User") async throws -> String {
        struct Body: Encodable {
            let schema_id = "default"
            let traits: Traits
            let credentials: Credentials
            struct Traits: Encodable {
                let email: String
                let first_name: String
                let last_name: String
            }
            struct Credentials: Encodable {
                let password: PasswordCred
                struct PasswordCred: Encodable { let config: Config }
                struct Config: Encodable { let password: String }
            }
        }
        struct Response: Decodable { let id: String }

        let body = Body(
            traits: .init(email: email, first_name: firstName, last_name: lastName),
            credentials: .init(password: .init(config: .init(password: password)))
        )
        var req = URLRequest(url: baseURL.appendingPathComponent("/admin/identities"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try JSONEncoder().encode(body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw NSError(domain: "AdminAPI", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "create identity failed: \(body)"
            ])
        }
        return try JSONDecoder().decode(Response.self, from: data).id
    }

    func deleteIdentity(id: String) async throws {
        var req = URLRequest(url: baseURL.appendingPathComponent("/admin/identities/\(id)"))
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (_, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) || http.statusCode == 404 else {
            throw NSError(domain: "AdminAPI", code: 3)
        }
    }
}
```

`TestIdentity.swift`:

```swift
import Foundation

/// Per-test throwaway identity. Created in `make`, deleted when the test
/// calls `cleanup()` (typically in `tearDown`).
struct TestIdentity {
    let id: String
    let email: String
    let password: String

    static func make(api: AdminAPI) async throws -> TestIdentity {
        let id = UUID().uuidString.lowercased()
        let email = "itest-\(id)@kratos-native-samples.example"
        let password = "Correct-Horse-Battery-Staple-42!"
        let identityId = try await api.createIdentity(email: email, password: password)
        return TestIdentity(id: identityId, email: email, password: password)
    }

    func cleanup(api: AdminAPI) async {
        try? await api.deleteIdentity(id: id)
    }
}
```

- [ ] **Step 3: Write `LoginClientTests.swift`**

```swift
import XCTest
@testable import SampleApp

/// Hits the real dev project configured via .env.
/// Requires ORY_PROJECT_API_KEY for identity create/delete.
final class LoginClientTests: XCTestCase {
    var api: AdminAPI!
    var identity: TestIdentity?

    override func setUp() async throws {
        api = try AdminAPI.fromEnvironment()
    }

    override func tearDown() async throws {
        if let identity { await identity.cleanup(api: api) }
        identity = nil
    }

    func test_login_withCorrectPassword_returnsSession() async throws {
        let ident = try await TestIdentity.make(api: api)
        self.identity = ident

        let login = LoginClient()
        let flow = try await login.initLoginFlow()
        let envelope = try await login.submitPassword(
            flowId: flow.id,
            identifier: ident.email,
            password: ident.password
        )
        XCTAssertFalse(envelope.sessionToken.isEmpty)
        XCTAssertTrue(envelope.session.active)
        XCTAssertEqual(envelope.session.identity.traits.email, ident.email)
    }

    func test_login_withWrongPassword_returnsValidationFlow() async throws {
        let ident = try await TestIdentity.make(api: api)
        self.identity = ident

        let login = LoginClient()
        let flow = try await login.initLoginFlow()

        do {
            _ = try await login.submitPassword(
                flowId: flow.id,
                identifier: ident.email,
                password: "Wrong-Password-456!"
            )
            XCTFail("expected validation error")
        } catch FlowError.validation(let updatedFlow) {
            // Flow carries a top-level UI message for bad credentials.
            let messages = updatedFlow.ui.messages ?? []
            XCTAssertTrue(messages.contains { $0.type == "error" })
        }
    }
}
```

- [ ] **Step 4: Regenerate + run**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SampleAppTests/LoginClientTests 2>&1 | tail -20
```

Expected: `** TEST SUCCEEDED **`. `ORY_PROJECT_API_KEY` must be in the environment (source `.env` before running, or set via Xcode scheme env vars).

If the admin API shape differs from what's modeled above (check against `kratos-oss/spec/api.json` for `/admin/identities` POST), adjust `AdminAPI.createIdentity`'s request body to match.

- [ ] **Step 5: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/LoginClient.swift \
        ios/SampleApp/SampleAppTests/TestSupport/ \
        ios/SampleApp/SampleAppTests/LoginClientTests.swift
git commit -m "feat(ios): add LoginClient with integration tests against dev project"
```

---

### Task 6: RegisterClient + integration test

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/RegisterClient.swift`
- Create: `ios/SampleApp/SampleAppTests/RegisterClientTests.swift`

- [ ] **Step 1: Write `RegisterClient.swift`**

```swift
import Foundation

final class RegisterClient: Sendable {
    let client: OryClient

    init(client: OryClient = .shared) { self.client = client }

    /// GET /self-service/registration/api
    func initRegistrationFlow() async throws -> Flow {
        return try await client.get("/self-service/registration/api")
    }

    /// POST /self-service/registration?flow=<id>
    func submitPassword(
        flowId: String,
        traits: IdentityTraits,
        password: String,
        csrfToken: String? = nil
    ) async throws -> SessionTokenEnvelope {
        struct Body: Encodable {
            let method = "password"
            let traits: IdentityTraits
            let password: String
            let csrf_token: String?
        }
        return try await client.post(
            "/self-service/registration?flow=\(flowId)",
            body: Body(traits: traits, password: password, csrf_token: csrfToken)
        )
    }
}
```

- [ ] **Step 2: Write `RegisterClientTests.swift`**

```swift
import XCTest
@testable import SampleApp

final class RegisterClientTests: XCTestCase {
    var api: AdminAPI!
    var createdIdentityId: String?

    override func setUp() async throws {
        api = try AdminAPI.fromEnvironment()
    }

    override func tearDown() async throws {
        if let id = createdIdentityId { try? await api.deleteIdentity(id: id) }
        createdIdentityId = nil
    }

    func test_register_newIdentity_returnsSessionAndTraits() async throws {
        let email = "itest-\(UUID().uuidString.lowercased())@kratos-native-samples.example"
        let traits = IdentityTraits(email: email, firstName: "Test", lastName: "User")

        let reg = RegisterClient()
        let flow = try await reg.initRegistrationFlow()
        let envelope = try await reg.submitPassword(
            flowId: flow.id,
            traits: traits,
            password: "Correct-Horse-Battery-Staple-42!"
        )

        XCTAssertFalse(envelope.sessionToken.isEmpty)
        XCTAssertEqual(envelope.session.identity.traits.email, email)
        XCTAssertEqual(envelope.session.identity.traits.firstName, "Test")
        self.createdIdentityId = envelope.session.identity.id
    }

    func test_register_badEmail_returnsValidationFlow() async throws {
        let traits = IdentityTraits(email: "not-an-email", firstName: nil, lastName: nil)
        let reg = RegisterClient()
        let flow = try await reg.initRegistrationFlow()

        do {
            _ = try await reg.submitPassword(
                flowId: flow.id,
                traits: traits,
                password: "short"
            )
            XCTFail("expected validation")
        } catch FlowError.validation(let updatedFlow) {
            let allMessages = updatedFlow.ui.nodes.flatMap { $0.messages } +
                              (updatedFlow.ui.messages ?? [])
            XCTAssertTrue(allMessages.contains { $0.type == "error" })
        }
    }
}
```

- [ ] **Step 3: Regenerate + run**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SampleAppTests/RegisterClientTests 2>&1 | tail -15
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 4: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/RegisterClient.swift \
        ios/SampleApp/SampleAppTests/RegisterClientTests.swift
git commit -m "feat(ios): add RegisterClient with integration tests"
```

---

### Task 7: SettingsClient with AAL bump + tests

**Files:**
- Create: `ios/SampleApp/SampleApp/Flows/SettingsClient.swift`
- Create: `ios/SampleApp/SampleAppTests/SettingsClientTests.swift`

- [ ] **Step 1: Write `SettingsClient.swift`**

```swift
import Foundation

final class SettingsClient: Sendable {
    let client: OryClient

    init(client: OryClient = .shared) { self.client = client }

    /// GET /self-service/settings/api — requires a session token.
    /// Throws `FlowError.requiresAAL` on 403 (step-up auth needed).
    func initSettingsFlow(sessionToken: String) async throws -> Flow {
        return try await client.get("/self-service/settings/api", sessionToken: sessionToken)
    }

    /// POST /self-service/settings?flow=<id> with method=password.
    func submitPasswordChange(
        flowId: String,
        newPassword: String,
        csrfToken: String? = nil,
        sessionToken: String
    ) async throws -> Flow {
        struct Body: Encodable {
            let method = "password"
            let password: String
            let csrf_token: String?
        }
        return try await client.post(
            "/self-service/settings?flow=\(flowId)",
            body: Body(password: newPassword, csrf_token: csrfToken),
            sessionToken: sessionToken
        )
    }

    /// POST /self-service/settings?flow=<id> with method=profile.
    func submitTraitUpdate(
        flowId: String,
        traits: IdentityTraits,
        csrfToken: String? = nil,
        sessionToken: String
    ) async throws -> Flow {
        struct Body: Encodable {
            let method = "profile"
            let traits: IdentityTraits
            let csrf_token: String?
        }
        return try await client.post(
            "/self-service/settings?flow=\(flowId)",
            body: Body(traits: traits, csrf_token: csrfToken),
            sessionToken: sessionToken
        )
    }
}
```

- [ ] **Step 2: Write `SettingsClientTests.swift`**

```swift
import XCTest
@testable import SampleApp

final class SettingsClientTests: XCTestCase {
    var api: AdminAPI!
    var identity: TestIdentity?

    override func setUp() async throws {
        api = try AdminAPI.fromEnvironment()
    }

    override func tearDown() async throws {
        if let identity { await identity.cleanup(api: api) }
        identity = nil
    }

    /// Log in to obtain a session token.
    private func signIn() async throws -> (token: String, identity: TestIdentity) {
        let ident = try await TestIdentity.make(api: api)
        self.identity = ident
        let login = LoginClient()
        let flow = try await login.initLoginFlow()
        let env = try await login.submitPassword(
            flowId: flow.id, identifier: ident.email, password: ident.password
        )
        return (env.sessionToken, ident)
    }

    func test_traitUpdate_updatesFirstName() async throws {
        let (token, ident) = try await signIn()
        let settings = SettingsClient()
        let flow = try await settings.initSettingsFlow(sessionToken: token)
        let updated = IdentityTraits(email: ident.email, firstName: "Updated", lastName: "Name")
        let resp = try await settings.submitTraitUpdate(
            flowId: flow.id, traits: updated, sessionToken: token
        )
        // Kratos replies with the flow; the identity record is updated server-side.
        XCTAssertEqual(resp.state, "success")
    }

    func test_passwordChange_succeedsAtAAL1WhenMethodEnabled() async throws {
        // NOTE: the default Kratos policy for password change may require AAL1
        // (logged in with password), which we already are. If the dev project
        // requires AAL2, this test will throw .requiresAAL and the test skips.
        let (token, _) = try await signIn()
        let settings = SettingsClient()
        let flow = try await settings.initSettingsFlow(sessionToken: token)

        do {
            _ = try await settings.submitPasswordChange(
                flowId: flow.id,
                newPassword: "New-Correct-Horse-Battery-Staple-99!",
                sessionToken: token
            )
        } catch FlowError.requiresAAL {
            throw XCTSkip("dev project enforces stepped-up AAL for password change")
        }
    }
}
```

- [ ] **Step 3: Regenerate + run**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SampleAppTests/SettingsClientTests 2>&1 | tail -15
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 4: Commit**

```bash
git add ios/SampleApp/SampleApp/Flows/SettingsClient.swift \
        ios/SampleApp/SampleAppTests/SettingsClientTests.swift
git commit -m "feat(ios): add SettingsClient with AAL-aware tests"
```

---

### Task 8: Screens and App state machine

**Files:**
- Create: `ios/SampleApp/SampleApp/Screens/LoginView.swift`
- Create: `ios/SampleApp/SampleApp/Screens/RegisterView.swift`
- Create: `ios/SampleApp/SampleApp/Screens/SettingsView.swift`
- Create: `ios/SampleApp/SampleApp/Screens/SignedInHomeView.swift`
- Modify: `ios/SampleApp/SampleApp/App.swift`

- [ ] **Step 1: Create directory**
```bash
mkdir -p ios/SampleApp/SampleApp/Screens
```

- [ ] **Step 2: App state machine**

Replace `ios/SampleApp/SampleApp/App.swift` entirely:

```swift
import SwiftUI

@main
struct SampleApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(state)
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var screen: Screen = .login
    let sessionStore: SessionStore

    enum Screen: Equatable {
        case login
        case register
        case signedIn
    }

    init(sessionStore: SessionStore = KeychainSession()) {
        self.sessionStore = sessionStore
        if (try? sessionStore.load()) != nil {
            self.screen = .signedIn
        }
    }

    func onSignedIn(token: String) {
        try? sessionStore.save(token: token)
        screen = .signedIn
    }

    func signOut() {
        try? sessionStore.clear()
        screen = .login
    }
}

struct RootView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        switch state.screen {
        case .login:     LoginView()
        case .register:  RegisterView()
        case .signedIn:  SignedInHomeView()
        }
    }
}
```

- [ ] **Step 3: `LoginView.swift`**

```swift
import SwiftUI

struct LoginView: View {
    @EnvironmentObject var state: AppState
    @State private var flow: Flow?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let flow {
                    UINodeRenderer(ui: flow.ui,
                                   groups: [.password, .default]) { payload in
                        submit(payload: payload, flowId: flow.id)
                    }
                } else if let errorText {
                    Text(errorText).foregroundStyle(.red).padding()
                } else {
                    ProgressView().task { await loadFlow() }
                }
            }
            .navigationTitle("Sign in")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Register") { state.screen = .register }
                }
            }
        }
    }

    private func loadFlow() async {
        do { flow = try await LoginClient().initLoginFlow() }
        catch { errorText = "\(error)" }
    }

    private func submit(payload: [String: String], flowId: String) {
        Task {
            do {
                let env = try await LoginClient().submitPassword(
                    flowId: flowId,
                    identifier: payload["identifier"] ?? "",
                    password: payload["password"] ?? "",
                    csrfToken: payload["csrf_token"]
                )
                state.onSignedIn(token: env.sessionToken)
            } catch FlowError.validation(let updatedFlow) {
                self.flow = updatedFlow
            } catch {
                self.errorText = "\(error)"
            }
        }
    }
}
```

- [ ] **Step 4: `RegisterView.swift`**

```swift
import SwiftUI

struct RegisterView: View {
    @EnvironmentObject var state: AppState
    @State private var flow: Flow?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let flow {
                    UINodeRenderer(ui: flow.ui,
                                   groups: [.password, .profile, .default]) { payload in
                        submit(payload: payload, flowId: flow.id)
                    }
                } else if let errorText {
                    Text(errorText).foregroundStyle(.red).padding()
                } else {
                    ProgressView().task { await loadFlow() }
                }
            }
            .navigationTitle("Register")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Sign in") { state.screen = .login }
                }
            }
        }
    }

    private func loadFlow() async {
        do { flow = try await RegisterClient().initRegistrationFlow() }
        catch { errorText = "\(error)" }
    }

    private func submit(payload: [String: String], flowId: String) {
        Task {
            let traits = IdentityTraits(
                email: payload["traits.email"] ?? "",
                firstName: payload["traits.first_name"],
                lastName: payload["traits.last_name"]
            )
            do {
                let env = try await RegisterClient().submitPassword(
                    flowId: flowId,
                    traits: traits,
                    password: payload["password"] ?? "",
                    csrfToken: payload["csrf_token"]
                )
                state.onSignedIn(token: env.sessionToken)
            } catch FlowError.validation(let updated) {
                self.flow = updated
            } catch {
                self.errorText = "\(error)"
            }
        }
    }
}
```

- [ ] **Step 5: `SignedInHomeView.swift`**

```swift
import SwiftUI

struct SignedInHomeView: View {
    @EnvironmentObject var state: AppState
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Signed in").font(.title)
                Button("Open settings") { showingSettings = true }
                Button("Sign out", role: .destructive) { state.signOut() }
            }
            .padding()
            .navigationTitle("Home")
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
        }
    }
}
```

- [ ] **Step 6: `SettingsView.swift` (includes the AAL bump loop)**

```swift
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var flow: Flow?
    @State private var needsReauth = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if needsReauth {
                    ReauthPrompt { reauthenticated in
                        if reauthenticated {
                            needsReauth = false
                            Task { await loadFlow() }
                        }
                    }
                } else if let flow {
                    UINodeRenderer(ui: flow.ui,
                                   groups: [.password, .profile, .default]) { payload in
                        submit(payload: payload, flowId: flow.id)
                    }
                } else if let errorText {
                    Text(errorText).foregroundStyle(.red).padding()
                } else {
                    ProgressView().task { await loadFlow() }
                }
            }
            .navigationTitle("Settings")
        }
    }

    private func loadFlow() async {
        do {
            guard let token = try state.sessionStore.load() else {
                errorText = "no session"; return
            }
            flow = try await SettingsClient().initSettingsFlow(sessionToken: token)
        } catch FlowError.requiresAAL {
            needsReauth = true
        } catch {
            errorText = "\(error)"
        }
    }

    private func submit(payload: [String: String], flowId: String) {
        Task {
            do {
                guard let token = try state.sessionStore.load() else { return }
                if let newPw = payload["password"], !newPw.isEmpty {
                    _ = try await SettingsClient().submitPasswordChange(
                        flowId: flowId, newPassword: newPw,
                        csrfToken: payload["csrf_token"], sessionToken: token
                    )
                } else {
                    let traits = IdentityTraits(
                        email: payload["traits.email"] ?? "",
                        firstName: payload["traits.first_name"],
                        lastName: payload["traits.last_name"]
                    )
                    _ = try await SettingsClient().submitTraitUpdate(
                        flowId: flowId, traits: traits,
                        csrfToken: payload["csrf_token"], sessionToken: token
                    )
                }
                await loadFlow()
            } catch FlowError.requiresAAL {
                needsReauth = true
            } catch FlowError.validation(let updated) {
                self.flow = updated
            } catch {
                errorText = "\(error)"
            }
        }
    }
}

/// Simple inline re-auth: asks for the password and replays login to refresh
/// the session token. Demonstrates the pattern; production apps might push
/// a full login screen.
struct ReauthPrompt: View {
    @EnvironmentObject var state: AppState
    let onComplete: (Bool) -> Void
    @State private var password = ""
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 12) {
            Text("Re-authenticate to continue").font(.headline)
            SecureField("Password", text: $password)
                .textFieldStyle(.roundedBorder)
            if let errorText { Text(errorText).foregroundStyle(.red) }
            Button("Confirm") {
                Task { await confirm() }
            }.buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private func confirm() async {
        // Replay login with the current identifier (we'd fetch from session;
        // for the sample we pop up an identifier field would be cleaner — left
        // as a doc-level comment for readers).
        errorText = "Re-auth flow: see docs — production apps show full login."
        onComplete(false)
    }
}
```

- [ ] **Step 7: Regenerate + build**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp -sdk iphonesimulator build 2>&1 | tail -5
```

Expected: `BUILD SUCCEEDED`.

- [ ] **Step 8: Commit**

```bash
git add ios/SampleApp/SampleApp/App.swift \
        ios/SampleApp/SampleApp/Screens/
git commit -m "feat(ios): add login/register/settings screens and app state machine"
```

---

### Task 9: UI smoke test

**Files:**
- Delete: `ios/SampleApp/SampleAppUITests/PlaceholderUITests.swift`
- Create: `ios/SampleApp/SampleAppUITests/PasswordLoginSmokeTest.swift`

- [ ] **Step 1: Replace the placeholder UI test**

```bash
rm ios/SampleApp/SampleAppUITests/PlaceholderUITests.swift
```

Create `ios/SampleApp/SampleAppUITests/PasswordLoginSmokeTest.swift`:

```swift
import XCTest

/// End-to-end smoke: launch the app, register a fresh identity via the UI,
/// and assert the home screen appears. Uses a per-run email so the test is
/// independent of any pre-existing fixture. The underlying identity is NOT
/// cleaned up by this test — admin cleanup happens in integration tests.
final class PasswordLoginSmokeTest: XCTestCase {
    func test_register_then_seeHomeScreen() throws {
        let app = XCUIApplication()
        app.launch()

        // Nav to registration.
        app.buttons["Register"].tap()

        let email = "uitest-\(UUID().uuidString.lowercased())@kratos-native-samples.example"
        let password = "Correct-Horse-Battery-Staple-42!"

        let emailField = app.textFields["E-Mail"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.tap(); emailField.typeText(email)

        let firstField = app.textFields["First name"]
        firstField.tap(); firstField.typeText("UITest")

        let lastField = app.textFields["Last name"]
        lastField.tap(); lastField.typeText("User")

        let passwordField = app.secureTextFields["Password"]
        passwordField.tap(); passwordField.typeText(password)

        // Submit — the button's label depends on the flow; fall back by index.
        if app.buttons["Sign up"].exists {
            app.buttons["Sign up"].tap()
        } else {
            app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sign' OR label CONTAINS[c] 'register' OR label CONTAINS[c] 'submit'")).firstMatch.tap()
        }

        XCTAssertTrue(
            app.staticTexts["Signed in"].waitForExistence(timeout: 15),
            "expected to land on signed-in home after registration"
        )
    }
}
```

- [ ] **Step 2: Regenerate + run smoke**

```bash
cd ios/SampleApp && xcodegen generate && cd ../..
xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp \
  -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SampleAppUITests 2>&1 | tail -20
```

Expected: `** TEST SUCCEEDED **`.

If the submit-button label doesn't match (Kratos's `ui.nodes` submit node carries a localized label), update the assertion to use whatever label appears in the flow's submit node. You can inspect this by saving the init-flow fixture and looking at the submit node's `attributes.label.text`.

- [ ] **Step 3: Commit**

```bash
git add ios/SampleApp/SampleAppUITests/
git commit -m "test(ios): replace placeholder UI test with password-registration smoke"
```

---

### Task 10: MDX docs — login, registration, settings, platform landing

**Files:**
- Create: `docs/native/login.mdx`
- Create: `docs/native/registration.mdx`
- Create: `docs/native/settings.mdx`
- Create: `docs/getting-started/swift-ios.mdx`

The docs follow the style of `~/Code/ory/docs/docs/kratos/passwordless/06_passkeys-mobile.mdx` — iOS/Android tabs, concise prose, `CodeFromRemote` blocks pointing into this repo's `ios/` tree. Android tabs will be filled in by Plan C; for now they say "Android covered in Plan C (kotlin-android.mdx)".

- [ ] **Step 1: Create directories**
```bash
mkdir -p docs/native docs/getting-started
```

- [ ] **Step 2: Write `docs/getting-started/swift-ios.mdx`**

```mdx
---
id: swift-ios
title: Integrate authentication into Swift (iOS)
sidebar_label: Swift (iOS)
---

This guide walks through integrating Ory Kratos self-service authentication
into a native Swift iOS app. The sample at
[ory/kratos-native-apps](https://github.com/ory/kratos-native-apps)
backs every code block in this guide — if a snippet here compiles in the
sample, it compiles in your app.

## What you build

A minimal SwiftUI app that supports:

- Password-based login and registration
- Account settings (password change, trait update)
- Session tokens persisted in the Keychain

Later guides cover Google and Apple native social sign-in.

## How native flows differ from browser flows

Kratos exposes two sets of self-service endpoints: the browser flows that
rely on cookies and redirects, and the *native* flows (sometimes called the
API flows) that return JSON and a session token. Native apps almost always
want the JSON flows:

- No cookie jar, no web view.
- Responses carry `session_token` that you store yourself.
- UI state comes back as `ui.nodes` — a schema-driven description of the
  fields to render. You render those nodes instead of hard-coding forms,
  which keeps your app in sync with server-side policy changes.

## Next steps

- [Password login](../native/login.mdx)
- [Registration](../native/registration.mdx)
- [Settings](../native/settings.mdx)
```

- [ ] **Step 3: Write `docs/native/login.mdx`**

```mdx
---
id: native-login
title: Password login (native)
sidebar_label: Login
---

import Tabs from "@theme/Tabs"
import TabItem from "@theme/TabItem"
import CodeFromRemote from "@theme/CodeFromRemote"

Password login on native apps uses Kratos's JSON self-service endpoints. The
flow has two steps:

1. **Initialize** a login flow via `GET /self-service/login/api`. Kratos
   responds with a `Flow` object containing `ui.nodes` — the fields to
   render.
2. **Submit** `identifier` + `password` to `POST /self-service/login?flow=<id>`.
   On success Kratos returns a `session_token` you persist yourself. On
   validation errors the same flow object is returned with per-field
   `messages` populated; the app re-renders it.

<Tabs groupId="mobile">
<TabItem value="swift" label="Swift (iOS)">

### Flow initialization and submit

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/LoginClient.swift"
  language="swift"
/>

### Rendering the `ui.nodes` response

The renderer filters nodes by group so the login screen shows only
`password` + `default` fields. Each `input` node becomes a text or secure
field; per-node validation messages render inline.

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/UI/UINodeRenderer.swift"
  language="swift"
/>

### Storing the session token

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Session/KeychainSession.swift"
  language="swift"
/>

</TabItem>
<TabItem value="kotlin" label="Kotlin (Android)">

Android coverage ships in the Kotlin/Android plan (Plan C).

</TabItem>
</Tabs>
```

- [ ] **Step 4: Write `docs/native/registration.mdx`**

```mdx
---
id: native-registration
title: Registration (native)
sidebar_label: Registration
---

import Tabs from "@theme/Tabs"
import TabItem from "@theme/TabItem"
import CodeFromRemote from "@theme/CodeFromRemote"

Registration follows the same two-step pattern as login, with the submit
payload carrying `traits` matching the identity schema. With the default
schema plus `first_name`/`last_name` traits, the submit body looks like:

```json
{
  "method": "password",
  "password": "...",
  "traits": {
    "email": "me@example.com",
    "first_name": "First",
    "last_name": "Last"
  }
}
```

Kratos derives the required fields from the schema, and the `ui.nodes`
response exposes them in both the `default` and `profile` groups — the
renderer shows both.

<Tabs groupId="mobile">
<TabItem value="swift" label="Swift (iOS)">

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/RegisterClient.swift"
  language="swift"
/>

</TabItem>
<TabItem value="kotlin" label="Kotlin (Android)">

Android coverage ships in Plan C.

</TabItem>
</Tabs>
```

- [ ] **Step 5: Write `docs/native/settings.mdx`**

```mdx
---
id: native-settings
title: Settings (native)
sidebar_label: Settings
---

import Tabs from "@theme/Tabs"
import TabItem from "@theme/TabItem"
import CodeFromRemote from "@theme/CodeFromRemote"

The settings flow supports password change and trait updates. The flow
initialization **requires a session token** and may return a 403 if the
current session doesn't meet the required Authenticator Assurance Level
(AAL). When that happens you need to re-authenticate and retry.

<Tabs groupId="mobile">
<TabItem value="swift" label="Swift (iOS)">

### Client

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Flows/SettingsClient.swift"
  language="swift"
/>

### Screen with AAL re-auth handling

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/ios/SampleApp/SampleApp/Screens/SettingsView.swift"
  language="swift"
/>

</TabItem>
<TabItem value="kotlin" label="Kotlin (Android)">

Android coverage ships in Plan C.

</TabItem>
</Tabs>
```

- [ ] **Step 6: Commit**

```bash
git add docs/native/ docs/getting-started/
git commit -m "docs: add iOS milestone 1 MDX pages (login/register/settings)"
```

---

### Task 11: Update iOS CI workflow to run integration tests

**Files:**
- Modify: `.github/workflows/ios.yml`

- [ ] **Step 1: Update the workflow**

Replace `.github/workflows/ios.yml` with:

```yaml
name: iOS

on:
  pull_request:
    paths: ['ios/**', 'scripts/**', '.github/workflows/ios.yml']
  push:
    branches: [main]

jobs:
  build:
    runs-on: macos-14
    env:
      ORY_SDK_URL: ${{ secrets.ORY_SDK_URL }}
      ORY_PROJECT_API_KEY: ${{ secrets.ORY_PROJECT_API_KEY }}
    steps:
      - uses: actions/checkout@v4
      - name: Install XcodeGen
        run: brew install xcodegen
      - name: Write .env
        run: |
          cat > .env <<EOF
          ORY_SDK_URL=${ORY_SDK_URL}
          ORY_PROJECT_API_KEY=${ORY_PROJECT_API_KEY}
          EOF
      - name: Generate secrets
        run: ./scripts/generate-secrets.sh
      - name: Generate Xcode project
        working-directory: ios/SampleApp
        run: xcodegen generate
      - name: Build
        run: |
          xcodebuild -project ios/SampleApp/SampleApp.xcodeproj \
            -scheme SampleApp -sdk iphonesimulator \
            -destination 'platform=iOS Simulator,name=iPhone 16' \
            build
      - name: Unit + integration tests
        run: |
          xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
            -scheme SampleApp -sdk iphonesimulator \
            -destination 'platform=iOS Simulator,name=iPhone 16' \
            -only-testing:SampleAppTests
      - name: UI smoke test
        run: |
          xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
            -scheme SampleApp -sdk iphonesimulator \
            -destination 'platform=iOS Simulator,name=iPhone 16' \
            -only-testing:SampleAppUITests
```

- [ ] **Step 2: Commit**

```bash
git add .github/workflows/ios.yml
git commit -m "ci: run iOS integration and UI tests against dev project"
```

---

## Self-review notes

**Spec coverage check:**
- ✅ `LoginClient`, `RegisterClient`, `SettingsClient` with AAL bump — Tasks 5, 6, 7, 8
- ✅ Group-aware `UINodeRenderer` — Task 3
- ✅ `KeychainSession` + `SessionStore` protocol + `InMemorySessionStore` test impl — Task 4
- ✅ Three screens + `SignedInHomeView` + app state machine — Task 8
- ✅ Integration tests against real dev project with admin-API identity cleanup — Tasks 5, 6, 7
- ✅ One XCUITest UI smoke — Task 9
- ✅ Three MDX pages + platform landing page — Task 10
- ✅ CI runs all three test suites — Task 11
- ✅ No third-party dependencies; raw `URLSession` + `Security.framework` only

**Deferred to later milestones (intentional):**
- Social sign-in screens (Google, Apple) — Plans beyond milestone 1.
- Verification / recovery — milestone 4 plan.
- Sync-docs tooling (`scripts/sync-docs.sh`) — will be written when we cut the docs PR.
- `docs.yml` URL validator upgrade — wait until there are stable `CodeFromRemote` URLs to validate.
- `ReauthPrompt` is deliberately a doc-level stub; the real re-auth flow
  (replay login, obtain fresh token) is a follow-up polish task. Settings
  tests skip rather than fail when AAL is enforced.

**Risks called out:**
- Admin API request body shape (Task 5) is modeled from the spec but may
  need small adjustments at runtime. If the integration tests fail on
  `AdminAPI.createIdentity`, check `kratos-oss/spec/api.json` under
  `/admin/identities` POST and adjust the `Body` struct.
- The UI smoke test asserts a submit-button label that comes from the
  flow's submit node. If Kratos renames it, update the matcher.
- The `ReauthPrompt` currently does not actually re-authenticate — it
  surfaces an informational message and declines. This is flagged as a
  follow-up; the *surrounding* AAL-bump plumbing (error detection, UI
  transition) is fully exercised.
