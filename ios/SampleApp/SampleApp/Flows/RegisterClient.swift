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
