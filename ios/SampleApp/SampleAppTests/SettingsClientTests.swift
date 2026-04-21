import XCTest
@testable import SampleApp

final class SettingsClientTests: XCTestCase {
    var api: AdminAPI!
    var identity: TestIdentity?

    override func setUp() async throws {
        api = try AdminAPI.fromSecrets()
    }

    override func tearDown() async throws {
        if let identity { await identity.cleanup(api: api) }
        identity = nil
    }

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

        // Init the settings flow; AAL2 enforcement means the init itself may
        // return 403 on a project with strict step-up policy. Skip cleanly.
        let flow: Flow
        do {
            flow = try await settings.initSettingsFlow(sessionToken: token)
        } catch FlowError.requiresAAL {
            throw XCTSkip("dev project enforces stepped-up AAL for settings flow init")
        }

        let updated = IdentityTraits(
            email: ident.email,
            name: .init(first: "Updated", last: "Name"),
            newsletter: nil,
            enterprise: nil
        )
        let resp = try await settings.submitTraitUpdate(
            flowId: flow.id, traits: updated, sessionToken: token
        )
        // Kratos responds with the updated flow; state transitions to "success".
        XCTAssertEqual(resp.state, "success")
    }

    func test_passwordChange_succeedsAtAAL1OrSkipsIfAAL2Required() async throws {
        let (token, _) = try await signIn()
        let settings = SettingsClient()

        // Init the settings flow; AAL2 enforcement may block the init itself.
        let flow: Flow
        do {
            flow = try await settings.initSettingsFlow(sessionToken: token)
        } catch FlowError.requiresAAL {
            throw XCTSkip("dev project enforces stepped-up AAL for settings flow init")
        }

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
