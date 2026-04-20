package com.ory.sample.screens

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ory.sample.AppState
import com.ory.sample.flows.SettingsClient
import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.flows.models.UiNodeGroup
import com.ory.sample.ui.UiNodeRenderer
import kotlinx.coroutines.launch

@Composable
fun SettingsScreen(state: AppState) {
    var flow by remember { mutableStateOf<Flow?>(null) }
    var needsReauth by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    fun loadFlow() {
        scope.launch {
            try {
                val token = state.sessionStore.load() ?: run { errorText = "no session"; return@launch }
                flow = SettingsClient().initSettingsFlow(token)
            } catch (_: FlowError.RequiresAal) { needsReauth = true }
              catch (t: Throwable) { errorText = t.toString() }
        }
    }
    LaunchedEffect(Unit) { loadFlow() }

    Column(Modifier.padding(16.dp).verticalScroll(rememberScrollState())) {
        val currentFlow = flow
        when {
            needsReauth -> Text("Re-authentication required. Sign out and sign back in to continue.")
            currentFlow != null -> UiNodeRenderer(
                ui = currentFlow.ui,
                groups = setOf(UiNodeGroup.PASSWORD, UiNodeGroup.PROFILE, UiNodeGroup.DEFAULT),
                submitLabels = mapOf(
                    UiNodeGroup.PROFILE to "Save profile",
                    UiNodeGroup.PASSWORD to "Change password"
                )
            ) { payload ->
                scope.launch {
                    val token = state.sessionStore.load() ?: return@launch
                    try {
                        val pw = payload["password"].orEmpty()
                        if (pw.isNotEmpty()) {
                            SettingsClient().submitPasswordChange(
                                currentFlow.id, pw,
                                csrfToken = payload["csrf_token"], sessionToken = token
                            )
                        } else {
                            val traits = IdentityTraits(
                                email = payload["traits.email"] ?: "",
                                name = IdentityTraits.Name(
                                    first = payload["traits.name.first"],
                                    last = payload["traits.name.last"]
                                ),
                                newsletter = (payload["traits.newsletter"] ?: "false").equals("true", true),
                                enterprise = (payload["traits.enterprise"] ?: "false").equals("true", true)
                            )
                            SettingsClient().submitTraitUpdate(
                                currentFlow.id, traits,
                                csrfToken = payload["csrf_token"], sessionToken = token
                            )
                        }
                        loadFlow()
                    } catch (_: FlowError.RequiresAal) { needsReauth = true }
                      catch (e: FlowError.Validation) { flow = e.flow }
                      catch (t: Throwable) { errorText = t.toString() }
                }
            }
            errorText != null -> Text(errorText!!)
            else -> CircularProgressIndicator()
        }
    }
}
