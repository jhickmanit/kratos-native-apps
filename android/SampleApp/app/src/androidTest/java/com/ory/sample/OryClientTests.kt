package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.flows.OryClient
import com.ory.sample.flows.models.Flow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith

/** Network smoke — confirms the dev project is reachable and returns a parseable Flow. */
@RunWith(AndroidJUnit4::class)
class OryClientTests {
    @Test
    fun registrationFlowInit_returnsFlow() = runBlocking {
        val client = OryClient.shared
        val flow: Flow = client.get("/self-service/registration/api")
        assertFalse(flow.id.isEmpty())
        assertFalse(flow.ui.nodes.isEmpty())
    }
}
