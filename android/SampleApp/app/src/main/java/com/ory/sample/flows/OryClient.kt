package com.ory.sample.flows

import com.ory.sample.BuildConfig
import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.serializer
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

/**
 * Thin HTTP wrapper over OkHttp. OkHttp's default CookieJar is NO_COOKIES —
 * do NOT change that. Kratos rejects native flows that send cookies.
 *
 * URL paths with query strings (e.g. "/self-service/login?flow=<id>") are
 * concatenated literally to [baseUrl]. Do NOT use URL builders — they
 * percent-encode `?` which breaks Kratos routing.
 */
open class OryClient(
    val baseUrl: String,
    val httpClient: OkHttpClient = OkHttpClient(),
    val json: Json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true   // emit `method = "password"` and similar defaults
        explicitNulls = false   // omit nullable fields whose value is null,
                                // matching Swift JSONEncoder's default behavior
    }
) {
    companion object {
        val shared: OryClient by lazy {
            check(BuildConfig.ORY_SDK_URL.isNotEmpty()) {
                "ORY_SDK_URL missing — run scripts/generate-secrets.sh"
            }
            OryClient(BuildConfig.ORY_SDK_URL.trimEnd('/'))
        }
    }

    suspend inline fun <reified T> get(path: String, sessionToken: String? = null): T =
        sendString(method = "GET", path = path, bodyJson = null, sessionToken = sessionToken)
            .let { json.decodeFromString(json.serializersModule.serializer(), it) }

    suspend inline fun <reified T> post(
        path: String,
        body: Any,
        sessionToken: String? = null
    ): T {
        @Suppress("UNCHECKED_CAST")
        val bodySerializer = json.serializersModule.serializer(body::class.java) as KSerializer<Any>
        val bodyJson = json.encodeToString(bodySerializer, body)
        val responseBody = sendString(method = "POST", path = path,
            bodyJson = bodyJson, sessionToken = sessionToken)
        return json.decodeFromString(json.serializersModule.serializer(), responseBody)
    }

    // PUBLIC so inline reified callers can see it.
    open suspend fun sendString(
        method: String,
        path: String,
        bodyJson: String?,
        sessionToken: String?
    ): String = withContext(Dispatchers.IO) {
        val url = baseUrl + path
        val builder = Request.Builder()
            .url(url)
            .addHeader("Accept", "application/json")
        sessionToken?.let { builder.addHeader("X-Session-Token", it) }
        if (method == "POST") {
            builder.post((bodyJson ?: "{}").toRequestBody("application/json".toMediaType()))
        }

        val response = try {
            httpClient.newCall(builder.build()).execute()
        } catch (t: Throwable) {
            throw FlowError.Network(t)
        }

        response.use { resp ->
            val bodyStr = resp.body?.string().orEmpty()
            when (resp.code) {
                in 200..299 -> bodyStr
                400 -> {
                    val flow = runCatching { json.decodeFromString<Flow>(bodyStr) }.getOrNull()
                    if (flow != null) throw FlowError.Validation(flow)
                    throw FlowError.Server(400, bodyStr)
                }
                403 -> throw FlowError.RequiresAal(bodyStr)
                else -> throw FlowError.Server(resp.code, bodyStr)
            }
        }
    }
}
