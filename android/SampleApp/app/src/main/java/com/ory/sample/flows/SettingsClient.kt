package com.ory.sample.flows

import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.IdentityTraits
import kotlinx.serialization.Serializable
import com.ory.sample.flows.RawNonce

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

    /**
     * POST /self-service/settings?flow=<id> with method=oidc + link.
     * Caller passes a fresh id_token + the same nonce Google saw.
     */
    suspend fun submitOIDCLink(
        flowId: String, provider: String,
        idToken: String, nonce: RawNonce,
        sessionToken: String
    ): Flow {
        @Serializable
        data class Body(
            val method: String = "oidc",
            val link: String,
            val id_token: String,
            val id_token_nonce: String
        )
        return client.post(
            "/self-service/settings?flow=$flowId",
            body = Body(link = provider, id_token = idToken, id_token_nonce = nonce.sha256Hex),
            sessionToken = sessionToken
        )
    }

    /**
     * POST /self-service/settings?flow=<id> with method=oidc + unlink.
     * No token needed: Kratos only needs to know which provider to detach.
     */
    suspend fun submitOIDCUnlink(
        flowId: String, provider: String, sessionToken: String
    ): Flow {
        @Serializable
        data class Body(
            val method: String = "oidc",
            val unlink: String
        )
        return client.post(
            "/self-service/settings?flow=$flowId",
            body = Body(unlink = provider),
            sessionToken = sessionToken
        )
    }
}
