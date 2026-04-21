package com.ory.sample.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.ory.sample.flows.models.UiContainer
import com.ory.sample.flows.models.UiInputAttributes
import com.ory.sample.flows.models.UiNode
import com.ory.sample.flows.models.UiNodeAttributes
import com.ory.sample.flows.models.UiNodeGroup
import com.ory.sample.flows.models.UiText

/**
 * Renders a Kratos flow's `ui.nodes`, filtered by [groups], with per-group
 * [submitLabels] overrides. Values collected from inputs are passed to
 * [onSubmit] when a submit button is tapped.
 */
@Composable
fun UiNodeRenderer(
    ui: UiContainer,
    groups: Set<UiNodeGroup>,
    submitLabels: Map<UiNodeGroup, String> = emptyMap(),
    onSubmit: (Map<String, String>) -> Unit
) {
    val values = remember { mutableStateMapOf<String, String>() }

    LaunchedEffect(ui) {
        ui.nodes.forEach { node ->
            (node.attributes as? UiNodeAttributes.Input)?.attrs?.let { attrs ->
                if (values[attrs.name] == null) {
                    values[attrs.name] = attrs.value?.stringValue() ?: ""
                }
            }
        }
    }

    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        ui.messages?.forEach { msg ->
            Text(
                msg.text,
                color = if (msg.type == "error")
                    MaterialTheme.colorScheme.error
                else
                    MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        ui.nodes
            .filter { groups.contains(it.group) || it.group == UiNodeGroup.DEFAULT }
            .forEach { RenderNode(it, submitLabels, values, onSubmit) }
    }
}

@Composable
private fun RenderNode(
    node: UiNode,
    submitLabels: Map<UiNodeGroup, String>,
    values: MutableMap<String, String>,
    onSubmit: (Map<String, String>) -> Unit
) {
    when (val a = node.attributes) {
        is UiNodeAttributes.Input  -> RenderInput(node, a.attrs, submitLabels, values, onSubmit)
        is UiNodeAttributes.Anchor -> Text(a.attrs.title.text)
        is UiNodeAttributes.Text   -> Text(a.attrs.text.text)
        UiNodeAttributes.Unknown   -> Unit
    }
}

@Composable
private fun RenderInput(
    node: UiNode,
    attrs: UiInputAttributes,
    submitLabels: Map<UiNodeGroup, String>,
    values: MutableMap<String, String>,
    onSubmit: (Map<String, String>) -> Unit
) {
    when (attrs.type) {
        "hidden" -> { /* seeded into values only */ }
        "submit" -> {
            Button(
                onClick = {
                    val payload = values.toMutableMap()
                    payload[attrs.name] = attrs.value?.stringValue() ?: ""
                    onSubmit(payload)
                },
                enabled = attrs.disabled != true,
                modifier = Modifier.testTag(attrs.name)
            ) {
                Text(submitLabels[node.group] ?: attrs.label?.text ?: "Submit")
            }
        }
        "password" -> LabeledField(messages = node.messages) {
            OutlinedTextField(
                value = values[attrs.name] ?: "",
                onValueChange = { values[attrs.name] = it },
                label = { Text(titleFor(attrs)) },
                visualTransformation = PasswordVisualTransformation(),
                singleLine = true,
                modifier = Modifier
                    .testTag(attrs.name)
                    .fillMaxWidth()
            )
        }
        "checkbox" -> {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Switch(
                    checked = (values[attrs.name] ?: "").equals("true", ignoreCase = true),
                    onCheckedChange = { values[attrs.name] = if (it) "true" else "false" },
                    enabled = attrs.disabled != true,
                    modifier = Modifier.testTag(attrs.name)
                )
                Spacer(Modifier.width(8.dp))
                Text(titleFor(attrs))
            }
            node.messages.forEach { m ->
                Text(
                    m.text,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.error
                )
            }
        }
        else -> LabeledField(messages = node.messages) {
            OutlinedTextField(
                value = values[attrs.name] ?: "",
                onValueChange = { values[attrs.name] = it },
                label = { Text(titleFor(attrs)) },
                singleLine = true,
                keyboardOptions = if (attrs.type == "email")
                    KeyboardOptions(keyboardType = KeyboardType.Email)
                else
                    KeyboardOptions.Default,
                modifier = Modifier
                    .testTag(attrs.name)
                    .fillMaxWidth()
            )
        }
    }
}

@Composable
private fun LabeledField(
    messages: List<UiText>,
    content: @Composable () -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        content()
        messages.forEach { m ->
            Text(
                m.text,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.error
            )
        }
    }
}

private fun titleFor(attrs: UiInputAttributes): String =
    attrs.label?.text ?: humanize(attrs.name)

/** `traits.name.first` -> "First name", `newsletter` -> "Newsletter". */
internal fun humanize(raw: String): String {
    var s = raw
    if (s.startsWith("traits.")) s = s.removePrefix("traits.")
    if (s.startsWith("name.")) s = "${s.removePrefix("name.")} name"
    s = s.replace('.', ' ').replace('_', ' ')
    return s.replaceFirstChar { it.titlecase() }
}
