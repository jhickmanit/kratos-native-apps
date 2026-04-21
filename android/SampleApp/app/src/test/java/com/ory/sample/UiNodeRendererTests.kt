package com.ory.sample

import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.UiNodeAttributes
import com.ory.sample.flows.models.UiNodeGroup
import com.ory.sample.ui.humanize
import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test

class UiNodeRendererTests {
    private val json = Json { ignoreUnknownKeys = true }

    private fun <T> loadFixture(name: String, deserializer: kotlinx.serialization.KSerializer<T>): T {
        val text = Thread.currentThread().contextClassLoader
            ?.getResourceAsStream("$name.json")?.bufferedReader()?.readText()
            ?: error("fixture $name.json not found on classpath")
        return json.decodeFromString(deserializer, text)
    }

    @Test fun humanize_handlesTraitsAndNameDots() {
        assertEquals("Email", humanize("traits.email"))
        assertEquals("First name", humanize("traits.name.first"))
        assertEquals("Last name", humanize("traits.name.last"))
        assertEquals("Newsletter", humanize("traits.newsletter"))
        assertEquals("Method", humanize("method"))
    }

    @Test fun decodesLoginFlowFixture() {
        val flow = loadFixture("login_flow_password", Flow.serializer())
        assertTrue(flow.ui.nodes.isNotEmpty())
        val hasIdentifier = flow.ui.nodes.any { n ->
            (n.attributes as? UiNodeAttributes.Input)?.attrs?.name == "identifier"
        }
        assertTrue("expected an identifier input", hasIdentifier)
    }

    @Test fun groupFilter_excludesOidcWhenOnlyPasswordAndDefault() {
        val flow = loadFixture("login_flow_password", Flow.serializer())
        val filtered = flow.ui.nodes.filter {
            it.group == UiNodeGroup.PASSWORD || it.group == UiNodeGroup.DEFAULT
        }
        assertTrue(filtered.all { it.group != UiNodeGroup.OIDC })
    }

    @Test fun validationMessagesPresentOnFields() {
        val flow = loadFixture("register_flow_with_validation_errors", Flow.serializer())
        assertTrue(flow.ui.nodes.any { it.messages.isNotEmpty() })
    }
}
