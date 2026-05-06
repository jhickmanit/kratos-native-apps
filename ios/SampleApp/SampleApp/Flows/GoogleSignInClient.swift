import Foundation
import UIKit

/// Result of an OIDC submit step. Mirrors `LoginStepResult`: success returns
/// a session token; the flow may continue (e.g. Kratos requires additional
/// traits the id_token didn't include).
enum OIDCStepResult: Sendable {
    case signedIn(SessionTokenEnvelope)
    case continueFlow(Flow)
}

final class GoogleSignInClient: Sendable {
    let client: OryClient
    let tokenProvider: GoogleTokenProvider
    let providerId: String

    init(
        client: OryClient = .shared,
        tokenProvider: GoogleTokenProvider = GIDSignInTokenProvider(),
        providerId: String = GoogleSignInClient.defaultProviderId
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.providerId = providerId
    }

    /// Reads `Secrets.googleProviderId` (set in `.env` as `GOOGLE_PROVIDER_ID`).
    /// Falls back to `"google"` when the secret is empty — Ory Console
    /// auto-suffixes provider IDs (e.g. `google-fF5CRZOG`), so deployments
    /// where the user couldn't override that need to set it explicitly.
    static var defaultProviderId: String {
        Secrets.googleProviderId.isEmpty ? "google" : Secrets.googleProviderId
    }

    /// Submit a Google id_token to a login flow. The presenting view
    /// controller is required at the call site for the Google account
    /// chooser; pass `nil` only in tests (with a stub token provider).
    func submitToLogin(flowId: String, presenter: UIViewController?) async throws -> OIDCStepResult {
        // Body shape matches kratos-oss UpdateLoginFlowWithOidcMethod.
        struct Body: Encodable {
            let method = "oidc"
            let provider: String
            let id_token: String
            // Submit the SHA-256 hex — the EXACT value Google embedded into
            // the JWT's `nonce` claim. Kratos compares byte-for-byte.
            let id_token_nonce: String
        }
        let nonce = RawNonce.generate()
        let token = try await tokenProvider.requestIDToken(presenter: presenter, nonce: nonce)
        do {
            let envelope: SessionTokenEnvelope = try await client.post(
                "/self-service/login?flow=\(flowId)",
                body: Body(provider: providerId, id_token: token.jwt, id_token_nonce: token.nonce.sha256Hex)
            )
            return .signedIn(envelope)
        } catch FlowError.validation(let updatedFlow) {
            return .continueFlow(updatedFlow)
        }
    }

    /// Submit a Google id_token to a registration flow. `traits` is sent
    /// only when present — used on the recovery path after Kratos has told
    /// us a trait the id_token didn't satisfy is required.
    func submitToRegistration(flowId: String, traits: IdentityTraits?, presenter: UIViewController?) async throws -> OIDCStepResult {
        // Body shape matches kratos-oss UpdateRegistrationFlowWithOidcMethod.
        struct Body: Encodable {
            let method = "oidc"
            let provider: String
            let id_token: String
            let id_token_nonce: String
            let traits: IdentityTraits?
        }
        let nonce = RawNonce.generate()
        let token = try await tokenProvider.requestIDToken(presenter: presenter, nonce: nonce)
        do {
            let envelope: SessionTokenEnvelope = try await client.post(
                "/self-service/registration?flow=\(flowId)",
                body: Body(provider: providerId, id_token: token.jwt, id_token_nonce: token.nonce.sha256Hex, traits: traits)
            )
            return .signedIn(envelope)
        } catch FlowError.validation(let updatedFlow) {
            return .continueFlow(updatedFlow)
        }
    }
}
