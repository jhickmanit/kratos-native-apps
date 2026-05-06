package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.ory.sample.flows.GoogleIdToken
import com.ory.sample.flows.GoogleSignInClient
import com.ory.sample.flows.GoogleTokenProvider
import com.ory.sample.flows.LoginClient
import com.ory.sample.flows.OIDCStepResult
import com.ory.sample.flows.OryClient
import com.ory.sample.flows.RawNonce
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.testSupport.RecordingOryClient
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

class StubGoogleTokenProvider(
    private val result: Result<GoogleIdToken>
) : GoogleTokenProvider {
    override suspend fun requestIdToken(context: android.content.Context, nonce: RawNonce): GoogleIdToken =
        result.getOrThrow()
}

@RunWith(AndroidJUnit4::class)
class GoogleSignInClientWireFormatTests {
    private val ctx get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Test fun submitToLogin_sendsCorrectBody() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueSuccess("""
            {"session_token":"stk-123","session":{"id":"sess-1","active":true,
              "identity":{"id":"id-1","traits":{"email":"x@y.com",
                "name":{"first":"X","last":"Y"}}}}}
        """.trimIndent())
        val client = GoogleSignInClient(
            client = recorder,
            tokenProvider = StubGoogleTokenProvider(
                Result.success(GoogleIdToken("JWT", RawNonce(raw = "RAW")))
            ),
            providerId = "google"
        )
        val result = client.submitToLogin(ctx, "FLOW")
        assertTrue("expected SignedIn, got $result", result is OIDCStepResult.SignedIn)
        result as OIDCStepResult.SignedIn
        assertEquals("stk-123", result.envelope.sessionToken)
        assertEquals("/self-service/login?flow=FLOW", recorder.lastPath)
        val body = recorder.lastBodyJson!!
        assertEquals("oidc", body["method"]!!.jsonPrimitive.content)
        assertEquals("google", body["provider"]!!.jsonPrimitive.content)
        assertEquals("JWT", body["id_token"]!!.jsonPrimitive.content)
        assertEquals(RawNonce(raw = "RAW").sha256Hex, body["id_token_nonce"]!!.jsonPrimitive.content)
    }

    @Test fun submitToLogin_continueFlowOn400() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueFailure(FlowError.Validation(
            com.ory.sample.flows.models.Flow(
                id = "abc-123", type = "api", state = "choose_method",
                ui = com.ory.sample.flows.models.UiContainer(
                    action = "x", method = "POST", nodes = emptyList(), messages = null
                )
            )
        ))
        val client = GoogleSignInClient(
            client = recorder,
            tokenProvider = StubGoogleTokenProvider(
                Result.success(GoogleIdToken("JWT", RawNonce(raw = "RAW")))
            ),
            providerId = "google"
        )
        val result = client.submitToLogin(ctx, "FLOW")
        assertTrue("expected ContinueFlow, got $result", result is OIDCStepResult.ContinueFlow)
    }

    @Test fun submitToRegistration_includesTraitsWhenProvided() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueSuccess("""
            {"session_token":"stk-2","session":{"id":"s2","active":true,
              "identity":{"id":"i2","traits":{"email":"a@b.com",
                "name":{"first":"A","last":"B"}}}}}
        """.trimIndent())
        val traits = IdentityTraits(
            email = "a@b.com",
            name = IdentityTraits.Name(first = "A", last = "B")
        )
        val client = GoogleSignInClient(
            client = recorder,
            tokenProvider = StubGoogleTokenProvider(
                Result.success(GoogleIdToken("JWT", RawNonce(raw = "RAW")))
            ),
            providerId = "google"
        )
        val result = client.submitToRegistration(ctx, "RFLOW", traits)
        assertTrue(result is OIDCStepResult.SignedIn)
        assertEquals("/self-service/registration?flow=RFLOW", recorder.lastPath)
        val body = recorder.lastBodyJson!!
        assertEquals("oidc", body["method"]!!.jsonPrimitive.content)
        val traitsJson = body["traits"]!!.jsonObject
        assertEquals("a@b.com", traitsJson["email"]!!.jsonPrimitive.content)
        val nameJson = traitsJson["name"]!!.jsonObject
        assertEquals("A", nameJson["first"]!!.jsonPrimitive.content)
        assertEquals("B", nameJson["last"]!!.jsonPrimitive.content)
    }
}

/**
 * Hits the real dev project. Asserts the wire format reaches Kratos by
 * posting a clearly-bogus id_token. Since the `google-fF5CRZOG` provider
 * is configured (from Plan D), Kratos will run JWT verification and
 * return 403 — mapped to FlowError.RequiresAal. Accept either rejection
 * path; both prove the body reached the OIDC strategy.
 */
@RunWith(AndroidJUnit4::class)
class GoogleSignInClientLiveTests {
    private val ctx get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Test fun submitToLogin_withBogusToken_isRejectedByKratos() = runBlocking {
        val login = LoginClient()
        val flow = login.initLoginFlow()
        val client = GoogleSignInClient(
            client = OryClient.shared,
            tokenProvider = StubGoogleTokenProvider(
                Result.success(GoogleIdToken("bogus.jwt.value", RawNonce.generate()))
            )
        )
        try {
            val result = client.submitToLogin(ctx, flow.id)
            assertTrue("expected ContinueFlow or thrown error, got $result",
                result is OIDCStepResult.ContinueFlow)
            result as OIDCStepResult.ContinueFlow
            assertEquals(flow.id, result.flow.id)
        } catch (e: FlowError.RequiresAal) {
            assertTrue("expected token-verification rejection, got: ${e.body}",
                e.body.contains("id_token") || e.body.contains("verify") || e.body.contains("oidc"))
        } catch (e: FlowError.Validation) {
            assertEquals(flow.id, e.flow.id)
        }
    }
}
