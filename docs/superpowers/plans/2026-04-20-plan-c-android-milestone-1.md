# Plan C: Android Milestone 1 (Basic Login / Register / Settings)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement Android password-based login, registration, and settings (password change + trait update) against the Kratos native API using OkHttp — with a group-aware UI-node DSL renderer (Compose), Keystore-backed session storage, integration tests against the real Ory Network dev project, one UI smoke test, and Android tab content in the existing MDX docs.

**Architecture:** Mirrors the iOS architecture from Plan B. OkHttp client with no cookie jar. Per-flow clients (`LoginClient`, `RegisterClient`, `SettingsClient`) own flow lifecycles; submit returns a sealed `LoginStepResult` for login's two-step identifier-first flow. A `UiNodeRenderer` `@Composable` renders `ui.nodes` filtered by group with per-group submit label overrides. A `SessionStore` interface has a `KeystoreSession` production impl (EncryptedSharedPreferences) and `InMemorySessionStore` test impl. Three screens wire renderer to clients. One parent `AppState` with sealed `Screen` toggles signed-in vs signed-out.

**Tech Stack:** Kotlin 2.3.20, Jetpack Compose (Compose BOM 2026.03.00), OkHttp 4.12, kotlinx.serialization 1.7.x, androidx.security-crypto 1.1.x, JUnit 4 for unit tests, androidx.compose.ui:ui-test-junit4 for UI smoke. No third-party auth dependencies.

**Spec:** `docs/superpowers/specs/2026-04-14-kratos-native-samples-roadmap-design.md`
**Preceded by:** Plan A (scaffolding, landed), Plan B (iOS milestone 1, on `feat/ios-milestone-1`)

**Dev project for tests:** Same Ory Network project as iOS — `kind-mcclintock-qx0pdhsq4v`. `.env` already has `ORY_SDK_URL` and `ORY_PROJECT_API_KEY`. Admin API uses Bearer auth with the `ory_pat_*` key.

---

## Learnings from Plan B baked in

1. **No Ory Kotlin SDK exists.** Use OkHttp directly. Model only the types the flows actually need.
2. **Kratos rejects native flows that send cookies.** OkHttp's default `CookieJar` is `CookieJar.NO_COOKIES`, so no action needed — but do NOT add a persistent cookie jar.
3. **Query strings in paths:** use string concatenation for `?flow=<id>`, do NOT use URL builder methods that percent-encode.
4. **Trait shape is `{email, name: {first, last}, newsletter, enterprise}`** matching the Ory Network default schema — NOT flat `first_name`/`last_name`.
5. **Admin API `schema_id` is a hashed project-specific string**, not `"default"`. The iOS AdminAPI helper has the actual hash — copy it.
6. **Identifier-first login is default on Ory Network.** Include `IDENTIFIER_FIRST` in the group enum, include it in the `LoginView` filter, handle the two-step submit. Kratos returns HTTP 400 with an updated flow on step transition — the client maps 400→`FlowError.Validation(flow)` which the screen catches to re-render.
7. **Settings has TWO submit buttons** (one per group — `profile`, `password`). Use per-group submit-label overrides so they read as "Save profile" / "Change password" instead of both saying "Submit".
8. **Humanize field titles from `attrs.name`** when Kratos doesn't send a `label.text`. `traits.email` → "Email", `traits.name.first` → "First name", `newsletter` → "Newsletter".
9. **Render checkboxes as Switches**, not text fields.
10. **Stable test tags.** Set `Modifier.testTag(attrs.name)` on fields so UI tests bind to Kratos node names, not display labels.
11. **API key via generated config.** iOS uses `Secrets.swift` (gitignored). Android equivalent: `BuildConfig.ORY_PROJECT_API_KEY` generated from `local.properties` at build time (same pattern as `ORY_SDK_URL` already is).
12. **UI tests need a signed-out starting state.** Add a launch argument (Android equivalent: Intent extra like `reset_session`) that clears Keystore on app start.

---

## File Structure

**Models** (`android/SampleApp/app/src/main/java/com/ory/sample/flows/models/`) — one file per concept:
- `Flow.kt` — `Flow`, `UiContainer` data classes.
- `UiNode.kt` — `UiNode`, `UiNodeGroup` enum, `UiNodeAttributes` sealed class, `UiText`, `UiMeta`, `AnyPrimitive` sealed class (matches iOS `AnyCodable`).
- `Session.kt` — `Session`, `Identity`, `IdentityTraits`, `SessionTokenEnvelope`.
- `FlowError.kt` — sealed class for typed errors.

**Flow clients** (`android/SampleApp/app/src/main/java/com/ory/sample/flows/`):
- `OryClient.kt` — OkHttp wrapper: `suspend fun get<T>`, `suspend fun post<T>`, JSON encode/decode via kotlinx.serialization.
- `LoginClient.kt` — `initLoginFlow()`, `submit(flowId, payload) -> LoginStepResult`, `submitPassword(flowId, identifier, password)` convenience for tests.
- `RegisterClient.kt` — `initRegistrationFlow()`, `submitPassword(flowId, traits, password)`.
- `SettingsClient.kt` — `initSettingsFlow(sessionToken)`, `submitPasswordChange(...)`, `submitTraitUpdate(...)`.

**UI DSL** (`android/SampleApp/app/src/main/java/com/ory/sample/ui/`):
- `UiNodeRenderer.kt` — group-aware `@Composable` with `submitLabels` override map and stable test tags.

**Session storage** (`android/SampleApp/app/src/main/java/com/ory/sample/session/`):
- `SessionStore.kt` — interface.
- `KeystoreSession.kt` — production impl using `EncryptedSharedPreferences` + `MasterKey` (AES256_GCM).
- `InMemorySessionStore.kt` — test impl (in main source set so tests can use it).

**Screens** (`android/SampleApp/app/src/main/java/com/ory/sample/screens/`):
- `LoginScreen.kt`, `RegisterScreen.kt`, `SettingsScreen.kt`, `SignedInHomeScreen.kt`.

**App entry point** (`android/SampleApp/app/src/main/java/com/ory/sample/`):
- `MainActivity.kt` — replaced: state machine via `AppState`, `when` over `Screen` sealed class.

**Tests**:
- `app/src/test/java/com/ory/sample/UiNodeRendererUnitTests.kt` — pure JVM tests with fixture JSON (no Android runtime).
- `app/src/androidTest/java/com/ory/sample/` — instrumented tests that hit the real dev project:
  - `OryClientTests.kt` — registration-flow smoke.
  - `SessionStoreTests.kt` — Keystore + in-memory round-trip.
  - `LoginClientTests.kt`, `RegisterClientTests.kt`, `SettingsClientTests.kt` — real API, admin-API identity cleanup.
  - `PasswordRegistrationSmokeTest.kt` — Compose UI test, end-to-end.
  - `testSupport/AdminApi.kt`, `testSupport/TestIdentity.kt` — shared helpers.
- `app/src/test/resources/` — fixture JSON files.

**MDX** (on `main`, existing files — add Android tab content):
- `docs/native/login.mdx`
- `docs/native/registration.mdx`
- `docs/native/settings.mdx`
- `docs/getting-started/kotlin-android.mdx` (new, mirror of `swift-ios.mdx`)

