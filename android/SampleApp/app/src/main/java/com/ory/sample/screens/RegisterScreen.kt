package com.ory.sample.screens

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.ory.sample.AppState
import com.ory.sample.Screen
import com.ory.sample.flows.RegisterClient
import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.flows.models.UiNodeGroup
import com.ory.sample.ui.UiNodeRenderer
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RegisterScreen(state: AppState) {
    var flow by remember { mutableStateOf<Flow?>(null) }
    var errorText by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) {
        try { flow = RegisterClient().initRegistrationFlow() }
        catch (t: Throwable) { errorText = t.toString() }
    }

    Scaffold(
        topBar = {
            CenterAlignedTopAppBar(
                title = { Text("Register") },
                actions = { TextButton(onClick = { state.screen = Screen.Login }) { Text("Sign in") } }
            )
        }
    ) { pad ->
        Column(Modifier.padding(pad).verticalScroll(rememberScrollState())) {
            val currentFlow = flow
            when {
                currentFlow != null -> Column {
                    GoogleSignInButton(
                        mode = GoogleSignInMode.Register(currentFlow.id),
                        onSignedIn = { state.onSignedIn(it) },
                        onContinue = { flow = it }
                    )
                    UiNodeRenderer(
                        ui = currentFlow.ui,
                        groups = setOf(UiNodeGroup.PASSWORD, UiNodeGroup.PROFILE, UiNodeGroup.DEFAULT),
                        submitLabels = mapOf(UiNodeGroup.PASSWORD to "Create account")
                    ) { payload ->
                        scope.launch {
                            val traits = IdentityTraits(
                                email = payload["traits.email"] ?: "",
                                name = IdentityTraits.Name(
                                    first = payload["traits.name.first"],
                                    last = payload["traits.name.last"]
                                ),
                                newsletter = (payload["traits.newsletter"] ?: "false").equals("true", true),
                                enterprise = (payload["traits.enterprise"] ?: "false").equals("true", true)
                            )
                            try {
                                val env = RegisterClient().submitPassword(
                                    currentFlow.id, traits,
                                    password = payload["password"] ?: "",
                                    csrfToken = payload["csrf_token"]
                                )
                                state.onSignedIn(env.sessionToken)
                            } catch (e: FlowError.Validation) { flow = e.flow }
                            catch (t: Throwable) { errorText = t.toString() }
                        }
                    }
                }
                errorText != null -> Text(errorText!!)
                else -> CircularProgressIndicator()
            }
        }
    }
}
