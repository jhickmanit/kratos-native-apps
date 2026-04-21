package com.ory.sample.flows

import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.flows.models.SessionTokenEnvelope
import kotlinx.serialization.Serializable

class RegisterClient(private val client: OryClient = OryClient.shared) {

    suspend fun initRegistrationFlow(): Flow = client.get("/self-service/registration/api")

    suspend fun submitPassword(
        flowId: String,
        traits: IdentityTraits,
        password: String,
        csrfToken: String? = null
    ): SessionTokenEnvelope {
        @Serializable
        data class Body(
            val method: String = "password",
            val traits: IdentityTraits,
            val password: String,
            val csrf_token: String? = null
        )
        return client.post(
            "/self-service/registration?flow=$flowId",
            body = Body(traits = traits, password = password, csrf_token = csrfToken)
        )
    }
}