**CI**:
- `.github/workflows/android.yml` — add instrumented-test job on an emulator.

---

## Dependencies to add (`app/build.gradle.kts` + `libs.versions.toml`)

```toml
# libs.versions.toml additions
[versions]
kotlinx-serialization = "1.7.3"
okhttp = "4.12.0"
androidx-security-crypto = "1.1.0-alpha06"
compose-ui-test = "1.7.4"   # or whatever matches the Compose BOM

[libraries]
kotlinx-serialization-json = { group = "org.jetbrains.kotlinx", name = "kotlinx-serialization-json", version.ref = "kotlinx-serialization" }
okhttp = { group = "com.squareup.okhttp3", name = "okhttp", version.ref = "okhttp" }
androidx-security-crypto = { group = "androidx.security", name = "security-crypto", version.ref = "androidx-security-crypto" }
androidx-compose-ui-test-junit4 = { group = "androidx.compose.ui", name = "ui-test-junit4" }
androidx-compose-ui-test-manifest = { group = "androidx.compose.ui", name = "ui-test-manifest" }
androidx-test-runner = { group = "androidx.test", name = "runner", version = "1.6.2" }

[plugins]
kotlin-serialization = { id = "org.jetbrains.kotlin.plugin.serialization", version.ref = "kotlin" }
```

Versions are starting points — use the latest stable compatible with Kotlin 2.3.20 at execution time (`gh release list --repo square/okhttp` etc.).

---

### Task 1: Core models

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/models/Flow.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/models/UiNode.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/models/Session.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/models/FlowError.kt`
- Modify: `android/SampleApp/gradle/libs.versions.toml` (add kotlinx-serialization)
- Modify: `android/SampleApp/build.gradle.kts` (apply serialization plugin)
- Modify: `android/SampleApp/app/build.gradle.kts` (apply plugin, add dep)

- [ ] **Step 1: Add kotlinx.serialization to version catalog**

In `libs.versions.toml` add:
```toml
[versions]
kotlinx-serialization = "1.7.3"   # confirm latest compatible with Kotlin 2.3.20

[libraries]
kotlinx-serialization-json = { group = "org.jetbrains.kotlinx", name = "kotlinx-serialization-json", version.ref = "kotlinx-serialization" }

[plugins]
kotlin-serialization = { id = "org.jetbrains.kotlin.plugin.serialization", version.ref = "kotlin" }
```

In root `build.gradle.kts`:
```kotlin
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.compose.compiler)    apply false
    alias(libs.plugins.kotlin.serialization) apply false
}
```

In `app/build.gradle.kts` plugins block:
```kotlin
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)
    alias(libs.plugins.kotlin.serialization)
}
```

And in `dependencies { }`:
```kotlin
implementation(libs.kotlinx.serialization.json)
```

- [ ] **Step 2: Create the `flows/models/` directory**
```bash
mkdir -p android/SampleApp/app/src/main/java/com/ory/sample/flows/models
```

- [ ] **Step 3: `Flow.kt`**
```kotlin
package com.ory.sample.flows.models

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class Flow(
    val id: String,
    val type: String,
    @SerialName("expires_at") val expiresAt: String? = null,
    @SerialName("issued_at")  val issuedAt:  String? = null,
    @SerialName("request_url") val requestUrl: String? = null,
    val state: String? = null,
    val ui: UiContainer
)

@Serializable
data class UiContainer(
    val action: String,
    val method: String,
    val nodes: List<UiNode>,
    val messages: List<UiText>? = null
)
```

- [ ] **Step 4: `UiNode.kt`**
```kotlin
package com.ory.sample.flows.models

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerialName
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

@Serializable
enum class UiNodeGroup {
    @SerialName("default")          DEFAULT,
    @SerialName("password")         PASSWORD,
    @SerialName("profile")          PROFILE,
    @SerialName("oidc")             OIDC,
    @SerialName("code")             CODE,
    @SerialName("webauthn")         WEBAUTHN,
    @SerialName("passkey")          PASSKEY,
    @SerialName("totp")             TOTP,
    @SerialName("lookup_secret")    LOOKUP_SECRET,
    @SerialName("link")             LINK,
    /** Default login mode on Ory Network — two-step identifier-first. */
    @SerialName("identifier_first") IDENTIFIER_FIRST,
    UNKNOWN;

    companion object {
        fun fromRaw(raw: String) = entries.firstOrNull { it.name.equals(raw, true) } ?: UNKNOWN
    }
}

@Serializable
data class UiNode(
    val type: String,
    val group: UiNodeGroup,
    val attributes: UiNodeAttributes,
    val messages: List<UiText> = emptyList(),
    val meta: UiMeta? = null
)

/**
 * Kratos dispatches attributes by the `node_type` field on the same object.
 * We deserialize manually to map into a sealed class.
 */
@Serializable(with = UiNodeAttributesSerializer::class)
sealed class UiNodeAttributes {
    data class Input(val attrs: UiInputAttributes) : UiNodeAttributes()
    data class Anchor(val attrs: UiAnchorAttributes) : UiNodeAttributes()
    data class Text(val attrs: UiTextAttributes) : UiNodeAttributes()
    object Unknown : UiNodeAttributes()
}

object UiNodeAttributesSerializer : KSerializer<UiNodeAttributes> {
    override val descriptor: SerialDescriptor =
        buildClassSerialDescriptor("UiNodeAttributes")

    override fun deserialize(decoder: Decoder): UiNodeAttributes {
        val jsonDecoder = decoder as? JsonDecoder
            ?: return UiNodeAttributes.Unknown
        val obj = jsonDecoder.decodeJsonElement() as? JsonObject ?: return UiNodeAttributes.Unknown
        val nodeType = obj["node_type"]?.jsonPrimitive?.contentOrNull
        val json = jsonDecoder.json
        return when (nodeType) {
            "input"  -> UiNodeAttributes.Input(json.decodeFromJsonElement(UiInputAttributes.serializer(), obj))
            "a"      -> UiNodeAttributes.Anchor(json.decodeFromJsonElement(UiAnchorAttributes.serializer(), obj))
            "text"   -> UiNodeAttributes.Text(json.decodeFromJsonElement(UiTextAttributes.serializer(), obj))
            else     -> UiNodeAttributes.Unknown
        }
    }

    override fun serialize(encoder: Encoder, value: UiNodeAttributes) {
        error("not used — models are decode-only")
    }
}

@Serializable
data class UiInputAttributes(
    val name: String,
    val type: String,
    val value: AnyPrimitive? = null,
    val required: Boolean? = null,
    val disabled: Boolean? = null,
    val label: UiText? = null
)

@Serializable
data class UiAnchorAttributes(val href: String, val title: UiText, val id: String)

@Serializable
data class UiTextAttributes(val text: UiText, val id: String)

@Serializable
data class UiText(val id: Int, val text: String, val type: String? = null)

@Serializable
data class UiMeta(val label: UiText? = null)

