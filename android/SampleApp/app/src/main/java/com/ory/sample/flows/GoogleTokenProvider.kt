package com.ory.sample.flows

import android.content.Context
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.ory.sample.BuildConfig

/**
 * What we get back from a successful Google sign-in: the id_token JWT and
 * the nonce we asked Google to embed (so we submit the SAME value to
 * Kratos's `id_token_nonce`).
 */
data class GoogleIdToken(val jwt: String, val nonce: RawNonce)

/**
 * Production code paths use [CredentialManager]. Tests inject a stub
 * GoogleTokenProvider so the system chooser dialog doesn't appear.
 */
fun interface GoogleTokenProvider {
    suspend fun requestIdToken(context: Context, nonce: RawNonce): GoogleIdToken
}

/**
 * Real provider. Calls Credential Manager's `getCredential` with a
 * [GetGoogleIdOption] passing `nonce.sha256Hex` — Google embeds this
 * verbatim into the JWT's `nonce` claim. The same value goes into
 * `id_token_nonce` on the Kratos submit (hence the single [RawNonce]
 * round-trip).
 */
class CredentialManagerTokenProvider(
    private val webClientId: String = BuildConfig.GOOGLE_WEB_CLIENT_ID
) : GoogleTokenProvider {
    override suspend fun requestIdToken(context: Context, nonce: RawNonce): GoogleIdToken {
        require(webClientId.isNotEmpty()) {
            "GOOGLE_WEB_CLIENT_ID missing — set it in .env and run scripts/generate-secrets.sh"
        }
        val option = GetGoogleIdOption.Builder()
            .setServerClientId(webClientId)
            .setNonce(nonce.sha256Hex)
            .setFilterByAuthorizedAccounts(false)
            .build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
        val response = CredentialManager.create(context).getCredential(context, request)
        val cred = response.credential
        check(cred is androidx.credentials.CustomCredential
            && cred.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
            "expected Google id_token credential, got ${cred::class.java.simpleName}"
        }
        val token = GoogleIdTokenCredential.createFrom(cred.data)
        return GoogleIdToken(jwt = token.idToken, nonce = nonce)
    }
}
