package com.ory.sample.flows.models

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class Session(
    val id: String,
    val active: Boolean,
    val identity: Identity,
    @SerialName("expires_at")                    val expiresAt: String? = null,
    @SerialName("authenticated_at")              val authenticatedAt: String? = null,
    @SerialName("authenticator_assurance_level") val authenticatorAssuranceLevel: String? = null
)

@Serializable
data class Identity(val id: String, val traits: IdentityTraits)

/** Matches the Ory Network default schema: email + name{first,last} + newsletter + enterprise. */
@Serializable
data class IdentityTraits(
    val email: String,
    val name: Name? = null,
    val newsletter: Boolean? = null,
    val enterprise: Boolean? = null
) {
    @Serializable
    data class Name(val first: String? = null, val last: String? = null)
}

@Serializable
data class SessionTokenEnvelope(
    @SerialName("session_token") val sessionToken: String,
    val session: Session
)