/** Typed envelope for primitive input values (string/bool/number). */
@Serializable(with = AnyPrimitiveSerializer::class)
sealed class AnyPrimitive {
    data class Str(val value: String) : AnyPrimitive()
    data class Bool(val value: Boolean) : AnyPrimitive()
    data class Num(val value: Double) : AnyPrimitive()
    object Null : AnyPrimitive()

    fun stringValue(): String = when (this) {
        is Str  -> value
        is Bool -> value.toString()
        is Num  -> if (value.rem(1.0) == 0.0) value.toLong().toString() else value.toString()
        Null    -> ""
    }
}

object AnyPrimitiveSerializer : KSerializer<AnyPrimitive> {
    override val descriptor: SerialDescriptor = String.serializer().descriptor

    override fun deserialize(decoder: Decoder): AnyPrimitive {
        val jd = decoder as? JsonDecoder ?: return AnyPrimitive.Null
        val el = jd.decodeJsonElement()
        val prim = el as? JsonPrimitive ?: return AnyPrimitive.Null
        prim.booleanOrNull?.let { return AnyPrimitive.Bool(it) }
        prim.doubleOrNull?.let { return AnyPrimitive.Num(it) }
        return AnyPrimitive.Str(prim.content)
    }

    override fun serialize(encoder: Encoder, value: AnyPrimitive) {
        error("decode-only")
    }
}
```

- [ ] **Step 5: `Session.kt`**
```kotlin
package com.ory.sample.flows.models

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
data class Session(
    val id: String,
    val active: Boolean,
    val identity: Identity,
    @SerialName("expires_at")                   val expiresAt: String? = null,
    @SerialName("authenticated_at")             val authenticatedAt: String? = null,
    @SerialName("authenticator_assurance_level") val authenticatorAssuranceLevel: String? = null
)

@Serializable
data class Identity(val id: String, val traits: IdentityTraits)

/**
 * Matches the Ory Network default schema shape:
 * email + name{first, last} + newsletter + enterprise.
 */
@Serializable
data class IdentityTraits(
    val email: String,
    val name: Name? = null,
    val newsletter: Boolean? = null,
    val enterprise: Boolean? = null
) {
    @Serializable
    data class Name(val first: String? = null, val last: String? = null)
}

@Serializable
data class SessionTokenEnvelope(
    @SerialName("session_token") val sessionToken: String,
    val session: Session
)
```

- [ ] **Step 6: `FlowError.kt`**
```kotlin
package com.ory.sample.flows.models

/**
 * Errors produced by flow clients. Validation errors carry the updated
 * flow so the screen can re-render `ui.nodes` with per-field messages.
 */
sealed class FlowError : Exception() {
    data class Validation(val flow: Flow) : FlowError()
    data class RequiresAal(val body: String) : FlowError()
    data class Network(val throwable: Throwable) : FlowError()
    data class Decoding(val throwable: Throwable) : FlowError()
    data class Server(val statusCode: Int, val body: String) : FlowError()
}
```

- [ ] **Step 7: Build**
```bash
cd android/SampleApp && ./gradlew assembleDebug --console=plain 2>&1 | tail -5
```
Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 8: Commit**
```bash
git add android/SampleApp/gradle/libs.versions.toml \
        android/SampleApp/build.gradle.kts \
        android/SampleApp/app/build.gradle.kts \
        android/SampleApp/app/src/main/java/com/ory/sample/flows/models/
git commit -m "feat(android): add Kratos API models with kotlinx.serialization"
```

---

### Task 2: OryClient — OkHttp wrapper

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/OryClient.kt`
- Modify: `android/SampleApp/app/build.gradle.kts` (add OkHttp dep, add BuildConfig for API URL)
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/OryClientTests.kt`

- [ ] **Step 1: Add OkHttp to deps**

In `libs.versions.toml`:
```toml
[versions]
okhttp = "4.12.0"

[libraries]
okhttp = { group = "com.squareup.okhttp3", name = "okhttp", version.ref = "okhttp" }
```

In `app/build.gradle.kts` `dependencies { }`:
```kotlin
implementation(libs.okhttp)
androidTestImplementation(libs.androidx.test.runner)
```

Confirm `BuildConfig.ORY_SDK_URL` and `BuildConfig.ORY_PROJECT_API_KEY` are generated from `local.properties`. The current `app/build.gradle.kts` already generates `ORY_SDK_URL`; add `ORY_PROJECT_API_KEY` next to it:

```kotlin
buildConfigField("String", "ORY_PROJECT_API_KEY",
    "\"${localProps.getProperty("ory.project.api.key", "")}\"")
```

And update `scripts/generate-secrets.sh` to also write `ory.project.api.key` into `android/SampleApp/local.properties`. (The iOS side reads `ORY_PROJECT_API_KEY` from `.env` already — extend the same script.)

- [ ] **Step 2: Write `OryClient.kt`**

```kotlin
package com.ory.sample.flows

import com.ory.sample.BuildConfig
import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.serializer
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

/**
 * Thin HTTP wrapper used by all flow clients. OkHttp's default CookieJar
 * is NO_COOKIES — do not add a persistent jar, Kratos rejects native flows
 * that send cookies.
 */
class OryClient(
    val baseUrl: String,
    private val httpClient: OkHttpClient = OkHttpClient(),
    val json: Json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
) {
    companion object {
        val shared by lazy {
            check(BuildConfig.ORY_SDK_URL.isNotEmpty()) {
                "ORY_SDK_URL missing — run scripts/generate-secrets.sh"
            }
            OryClient(BuildConfig.ORY_SDK_URL.trimEnd('/'))
        }
    }

    suspend inline fun <reified T> get(path: String, sessionToken: String? = null): T {
        return request<T>("GET", path, null, sessionToken)
    }

    suspend inline fun <reified T> post(
        path: String,
        body: Any,
        sessionToken: String? = null
    ): T {
        val serializer: KSerializer<Any> = json.serializersModule.serializer(body::class.java) as KSerializer<Any>
        val bodyJson = json.encodeToString(serializer, body)
        return request<T>("POST", path, bodyJson, sessionToken)
    }

    suspend inline fun <reified T> request(
        method: String,
        path: String,
        bodyJson: String?,
        sessionToken: String?
    ): T = withContext(Dispatchers.IO) {
        // DO NOT use URL builders that percent-encode — "?" in the path
        // must pass through verbatim for `?flow=<id>` query strings.
        val url = baseUrl + path
        val builder = Request.Builder()
            .url(url)
            .addHeader("Accept", "application/json")
        sessionToken?.let { builder.addHeader("X-Session-Token", it) }
        if (method == "POST") {
            builder.post((bodyJson ?: "{}").toRequestBody("application/json".toMediaType()))
        }

        val response = try {
            httpClient.newCall(builder.build()).execute()
        } catch (t: Throwable) {
            throw FlowError.Network(t)
        }

        response.use { resp ->
            val bodyStr = resp.body?.string().orEmpty()
            when (resp.code) {
                in 200..299 -> try {
                    json.decodeFromString<T>(bodyStr)
                } catch (t: Throwable) {
                    throw FlowError.Decoding(t)
                }
                400 -> {
                    val flow = runCatching { json.decodeFromString<Flow>(bodyStr) }.getOrNull()
                    if (flow != null) throw FlowError.Validation(flow)
                    throw FlowError.Server(400, bodyStr)
                }
                403 -> throw FlowError.RequiresAal(bodyStr)
                else -> throw FlowError.Server(resp.code, bodyStr)
            }
        }
    }
}
```

Note: `inline reified` generics keep `kotlinx.serialization` ergonomic. Some edge cases around serializer resolution for `post<Body>(body: Body)` may need `KSerializer<Body>` explicitly — if so, convert `post` to take a `KSerializer` parameter.

- [ ] **Step 3: Write `OryClientTests.kt`**

(`androidTest` — instrumented test, runs on device/emulator)

```kotlin
package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.flows.OryClient
import com.ory.sample.flows.models.Flow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Network smoke — confirms the dev project is reachable and returns a
 * parseable Flow for a registration init call.
 */
