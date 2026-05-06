# Plan E — Android Milestone 2: Google native social sign-in + audiences + account linking

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Mirror Plan D's iOS Google sign-in on Android — registration, login, and account linking from Settings — using `androidx.credentials.CredentialManager` and `GetGoogleIdOption`. Reuse the same Ory project's `google-fF5CRZOG` provider, extended with a Web OAuth client ID in `additional_id_token_audiences`. Fill in the Android tab on `docs/native/social-google.mdx`.

**Architecture:** Add `GoogleSignInClient` (auth-layer, no UI), an injectable `GoogleTokenProvider` interface so unit tests can stub the Credential Manager, and a `RawNonce` Kotlin helper using `MessageDigest`. Reuse the existing `Flow` / `SessionTokenEnvelope` models — Kratos's wire format is identical to iOS. Add `submitOIDCLink` / `submitOIDCUnlink` to `SettingsClient`. Wire a "Continue with Google" Compose button into Login + Register, and Link/Unlink controls into Settings.

**Tech Stack:** Kotlin 2.3.20, Compose BOM 2026.03.00, OkHttp 4.12.0 (existing), kotlinx.serialization 1.11.0 (existing), `androidx.credentials:credentials:1.5.0`, `androidx.credentials:credentials-play-services-auth:1.5.0`, `com.google.android.libraries.identity.googleid:googleid:1.1.1`. JUnit 4 instrumented tests on a real device/emulator.

---

## Learnings from Plan D baked in

These are reflexes from the iOS milestone the engineer must carry into this plan — Plan D burned cycles on each one.

1. **Console auto-suffixes provider IDs.** The `google-fF5CRZOG` provider on the Ory project is already configured (from Plan D). Do NOT create a new provider; extend the existing one's `additional_id_token_audiences`. The Android app submits the same provider id as iOS — surface it via `BuildConfig.GOOGLE_PROVIDER_ID` (default `"google"` when empty).
2. **Google issues `aud = <Web client ID>` on Android.** Credential Manager's `GetGoogleIdOption` takes a "server client ID" which is the Web OAuth client. The Android OAuth client (package + SHA-1) only authorizes the app to use the API; the issued JWT's audience is the Web client ID. So the Web client ID — NOT the Android client ID — must appear in the Ory provider's `client_id` or `additional_id_token_audiences`.
3. **No URL scheme to register.** Unlike iOS (`CFBundleURLTypes`), Android Credential Manager handles its own callback synchronously via the launching activity. Skip URL plumbing entirely.
4. **`local.properties` is the env-injection point.** Like Plan D's `Secrets.swift` from `.env`, Android maps `.env` → `local.properties` → `BuildConfig` fields at Gradle eval time. `scripts/generate-secrets.sh` already does this — add new fields alongside.
5. **Live test must accept multiple rejection paths.** A bogus JWT against a configured provider returns 403 ("Could not verify id_token") not 400. Accept both `FlowError.Validation` and `FlowError.RequiresAal`.
6. **Wire-format tests via a recording client.** Don't use OkHttp `MockWebServer` (overkill for body-shape assertions and brittle to Kratos URL changes). A `RecordingOryClient` subclass captures the last `post(...)` path + body and returns queued responses.
7. **Provider id reuse, not duplication.** The Kratos provider id (`google-fF5CRZOG`) is the same across iOS and Android. Centralize it via `Secrets.googleProviderId` / `BuildConfig.GOOGLE_PROVIDER_ID`. Tests pass `providerId = "google"` explicitly to stay deterministic regardless of `local.properties`.

---

## File Structure

**New files:**

- `android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleSignInClient.kt` — auth-layer client (~80 LOC). OIDC submit to login or registration flow. `OIDCStepResult` sealed class.
- `android/SampleApp/app/src/main/java/com/ory/sample/flows/Nonce.kt` — `RawNonce` data class: raw UUID + SHA-256 hex.
- `android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleTokenProvider.kt` — interface that wraps Credential Manager. Tests inject a stub.
- `android/SampleApp/app/src/main/java/com/ory/sample/screens/GoogleSignInButton.kt` — Compose button driving the OIDC flow.
- `android/SampleApp/app/src/test/java/com/ory/sample/NonceTests.kt` — pure JVM unit tests for the SHA-256 helper.
- `android/SampleApp/app/src/androidTest/java/com/ory/sample/GoogleSignInClientTests.kt` — wire-format tests + one live test.
- `android/SampleApp/app/src/androidTest/java/com/ory/sample/SettingsClientOIDCTests.kt` — wire-format tests for link/unlink.
- `android/SampleApp/app/src/androidTest/java/com/ory/sample/testSupport/RecordingOryClient.kt` — test helper.

**Modified files:**

- `android/SampleApp/gradle/libs.versions.toml` — add `androidx-credentials`, `googleid` library entries.
- `android/SampleApp/app/build.gradle.kts` — add the Credential Manager + googleid deps; add `GOOGLE_WEB_CLIENT_ID` and `GOOGLE_PROVIDER_ID` `buildConfigField`s.
- `android/SampleApp/app/src/main/java/com/ory/sample/flows/SettingsClient.kt` — add `submitOIDCLink` / `submitOIDCUnlink`.
- `android/SampleApp/app/src/main/java/com/ory/sample/flows/OryClient.kt` — open class `OryClient` (currently `class`) and `open` the `post` method so RecordingOryClient can subclass.
- `android/SampleApp/app/src/main/java/com/ory/sample/screens/LoginScreen.kt` — render `GoogleSignInButton` above the renderer.
- `android/SampleApp/app/src/main/java/com/ory/sample/screens/RegisterScreen.kt` — same.
- `android/SampleApp/app/src/main/java/com/ory/sample/screens/SettingsScreen.kt` — add Link/Unlink controls.
- `scripts/generate-secrets.sh` — emit `google.web.client.id` and `google.provider.id` into `local.properties`.
- `.env.example` — add `GOOGLE_WEB_CLIENT_ID`.
- `docs/native/social-google.mdx` — fill in the Android tab.
- `.github/workflows/android.yml` — add `GOOGLE_WEB_CLIENT_ID` and `GOOGLE_PROVIDER_ID` to instrumented job env.

---

## Manual setup the engineer must do once before Task 4 runs

These three steps take ~15 minutes the first time. Plan E does NOT script GCP OAuth client creation — Google's API requires Workspace admin access to automate. The Web client may already exist if Plan A's bootstrap script created one (`GOOGLE_OAUTH_CLIENT_SECRET=` in `.env`); check before creating a new one.

