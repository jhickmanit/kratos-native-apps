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