@RunWith(AndroidJUnit4::class)
class OryClientTests {
    @Test
    fun registrationFlowInit_returnsFlow() = runBlocking {
        val client = OryClient.shared
        val flow: Flow = client.get("/self-service/registration/api")
        assertFalse(flow.id.isEmpty())
        assertFalse(flow.ui.nodes.isEmpty())
    }
}
```

- [ ] **Step 4: Regenerate secrets + build + run smoke**

```bash
./scripts/generate-secrets.sh
cd android/SampleApp
./gradlew assembleDebug --console=plain 2>&1 | tail -5
./gradlew connectedAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.OryClientTests --console=plain 2>&1 | tail -15
```

Emulator must be running. If none: start one first via Android Studio or `emulator -list-avds && emulator @<avd>`.

Expected: `BUILD SUCCESSFUL` and the one test passes.

- [ ] **Step 5: Commit**

```bash
git add android/SampleApp/gradle/libs.versions.toml \
        android/SampleApp/app/build.gradle.kts \
        android/SampleApp/app/src/main/java/com/ory/sample/flows/OryClient.kt \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/OryClientTests.kt \
        scripts/generate-secrets.sh
git commit -m "feat(android): add OryClient OkHttp wrapper + dev-project smoke test"
```

---

### Task 3: UiNodeRenderer (Compose)

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/ui/UiNodeRenderer.kt`
- Create: `android/SampleApp/app/src/test/java/com/ory/sample/UiNodeRendererTests.kt`
- Create: `android/SampleApp/app/src/test/resources/login_flow_password.json`
- Create: `android/SampleApp/app/src/test/resources/register_flow_with_validation_errors.json`

- [ ] **Step 1: Capture fixtures (same approach as Plan B)**

```bash
source .env
curl -s "$ORY_SDK_URL/self-service/login/api" -H "Accept: application/json" \
  | python3 -m json.tool > android/SampleApp/app/src/test/resources/login_flow_password.json
# And the validation-error fixture (intentionally bad registration submit):
FLOW_ID=$(curl -s "$ORY_SDK_URL/self-service/registration/api" -H "Accept: application/json" \
  | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])')
curl -s -X POST "$ORY_SDK_URL/self-service/registration?flow=$FLOW_ID" \
  -H "Content-Type: application/json" -H "Accept: application/json" \
  -d '{"method":"password","password":"x","traits":{"email":"not-an-email"}}' \
  | python3 -m json.tool > android/SampleApp/app/src/test/resources/register_flow_with_validation_errors.json
```

- [ ] **Step 2: Write `UiNodeRenderer.kt`**

```kotlin
package com.ory.sample.ui

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.ory.sample.flows.models.*

/**
 * Renders a Kratos flow's ui.nodes, filtered to the given groups.
 * Screens pass [submitLabels] to override the generic "Submit" label
 * per group (e.g. [UiNodeGroup.PASSWORD] -> "Change password").
 */
@Composable
fun UiNodeRenderer(
    ui: UiContainer,
    groups: Set<UiNodeGroup>,
    submitLabels: Map<UiNodeGroup, String> = emptyMap(),
    onSubmit: (Map<String, String>) -> Unit
) {
    val values = remember { mutableStateMapOf<String, String>() }

    // Seed initial values from each node's `value` field (csrf_token, pre-filled
    // traits, method's submit value, etc.) — once, on first composition.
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
            Text(msg.text,
                 color = if (msg.type == "error") MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant)
        }
        ui.nodes
            .filter { groups.contains(it.group) || it.group == UiNodeGroup.DEFAULT }
            .forEach { node -> RenderNode(node, submitLabels, values, onSubmit) }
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
        "hidden" -> {} // collected, not rendered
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
        "password" -> {
            LabeledField(title = titleFor(attrs), messages = node.messages) {
                OutlinedTextField(
                    value = values[attrs.name] ?: "",
                    onValueChange = { values[attrs.name] = it },
                    label = { Text(titleFor(attrs)) },
                    visualTransformation = PasswordVisualTransformation(),
                    singleLine = true,
                    modifier = Modifier.testTag(attrs.name).fillMaxWidth()
                )
            }
        }
        "checkbox" -> {
            Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                Switch(
                    checked = (values[attrs.name] ?: "").equals("true", true),
                    onCheckedChange = { values[attrs.name] = if (it) "true" else "false" },
                    enabled = attrs.disabled != true,
                    modifier = Modifier.testTag(attrs.name)
                )
                Spacer(Modifier.width(8.dp))
                Text(titleFor(attrs))
            }
            node.messages.forEach { m ->
                Text(m.text, style = MaterialTheme.typography.bodySmall,
                     color = MaterialTheme.colorScheme.error)
            }
        }
        else -> {
            LabeledField(title = titleFor(attrs), messages = node.messages) {
                OutlinedTextField(
                    value = values[attrs.name] ?: "",
                    onValueChange = { values[attrs.name] = it },
                    label = { Text(titleFor(attrs)) },
                    singleLine = true,
                    keyboardOptions = if (attrs.type == "email")
                        androidx.compose.foundation.text.KeyboardOptions(keyboardType = KeyboardType.Email)
                    else
                        androidx.compose.foundation.text.KeyboardOptions.Default,
                    modifier = Modifier.testTag(attrs.name).fillMaxWidth()
                )
            }
        }
    }
}

@Composable
private fun LabeledField(
    title: String,
    messages: List<UiText>,
    content: @Composable () -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        content()
        messages.forEach { m ->
            Text(m.text, style = MaterialTheme.typography.bodySmall,
                 color = MaterialTheme.colorScheme.error)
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
```

- [ ] **Step 3: Write `UiNodeRendererTests.kt`** (JVM-only, no Android runtime)

```kotlin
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

    @Test fun humanize_dropsTraitsPrefixAndReversesNameDots() {
        assertEquals("Email", humanize("traits.email"))
        assertEquals("First name", humanize("traits.name.first"))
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
```

- [ ] **Step 4: Build + run tests**
```bash
cd android/SampleApp
./gradlew assembleDebug test --console=plain 2>&1 | tail -10
```
Expected: 4 tests, all passing.

