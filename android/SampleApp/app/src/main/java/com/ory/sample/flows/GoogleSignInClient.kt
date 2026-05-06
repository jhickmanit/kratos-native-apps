package com.ory.sample.flows

import android.content.Context
import com.ory.sample.BuildConfig
import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.flows.models.SessionTokenEnvelope
import kotlinx.serialization.Serializable

/**
 * Result of an OIDC submit step. Mirrors [LoginStepResult]: success returns
 * a session token; the flow may continue (e.g. Kratos requires additional
 * traits the id_token didn't include).
 */
sealed class OIDCStepResult {
    data class SignedIn(val envelope: SessionTokenEnvelope) : OIDCStepResult()
    data class ContinueFlow(val flow: Flow) : OIDCStepResult()
}

class GoogleSignInClient(
    private val client: OryClient = OryClient.shared,
    private val tokenProvider: GoogleTokenProvider = CredentialManagerTokenProvider(),
    private val providerId: String = defaultProviderId
) {
    /**
     * Submit a Google id_token to a login flow. The Activity context is
     * required for Credential Manager's chooser dialog.
     */
    suspend fun submitToLogin(context: Context, flowId: String): OIDCStepResult {
        @Serializable
        data class Body(
            val method: String = "oidc",
            val provider: String,
            val id_token: String,
            // Submit the SHA-256 hex — the EXACT value Google embedded into
            // the JWT's `nonce` claim. Kratos compares byte-for-byte.
            val id_token_nonce: String
        )
        val nonce = RawNonce.generate()
        val token = tokenProvider.requestIdToken(context, nonce)
        return try {
            val envelope: SessionTokenEnvelope = client.post(
                "/self-service/login?flow=$flowId",
                body = Body(provider = providerId, id_token = token.jwt, id_token_nonce = token.nonce.sha256Hex)
            )
            OIDCStepResult.SignedIn(envelope)
        } catch (e: FlowError.Validation) {
            OIDCStepResult.ContinueFlow(e.flow)
        }
    }

    /**
     * Submit a Google id_token to a registration flow. [traits] is sent only
     * when present — used on the recovery path after Kratos has told us a
     * trait the id_token didn't satisfy is required.
     */
    suspend fun submitToRegistration(context: Context, flowId: String, traits: IdentityTraits?): OIDCStepResult {
        @Serializable
        data class Body(
            val method: String = "oidc",
            val provider: String,
            val id_token: String,
            val id_token_nonce: String,
            val traits: IdentityTraits? = null
        )
        val nonce = RawNonce.generate()
        val token = tokenProvider.requestIdToken(context, nonce)
        return try {
            val envelope: SessionTokenEnvelope = client.post(
                "/self-service/registration?flow=$flowId",
                body = Body(
                    provider = providerId,
                    id_token = token.jwt,
                    id_token_nonce = token.nonce.sha256Hex,
                    traits = traits
                )
            )
            OIDCStepResult.SignedIn(envelope)
        } catch (e: FlowError.Validation) {
            OIDCStepResult.ContinueFlow(e.flow)
        }
    }

    companion object {
        /**
         * Reads `BuildConfig.GOOGLE_PROVIDER_ID` (set in `.env` as `GOOGLE_PROVIDER_ID`).
         * Falls back to `"google"` when empty — Ory Console auto-suffixes
         * provider IDs (e.g. `google-fF5CRZOG`), so deployments where the
         * user couldn't override that need to set it explicitly.
         */
        val defaultProviderId: String
            get() = if (BuildConfig.GOOGLE_PROVIDER_ID.isEmpty()) "google" else BuildConfig.GOOGLE_PROVIDER_ID
    }
}
