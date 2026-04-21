import XCTest
@testable import SampleApp

final class RegisterClientTests: XCTestCase {
    var api: AdminAPI!
    var createdIdentityId: String?

    override func setUp() async throws {
        api = try AdminAPI.fromSecrets()
    }

    override func tearDown() async throws {
        if let id = createdIdentityId { try? await api.deleteIdentity(id: id) }
        createdIdentityId = nil
    }

    func test_register_newIdentity_returnsSessionAndTraits() async throws {
        let email = "itest-\(UUID().uuidString.lowercased())@kratos-native-samples.example"
        let traits = IdentityTraits(
            email: email,
            name: .init(first: "Test", last: "User"),
            newsletter: nil,
            enterprise: nil
        )

        let reg = RegisterClient()
        let flow = try await reg.initRegistrationFlow()
        let envelope = try await reg.submitPassword(
            flowId: flow.id,
            traits: traits,
            password: "Correct-Horse-Battery-Staple-42!"
        )

        XCTAssertFalse(envelope.sessionToken.isEmpty)
        XCTAssertEqual(envelope.session.identity.traits.email, email)
        XCTAssertEqual(envelope.session.identity.traits.name?.first, "Test")
        self.createdIdentityId = envelope.session.identity.id
    }

    func test_register_badEmail_returnsValidationFlow() async throws {
        let traits = IdentityTraits(
            email: "not-an-email",
            name: .init(first: "Bad", last: "Email"),
            newsletter: nil,
            enterprise: nil
        )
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
            XCTAssertTrue(allMessages.contains { $0.type == "error" },
                          "expected at least one error-level message")
        }
    }
}
