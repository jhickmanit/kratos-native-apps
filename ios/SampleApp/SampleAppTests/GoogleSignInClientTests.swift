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

/// Test stub used here and reused in `GoogleSignInClientTests` (Task 4).
///
/// The stored `Result<_, Error>` makes `Result` formally non-Sendable (Swift 6
/// strict concurrency considers the `Error` existential non-Sendable). Marked
/// `@unchecked Sendable` because the property is `let`-bound after init and
/// the class is test-only. Using `Error` (rather than a concrete type) preserves
/// the ability for Task 4 to inject arbitrary errors (e.g. `FlowError`).
final class StubGoogleTokenProvider: GoogleTokenProvider, @unchecked Sendable {
    let result: Result<GoogleIDToken, Error>
    init(result: Result<GoogleIDToken, Error>) { self.result = result }

    @MainActor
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

    private func loadFixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw XCTSkip("fixture \(name).json missing — did the test target bundle Fixtures?")
        }
        return try JSONDecoder.kratos.decode(T.self, from: try Data(contentsOf: url))
    }
}

/// Hits the real dev project. Asserts the wire format reaches Kratos by
/// posting a clearly-bogus id_token and verifying we get back a 400 with a
/// validation flow (not a network error). This proves the request was
/// well-formed enough to clear request validation; the JWT signature failure
/// happens AFTER body decoding.
///
/// `submitToLogin` converts a Kratos 400-validation response into
/// `OIDCStepResult.continueFlow` rather than rethrowing. The live test
/// therefore checks for `.continueFlow` and verifies the flow id matches
/// the original — confirming Kratos received and decoded the request body.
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
        let result = try await client.submitToLogin(flowId: flow.id, presenter: nil)
        // Kratos returns HTTP 400 + updated flow when token validation fails.
        // GoogleSignInClient maps that to .continueFlow — NOT a thrown error.
        guard case .continueFlow(let updatedFlow) = result else {
            return XCTFail("expected continueFlow(validationFlow), got \(result)")
        }
        // The flow id must match — proving Kratos decoded our request body
        // and rejected the bogus JWT (not a request-level parse failure).
        XCTAssertEqual(updatedFlow.id, flow.id)
    }
}
