package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.flows.RawNonce
import com.ory.sample.flows.SettingsClient
import com.ory.sample.testSupport.RecordingOryClient
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SettingsClientOIDCWireFormatTests {

    @Test fun submitOIDCLink_sendsCorrectBody() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueSuccess(MISSING_TRAITS_FIXTURE)
        val client = SettingsClient(client = recorder)
        client.submitOIDCLink(
            flowId = "SFLOW", provider = "google",
            idToken = "JWT", nonce = RawNonce(raw = "RAW"),
            sessionToken = "STK"
        )
        assertEquals("/self-service/settings?flow=SFLOW", recorder.lastPath)
        val body = recorder.lastBodyJson!!
        assertEquals("oidc", body["method"]!!.jsonPrimitive.content)
        assertEquals("google", body["link"]!!.jsonPrimitive.content)
        assertEquals("JWT", body["id_token"]!!.jsonPrimitive.content)
        assertEquals(RawNonce(raw = "RAW").sha256Hex,
            body["id_token_nonce"]!!.jsonPrimitive.content)
    }

    @Test fun submitOIDCUnlink_sendsCorrectBody() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueSuccess(MISSING_TRAITS_FIXTURE)
        val client = SettingsClient(client = recorder)
        client.submitOIDCUnlink(flowId = "SFLOW", provider = "google", sessionToken = "STK")
        val body = recorder.lastBodyJson!!
        assertEquals("oidc", body["method"]!!.jsonPrimitive.content)
        assertEquals("google", body["unlink"]!!.jsonPrimitive.content)
        assertNull(body["id_token"])
    }

    private val MISSING_TRAITS_FIXTURE = """
        {"id":"abc-123","type":"api","ui":{"action":"x","method":"POST","nodes":[],"messages":null}}
    """.trimIndent()
}
