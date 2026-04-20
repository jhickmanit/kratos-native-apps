import XCTest
@testable import SampleApp

/// Network smoke test — confirms the configured dev project is reachable.
///
/// Ory Network project endpoints do not expose /health/ready; instead we
/// initialise a native registration flow (GET /self-service/registration/api)
/// which always returns 200 + a Flow JSON body when the project is reachable.
final class OryClientTests: XCTestCase {
    func test_registrationFlowInit_returnsFlow() async throws {
        let client = OryClient.shared
        let flow: Flow = try await client.get("/self-service/registration/api")
        XCTAssertFalse(flow.id.isEmpty, "Expected a non-empty flow id")
    }
}