- [ ] **Step 5: Commit**
```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/ui/UiNodeRenderer.kt \
        android/SampleApp/app/src/test/java/com/ory/sample/UiNodeRendererTests.kt \
        android/SampleApp/app/src/test/resources/*.json
git commit -m "feat(android): add group-aware UiNodeRenderer with fixture tests"
```

---

### Task 4: Session storage

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/session/SessionStore.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/session/KeystoreSession.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/session/InMemorySessionStore.kt`
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/SessionStoreTests.kt`

- [ ] **Step 1: Add androidx.security-crypto dep**

In `libs.versions.toml`:
```toml
[versions]
androidx-security-crypto = "1.1.0-alpha06"

[libraries]
androidx-security-crypto = { group = "androidx.security", name = "security-crypto", version.ref = "androidx-security-crypto" }
```

In `app/build.gradle.kts`:
```kotlin
implementation(libs.androidx.security.crypto)
```

- [ ] **Step 2: `SessionStore.kt`**
```kotlin
package com.ory.sample.session

interface SessionStore {
    fun save(token: String)
    fun load(): String?
    fun clear()
}
```

- [ ] **Step 3: `KeystoreSession.kt`**
```kotlin
package com.ory.sample.session

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

class KeystoreSession(
    context: Context,
    fileName: String = "ory.session"
) : SessionStore {
    private val prefs: SharedPreferences = run {
        val masterKey = MasterKey.Builder(context)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        EncryptedSharedPreferences.create(
            context, fileName, masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
        )
    }

    override fun save(token: String) { prefs.edit().putString(KEY, token).apply() }
    override fun load(): String? = prefs.getString(KEY, null)
    override fun clear() { prefs.edit().remove(KEY).apply() }

    private companion object { const val KEY = "session_token" }
}
```

- [ ] **Step 4: `InMemorySessionStore.kt`**
```kotlin
package com.ory.sample.session

import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock

class InMemorySessionStore(initial: String? = null) : SessionStore {
    private val lock = ReentrantLock()
    private var token: String? = initial
    override fun save(token: String) { lock.withLock { this.token = token } }
    override fun load(): String? = lock.withLock { token }
    override fun clear() { lock.withLock { token = null } }
}
```

- [ ] **Step 5: `SessionStoreTests.kt`** (instrumented — needs a real Context for Keystore)

```kotlin
package com.ory.sample

import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.session.InMemorySessionStore
import com.ory.sample.session.KeystoreSession
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SessionStoreTests {
    @Test fun keystore_roundTrip() {
        val ctx = ApplicationProvider.getApplicationContext<android.content.Context>()
        val store = KeystoreSession(ctx, fileName = "ory.test.${System.nanoTime()}")
        store.clear()
        assertNull(store.load())
        store.save("abc"); assertEquals("abc", store.load())
        store.save("xyz"); assertEquals("xyz", store.load())
        store.clear(); assertNull(store.load())
    }

    @Test fun inMemory_roundTrip() {
        val s = InMemorySessionStore()
        assertNull(s.load())
        s.save("abc"); assertEquals("abc", s.load())
        s.clear(); assertNull(s.load())
    }
}
```

- [ ] **Step 6: Run**
```bash
cd android/SampleApp
./gradlew connectedAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.SessionStoreTests --console=plain 2>&1 | tail -10
```
Expected: 2 tests, both pass.

- [ ] **Step 7: Commit**
```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/session/ \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/SessionStoreTests.kt \
        android/SampleApp/gradle/libs.versions.toml \
        android/SampleApp/app/build.gradle.kts
git commit -m "feat(android): add SessionStore with Keystore + in-memory impls"
```

---

### Task 5: LoginClient + integration test

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/LoginClient.kt`
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/testSupport/AdminApi.kt`
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/testSupport/TestIdentity.kt`
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/LoginClientTests.kt`

- [ ] **Step 1: `LoginClient.kt`**

```kotlin
package com.ory.sample.flows

import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.flows.models.SessionTokenEnvelope
import kotlinx.serialization.Serializable

sealed class LoginStepResult {
    data class SignedIn(val envelope: SessionTokenEnvelope) : LoginStepResult()
    data class ContinueFlow(val flow: Flow) : LoginStepResult()
}

class LoginClient(private val client: OryClient = OryClient.shared) {

    suspend fun initLoginFlow(): Flow = client.get("/self-service/login/api")

    /** Generic submit — the renderer's submit button determines `method`. */
    suspend fun submit(flowId: String, payload: Map<String, String>): LoginStepResult {
        return try {
            val envelope: SessionTokenEnvelope = client.post(
                "/self-service/login?flow=$flowId",
                body = payload
            )
            LoginStepResult.SignedIn(envelope)
        } catch (e: FlowError.Validation) {
            // Kratos returns 400 on step transitions (identifier-first → password).
            LoginStepResult.ContinueFlow(e.flow)
        }
    }

    /** Single-shot convenience for integration tests. */
    suspend fun submitPassword(
        flowId: String,
        identifier: String,
        password: String,
        csrfToken: String? = null
    ): SessionTokenEnvelope {
        @Serializable
        data class Body(
            val method: String = "password",
            val identifier: String,
            val password: String,
            val csrf_token: String? = null
        )
        return client.post("/self-service/login?flow=$flowId",
            body = Body(identifier = identifier, password = password, csrf_token = csrfToken))
    }
}
```

- [ ] **Step 2: `testSupport/AdminApi.kt`**

```kotlin
package com.ory.sample.testSupport

import com.ory.sample.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

/**
 * Minimal admin API helper for integration tests. Uses a project API key
 * from BuildConfig (generated from local.properties → .env).
 *
 * schema_id is the hashed schema used by this Ory Network project; it
 * matches the one the iOS AdminAPI helper uses.
 */
object AdminApi {
    private const val SCHEMA_ID =
        "ba80cecbef045b16316f9637c6d0b1b571d0cfe5ec2d17ff05715705baefa735a54c41e4f7f89b66ecb4c5d5beee25b5d55d42d160524202745bdd907454ea43"

    private val http = OkHttpClient()
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val baseUrl = BuildConfig.ORY_SDK_URL.trimEnd('/')
    private val apiKey = BuildConfig.ORY_PROJECT_API_KEY

    @Serializable
    private data class CreateBody(
        val schema_id: String,
        val traits: Traits,
        val credentials: Credentials
    ) {
        @Serializable data class Traits(val email: String, val name: Name) {
            @Serializable data class Name(val first: String, val last: String)
        }
        @Serializable data class Credentials(val password: Password) {
            @Serializable data class Password(val config: Config) {
                @Serializable data class Config(val password: String)
            }
        }
    }

    @Serializable private data class IdResponse(val id: String)

    suspend fun createIdentity(
        email: String, password: String,
        firstName: String = "Test", lastName: String = "User"
    ): String = withContext(Dispatchers.IO) {
        check(apiKey.isNotEmpty()) { "ORY_PROJECT_API_KEY missing" }
        val body = CreateBody(
            schema_id = SCHEMA_ID,
            traits = CreateBody.Traits(email, CreateBody.Traits.Name(firstName, lastName)),
            credentials = CreateBody.Credentials(
                CreateBody.Credentials.Password(CreateBody.Credentials.Password.Config(password))
            )
        )
        val req = Request.Builder()
            .url("$baseUrl/admin/identities")
            .addHeader("Authorization", "Bearer $apiKey")
            .addHeader("Accept", "application/json")
            .post(json.encodeToString(CreateBody.serializer(), body)
                .toRequestBody("application/json".toMediaType()))
            .build()
        http.newCall(req).execute().use { resp ->
            val txt = resp.body?.string().orEmpty()
            check(resp.isSuccessful) { "create identity failed ${resp.code}: $txt" }
            json.decodeFromString(IdResponse.serializer(), txt).id
        }
    }

    suspend fun deleteIdentity(id: String) = withContext(Dispatchers.IO) {
        val req = Request.Builder()
            .url("$baseUrl/admin/identities/$id")
            .addHeader("Authorization", "Bearer $apiKey")
            .delete()
            .build()
        http.newCall(req).execute().close()
    }
}
```