1. **GCP Android OAuth client.** Console → APIs & Services → Credentials → Create credentials → OAuth client ID → Android. Package: `com.ory.sample` (matches `applicationId` in `app/build.gradle.kts`). SHA-1: run `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android` and paste the SHA1 line. This OAuth client doesn't get a `client_id` you'll use in code — it just authorizes the app to call Play services.

2. **GCP Web OAuth client.** If you don't already have one, Console → Credentials → Create credentials → OAuth client ID → **Web application**. Name: `Kratos native sample (Web — for Android)`. Leave authorized origins/redirects blank. Copy the **Client ID** (looks like `<digits>-<hash>.apps.googleusercontent.com`).

3. **Add the Web client ID to Ory.** Open https://console.ory.sh/projects/be991127-3dc3-4fcf-a097-9d755dc9da42/social-signin → click into the existing `google-fF5CRZOG` provider → in **Additional id_token audiences** add the Web client ID from step 2. Save.

4. **Update `.env`:**
   ```
   GOOGLE_WEB_CLIENT_ID=<digits>-<hash>.apps.googleusercontent.com
   ```
   The `GOOGLE_ANDROID_CLIENT_ID` placeholder in `.env` is NOT used by Credential Manager (the Android OAuth client only authorizes the app) — leave it empty unless something else needs it.

5. **Run `./scripts/generate-secrets.sh`** so `local.properties` picks up the value.

---

### Task 1: RawNonce helper + unit tests

Pure JVM test — no Android runtime needed. Mirrors iOS `Nonce.swift`.

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/Nonce.kt`
- Create: `android/SampleApp/app/src/test/java/com/ory/sample/NonceTests.kt`

- [ ] **Step 1: Write the failing test**

Create `android/SampleApp/app/src/test/java/com/ory/sample/NonceTests.kt`:

```kotlin
package com.ory.sample

import com.ory.sample.flows.RawNonce
import org.junit.Assert.*
import org.junit.Test

class NonceTests {
    @Test fun generate_returnsRawAndSha256Hex() {
        val nonce = RawNonce.generate()
        // UUID string is 36 chars (8-4-4-4-12 with dashes).
        assertEquals(36, nonce.raw.length)
        // SHA-256 hex is 64 lowercase hex chars.
        assertEquals(64, nonce.sha256Hex.length)
        assertTrue(nonce.sha256Hex.all { it in "0123456789abcdef" })
    }

    @Test fun sha256Hex_isStableForKnownInput() {
        // sha256("hello") = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
        val nonce = RawNonce(raw = "hello")
        assertEquals(
            "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824",
            nonce.sha256Hex
        )
    }

