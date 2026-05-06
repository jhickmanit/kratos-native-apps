import Foundation
import AuthenticationServices

final class AppleSignInClient: Sendable {
    let client: OryClient
    let tokenProvider: AppleTokenProvider
    let providerId: String

    init(
        client: OryClient = .shared,
        tokenProvider: AppleTokenProvider = ASAuthorizationTokenProvider(),
        providerId: String = "apple"
    ) {
        self.client = client
        self.tokenProvider = tokenProvider
        self.providerId = providerId
    }

    /// Submit an Apple id_token to a login flow.
    ///
    /// The `id_token_nonce` sent to Kratos is `token.nonce.sha256Hex` — the
    /// exact value Apple embedded into the JWT's `nonce` claim. Kratos
    /// compares byte-for-byte; submitting `token.nonce.raw` is the most
    /// common bug on this flow.
    func submitToLogin(flowId: String, presenter: ASPresentationAnchor?) async throws -> OIDCStepResult {
        // Body shape matches kratos-oss UpdateLoginFlowWithOidcMethod.
        struct Body: Encodable {
            let method = "oidc"
            let provider: String
            let id_token: String
            // Submit the SHA-256 hex — the EXACT value Apple embedded into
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

    /// Submit an Apple id_token to a registration flow.
    ///
    /// `traits` is sent only when present — used on the recovery path after
    /// Kratos has told us a trait the id_token didn't satisfy is required.
    /// Apple only provides name/email on the FIRST authorization; repeat
    /// sign-ins return nil for both. The Jsonnet mapper must handle this
    /// gracefully.
    func submitToRegistration(flowId: String, traits: IdentityTraits?, presenter: ASPresentationAnchor?) async throws -> OIDCStepResult {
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
