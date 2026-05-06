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

extension SettingsClient {
    /// POST /self-service/settings?flow=<id> with method=oidc + link.
    /// Caller passes a fresh id_token + the same nonce Google saw.
    func submitOIDCLink(flowId: String, provider: String,
                        idToken: String, nonce: RawNonce,
                        sessionToken: String) async throws -> Flow {
        struct Body: Encodable {
            let method = "oidc"
            let link: String
            let id_token: String
            let id_token_nonce: String
        }
        return try await client.post(
            "/self-service/settings?flow=\(flowId)",
            body: Body(link: provider, id_token: idToken, id_token_nonce: nonce.sha256Hex),
            sessionToken: sessionToken
        )
    }

    /// POST /self-service/settings?flow=<id> with method=oidc + unlink.
    /// No token needed: Kratos only needs to know which provider to detach.
    func submitOIDCUnlink(flowId: String, provider: String, sessionToken: String) async throws -> Flow {
        struct Body: Encodable {
            let method = "oidc"
            let unlink: String
        }
        return try await client.post(
            "/self-service/settings?flow=\(flowId)",
            body: Body(unlink: provider),
            sessionToken: sessionToken
        )
    }
}
