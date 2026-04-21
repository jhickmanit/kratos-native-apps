package com.ory.sample.testSupport

import com.ory.sample.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

/**
 * Minimal admin API helper. Project API keys ("ory_pat_...") have full
 * project access; no scoping. Key is baked into BuildConfig at build time.
 *
 * SCHEMA_ID is the hashed identity schema used by this Ory Network dev
 * project. If the schema is ever swapped, update this constant.
 */
object AdminApi {
    private const val SCHEMA_ID =
        "ba80cecbef045b16316f9637c6d0b1b571d0cfe5ec2d17ff05715705baefa735a54c41e4f7f89b66ecb4c5d5beee25b5d55d42d160524202745bdd907454ea43"

    private val http = OkHttpClient()
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val baseUrl = BuildConfig.ORY_SDK_URL.trimEnd('/')
    private val apiKey = BuildConfig.ORY_PROJECT_API_KEY

    @Serializable
    private data class CreateBody(
        val schema_id: String,
        val traits: Traits,
        val credentials: Credentials
    ) {
        @Serializable data class Traits(val email: String, val name: Name) {
            @Serializable data class Name(val first: String, val last: String)
        }
        @Serializable data class Credentials(val password: Password) {
            @Serializable data class Password(val config: Config) {
                @Serializable data class Config(val password: String)
            }
        }
    }

    @Serializable
    private data class IdResponse(val id: String)

    suspend fun createIdentity(
        email: String, password: String,
        firstName: String = "Test", lastName: String = "User"
    ): String = withContext(Dispatchers.IO) {
        check(apiKey.isNotEmpty()) { "ORY_PROJECT_API_KEY missing from BuildConfig" }
        val body = CreateBody(
            schema_id = SCHEMA_ID,
            traits = CreateBody.Traits(email, CreateBody.Traits.Name(firstName, lastName)),
            credentials = CreateBody.Credentials(
                CreateBody.Credentials.Password(CreateBody.Credentials.Password.Config(password))
            )
        )
        val req = Request.Builder()
            .url("$baseUrl/admin/identities")
            .addHeader("Authorization", "Bearer $apiKey")
            .addHeader("Accept", "application/json")
            .post(json.encodeToString(CreateBody.serializer(), body)
                .toRequestBody("application/json".toMediaType()))
            .build()
        http.newCall(req).execute().use { resp ->
            val txt = resp.body?.string().orEmpty()
            check(resp.isSuccessful) { "create identity failed ${resp.code}: $txt" }
            json.decodeFromString(IdResponse.serializer(), txt).id
        }
    }

    suspend fun deleteIdentity(id: String) = withContext(Dispatchers.IO) {
        val req = Request.Builder()
            .url("$baseUrl/admin/identities/$id")
            .addHeader("Authorization", "Bearer $apiKey")
            .delete()
            .build()
        http.newCall(req).execute().close()
    }
}
