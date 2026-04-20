import Foundation

final class LoginClient: Sendable {
    let client: OryClient

    init(client: OryClient = .shared) { self.client = client }

    /// GET /self-service/login/api
    func initLoginFlow() async throws -> Flow {
        return try await client.get("/self-service/login/api")
    }

    /// POST /self-service/login?flow=<id>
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
