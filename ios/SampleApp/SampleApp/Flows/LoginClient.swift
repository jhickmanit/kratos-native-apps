import Foundation

/// Result of a login-flow submit step. Kratos's native login is a state
/// machine: an identifier-first submit returns an updated flow (with the
/// password field now visible); the final password submit returns a session
/// token. Both cases come back through a single endpoint.
enum LoginStepResult: Sendable {
    /// The flow is done — a session token was returned.
    case signedIn(SessionTokenEnvelope)
    /// The flow advanced to a new step — re-render `ui.nodes`.
    case continueFlow(Flow)
}

final class LoginClient: Sendable {
    let client: OryClient

    init(client: OryClient = .shared) { self.client = client }

    /// GET /self-service/login/api
    func initLoginFlow() async throws -> Flow {
        return try await client.get("/self-service/login/api")
    }

    /// Generic submit that forwards the payload collected by `UINodeRenderer`.
    /// The submit button's `name=value` pair (e.g., `method=identifier_first`
    /// or `method=password`) is already in the payload.
    func submit(flowId: String, payload: [String: String]) async throws -> LoginStepResult {
        do {
            let envelope: SessionTokenEnvelope = try await client.post(
                "/self-service/login?flow=\(flowId)",
                body: payload
            )
            return .signedIn(envelope)
        } catch FlowError.validation(let updatedFlow) {
            // Kratos returns 400 on step transitions (e.g., identifier-first
            // → password prompt). The "error" here is actually a new flow
            // with the next step's nodes to render.
            return .continueFlow(updatedFlow)
        }
    }

    /// Convenience used by integration tests: submit identifier + password
    /// in one call. Kratos's identifier-first mode accepts both together
    /// and collapses the two steps.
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
