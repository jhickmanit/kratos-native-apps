package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.flows.LoginClient
import com.ory.sample.flows.SettingsClient
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.testSupport.TestIdentity
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SettingsClientTests {
    private var identity: TestIdentity? = null

    @After fun tearDown() = runBlocking {
        identity?.cleanup()
        identity = null
        Unit
    }

    private suspend fun signIn(): Pair<String, TestIdentity> {
        val ident = TestIdentity.make().also { identity = it }
        val login = LoginClient()
        val flow = login.initLoginFlow()
        val env = login.submitPassword(flow.id, ident.email, ident.password)
        return env.sessionToken to ident
    }

    @Test fun traitUpdate_updatesFirstName() = runBlocking {
        val (token, ident) = signIn()
        val settings = SettingsClient()
        val flow = settings.initSettingsFlow(token)
        val updated = IdentityTraits(
            email = ident.email,
            name = IdentityTraits.Name(first = "Updated", last = "Name"),
            newsletter = false,
            enterprise = false
        )
        val resp = settings.submitTraitUpdate(flow.id, updated, sessionToken = token)
        assertEquals("success", resp.state)
    }

    @Test fun passwordChange_succeedsAtAAL1() = runBlocking {
        val (token, _) = signIn()
        val settings = SettingsClient()
        val flow = settings.initSettingsFlow(token)
        settings.submitPasswordChange(
            flow.id,
            newPassword = "New-Correct-Horse-Battery-Staple-99!",
            sessionToken = token
        )
        Unit
    }
}
