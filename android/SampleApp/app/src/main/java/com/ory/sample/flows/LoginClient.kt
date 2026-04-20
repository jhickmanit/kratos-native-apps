package com.ory.sample.flows

import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.SessionTokenEnvelope
import kotlinx.serialization.Serializable

sealed class LoginStepResult {
    data class SignedIn(val envelope: SessionTokenEnvelope) : LoginStepResult()
    data class ContinueFlow(val flow: Flow) : LoginStepResult()
}

class LoginClient(private val client: OryClient = OryClient.shared) {

    suspend fun initLoginFlow(): Flow = client.get("/self-service/login/api")

    /**
     * Generic submit. The renderer's submit button includes its own name=value
     * pair in the payload (e.g. `method=identifier_first` or `method=password`).
     * Kratos returns HTTP 400 on step transitions — we map that to
     * [LoginStepResult.ContinueFlow].
     */
    suspend fun submit(flowId: String, payload: Map<String, String>): LoginStepResult {
        return try {
            val envelope: SessionTokenEnvelope = client.post(
                "/self-service/login?flow=$flowId",
                body = payload
            )
            LoginStepResult.SignedIn(envelope)
        } catch (e: FlowError.Validation) {
            LoginStepResult.ContinueFlow(e.flow)
        }
    }

    /**
     * Single-shot convenience used by integration tests. Kratos's
     * identifier-first mode accepts identifier+password in one POST.
     */
    suspend fun submitPassword(
        flowId: String,
        identifier: String,
        password: String,
        csrfToken: String? = null
    ): SessionTokenEnvelope {
        @Serializable
        data class Body(
            val method: String = "password",
            val identifier: String,
            val password: String,
            val csrf_token: String? = null
        )
        return client.post(
            "/self-service/login?flow=$flowId",
            body = Body(identifier = identifier, password = password, csrf_token = csrfToken)
        )
    }
}
