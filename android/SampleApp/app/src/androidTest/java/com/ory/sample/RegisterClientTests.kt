package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.flows.RegisterClient
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.testSupport.AdminApi
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class RegisterClientTests {
    private var createdId: String? = null

    @After fun tearDown() = runBlocking {
        createdId?.let { runCatching { AdminApi.deleteIdentity(it) } }
        Unit
    }

    @Test fun register_newIdentity_returnsSessionAndTraits() = runBlocking {
        val email = "itest-${UUID.randomUUID().toString().lowercase()}@kratos-native-samples.example"
        val traits = IdentityTraits(
            email = email,
            name = IdentityTraits.Name(first = "Test", last = "User"),
            newsletter = false,
            enterprise = false
        )
        val reg = RegisterClient()
        val flow = reg.initRegistrationFlow()
        val env = reg.submitPassword(flow.id, traits, "Correct-Horse-Battery-Staple-42!")
        assertFalse(env.sessionToken.isEmpty())
        assertEquals(email, env.session.identity.traits.email)
        assertEquals("Test", env.session.identity.traits.name?.first)
        createdId = env.session.identity.id
    }

    @Test fun register_badEmail_returnsValidationFlow() = runBlocking {
        val traits = IdentityTraits(
            email = "not-an-email",
            name = IdentityTraits.Name(first = "Bad", last = "Email")
        )
        val reg = RegisterClient()
        val flow = reg.initRegistrationFlow()
        try {
            reg.submitPassword(flow.id, traits, "short")
            fail("expected validation")
        } catch (e: FlowError.Validation) {
            val all = e.flow.ui.nodes.flatMap { it.messages } + (e.flow.ui.messages ?: emptyList())
            assertTrue(all.any { it.type == "error" })
        }
    }
}
