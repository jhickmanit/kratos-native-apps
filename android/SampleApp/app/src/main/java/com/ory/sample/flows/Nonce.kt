package com.ory.sample.flows

import java.security.MessageDigest
import java.util.UUID

/**
 * A pair: the raw nonce we ask the OIDC provider to embed in the id_token,
 * and its SHA-256 hex. Google's Credential Manager / GetGoogleIdOption
 * accepts the SHA-256 hex as the `nonce` parameter and embeds it (literally,
 * no further hashing) into the JWT's `nonce` claim. So we pass `sha256Hex`
 * to GetGoogleIdOption AND to Kratos's `id_token_nonce` field — they must
 * match byte-for-byte.
 *
 * The single-value design exists to prevent the most common bug on this
 * flow: passing `raw` to Kratos and `sha256Hex` to Google.
 */
data class RawNonce(val raw: String) {
    val sha256Hex: String = MessageDigest.getInstance("SHA-256")
        .digest(raw.toByteArray(Charsets.UTF_8))
        .joinToString("") { "%02x".format(it) }

    companion object {
        /** Fresh nonce backed by a random UUID. */
        fun generate(): RawNonce = RawNonce(UUID.randomUUID().toString())
    }
}
