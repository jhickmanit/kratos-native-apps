import XCTest
import AuthenticationServices
@testable import SampleApp

/// Test stub for the Apple token provider. Reuse pattern from
/// StubGoogleTokenProvider — class with @unchecked Sendable + Result storage.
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
