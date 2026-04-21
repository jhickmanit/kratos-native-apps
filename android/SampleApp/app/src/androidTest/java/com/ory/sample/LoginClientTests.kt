package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.flows.LoginClient
import com.ory.sample.flows.models.FlowError
import com.ory.sample.testSupport.TestIdentity
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LoginClientTests {
    private var identity: TestIdentity? = null

    @After fun tearDown() = runBlocking { identity?.cleanup(); identity = null }

    @Test fun login_withCorrectPassword_returnsSession() = runBlocking {
        val ident = TestIdentity.make().also { identity = it }
        val login = LoginClient()
        val flow = login.initLoginFlow()
        val env = login.submitPassword(flow.id, ident.email, ident.password)
        assertFalse(env.sessionToken.isEmpty())
        assertTrue(env.session.active)
        assertEquals(ident.email, env.session.identity.traits.email)
    }

    @Test fun login_withWrongPassword_returnsValidationFlow() = runBlocking {
        val ident = TestIdentity.make().also { identity = it }
        val login = LoginClient()
        val flow = login.initLoginFlow()
        try {
            login.submitPassword(flow.id, ident.email, "Wrong-Password-456!")
            fail("expected validation error")
        } catch (e: FlowError.Validation) {
            val hasError = (e.flow.ui.messages ?: emptyList()).any { it.type == "error" }
            assertTrue(hasError)
        }
    }
}
