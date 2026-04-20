package com.ory.sample.flows

import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.IdentityTraits
import kotlinx.serialization.Serializable

class SettingsClient(private val client: OryClient = OryClient.shared) {

    /** GET /self-service/settings/api — requires a session token. Throws [FlowError.RequiresAal] on 403. */
    suspend fun initSettingsFlow(sessionToken: String): Flow =
        client.get("/self-service/settings/api", sessionToken = sessionToken)

    suspend fun submitPasswordChange(
        flowId: String,
        newPassword: String,
        csrfToken: String? = null,
        sessionToken: String
    ): Flow {
        @Serializable
        data class Body(
            val method: String = "password",
            val password: String,
            val csrf_token: String? = null
        )
        return client.post(
            "/self-service/settings?flow=$flowId",
            body = Body(password = newPassword, csrf_token = csrfToken),
            sessionToken = sessionToken
        )
    }

    suspend fun submitTraitUpdate(
        flowId: String,
        traits: IdentityTraits,
        csrfToken: String? = null,
        sessionToken: String
    ): Flow {
        @Serializable
        data class Body(
            val method: String = "profile",
            val traits: IdentityTraits,
            val csrf_token: String? = null
        )
        return client.post(
            "/self-service/settings?flow=$flowId",
            body = Body(traits = traits, csrf_token = csrfToken),
            sessionToken = sessionToken
        )
    }
}