    @Test fun generate_returnsDistinctValuesEachCall() {
        assertNotEquals(RawNonce.generate().raw, RawNonce.generate().raw)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

```bash
cd /Users/jeff.hickman/Code/scratchpad/kratos-native-apps-android-m2/android/SampleApp
./gradlew :app:testDebugUnitTest --tests "com.ory.sample.NonceTests"
```
Expected: FAIL — `RawNonce` unresolved.

- [ ] **Step 3: Write the implementation**

Create `android/SampleApp/app/src/main/java/com/ory/sample/flows/Nonce.kt`:

```kotlin
package com.ory.sample.flows

import java.security.MessageDigest
import java.util.UUID

/**
 * A pair: the raw nonce we ask the OIDC provider to embed in the id_token,
 * and its SHA-256 hex. Google's Credential Manager / GetGoogleIdOption
 * accepts the SHA-256 hex as the `nonce` parameter and embeds it (literally,
 * no further hashing) into the JWT's `nonce` claim. So we pass `sha256Hex`
 * to GetGoogleIdOption AND to Kratos's `id_token_nonce` field — they must
 * match byte-for-byte.
 *
 * The single-value design exists to prevent the most common bug on this
 * flow: passing `raw` to Kratos and `sha256Hex` to Google.
 */
data class RawNonce(val raw: String) {
    val sha256Hex: String = MessageDigest.getInstance("SHA-256")
        .digest(raw.toByteArray(Charsets.UTF_8))
        .joinToString("") { "%02x".format(it) }

    companion object {
        /** Fresh nonce backed by a random UUID. */
        fun generate(): RawNonce = RawNonce(UUID.randomUUID().toString())
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

```bash
./gradlew :app:testDebugUnitTest --tests "com.ory.sample.NonceTests"
```
Expected: PASS — three tests green.

- [ ] **Step 5: Commit**

```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/flows/Nonce.kt \
        android/SampleApp/app/src/test/java/com/ory/sample/NonceTests.kt
git commit -m "feat(android): add RawNonce helper for OIDC id_token_nonce"
```

---

### Task 2: GoogleTokenProvider interface + CredentialManager-backed impl

Wraps the Credential Manager API behind an interface so unit tests can stub the chooser. Adds three deps: `androidx.credentials:credentials`, `androidx.credentials:credentials-play-services-auth`, `com.google.android.libraries.identity.googleid:googleid`.

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleTokenProvider.kt`
- Modify: `android/SampleApp/gradle/libs.versions.toml`
- Modify: `android/SampleApp/app/build.gradle.kts`
- Modify: `scripts/generate-secrets.sh` (add `google.web.client.id`, `google.provider.id`)
- Modify: `.env.example` (add `GOOGLE_WEB_CLIENT_ID`)

- [ ] **Step 1: Add deps to libs.versions.toml**

Edit `android/SampleApp/gradle/libs.versions.toml`. Add to `[versions]`:

```toml
androidx-credentials = "1.5.0"
googleid = "1.1.1"
```

Add to `[libraries]`:

```toml
androidx-credentials = { group = "androidx.credentials", name = "credentials", version.ref = "androidx-credentials" }
androidx-credentials-play-services-auth = { group = "androidx.credentials", name = "credentials-play-services-auth", version.ref = "androidx-credentials" }
googleid = { group = "com.google.android.libraries.identity.googleid", name = "googleid", version.ref = "googleid" }
```

- [ ] **Step 2: Wire deps + BuildConfig fields in app/build.gradle.kts**

Edit `android/SampleApp/app/build.gradle.kts`. In `defaultConfig`:

```kotlin
buildConfigField("String", "ORY_SDK_URL", "\"${localProps.getProperty("ory.sdk.url", "")}\"")
buildConfigField("String", "ORY_PROJECT_API_KEY", "\"${localProps.getProperty("ory.project.api.key", "")}\"")
buildConfigField("String", "GOOGLE_WEB_CLIENT_ID", "\"${localProps.getProperty("google.web.client.id", "")}\"")
buildConfigField("String", "GOOGLE_PROVIDER_ID", "\"${localProps.getProperty("google.provider.id", "")}\"")
```

In `dependencies`:

```kotlin
implementation(libs.androidx.credentials)
implementation(libs.androidx.credentials.play.services.auth)
implementation(libs.googleid)
```

- [ ] **Step 3: Update generate-secrets.sh**

Edit `scripts/generate-secrets.sh`. Add to the `PROPS_OUT` heredoc:

```bash
google.web.client.id=${GOOGLE_WEB_CLIENT_ID:-}
google.provider.id=${GOOGLE_PROVIDER_ID:-}
```

The `local.properties` file should end up with these two lines added.

- [ ] **Step 4: Update .env.example**

Add after the existing Google block in `.env.example`:

```
# Web (server) OAuth client — used by Android Credential Manager as the
# audience for the id_token Google issues. NOT a redirect-flow web client;
# can have empty origins / redirect URIs.
GOOGLE_WEB_CLIENT_ID=
```

(`GOOGLE_PROVIDER_ID` is already documented from Plan D.)

- [ ] **Step 5: Write the GoogleTokenProvider interface + impl**

Create `android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleTokenProvider.kt`:

```kotlin
package com.ory.sample.flows

import android.content.Context
import androidx.credentials.CredentialManager
import androidx.credentials.GetCredentialRequest
import com.google.android.libraries.identity.googleid.GetGoogleIdOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import com.ory.sample.BuildConfig

/**
 * What we get back from a successful Google sign-in: the id_token JWT and
 * the nonce we asked Google to embed (so we submit the SAME value to
 * Kratos's `id_token_nonce`).
 */
data class GoogleIdToken(val jwt: String, val nonce: RawNonce)

/**
 * Production code paths use [CredentialManager]. Tests inject [StubGoogleTokenProvider]
 * so the system chooser dialog doesn't appear.
 */
fun interface GoogleTokenProvider {
    suspend fun requestIdToken(context: Context, nonce: RawNonce): GoogleIdToken
}

/**
 * Real provider. Calls Credential Manager's `getCredential` with a
 * [GetGoogleIdOption] passing `nonce.sha256Hex` — Google embeds this
 * verbatim into the JWT's `nonce` claim. The same value goes into
 * `id_token_nonce` on the Kratos submit (hence the single [RawNonce]
 * round-trip).
 */
class CredentialManagerTokenProvider(
    private val webClientId: String = BuildConfig.GOOGLE_WEB_CLIENT_ID
) : GoogleTokenProvider {
    override suspend fun requestIdToken(context: Context, nonce: RawNonce): GoogleIdToken {
        require(webClientId.isNotEmpty()) {
            "GOOGLE_WEB_CLIENT_ID missing — set it in .env and run scripts/generate-secrets.sh"
        }
        val option = GetGoogleIdOption.Builder()
            .setServerClientId(webClientId)
            .setNonce(nonce.sha256Hex)
            .setFilterByAuthorizedAccounts(false)
            .build()
        val request = GetCredentialRequest.Builder().addCredentialOption(option).build()
        val response = CredentialManager.create(context).getCredential(context, request)
        val cred = response.credential
        check(cred is androidx.credentials.CustomCredential
            && cred.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL) {
            "expected Google id_token credential, got ${cred::class.java.simpleName}"
        }
        val token = GoogleIdTokenCredential.createFrom(cred.data)
        return GoogleIdToken(jwt = token.idToken, nonce = nonce)
    }
}
```

- [ ] **Step 6: Regenerate secrets and build**

```bash
cd /Users/jeff.hickman/Code/scratchpad/kratos-native-apps-android-m2
./scripts/generate-secrets.sh
cd android/SampleApp && ./gradlew :app:assembleDebug
```
Expected: BUILD SUCCESSFUL — new deps resolve, GoogleTokenProvider compiles.

- [ ] **Step 7: Commit**

```bash
git add android/SampleApp/gradle/libs.versions.toml \
        android/SampleApp/app/build.gradle.kts \
        android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleTokenProvider.kt \
        scripts/generate-secrets.sh .env.example
git commit -m "feat(android): add GoogleTokenProvider + CredentialManager impl"
```

---

### Task 3: RecordingOryClient test helper

Mirrors Plan D's RecordingOryClient. Requires opening `OryClient` for subclassing.

**Files:**
- Modify: `android/SampleApp/app/src/main/java/com/ory/sample/flows/OryClient.kt` — change `class OryClient` to `open class OryClient` and `open` the `post` reified inline (this needs care — see step 1).
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/testSupport/RecordingOryClient.kt`

- [ ] **Step 1: Open OryClient for subclassing**

Kotlin's `inline reified` functions cannot be `open` (the type parameter is inlined into the call site). The current `OryClient.post<T>(path, body, sessionToken)` is `inline reified`. We can't override that directly. Two options:

**A. Override `sendString` instead** (the underlying suspend function `post` delegates to). `sendString` is already a regular suspend fun returning `String`. We can mark it `open` and have RecordingOryClient override it to capture the body and return queued JSON.

**B. Make a non-reified `postRaw(path, bodyJson, sessionToken): String` overridable.**

Going with A — minimal surface change.

Edit `android/SampleApp/app/src/main/java/com/ory/sample/flows/OryClient.kt`. Change line 24:

```kotlin
// Before:
class OryClient(

// After:
open class OryClient(
```

And change the `sendString` declaration (line 61):

```kotlin
// Before:
suspend fun sendString(

// After:
open suspend fun sendString(
```

The body stays unchanged. Verify the build still works:

```bash
cd /Users/jeff.hickman/Code/scratchpad/kratos-native-apps-android-m2/android/SampleApp
./gradlew :app:assembleDebug
```
Expected: BUILD SUCCESSFUL.

- [ ] **Step 2: Write the helper**

Create `android/SampleApp/app/src/androidTest/java/com/ory/sample/testSupport/RecordingOryClient.kt`:

```kotlin
package com.ory.sample.testSupport

import com.ory.sample.flows.OryClient
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import java.util.concurrent.ConcurrentLinkedDeque

/**
 * Captures the path + JSON body of the last `sendString(...)` call so wire-format
 * tests can assert without a real network round-trip. Returns whatever
 * fixture response the test pre-loads.
 */
class RecordingOryClient : OryClient(baseUrl = "https://recording.invalid") {
    private val queue = ConcurrentLinkedDeque<Result<String>>()

    @Volatile var lastPath: String? = null
        private set
    @Volatile var lastBodyJson: JsonObject? = null
        private set

    /** Preload a JSON-encoded success response for the next `post(...)`. */
    fun enqueueSuccess(json: String) { queue.addLast(Result.success(json)) }

    /** Preload an error for the next `post(...)`. */
    fun enqueueFailure(error: Throwable) { queue.addLast(Result.failure(error)) }

    override suspend fun sendString(
        method: String,
        path: String,
        bodyJson: String?,
        sessionToken: String?
    ): String {
        lastPath = path
        lastBodyJson = bodyJson?.let { Json.parseToJsonElement(it) as? JsonObject }
        val next = queue.pollFirst()
            ?: error("RecordingOryClient: no response queued for $method $path")
        return next.getOrThrow()
    }
}
```

- [ ] **Step 3: Commit**

```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/flows/OryClient.kt \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/testSupport/RecordingOryClient.kt
git commit -m "test(android): open OryClient for subclassing + add RecordingOryClient"
```

---

### Task 4: GoogleSignInClient + tests

The auth-layer client. Mirrors `LoginClient.submit` shape: a single `submitToLogin` returns a sealed `OIDCStepResult`; the registration variant takes optional `traits`.

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleSignInClient.kt`
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/GoogleSignInClientTests.kt`

- [ ] **Step 1: Write the failing tests**

Create `android/SampleApp/app/src/androidTest/java/com/ory/sample/GoogleSignInClientTests.kt`:

```kotlin
package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.ory.sample.flows.GoogleIdToken
import com.ory.sample.flows.GoogleSignInClient
import com.ory.sample.flows.GoogleTokenProvider
import com.ory.sample.flows.LoginClient
import com.ory.sample.flows.OIDCStepResult
import com.ory.sample.flows.OryClient
import com.ory.sample.flows.RawNonce
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.testSupport.RecordingOryClient
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

class StubGoogleTokenProvider(
    private val result: Result<GoogleIdToken>
) : GoogleTokenProvider {
    override suspend fun requestIdToken(context: android.content.Context, nonce: RawNonce): GoogleIdToken =
        result.getOrThrow()
}

@RunWith(AndroidJUnit4::class)
class GoogleSignInClientWireFormatTests {
    private val ctx get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Test fun submitToLogin_sendsCorrectBody() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueSuccess("""
            {"session_token":"stk-123","session":{"id":"sess-1","active":true,
              "identity":{"id":"id-1","traits":{"email":"x@y.com",
                "name":{"first":"X","last":"Y"}}}}}
        """.trimIndent())
        val client = GoogleSignInClient(
            client = recorder,
            tokenProvider = StubGoogleTokenProvider(
                Result.success(GoogleIdToken("JWT", RawNonce(raw = "RAW")))
            ),
            providerId = "google"
        )
        val result = client.submitToLogin(ctx, "FLOW")
        assertTrue("expected SignedIn, got $result", result is OIDCStepResult.SignedIn)
        result as OIDCStepResult.SignedIn
        assertEquals("stk-123", result.envelope.sessionToken)
        assertEquals("/self-service/login?flow=FLOW", recorder.lastPath)
        val body = recorder.lastBodyJson!!
        assertEquals("oidc", body["method"]!!.jsonPrimitive.content)
        assertEquals("google", body["provider"]!!.jsonPrimitive.content)
        assertEquals("JWT", body["id_token"]!!.jsonPrimitive.content)
        // Critical invariant: submitted nonce equals what Google saw, which is
        // RawNonce.sha256Hex (NOT the raw UUID).
        assertEquals(RawNonce(raw = "RAW").sha256Hex, body["id_token_nonce"]!!.jsonPrimitive.content)
    }

    @Test fun submitToLogin_continueFlowOn400() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueFailure(FlowError.Validation(
            com.ory.sample.flows.models.Flow(
                id = "abc-123", type = "api", state = "choose_method",
                ui = com.ory.sample.flows.models.UiContainer(
                    action = "x", method = "POST", nodes = emptyList(), messages = null
                )
            )
        ))
        val client = GoogleSignInClient(
            client = recorder,
            tokenProvider = StubGoogleTokenProvider(
                Result.success(GoogleIdToken("JWT", RawNonce(raw = "RAW")))
            ),
            providerId = "google"
        )
        val result = client.submitToLogin(ctx, "FLOW")
        assertTrue("expected ContinueFlow, got $result", result is OIDCStepResult.ContinueFlow)
    }

    @Test fun submitToRegistration_includesTraitsWhenProvided() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueSuccess("""
            {"session_token":"stk-2","session":{"id":"s2","active":true,
              "identity":{"id":"i2","traits":{"email":"a@b.com",
                "name":{"first":"A","last":"B"}}}}}
        """.trimIndent())
        val traits = IdentityTraits(
            email = "a@b.com",
            name = IdentityTraits.Name(first = "A", last = "B")
        )
        val client = GoogleSignInClient(
            client = recorder,
            tokenProvider = StubGoogleTokenProvider(
                Result.success(GoogleIdToken("JWT", RawNonce(raw = "RAW")))
            ),
            providerId = "google"
        )
        val result = client.submitToRegistration(ctx, "RFLOW", traits)
        assertTrue(result is OIDCStepResult.SignedIn)
        assertEquals("/self-service/registration?flow=RFLOW", recorder.lastPath)
        val body = recorder.lastBodyJson!!
        assertEquals("oidc", body["method"]!!.jsonPrimitive.content)
        val traitsJson = body["traits"]!!.jsonObject
        assertEquals("a@b.com", traitsJson["email"]!!.jsonPrimitive.content)
        val nameJson = traitsJson["name"]!!.jsonObject
        assertEquals("A", nameJson["first"]!!.jsonPrimitive.content)
        assertEquals("B", nameJson["last"]!!.jsonPrimitive.content)
    }
}

/**
 * Hits the real dev project. Asserts the wire format reaches Kratos by
 * posting a clearly-bogus id_token. Since the `google-fF5CRZOG` provider
 * is configured (from Plan D), Kratos will run JWT verification and
 * return 403 — mapped to FlowError.RequiresAal. Accept either rejection
 * path; both prove the body reached the OIDC strategy.
 */
@RunWith(AndroidJUnit4::class)
class GoogleSignInClientLiveTests {
    private val ctx get() = InstrumentationRegistry.getInstrumentation().targetContext

    @Test fun submitToLogin_withBogusToken_isRejectedByKratos() = runBlocking {
        val login = LoginClient()
        val flow = login.initLoginFlow()
        val client = GoogleSignInClient(
            client = OryClient.shared,
            tokenProvider = StubGoogleTokenProvider(
                Result.success(GoogleIdToken("bogus.jwt.value", RawNonce.generate()))
            )
        )
        try {
            val result = client.submitToLogin(ctx, flow.id)
            // 400 unknown-provider path:
            assertTrue("expected ContinueFlow or thrown error, got $result",
                result is OIDCStepResult.ContinueFlow)
            result as OIDCStepResult.ContinueFlow
            assertEquals(flow.id, result.flow.id)
        } catch (e: FlowError.RequiresAal) {
            // 403 token-verification path (provider configured, JWT unverifiable):
            assertTrue("expected token-verification rejection, got: ${e.body}",
                e.body.contains("id_token") || e.body.contains("verify") || e.body.contains("oidc"))
        } catch (e: FlowError.Validation) {
            assertEquals(flow.id, e.flow.id)
        }
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
./gradlew :app:connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.GoogleSignInClientWireFormatTests
```
Expected: FAIL — `GoogleSignInClient`, `OIDCStepResult` unresolved.

- [ ] **Step 3: Write the implementation**

Create `android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleSignInClient.kt`:

```kotlin
package com.ory.sample.flows

import android.content.Context
import com.ory.sample.BuildConfig
import com.ory.sample.flows.models.Flow
import com.ory.sample.flows.models.FlowError
import com.ory.sample.flows.models.IdentityTraits
import com.ory.sample.flows.models.SessionTokenEnvelope
import kotlinx.serialization.Serializable

/**
 * Result of an OIDC submit step. Mirrors [LoginStepResult]: success returns
 * a session token; the flow may continue (e.g. Kratos requires additional
 * traits the id_token didn't include).
 */
sealed class OIDCStepResult {
    data class SignedIn(val envelope: SessionTokenEnvelope) : OIDCStepResult()
    data class ContinueFlow(val flow: Flow) : OIDCStepResult()
}

class GoogleSignInClient(
    private val client: OryClient = OryClient.shared,
    private val tokenProvider: GoogleTokenProvider = CredentialManagerTokenProvider(),
    private val providerId: String = defaultProviderId
) {
    /**
     * Submit a Google id_token to a login flow. The Activity context is
     * required for Credential Manager's chooser dialog.
     */
    suspend fun submitToLogin(context: Context, flowId: String): OIDCStepResult {
        // Body shape matches kratos-oss UpdateLoginFlowWithOidcMethod.
        @Serializable
        data class Body(
            val method: String = "oidc",
            val provider: String,
            val id_token: String,
            // Submit the SHA-256 hex — the EXACT value Google embedded into
            // the JWT's `nonce` claim. Kratos compares byte-for-byte.
            val id_token_nonce: String
        )
        val nonce = RawNonce.generate()
        val token = tokenProvider.requestIdToken(context, nonce)
        return try {
            val envelope: SessionTokenEnvelope = client.post(
                "/self-service/login?flow=$flowId",
                body = Body(provider = providerId, id_token = token.jwt, id_token_nonce = token.nonce.sha256Hex)
            )
            OIDCStepResult.SignedIn(envelope)
        } catch (e: FlowError.Validation) {
            OIDCStepResult.ContinueFlow(e.flow)
        }
    }

    /**
     * Submit a Google id_token to a registration flow. [traits] is sent only
     * when present — used on the recovery path after Kratos has told us a
     * trait the id_token didn't satisfy is required.
     */
    suspend fun submitToRegistration(context: Context, flowId: String, traits: IdentityTraits?): OIDCStepResult {
        @Serializable
        data class Body(
            val method: String = "oidc",
            val provider: String,
            val id_token: String,
            val id_token_nonce: String,
            val traits: IdentityTraits? = null
        )
        val nonce = RawNonce.generate()
        val token = tokenProvider.requestIdToken(context, nonce)
        return try {
            val envelope: SessionTokenEnvelope = client.post(
                "/self-service/registration?flow=$flowId",
                body = Body(provider = providerId, id_token = token.jwt,
                            id_token_nonce = token.nonce.sha256Hex, traits = traits)
            )
            OIDCStepResult.SignedIn(envelope)
        } catch (e: FlowError.Validation) {
            OIDCStepResult.ContinueFlow(e.flow)
        }
    }

    companion object {
        /**
         * Reads `BuildConfig.GOOGLE_PROVIDER_ID` (set in `.env` as `GOOGLE_PROVIDER_ID`).
         * Falls back to `"google"` when empty — Ory Console auto-suffixes
         * provider IDs (e.g. `google-fF5CRZOG`), so deployments where the
         * user couldn't override that need to set it explicitly.
         */
        val defaultProviderId: String
            get() = if (BuildConfig.GOOGLE_PROVIDER_ID.isEmpty()) "google" else BuildConfig.GOOGLE_PROVIDER_ID
    }
}
```

- [ ] **Step 4: Run wire-format tests**

```bash
./gradlew :app:connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.GoogleSignInClientWireFormatTests
```
Expected: PASS — three wire-format tests green.

- [ ] **Step 5: Run live test**

```bash
./gradlew :app:connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.GoogleSignInClientLiveTests
```
Expected: PASS — bogus token rejected by Kratos via either path.

- [ ] **Step 6: Commit**

```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleSignInClient.kt \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/GoogleSignInClientTests.kt
git commit -m "feat(android): add GoogleSignInClient + wire-format tests"
```

---

### Task 5: SettingsClient OIDC link/unlink + wire-format tests

Adds link/unlink to `SettingsClient`. Same pattern as Plan D iOS.

**Files:**
- Modify: `android/SampleApp/app/src/main/java/com/ory/sample/flows/SettingsClient.kt`
- Create: `android/SampleApp/app/src/androidTest/java/com/ory/sample/SettingsClientOIDCTests.kt`

- [ ] **Step 1: Write the failing tests**

Create `android/SampleApp/app/src/androidTest/java/com/ory/sample/SettingsClientOIDCTests.kt`:

```kotlin
package com.ory.sample

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.ory.sample.flows.RawNonce
import com.ory.sample.flows.SettingsClient
import com.ory.sample.testSupport.RecordingOryClient
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class SettingsClientOIDCWireFormatTests {

    @Test fun submitOIDCLink_sendsCorrectBody() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueSuccess(MISSING_TRAITS_FIXTURE)
        val client = SettingsClient(client = recorder)
        client.submitOIDCLink(
            flowId = "SFLOW", provider = "google",
            idToken = "JWT", nonce = RawNonce(raw = "RAW"),
            sessionToken = "STK"
        )
        assertEquals("/self-service/settings?flow=SFLOW", recorder.lastPath)
        val body = recorder.lastBodyJson!!
        assertEquals("oidc", body["method"]!!.jsonPrimitive.content)
        assertEquals("google", body["link"]!!.jsonPrimitive.content)
        assertEquals("JWT", body["id_token"]!!.jsonPrimitive.content)
        assertEquals(RawNonce(raw = "RAW").sha256Hex,
            body["id_token_nonce"]!!.jsonPrimitive.content)
    }

    @Test fun submitOIDCUnlink_sendsCorrectBody() = runBlocking {
        val recorder = RecordingOryClient()
        recorder.enqueueSuccess(MISSING_TRAITS_FIXTURE)
        val client = SettingsClient(client = recorder)
        client.submitOIDCUnlink(flowId = "SFLOW", provider = "google", sessionToken = "STK")
        val body = recorder.lastBodyJson!!
        assertEquals("oidc", body["method"]!!.jsonPrimitive.content)
        assertEquals("google", body["unlink"]!!.jsonPrimitive.content)
        assertNull(body["id_token"])
    }

    private val MISSING_TRAITS_FIXTURE = """
        {"id":"abc-123","type":"api","ui":{"action":"x","method":"POST","nodes":[],"messages":null}}
    """.trimIndent()
}
```

- [ ] **Step 2: Run tests to verify they fail**

```bash
./gradlew :app:connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.SettingsClientOIDCWireFormatTests
```
Expected: FAIL — `submitOIDCLink` / `submitOIDCUnlink` unresolved.

- [ ] **Step 3: Add to SettingsClient**

Append to `android/SampleApp/app/src/main/java/com/ory/sample/flows/SettingsClient.kt` (above the closing brace of the class, OR in an extension block — match the style already used):

```kotlin
    /**
     * POST /self-service/settings?flow=<id> with method=oidc + link.
     * Caller passes a fresh id_token + the same nonce Google saw.
     */
    suspend fun submitOIDCLink(
        flowId: String, provider: String,
        idToken: String, nonce: RawNonce,
        sessionToken: String
    ): Flow {
        @Serializable
        data class Body(
            val method: String = "oidc",
            val link: String,
            val id_token: String,
            val id_token_nonce: String
        )
        return client.post(
            "/self-service/settings?flow=$flowId",
            body = Body(link = provider, id_token = idToken, id_token_nonce = nonce.sha256Hex),
            sessionToken = sessionToken
        )
    }

    /**
     * POST /self-service/settings?flow=<id> with method=oidc + unlink.
     * No token needed: Kratos only needs to know which provider to detach.
     */
    suspend fun submitOIDCUnlink(
        flowId: String, provider: String, sessionToken: String
    ): Flow {
        @Serializable
        data class Body(
            val method: String = "oidc",
            val unlink: String
        )
        return client.post(
            "/self-service/settings?flow=$flowId",
            body = Body(unlink = provider),
            sessionToken = sessionToken
        )
    }
```

Also add the `RawNonce` import at the top.

- [ ] **Step 4: Run tests to verify they pass**

```bash
./gradlew :app:connectedDebugAndroidTest \
  -Pandroid.testInstrumentationRunnerArguments.class=com.ory.sample.SettingsClientOIDCWireFormatTests
```
Expected: PASS — both tests green.

- [ ] **Step 5: Commit**

```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/flows/SettingsClient.kt \
        android/SampleApp/app/src/androidTest/java/com/ory/sample/SettingsClientOIDCTests.kt
git commit -m "feat(android): add SettingsClient OIDC link/unlink"
```

---

### Task 6: GoogleSignInButton (Compose) + Login/Register integration

A small Composable that owns the "Continue with Google" UX and the post-sign-in flow continuation. Reusable across login + register.

**Files:**
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/screens/GoogleSignInButton.kt`
- Modify: `android/SampleApp/app/src/main/java/com/ory/sample/screens/LoginScreen.kt`
- Modify: `android/SampleApp/app/src/main/java/com/ory/sample/screens/RegisterScreen.kt`

- [ ] **Step 1: Write GoogleSignInButton.kt**

```kotlin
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
```

- [ ] **Step 2: Wire into LoginScreen**

Edit `android/SampleApp/app/src/main/java/com/ory/sample/screens/LoginScreen.kt`. Find the `currentFlow != null ->` branch and replace its body to render the Google button above the renderer:

```kotlin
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
```

- [ ] **Step 3: Wire into RegisterScreen**

Edit `android/SampleApp/app/src/main/java/com/ory/sample/screens/RegisterScreen.kt`. Same pattern: read the existing `flow != null ->` branch and prepend the Google button. Preserve whatever `groups` / `submitLabels` the existing renderer call uses; just wrap in a `Column` with `GoogleSignInButton(mode = GoogleSignInMode.Register(currentFlow.id), ...)` above.

- [ ] **Step 4: Build**

```bash
cd /Users/jeff.hickman/Code/scratchpad/kratos-native-apps-android-m2/android/SampleApp
./gradlew :app:assembleDebug
```
Expected: BUILD SUCCESSFUL.

- [ ] **Step 5: Run unit + instrumented tests to confirm no regression**

```bash
./gradlew :app:testDebugUnitTest
./gradlew :app:connectedDebugAndroidTest
```
Expected: all existing tests still pass + the wire-format tests from Tasks 4-5.

- [ ] **Step 6: Commit**

```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/screens/GoogleSignInButton.kt \
        android/SampleApp/app/src/main/java/com/ory/sample/screens/LoginScreen.kt \
        android/SampleApp/app/src/main/java/com/ory/sample/screens/RegisterScreen.kt
git commit -m "feat(android): wire Google sign-in into login + register screens"
```

---

### Task 7: Settings link/unlink UI

Adds the affordance into `SettingsScreen`. Reuses `CredentialManagerTokenProvider` directly to obtain a fresh id_token before submitting to settings.

**Files:**
- Modify: `android/SampleApp/app/src/main/java/com/ory/sample/screens/SettingsScreen.kt`

- [ ] **Step 1: Read the existing SettingsScreen**

Look at the current shape — particularly:
- where the existing `UiNodeRenderer` is rendered
- the `state` / session-token property names
- whether there's an AAL re-auth section to preserve

- [ ] **Step 2: Add link/unlink section above the renderer**

Replace the existing `UiNodeRenderer` call site with a `Column` that has the linking section above:

```kotlin
Column(
    modifier = Modifier.padding(16.dp),
    verticalArrangement = Arrangement.spacedBy(12.dp)
) {
    Text("Connected accounts", style = MaterialTheme.typography.titleMedium)
    OutlinedButton(
        onClick = { scope.launch { toggleGoogle(ctx, currentFlow.id) } },
        modifier = Modifier.testTag(if (linked) "unlinkGoogle" else "linkGoogle")
    ) {
        Text(if (linked) "Unlink Google" else "Link Google")
    }
    oidcMessage?.let { Text(it, style = MaterialTheme.typography.bodySmall) }

    HorizontalDivider()

    UiNodeRenderer(
        ui = currentFlow.ui,
        groups = setOf(UiNodeGroup.PROFILE, UiNodeGroup.PASSWORD, UiNodeGroup.DEFAULT),
        submitLabels = mapOf(
            UiNodeGroup.PROFILE to "Save profile",
            UiNodeGroup.PASSWORD to "Change password"
        )
    ) { payload -> /* existing submit logic */ }
}
```

- [ ] **Step 3: Add the linked state + toggleGoogle helper**

Inside `SettingsScreen`:

```kotlin
var oidcMessage by remember { mutableStateOf<String?>(null) }

val linked: Boolean = run {
    val f = flow ?: return@run false
    val providerId = GoogleSignInClient.defaultProviderId
    f.ui.nodes.any { node ->
        if (node.group != UiNodeGroup.OIDC) return@any false
        val attrs = node.attributes as? UiNodeAttributes.Input ?: return@any false
        attrs.name == "unlink" && attrs.value?.stringValue == providerId
    }
}

suspend fun toggleGoogle(ctx: Context, flowId: String) {
    val token = state.sessionStore.load() ?: return
    val settings = SettingsClient()
    val providerId = GoogleSignInClient.defaultProviderId
    try {
        if (linked) {
            val updated = settings.submitOIDCUnlink(
                flowId = flowId, provider = providerId, sessionToken = token
            )
            flow = updated
            oidcMessage = "Google unlinked."
        } else {
            val nonce = RawNonce.generate()
            val token2 = CredentialManagerTokenProvider().requestIdToken(ctx, nonce)
            val updated = settings.submitOIDCLink(
                flowId = flowId, provider = providerId,
                idToken = token2.jwt, nonce = token2.nonce,
                sessionToken = token
            )
            flow = updated
            oidcMessage = "Google linked."
        }
    } catch (t: Throwable) {
        oidcMessage = "Failed: $t"
    }
}
```

(Adapt `state.sessionStore.load()` to whatever the existing `AppState` exposes — it might be `state.sessionToken` or similar. Read the existing `SettingsScreen` first.)

- [ ] **Step 4: Build + manual verify**

```bash
./gradlew :app:assembleDebug
```
Expected: BUILD SUCCESSFUL.

Install on emulator/device via Android Studio. Sign in with a password account, open Settings, verify "Link Google" appears.

- [ ] **Step 5: Commit**

```bash
git add android/SampleApp/app/src/main/java/com/ory/sample/screens/SettingsScreen.kt
git commit -m "feat(android): add Google link/unlink to SettingsScreen"
```

---

### Task 8: Bootstrap-script note + .env.example for Web client

Documents the dual-OAuth-client setup that's specific to Android. The `bootstrap-dev-project.sh google` subcommand still applies (it patches the `google` provider with iOS client_id from Plan D); Android piggy-backs by adding `additional_id_token_audiences`, which we leave as a manual Console step.

**Files:**
- Modify: `scripts/setup-google-provider.md` — add an Android section.

- [ ] **Step 1: Add an "Android additions" section to setup-google-provider.md**

Append to the file:

```markdown
## Android (Plan E) — additions

Android Credential Manager issues id_tokens with `aud = <Web client ID>` (NOT the Android client ID). The Android OAuth client (package + SHA-1) only authorizes the app to call Play services; it doesn't appear as a JWT audience.

So the Android setup adds two things to the existing iOS-flavored setup:

### 1. Android OAuth client in GCP

1. Console → Credentials → Create credentials → OAuth client ID → **Android**
2. Package: `com.ory.sample`
3. SHA-1: from your debug keystore:
   ```bash
   keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android | grep SHA1
   ```
4. Save.

### 2. Web OAuth client in GCP

1. Console → Credentials → Create credentials → OAuth client ID → **Web application**
2. Name: `Kratos native sample (Web — for Android)`
3. Authorized origins / redirect URIs: leave empty
4. Save. Copy the **Client ID** (looks like `<digits>-<hash>.apps.googleusercontent.com`).

### 3. Add Web client ID to the Ory provider's audiences

1. Open https://console.ory.sh/projects/be991127-3dc3-4fcf-a097-9d755dc9da42/social-signin
2. Click into the existing `google-fF5CRZOG` provider
3. **Additional id_token audiences** → add the Web client ID from step 2
4. Save.

### 4. Update `.env`

```
GOOGLE_WEB_CLIENT_ID=<digits>-<hash>.apps.googleusercontent.com
```

Then `./scripts/generate-secrets.sh` so `local.properties` picks it up.
```

- [ ] **Step 2: Commit**

```bash
git add scripts/setup-google-provider.md
git commit -m "docs(scripts): add Android-specific Google setup steps"
```

---

### Task 9: Manual test checklist — Android scenarios

Reuse Plan D's `docs/native/social-google-manual-test.md` and add an Android-specific section.

**Files:**
- Modify: `docs/native/social-google-manual-test.md`

- [ ] **Step 1: Append Android section**

Append to `docs/native/social-google-manual-test.md`:

```markdown
---

## Android (Plan E) — same scenarios

Prerequisites:
- All of the iOS prerequisites above PLUS:
- Android OAuth client + Web OAuth client both created in GCP (see `scripts/setup-google-provider.md` Android section)
- `.env` has `GOOGLE_WEB_CLIENT_ID`
- `./scripts/generate-secrets.sh` has run, populating `local.properties`
- Emulator (API 28+) or physical device with Google Play services installed
- A Google account on the device that is NOT in the Ory project's identities

### A1. Fresh signup (Android)

1. From Android Studio, run the app on emulator/device.
2. On the Sign in screen, tap **Continue with Google**.
3. Pick the test account in the system chooser.
4. Expect: signed-in home screen with email + first/last name.

**Verify in Ory Console:** identity has `traits.email`, `traits.name.first`, `traits.name.last` populated by the Jsonnet mapper.

### A2. Sign-out + sign-in (existing)

Same as iOS scenario 2.

### A3. Password account → link Google

1. Register a password identity via the Sign-up screen.
2. Sign in. Open Settings.
3. Tap **Link Google**. Pick the test account. Expect: "Google linked."
4. Sign out. Tap **Continue with Google**. Pick the same account. Expect: signed in as the original password identity.

### A4. Unlink Google

Same as iOS scenario 5.

### A5. Wrong audience trap (negative)

Temporarily change `GOOGLE_WEB_CLIENT_ID` in `.env` to something invalid, regenerate secrets, reinstall the app, and tap **Continue with Google**. Expect: a Kratos rejection (audience mismatch). Restore the correct value afterwards.
```

- [ ] **Step 2: Commit**

```bash
git add docs/native/social-google-manual-test.md
git commit -m "docs(native): add Android manual test scenarios"
```

---

### Task 10: MDX — fill in Android tab on social-google.mdx

**Files:**
- Modify: `docs/native/social-google.mdx`

- [ ] **Step 1: Read the existing social-google.mdx**

Find the current `<TabItem value="android" label="Kotlin (Android)">` block — it currently says "The Android equivalent is covered in Plan E (forthcoming)." Replace its body.

- [ ] **Step 2: Replace the Android tab body in the "Sign in flow" section**

```mdx
<TabItem value="android" label="Kotlin (Android)">

The auth-layer client wraps Credential Manager behind a stub-able interface
so unit tests don't drive the system chooser:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleTokenProvider.kt"
/>

The nonce uses the same single-value design as iOS — Google sees the SHA-256
hex; Kratos's `id_token_nonce` field receives the same value:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/flows/Nonce.kt"
/>

The `GoogleSignInClient` puts it together. `submitToLogin` returns either
a session (existing user with linked Google) or a continuation flow
(missing-trait recovery on first signup):

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/flows/GoogleSignInClient.kt"
/>

The "Continue with Google" Compose button view:

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/screens/GoogleSignInButton.kt"
/>

Drop it above the password / identifier-first DSL on both your login and
registration screens. Note that Android's audience differs from iOS — the
JWT Google issues has `aud = <Web client ID>`, so the Web client ID must
be in the Ory provider's `client_id` or `additional_id_token_audiences`.

</TabItem>
```

- [ ] **Step 3: Update the Account linking section's Android tab**

In the "Account linking" section, add an Android tab if not already present:

```mdx
<TabItem value="android" label="Kotlin (Android)">

<CodeFromRemote
  url="https://github.com/ory/kratos-native-apps/blob/main/android/SampleApp/app/src/main/java/com/ory/sample/flows/SettingsClient.kt"
/>

</TabItem>
```

- [ ] **Step 4: Add an Android-specific trap to "Common traps"**

Append a fifth trap to the existing list:

```mdx
5. **Android audience confusion.** Credential Manager's
   `GetGoogleIdOption.setServerClientId()` takes the **Web** OAuth client
   ID — not the Android one. Google issues the JWT with that as `aud`.
   The Android OAuth client (package + SHA-1) only authorizes the app to
   call Play services; it never appears as a JWT audience. Add the Web
   client ID to the provider's `additional_id_token_audiences` (or use it
   as the `client_id` if you only run on Android).
```

- [ ] **Step 5: Update kotlin-android.mdx Next-steps**

Edit `docs/getting-started/kotlin-android.mdx` and add to the Next-steps list:

```mdx
- [Sign in with Google](../native/social-google.mdx) — native id_token submit + Jsonnet mapping + account linking.
```

- [ ] **Step 6: Commit**

```bash
git add docs/native/social-google.mdx docs/getting-started/kotlin-android.mdx
git commit -m "docs(native): fill in Android tab on social-google.mdx"
```

---

### Task 11: CI workflow update

Adds `GOOGLE_WEB_CLIENT_ID` and `GOOGLE_PROVIDER_ID` to the Android instrumented-test job env.

**Files:**
- Modify: `.github/workflows/android.yml`

- [ ] **Step 1: Read the existing workflow**

```bash
cat .github/workflows/android.yml
```

Identify the instrumented-test job's `env:` block.

- [ ] **Step 2: Add GOOGLE_WEB_CLIENT_ID and GOOGLE_PROVIDER_ID**

Add to the `env:` block of the instrumented job:

```yaml
GOOGLE_WEB_CLIENT_ID: ${{ secrets.GOOGLE_WEB_CLIENT_ID }}
GOOGLE_PROVIDER_ID: ${{ secrets.GOOGLE_PROVIDER_ID }}
```

And to the `Write .env` heredoc step:

```yaml
GOOGLE_WEB_CLIENT_ID=${GOOGLE_WEB_CLIENT_ID}
GOOGLE_PROVIDER_ID=${GOOGLE_PROVIDER_ID}
```

- [ ] **Step 3: Add secrets to the GitHub repo (one-time)**

The engineer running CI does this once:

```bash
gh secret set GOOGLE_WEB_CLIENT_ID
gh secret set GOOGLE_PROVIDER_ID
```

- [ ] **Step 4: Commit**

```bash
git add .github/workflows/android.yml
git commit -m "ci(android): wire GoogleSignIn deps + Google OAuth secrets"
```

---

## Self-review notes

**Spec coverage check:**
- ✅ Same six-step OIDC sequence as iOS (init → nonce → SDK → submit → branch → persist) — Tasks 1, 2, 4, 6.
- ✅ `GoogleSignInClient` mirrors iOS shape — Task 4.
- ✅ Reuses Jsonnet mapper from Plan D (already on main); audience extension via Console step — Task 8.
- ✅ Account linking from Settings — Tasks 5, 7.
- ✅ All four CLAUDE.md traps from iOS plus an Android-specific audience trap — Task 10.
- ✅ Manual test checklist — Task 9.
- ✅ CI wired — Task 11.

**Deliberately not in scope:**
- Apple sign-in on Android (web-redirect only) — Plan G.
- Verification + recovery — Plan H/I.
- MFA — Plan J/K.

**Risks called out:**
- The Credential Manager API (`androidx.credentials:credentials:1.5.0`) is currently the recommended path; older samples may show `GoogleSignIn` (deprecated). If the API surface has changed by the time this plan is executed, check https://developer.android.com/identity/sign-in/credential-manager-siwg.
- Live test depends on the `google-fF5CRZOG` provider already being configured (from Plan D) AND the Web client ID being added to its `additional_id_token_audiences`. If the test fails with "audience mismatch", re-check Task 8 step 3.
- Compose Material3 `HorizontalDivider` requires `material3` ≥ 1.2.x; Compose BOM 2026.03.00 is fine.

**Type-consistency check:**
- `RawNonce` (Task 1) → used by `GoogleTokenProvider` (Task 2), `GoogleSignInClient` (Task 4), `SettingsClient.submitOIDCLink` (Task 5), `SettingsScreen.toggleGoogle` (Task 7). All call `.sha256Hex` consistently.
- `OIDCStepResult` (Task 4) → used by `GoogleSignInButton` (Task 6). No competing return types.
- `GoogleIdToken.jwt` / `.nonce` field names consistent across Tasks 2, 4, 7.
- `GoogleSignInClient.defaultProviderId` is the public API for resolving the provider id; SettingsScreen uses it via `GoogleSignInClient.defaultProviderId`.
- `OryClient` is `open` (Task 3); `RecordingOryClient` extends it via the `open suspend fun sendString` override.