- [ ] **Step 3: `testSupport/TestIdentity.kt`**

```kotlin
package com.ory.sample.testSupport

import java.util.UUID

data class TestIdentity(val id: String, val email: String, val password: String) {
    suspend fun cleanup() { runCatching { AdminApi.deleteIdentity(id) } }

    companion object {
        suspend fun make(): TestIdentity {
            val email = "itest-${UUID.randomUUID().toString().lowercase()}@kratos-native-samples.example"
            val password = "Correct-Horse-Battery-Staple-42!"
            val id = AdminApi.createIdentity(email, password)
            return TestIdentity(id, email, password)
        }
    }
}
```

- [ ] **Step 4: `LoginClientTests.kt`**

```kotlin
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
```

- [ ] **Step 5: Run**
```bash
cd android/SampleApp
./gradlew connectedAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.LoginClientTests --console=plain 2>&1 | tail -15
```
Expected: 2 tests, both pass.

- [ ] **Step 6: Commit**
```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/flows/LoginClient.kt \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/testSupport/ \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/LoginClientTests.kt
git commit -m "feat(android): add LoginClient with integration tests against dev project"
```

---

### Task 6: RegisterClient + integration test

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/RegisterClient.kt`
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/RegisterClientTests.kt`

- [ ] **Step 1: `RegisterClient.kt`**

```kotlin
package com.ory.sample.flows

import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.flows.models.SessionTokenEnvelope
import kotlinx.serialization.Serializable

class RegisterClient(private val client: OryClient = OryClient.shared) {

    suspend fun initRegistrationFlow(): Flow = client.get("/self-service/registration/api")

    suspend fun submitPassword(
        flowId: String,
        traits: IdentityTraits,
        password: String,
        csrfToken: String? = null
    ): SessionTokenEnvelope {
        @Serializable
        data class Body(
            val method: String = "password",
            val traits: IdentityTraits,
            val password: String,
            val csrf_token: String? = null
        )
        return client.post("/self-service/registration?flow=$flowId",
            body = Body(traits = traits, password = password, csrf_token = csrfToken))
    }
}
```

- [ ] **Step 2: `RegisterClientTests.kt`**

```kotlin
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

    @After fun tearDown() = runBlocking { createdId?.let { runCatching { AdminApi.deleteIdentity(it) } } }

    @Test fun register_newIdentity_returnsSessionAndTraits() = runBlocking {
        val email = "itest-${UUID.randomUUID().toString().lowercase()}@kratos-native-samples.example"
        val traits = IdentityTraits(email = email,
            name = IdentityTraits.Name(first = "Test", last = "User"))
        val reg = RegisterClient()
        val flow = reg.initRegistrationFlow()
        val env = reg.submitPassword(flow.id, traits, "Correct-Horse-Battery-Staple-42!")
        assertFalse(env.sessionToken.isEmpty())
        assertEquals(email, env.session.identity.traits.email)
        assertEquals("Test", env.session.identity.traits.name?.first)
        createdId = env.session.identity.id
    }

    @Test fun register_badEmail_returnsValidationFlow() = runBlocking {
        val traits = IdentityTraits(email = "not-an-email",
            name = IdentityTraits.Name(first = "Bad", last = "Email"))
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
```

- [ ] **Step 3: Run + commit**

```bash
cd android/SampleApp
./gradlew connectedAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.RegisterClientTests --console=plain 2>&1 | tail -15
# Expected: 2 tests pass
git add android/SampleApp/app/src/main/java/com/ory/sample/flows/RegisterClient.kt \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/RegisterClientTests.kt
git commit -m "feat(android): add RegisterClient with integration tests"
```

---

### Task 7: SettingsClient + tests

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/SettingsClient.kt`
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/SettingsClientTests.kt`

- [ ] **Step 1: `SettingsClient.kt`**

```kotlin
package com.ory.sample.flows

import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.IdentityTraits
import kotlinx.serialization.Serializable

class SettingsClient(private val client: OryClient = OryClient.shared) {

    suspend fun initSettingsFlow(sessionToken: String): Flow =
        client.get("/self-service/settings/api", sessionToken = sessionToken)

    suspend fun submitPasswordChange(
        flowId: String,
        newPassword: String,
        csrfToken: String? = null,
        sessionToken: String
    ): Flow {
        @Serializable
        data class Body(
            val method: String = "password",
            val password: String,
            val csrf_token: String? = null
        )
        return client.post("/self-service/settings?flow=$flowId",
            body = Body(password = newPassword, csrf_token = csrfToken),
            sessionToken = sessionToken)
    }

    suspend fun submitTraitUpdate(
        flowId: String,
        traits: IdentityTraits,
        csrfToken: String? = null,
        sessionToken: String
    ): Flow {
        @Serializable
        data class Body(
            val method: String = "profile",
            val traits: IdentityTraits,
            val csrf_token: String? = null
        )
        return client.post("/self-service/settings?flow=$flowId",
            body = Body(traits = traits, csrf_token = csrfToken),
            sessionToken = sessionToken)
    }
}
```

- [ ] **Step 2: `SettingsClientTests.kt`**

```kotlin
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

    @After fun tearDown() = runBlocking { identity?.cleanup(); identity = null }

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
            name = IdentityTraits.Name(first = "Updated", last = "Name")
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
    }
}
```

- [ ] **Step 3: Run + commit**
```bash
cd android/SampleApp
./gradlew connectedAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.SettingsClientTests --console=plain 2>&1 | tail -15
git add android/SampleApp/app/src/main/java/com/ory/sample/flows/SettingsClient.kt \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/SettingsClientTests.kt
git commit -m "feat(android): add SettingsClient with integration tests"
```

---

### Task 8: Screens + AppState

**Files:**
- Modify: `android/SampleApp/app/src/main/java/com/ory/sample/MainActivity.kt` (replace placeholder)
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/AppState.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/screens/LoginScreen.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/screens/RegisterScreen.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/screens/SettingsScreen.kt`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/screens/SignedInHomeScreen.kt`

