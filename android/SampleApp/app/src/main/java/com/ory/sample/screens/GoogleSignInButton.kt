package com.ory.sample.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.ory.sample.flows.GoogleSignInClient
import com.ory.sample.flows.OIDCStepResult
import com.ory.sample.flows.models.Flow
import kotlinx.coroutines.launch

sealed class GoogleSignInMode {
    data class Login(val flowId: String) : GoogleSignInMode()
    data class Register(val flowId: String) : GoogleSignInMode()
}

/**
 * "Continue with Google" Compose button. Drives the entire OIDC flow:
 *  - obtains an id_token via Credential Manager
 *  - submits to either login or registration depending on [mode]
 *  - signs the user in on success
 *  - re-renders a continuation flow on missing-trait recovery
 */
@Composable
fun GoogleSignInButton(
    mode: GoogleSignInMode,
    onSignedIn: (String) -> Unit,
    onContinue: (Flow) -> Unit,
) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var inFlight by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }

    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        OutlinedButton(
            onClick = {
                inFlight = true
                scope.launch {
                    try {
                        val client = GoogleSignInClient()
                        val result = when (mode) {
                            is GoogleSignInMode.Login ->
                                client.submitToLogin(ctx, mode.flowId)
                            is GoogleSignInMode.Register ->
                                client.submitToRegistration(ctx, mode.flowId, traits = null)
                        }
                        when (result) {
                            is OIDCStepResult.SignedIn -> onSignedIn(result.envelope.sessionToken)
                            is OIDCStepResult.ContinueFlow -> onContinue(result.flow)
                        }
                    } catch (t: Throwable) {
                        errorText = t.toString()
                    } finally {
                        inFlight = false
                    }
                }
            },
            enabled = !inFlight,
            modifier = Modifier.fillMaxWidth().testTag("continueWithGoogle"),
        ) {
            Text("Continue with Google")
        }
        errorText?.let {
            Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.error)
        }
    }
}
