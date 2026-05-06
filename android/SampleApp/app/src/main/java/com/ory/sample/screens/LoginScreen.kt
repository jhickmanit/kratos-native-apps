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
import com.ory.sample.flows.LoginClient
import com.ory.sample.flows.LoginStepResult
import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.UiNodeGroup
import com.ory.sample.ui.UiNodeRenderer
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LoginScreen(state: AppState) {
    var flow by remember { mutableStateOf<Flow?>(null) }
    var errorText by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    LaunchedEffect(Unit) {
        try { flow = LoginClient().initLoginFlow() }
        catch (t: Throwable) { errorText = t.toString() }
    }

    Scaffold(
        topBar = {
            CenterAlignedTopAppBar(
                title = { Text("Sign in") },
                actions = { TextButton(onClick = { state.screen = Screen.Register }) { Text("Register") } }
            )
        }
    ) { pad ->
        Column(
            Modifier.padding(pad).verticalScroll(rememberScrollState())
        ) {
            val currentFlow = flow
            when {
                currentFlow != null -> Column {
                    GoogleSignInButton(
                        mode = GoogleSignInMode.Login(currentFlow.id),
                        onSignedIn = { state.onSignedIn(it) },
                        onContinue = { flow = it }
                    )
                    UiNodeRenderer(
                        ui = currentFlow.ui,
                        groups = setOf(UiNodeGroup.IDENTIFIER_FIRST, UiNodeGroup.PASSWORD, UiNodeGroup.DEFAULT),
                        submitLabels = mapOf(
                            UiNodeGroup.IDENTIFIER_FIRST to "Continue",
                            UiNodeGroup.PASSWORD to "Sign in"
                        )
                    ) { payload ->
                        scope.launch {
                            try {
                                when (val r = LoginClient().submit(currentFlow.id, payload)) {
                                    is LoginStepResult.SignedIn -> state.onSignedIn(r.envelope.sessionToken)
                                    is LoginStepResult.ContinueFlow -> flow = r.flow
                                }
                            } catch (t: Throwable) { errorText = t.toString() }
                        }
                    }
                }
                errorText != null -> Text(errorText!!)
                else -> CircularProgressIndicator()
            }
        }
    }
}