- [ ] **Step 1: `AppState.kt`**
```kotlin
package com.ory.sample

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.ory.sample.session.SessionStore

sealed class Screen {
    object Login : Screen()
    object Register : Screen()
    object SignedIn : Screen()
}

class AppState(val sessionStore: SessionStore, resetOnInit: Boolean = false) {
    var screen by mutableStateOf<Screen>(Screen.Login)
    init {
        if (resetOnInit) sessionStore.clear()
        if (sessionStore.load() != null) screen = Screen.SignedIn
    }
    fun onSignedIn(token: String) { sessionStore.save(token); screen = Screen.SignedIn }
    fun signOut() { sessionStore.clear(); screen = Screen.Login }
}
```

- [ ] **Step 2: `MainActivity.kt`**
```kotlin
package com.ory.sample

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.remember
import com.ory.sample.screens.*
import com.ory.sample.session.KeystoreSession

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val reset = intent?.getBooleanExtra("reset_session", false) == true

        setContent {
            MaterialTheme {
                Surface {
                    val state = remember {
                        AppState(KeystoreSession(this), resetOnInit = reset)
                    }
                    when (state.screen) {
                        Screen.Login    -> LoginScreen(state)
                        Screen.Register -> RegisterScreen(state)
                        Screen.SignedIn -> SignedInHomeScreen(state)
                    }
                }
            }
        }
    }
}
```

- [ ] **Step 3: `LoginScreen.kt`**
```kotlin
package com.ory.sample.screens

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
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
        Column(Modifier.padding(pad).verticalScroll(rememberScrollState())) {
            when {
                flow != null -> UiNodeRenderer(
                    ui = flow!!.ui,
                    groups = setOf(UiNodeGroup.IDENTIFIER_FIRST, UiNodeGroup.PASSWORD, UiNodeGroup.DEFAULT),
                    submitLabels = mapOf(
                        UiNodeGroup.IDENTIFIER_FIRST to "Continue",
                        UiNodeGroup.PASSWORD to "Sign in"
                    )
                ) { payload ->
                    scope.launch {
                        try {
                            when (val r = LoginClient().submit(flow!!.id, payload)) {
                                is LoginStepResult.SignedIn -> state.onSignedIn(r.envelope.sessionToken)
                                is LoginStepResult.ContinueFlow -> flow = r.flow
                            }
                        } catch (t: Throwable) { errorText = t.toString() }
                    }
                }
                errorText != null -> Text(errorText!!)
                else -> CircularProgressIndicator()
            }
        }
    }
}
```

- [ ] **Step 4: `RegisterScreen.kt`**
```kotlin
package com.ory.sample.screens

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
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
            when {
                flow != null -> UiNodeRenderer(
                    ui = flow!!.ui,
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
                            newsletter = null,
                            enterprise = null
                        )
                        try {
                            val env = RegisterClient().submitPassword(
                                flow!!.id, traits,
                                password = payload["password"] ?: "",
                                csrfToken = payload["csrf_token"]
                            )
                            state.onSignedIn(env.sessionToken)
                        } catch (e: FlowError.Validation) { flow = e.flow }
                        catch (t: Throwable) { errorText = t.toString() }
                    }
                }
                errorText != null -> Text(errorText!!)
                else -> CircularProgressIndicator()
            }
        }
    }
}
```

- [ ] **Step 5: `SignedInHomeScreen.kt`**
```kotlin
package com.ory.sample.screens

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.ory.sample.AppState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SignedInHomeScreen(state: AppState) {
    var showSettings by remember { mutableStateOf(false) }
    Scaffold(topBar = { CenterAlignedTopAppBar(title = { Text("Home") }) }) { pad ->
        Column(
            Modifier.padding(pad).fillMaxSize().padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Text("Signed in", style = MaterialTheme.typography.headlineMedium)
            Button(onClick = { showSettings = true }) { Text("Open settings") }
            Button(onClick = { state.signOut() }, colors = ButtonDefaults.buttonColors(
                containerColor = MaterialTheme.colorScheme.errorContainer
            )) { Text("Sign out") }
        }
    }
    if (showSettings) {
        ModalBottomSheet(onDismissRequest = { showSettings = false }) {
            SettingsScreen(state)
        }
    }
}
```

- [ ] **Step 6: `SettingsScreen.kt`**
```kotlin
package com.ory.sample.screens

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import com.ory.sample.AppState
import com.ory.sample.flows.SettingsClient
import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.flows.models.UiNodeGroup
import com.ory.sample.ui.UiNodeRenderer
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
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
        when {
            needsReauth -> Text("Re-authentication required. Sign out and sign back in to continue.")
            flow != null -> UiNodeRenderer(
                ui = flow!!.ui,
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
                            SettingsClient().submitPasswordChange(flow!!.id, pw,
                                csrfToken = payload["csrf_token"], sessionToken = token)
                        } else {
                            val traits = IdentityTraits(
                                email = payload["traits.email"] ?: "",
                                name = IdentityTraits.Name(
                                    first = payload["traits.name.first"],
                                    last = payload["traits.name.last"]
                                )
                            )
                            SettingsClient().submitTraitUpdate(flow!!.id, traits,
                                csrfToken = payload["csrf_token"], sessionToken = token)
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
```

- [ ] **Step 7: Build**
```bash
cd android/SampleApp
./gradlew assembleDebug --console=plain 2>&1 | tail -5
```
Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 8: Commit**
```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/MainActivity.kt \
        android/SampleApp/app/src/main/java/com/ory/sample/AppState.kt \
        android/SampleApp/app/src/main/java/com/ory/sample/screens/
git commit -m "feat(android): add login/register/settings screens and app state machine"
```

---

### Task 9: Compose UI smoke test

**Files:**
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/PasswordRegistrationSmokeTest.kt`

- [ ] **Step 1: Add Compose UI test deps**

In `libs.versions.toml`:
```toml
[libraries]
androidx-compose-ui-test-junit4 = { group = "androidx.compose.ui", name = "ui-test-junit4" }
androidx-compose-ui-test-manifest = { group = "androidx.compose.ui", name = "ui-test-manifest" }
```

In `app/build.gradle.kts`:
```kotlin
androidTestImplementation(platform(libs.compose.bom))
androidTestImplementation(libs.androidx.compose.ui.test.junit4)
debugImplementation(libs.androidx.compose.ui.test.manifest)
```

- [ ] **Step 2: Write the smoke test**

```kotlin
package com.ory.sample

import android.content.Intent
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.util.UUID

@RunWith(AndroidJUnit4::class)
class PasswordRegistrationSmokeTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Test fun register_then_seeHomeScreen() {
        // Relaunch MainActivity with reset_session extra so Keystore is clear.
        // createAndroidComposeRule launches via its own Intent; we trigger a
        // reset launch via ActivityScenario before the rule's activity picks up.
        val ctx = InstrumentationRegistry.getInstrumentation().targetContext
        val intent = Intent(ctx, MainActivity::class.java).putExtra("reset_session", true)
        ActivityScenario.launch<MainActivity>(intent).close()

        // Rule activity is live at this point.
        rule.onNodeWithText("Register").performClick()

