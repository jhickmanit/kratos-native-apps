package com.ory.sample.testSupport

import com.ory.sample.flows.OryClient
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import java.util.concurrent.ConcurrentLinkedDeque

/**
 * Captures the path + JSON body of the last `sendString(...)` call so wire-format
 * tests can assert without a real network round-trip. Returns whatever
 * fixture response the test pre-loads.
 */
class RecordingOryClient : OryClient(baseUrl = "https://recording.invalid") {
    private val queue = ConcurrentLinkedDeque<Result<String>>()

    @Volatile var lastPath: String? = null
        private set
    @Volatile var lastBodyJson: JsonObject? = null
        private set

    /** Preload a JSON-encoded success response for the next `post(...)`. */
    fun enqueueSuccess(json: String) { queue.addLast(Result.success(json)) }

    /** Preload an error for the next `post(...)`. */
    fun enqueueFailure(error: Throwable) { queue.addLast(Result.failure(error)) }

    override suspend fun sendString(
        method: String,
        path: String,
        bodyJson: String?,
        sessionToken: String?
    ): String {
        lastPath = path
        lastBodyJson = bodyJson?.let { Json.parseToJsonElement(it) as? JsonObject }
        val next = queue.pollFirst()
            ?: error("RecordingOryClient: no response queued for $method $path")
        return next.getOrThrow()
    }
}
