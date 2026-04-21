import XCTest
@testable import SampleApp

final class LoginClientTests: XCTestCase {
    var api: AdminAPI!
    var identity: TestIdentity?

    override func setUp() async throws {
        api = try AdminAPI.fromSecrets()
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
            let messages = updatedFlow.ui.messages ?? []
            XCTAssertTrue(messages.contains { $0.type == "error" })
        }
    }
}