        val email = "uitest-${UUID.randomUUID().toString().lowercase()}@kratos-native-samples.example"
        rule.onNodeWithTag("traits.email").performTextInput(email)
        rule.onNodeWithTag("traits.name.first").performTextInput("UITest")
        rule.onNodeWithTag("traits.name.last").performTextInput("User")
        rule.onNodeWithTag("password").performTextInput("Correct-Horse-Battery-Staple-42!")
        rule.onNodeWithText("Create account").performClick()

        rule.waitUntil(15_000) {
            rule.onAllNodesWithText("Signed in").fetchSemanticsNodes().isNotEmpty()
        }
    }
}
```

- [ ] **Step 3: Run + commit**
```bash
cd android/SampleApp
./gradlew connectedAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.PasswordRegistrationSmokeTest --console=plain 2>&1 | tail -20
git add android/SampleApp/app/src/androidTest/java/com/ory/sample/PasswordRegistrationSmokeTest.kt \
        android/SampleApp/gradle/libs.versions.toml \
        android/SampleApp/app/build.gradle.kts
git commit -m "test(android): add Compose UI smoke test for password registration"
```

---

### Task 10: MDX — add Android tab content + landing page

**Files:**
- Modify: `docs/native/login.mdx`
- Modify: `docs/native/registration.mdx`
- Modify: `docs/native/settings.mdx`
- Create: `docs/getting-started/kotlin-android.mdx`

- [ ] **Step 1: `kotlin-android.mdx` landing page**

Mirror `swift-ios.mdx` with Kotlin-flavored concepts. Cover:
- What you build (password login/register/settings, Keystore storage)
- How native flows differ from browser flows (same three bullets as iOS)
- Platform gotchas: no Ory Kotlin SDK, OkHttp `CookieJar.NO_COOKIES` by default (DON'T change), same URL query-string trap, nested `name.first` trait
- Links to per-flow pages

- [ ] **Step 2: Update each flow MDX to replace the "ships in Plan C" stub**

For each of `login.mdx`, `registration.mdx`, `settings.mdx`, replace the Kotlin TabItem's placeholder text with `CodeFromRemote` blocks pointing at the Kotlin source files.

Example for `login.mdx`:
```mdx
<TabItem value="kotlin" label="Kotlin (Android)">

### Flow initialization and submit

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/flows/LoginClient.kt"
  language="kotlin"
/>

### HTTP wrapper

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/flows/OryClient.kt"
  language="kotlin"
/>

### Rendering the `ui.nodes` response

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/ui/UiNodeRenderer.kt"
  language="kotlin"
/>

### Storing the session token

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/session/KeystoreSession.kt"
  language="kotlin"
/>

</TabItem>
```

Do the analogous update for registration.mdx (RegisterClient + Session.kt model) and settings.mdx (SettingsClient + SettingsScreen).

- [ ] **Step 3: Commit**
```bash
git add docs/native/ docs/getting-started/kotlin-android.mdx
git commit -m "docs: add Android tab content for milestone 1"
```

---

### Task 11: Android CI workflow update

**Files:**
- Modify: `.github/workflows/android.yml`

- [ ] **Step 1: Add instrumented test job**

Replace the workflow with a two-job setup: one for unit tests (fast, runs on every PR), one for instrumented tests (emulator, runs on `main` push + nightly).

```yaml
name: Android

on:
  pull_request:
    paths: ['android/**', 'scripts/**', '.github/workflows/android.yml']
  push:
    branches: [main]

jobs:
  unit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: '17' }
      - name: Write .env
        env:
          ORY_SDK_URL: ${{ secrets.ORY_SDK_URL }}
          ORY_PROJECT_API_KEY: ${{ secrets.ORY_PROJECT_API_KEY }}
        run: |
          cat > .env <<EOF
          ORY_SDK_URL=${ORY_SDK_URL}
          ORY_PROJECT_API_KEY=${ORY_PROJECT_API_KEY}
          EOF
      - name: Generate secrets
        run: ./scripts/generate-secrets.sh
      - name: Assemble + unit tests
        working-directory: android/SampleApp
        run: ./gradlew assembleDebug test --console=plain

  instrumented:
    # Only on main push — emulator boots are expensive. Use reactivecircus.
    if: github.event_name == 'push' && github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: '17' }
      - name: Write .env
        env:
          ORY_SDK_URL: ${{ secrets.ORY_SDK_URL }}
          ORY_PROJECT_API_KEY: ${{ secrets.ORY_PROJECT_API_KEY }}
        run: |
          cat > .env <<EOF
          ORY_SDK_URL=${ORY_SDK_URL}
          ORY_PROJECT_API_KEY=${ORY_PROJECT_API_KEY}
          EOF
      - name: Generate secrets
        run: ./scripts/generate-secrets.sh
      - name: Enable KVM
        run: |
          echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules
          sudo udevadm control --reload-rules
          sudo udevadm trigger --name-match=kvm
      - uses: reactivecircus/android-emulator-runner@v2
        with:
          api-level: 34
          arch: x86_64
          profile: pixel_6
          working-directory: android/SampleApp
          script: ./gradlew connectedAndroidTest --console=plain
```

- [ ] **Step 2: Commit**
```bash
git add .github/workflows/android.yml
git commit -m "ci: add Android instrumented-test job for main pushes"
```

---

## Self-review notes

**Spec coverage check:**
- ✅ LoginClient, RegisterClient, SettingsClient — Tasks 5, 6, 7
- ✅ Group-aware UiNodeRenderer with identifier-first + per-group submit labels — Task 3
- ✅ KeystoreSession + SessionStore interface + InMemorySessionStore — Task 4
- ✅ Four screens + AppState — Task 8
- ✅ Integration tests against real dev project with admin-API identity cleanup — Tasks 5, 6, 7
- ✅ One Compose UI smoke — Task 9
- ✅ MDX Android tab content + landing page — Task 10
- ✅ CI runs unit tests on PRs, instrumented tests on main — Task 11
- ✅ No third-party auth deps; OkHttp + kotlinx.serialization + androidx.security.crypto

**Known risks to iterate on (same shape as Plan B):**
- Admin API schema_id is project-specific — baked into `AdminApi.SCHEMA_ID` constant. If the dev project schema changes, update it.
- `UiNodeAttributes` custom serializer is the trickiest bit — its fallback-on-unknown-node-type behavior needs to match iOS's. Decode-only is fine.
- OkHttp's cookie policy is `NO_COOKIES` by default; don't accidentally add a CookieJar later.
- `ModalBottomSheet` for Settings may need layout tweaks at execution time; if it looks bad, swap for a full screen transition.
- The Compose UI test's `reset_session` extra on MainActivity is a little hack — ActivityScenario+extra+then the rule's activity. If flaky, fall back to clearing `EncryptedSharedPreferences` directly before the test via `ApplicationProvider.getApplicationContext().getSharedPreferences("ory.session", 0).edit().clear().commit()`.

**Deferred (intentional):**
- Verification / recovery flows — milestone 4.
- Real AAL-bump reauth UX (both platforms currently stub it as a message).
- sync-docs.sh updates for real — wait until iOS + Android docs pages are both final.
- `docs.yml` URL validator upgrade — same reason.
