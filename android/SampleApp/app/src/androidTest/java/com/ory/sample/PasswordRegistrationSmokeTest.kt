package com.ory.sample

import android.content.Intent
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.test.ext.junit.rules.ActivityScenarioRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class PasswordRegistrationSmokeTest {
    // Build an Intent with reset_session extra so MainActivity clears Keystore
    // on launch — ensures a signed-out starting state regardless of prior runs.
    private val launchIntent: Intent = run {
        val ctx = InstrumentationRegistry.getInstrumentation().targetContext
        Intent(ctx, MainActivity::class.java).putExtra("reset_session", true)
    }

    private val scenarioRule = ActivityScenarioRule<MainActivity>(launchIntent)

    @get:Rule
    val rule: AndroidComposeTestRule<ActivityScenarioRule<MainActivity>, MainActivity> =
        AndroidComposeTestRule(scenarioRule) { rule ->
            var activity: MainActivity? = null
            rule.scenario.onActivity { activity = it }
            activity!!
        }

    @Test fun register_then_seeHomeScreen() {
        // Tap the "Register" toolbar action to navigate to the registration screen.
        rule.onNodeWithText("Register").performClick()

        // Wait for the registration form to load (LaunchedEffect calls initRegistrationFlow).
        rule.waitUntil(10_000) {
            rule.onAllNodesWithTag("traits.email").fetchSemanticsNodes().isNotEmpty()
        }

        val email = "uitest-${UUID.randomUUID().toString().lowercase()}@kratos-native-samples.example"

        rule.onNodeWithTag("traits.email").performTextInput(email)
        rule.onNodeWithTag("traits.name.first").performTextInput("UITest")
        rule.onNodeWithTag("traits.name.last").performTextInput("User")
        rule.onNodeWithTag("password").performTextInput("Correct-Horse-Battery-Staple-42!")

        // Tap "Create account" (the submit label override for the password group).
        rule.onNodeWithText("Create account").performClick()

        // Wait for navigation to SignedInHomeScreen — up to 15 s for the network round-trip.
        rule.waitUntil(15_000) {
            rule.onAllNodesWithText("Signed in").fetchSemanticsNodes().isNotEmpty()
        }
    }
}
