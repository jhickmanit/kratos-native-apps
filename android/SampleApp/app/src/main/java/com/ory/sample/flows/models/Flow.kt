package com.ory.sample.flows.models

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class Flow(
    val id: String,
    val type: String,
    @SerialName("expires_at") val expiresAt: String? = null,
    @SerialName("issued_at")  val issuedAt:  String? = null,
    @SerialName("request_url") val requestUrl: String? = null,
    val state: String? = null,
    val ui: UiContainer
)

@Serializable
data class UiContainer(
    val action: String,
    val method: String,
    val nodes: List<UiNode>,
    val messages: List<UiText>? = null
)
