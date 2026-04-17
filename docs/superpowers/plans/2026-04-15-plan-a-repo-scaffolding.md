# Plan A: Repo Scaffolding Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Land the empty repo scaffolding — git init, gitignore, env handling, bootstrap script, empty iOS + Android projects with pinned Ory SDKs, secret generation hooks, and CI skeletons — so that Plans B and C (iOS and Android milestone 1) have a working foundation to add flows into.

**Architecture:** XcodeGen-driven iOS project (text-based `project.yml` so the project can be regenerated), standard Gradle Android project. Bash scripts for env/bootstrap/secrets. GitHub Actions workflows that build each platform. No application logic in this plan — just the skeleton.

**Tech Stack:** Bash, Ory CLI, XcodeGen, Swift Package Manager, Gradle (Kotlin DSL), GitHub Actions, Renovate.

**Spec:** `docs/superpowers/specs/2026-04-14-kratos-native-samples-roadmap-design.md`

---

## File Structure

Files this plan creates:

- `.gitignore`, `.env.example`, `.gitattributes`
- `scripts/bootstrap-dev-project.sh`, `scripts/generate-secrets.sh`, `scripts/check-no-secrets.sh`
- `scripts/identity-schema.json`
- `scripts/tests/generate-secrets.bats` (bats-core unit tests for generate-secrets)
- `ios/SampleApp/project.yml` (XcodeGen) — generates `SampleApp.xcodeproj`
- `ios/SampleApp/SampleApp/App.swift` (placeholder — single empty SwiftUI view)
- `ios/SampleApp/SampleApp/Info.plist`
- `ios/SampleApp/Package.resolved` (committed; pins Ory Swift SDK exact)
- `android/SampleApp/settings.gradle.kts`, `build.gradle.kts`
- `android/SampleApp/app/build.gradle.kts`
- `android/SampleApp/app/src/main/AndroidManifest.xml`
- `android/SampleApp/app/src/main/java/com/ory/sample/MainActivity.kt` (placeholder)
- `android/SampleApp/local.properties.example`
- `android/SampleApp/gradle/libs.versions.toml` (version catalog with exact SDK pin)
- `.github/workflows/ios.yml`, `android.yml`, `docs.yml`
- `.github/renovate.json`

---

### Task 1: Initialize git repo and add gitignore

**Files:**
- Create: `.gitignore`, `.gitattributes`, `.env.example`

- [ ] **Step 1: Initialize git**

```bash
cd /Users/jeff.hickman/Code/scratchpad/kratos-native-apps
git init
git branch -m main
```

- [ ] **Step 2: Write `.gitignore`**

Create `.gitignore`:

```
# Env / secrets
.env
.env.local
ios/SampleApp/SampleApp/Secrets.swift.generated
android/SampleApp/local.properties
android/SampleApp/app/src/main/res/values/secrets.xml

# macOS
.DS_Store

# Xcode
*.xcuserstate
xcuserdata/
ios/SampleApp/SampleApp.xcodeproj/
ios/SampleApp/SampleApp.xcworkspace/
ios/SampleApp/.swiftpm/
ios/SampleApp/DerivedData/

# Android / Gradle
android/SampleApp/.gradle/
android/SampleApp/build/
android/SampleApp/app/build/
android/SampleApp/.idea/
android/SampleApp/local.properties

# Logs
logs/
```

Note: `SampleApp.xcodeproj` is gitignored because XcodeGen regenerates it from `project.yml`.

- [ ] **Step 3: Write `.gitattributes`**

Create `.gitattributes`:

```
* text=auto eol=lf
*.sh text eol=lf
*.swift text eol=lf
*.kt text eol=lf
```

- [ ] **Step 4: Write `.env.example`**

Create `.env.example`:

```
# Ory Network dev project
ORY_SDK_URL=https://example.projects.oryapis.com
ORY_PROJECT_ID=
ORY_WORKSPACE_API_KEY=

# Google native social sign-in (milestone 2)
GOOGLE_IOS_CLIENT_ID=
GOOGLE_ANDROID_CLIENT_ID=
GOOGLE_OAUTH_CLIENT_SECRET=

# Apple native social sign-in (milestone 3)
APPLE_CLIENT_ID=
APPLE_TEAM_ID=
```

- [ ] **Step 5: Commit**

```bash
git add .gitignore .gitattributes .env.example CLAUDE.md README.md docs/
git commit -m "chore: initialize repo scaffolding"
```

---

### Task 2: Identity schema JSON

**Files:**
- Create: `scripts/identity-schema.json`

- [ ] **Step 1: Write identity schema**

Create `scripts/identity-schema.json`:

```json
{
  "$id": "https://schemas.ory.sh/presets/kratos/identity.email-name.schema.json",
  "$schema": "http://json-schema.org/draft-07/schema#",
  "title": "Person",
  "type": "object",
  "properties": {
    "traits": {
      "type": "object",
      "properties": {
        "email": {
          "type": "string",
          "format": "email",
          "title": "E-Mail",
          "minLength": 3,
          "ory.sh/kratos": {
            "credentials": {
              "password": { "identifier": true },
              "code": { "identifier": true, "via": "email" }
            },
            "verification": { "via": "email" },
            "recovery": { "via": "email" }
          }
        },
        "first_name": { "type": "string", "title": "First name" },
        "last_name":  { "type": "string", "title": "Last name" }
      },
      "required": ["email"],
      "additionalProperties": false
    }
  }
}
```

- [ ] **Step 2: Commit**

```bash
git add scripts/identity-schema.json
git commit -m "chore: add identity schema (email + first/last name)"
```

---

### Task 3: `generate-secrets.sh` (inline verification, no bats)

**Files:**
- Create: `scripts/generate-secrets.sh`
- No test framework dependency. Verification is inline via a tmp-dir smoke run.

- [ ] **Step 1: Confirm bats-core installed**

```bash
bats --version
```

Expected: prints version (e.g., `Bats 1.11.0`). If missing: `brew install bats-core`.

- [ ] **Step 2: Write failing test**

Create `scripts/tests/generate-secrets.bats`:

```bash
#!/usr/bin/env bats

setup() {
  TMPDIR_TEST="$(mktemp -d)"
  export REPO_ROOT="$TMPDIR_TEST"
  mkdir -p "$REPO_ROOT/ios/SampleApp/SampleApp"
  mkdir -p "$REPO_ROOT/android/SampleApp"
  cat > "$REPO_ROOT/.env" <<EOF
ORY_SDK_URL=https://test.projects.oryapis.com
GOOGLE_IOS_CLIENT_ID=ios-id.apps.googleusercontent.com
GOOGLE_ANDROID_CLIENT_ID=android-id.apps.googleusercontent.com
APPLE_CLIENT_ID=com.example.app
EOF
}

teardown() { rm -rf "$TMPDIR_TEST"; }

@test "generates Secrets.swift with constants from .env" {
  run "$BATS_TEST_DIRNAME/../generate-secrets.sh"
  [ "$status" -eq 0 ]
  swift_file="$REPO_ROOT/ios/SampleApp/SampleApp/Secrets.swift.generated"
  [ -f "$swift_file" ]
  grep -q 'static let orySdkUrl = "https://test.projects.oryapis.com"' "$swift_file"
  grep -q 'static let googleIosClientId = "ios-id.apps.googleusercontent.com"' "$swift_file"
}

@test "generates local.properties with matching values" {
  run "$BATS_TEST_DIRNAME/../generate-secrets.sh"
  [ "$status" -eq 0 ]
  props="$REPO_ROOT/android/SampleApp/local.properties"
  [ -f "$props" ]
  grep -q '^ory.sdk.url=https://test.projects.oryapis.com$' "$props"
  grep -q '^google.android.client.id=android-id.apps.googleusercontent.com$' "$props"
}

@test "fails clearly if .env is missing" {
  rm "$REPO_ROOT/.env"
  run "$BATS_TEST_DIRNAME/../generate-secrets.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *".env not found"* ]]
}
```

- [ ] **Step 3: Run tests, expect failure**

```bash
bats scripts/tests/generate-secrets.bats
```

Expected: all 3 fail (`generate-secrets.sh: No such file or directory`).

- [ ] **Step 4: Write `scripts/generate-secrets.sh`**

Create `scripts/generate-secrets.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="${REPO_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
ENV_FILE="$REPO_ROOT/.env"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "error: .env not found at $ENV_FILE" >&2
  echo "       cp .env.example .env  and fill it in" >&2
  exit 1
fi

# shellcheck disable=SC1090
set -a; . "$ENV_FILE"; set +a

SWIFT_OUT="$REPO_ROOT/ios/SampleApp/SampleApp/Secrets.swift.generated"
mkdir -p "$(dirname "$SWIFT_OUT")"
cat > "$SWIFT_OUT" <<EOF
// Auto-generated by scripts/generate-secrets.sh — do not edit.
import Foundation

enum Secrets {
    static let orySdkUrl = "${ORY_SDK_URL:-}"
    static let googleIosClientId = "${GOOGLE_IOS_CLIENT_ID:-}"
    static let appleClientId = "${APPLE_CLIENT_ID:-}"
}
EOF

PROPS_OUT="$REPO_ROOT/android/SampleApp/local.properties"
mkdir -p "$(dirname "$PROPS_OUT")"
cat > "$PROPS_OUT" <<EOF
# Auto-generated by scripts/generate-secrets.sh — do not edit.
ory.sdk.url=${ORY_SDK_URL:-}
google.android.client.id=${GOOGLE_ANDROID_CLIENT_ID:-}
apple.client.id=${APPLE_CLIENT_ID:-}
EOF

echo "wrote $SWIFT_OUT"
echo "wrote $PROPS_OUT"
```

```bash
chmod +x scripts/generate-secrets.sh
```

- [ ] **Step 5: Run tests, expect pass**

```bash
bats scripts/tests/generate-secrets.bats
```

Expected: 3 passing.

- [ ] **Step 6: Commit**

```bash
git add scripts/generate-secrets.sh scripts/tests/generate-secrets.bats
git commit -m "feat(scripts): add generate-secrets.sh with bats tests"
```

---

### Task 4: `check-no-secrets.sh` (pre-commit secret scan)

**Files:**
- Create: `scripts/check-no-secrets.sh`
- Create: `scripts/tests/check-no-secrets.bats`

- [ ] **Step 1: Write failing test**

Create `scripts/tests/check-no-secrets.bats`:

```bash
#!/usr/bin/env bats

setup() { TMPDIR_TEST="$(mktemp -d)"; }
teardown() { rm -rf "$TMPDIR_TEST"; }

@test "passes on clean file" {
  echo "let foo = bar" > "$TMPDIR_TEST/clean.swift"
  run "$BATS_TEST_DIRNAME/../check-no-secrets.sh" "$TMPDIR_TEST/clean.swift"
  [ "$status" -eq 0 ]
}

@test "fails on Google OAuth client secret pattern" {
  echo 'let secret = "GOCSPX-abcdefghijklmnopqrstuvwxyz"' > "$TMPDIR_TEST/dirty.swift"
  run "$BATS_TEST_DIRNAME/../check-no-secrets.sh" "$TMPDIR_TEST/dirty.swift"
  [ "$status" -ne 0 ]
  [[ "$output" == *"google oauth secret"* ]]
}

@test "fails on Ory API key pattern" {
  echo 'apiKey = "ory_pat_aBcDeFgHiJkLmNoPqRsTuVwXyZ0123456789aBcDeF"' > "$TMPDIR_TEST/dirty.swift"
  run "$BATS_TEST_DIRNAME/../check-no-secrets.sh" "$TMPDIR_TEST/dirty.swift"
  [ "$status" -ne 0 ]
  [[ "$output" == *"ory api key"* ]]
}
```

- [ ] **Step 2: Run, expect failure**

```bash
bats scripts/tests/check-no-secrets.bats
```

Expected: 3 fail (script missing).

- [ ] **Step 3: Write the script**

Create `scripts/check-no-secrets.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

if [[ $# -eq 0 ]]; then
  echo "usage: check-no-secrets.sh <file>..." >&2
  exit 2
fi

status=0
for f in "$@"; do
  if grep -E 'GOCSPX-[A-Za-z0-9_-]{20,}' "$f" >/dev/null; then
    echo "$f: google oauth secret pattern detected" >&2
    status=1
  fi
  if grep -E 'ory_(pat|api)_[A-Za-z0-9]{32,}' "$f" >/dev/null; then
    echo "$f: ory api key pattern detected" >&2
    status=1
  fi
done
exit $status
```

```bash
chmod +x scripts/check-no-secrets.sh
```

- [ ] **Step 4: Run tests, expect pass**

```bash
bats scripts/tests/check-no-secrets.bats
```

Expected: 3 passing.

- [ ] **Step 5: Commit**

```bash
git add scripts/check-no-secrets.sh scripts/tests/check-no-secrets.bats
git commit -m "feat(scripts): add check-no-secrets.sh pre-commit scanner"
```

---

### Task 5: `bootstrap-dev-project.sh` (idempotent dev project setup)

This script is hard to unit-test (it talks to a live Ory Cloud control plane). Test via dry-run + manual run.

**Files:**
- Create: `scripts/bootstrap-dev-project.sh`

- [ ] **Step 1: Confirm Ory CLI installed**

```bash
ory version
```

Expected: prints version. If missing: `brew install ory/tap/cli`.

- [ ] **Step 2: Write the script**

Create `scripts/bootstrap-dev-project.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCHEMA="$REPO_ROOT/scripts/identity-schema.json"
ENV_FILE="$REPO_ROOT/.env"
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

run() {
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "[dry-run] $*"
  else
    "$@"
  fi
}

# Load existing .env if present (so re-runs reuse the same project).
if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a; . "$ENV_FILE"; set +a
fi

if [[ -z "${ORY_PROJECT_ID:-}" ]]; then
  echo "Creating new Ory dev project..."
  run ory create project --name "kratos-native-samples-dev" --format json > /tmp/ory-project.json
  if [[ $DRY_RUN -eq 0 ]]; then
    PROJECT_ID="$(jq -r '.id' /tmp/ory-project.json)"
    SDK_URL="$(jq -r '.endpoints.api' /tmp/ory-project.json)"
    echo "ORY_PROJECT_ID=$PROJECT_ID"
    echo "ORY_SDK_URL=$SDK_URL"
    echo "→ add these to $ENV_FILE"
  fi
else
  echo "Reusing project $ORY_PROJECT_ID"
  PROJECT_ID="$ORY_PROJECT_ID"
fi

echo "Patching identity schema..."
SCHEMA_B64="$(base64 < "$SCHEMA" | tr -d '\n')"
PATCH=$(cat <<EOF
[
  {"op": "replace", "path": "/identity/default_schema_id", "value": "default"},
  {"op": "replace", "path": "/identity/schemas",
    "value": [{"id": "default", "url": "base64://$SCHEMA_B64"}]},
  {"op": "replace", "path": "/selfservice/methods/password/enabled", "value": true},
  {"op": "replace", "path": "/selfservice/methods/profile/enabled", "value": true},
  {"op": "replace", "path": "/selfservice/methods/oidc/enabled",     "value": true},
  {"op": "replace", "path": "/selfservice/methods/code/enabled",     "value": true}
]
EOF
)

run ory patch identity-config "$PROJECT_ID" --add "$PATCH"

echo "Done. Next: add Google OIDC provider via console or run with milestone 2 patches."
```

```bash
chmod +x scripts/bootstrap-dev-project.sh
```

- [ ] **Step 3: Smoke test in dry-run mode**

```bash
./scripts/bootstrap-dev-project.sh --dry-run
```

Expected: prints `[dry-run]` lines for each `ory` invocation; no errors.

- [ ] **Step 4: Commit**

```bash
git add scripts/bootstrap-dev-project.sh
git commit -m "feat(scripts): add bootstrap-dev-project.sh (idempotent)"
```

---

### Task 6: iOS XcodeGen project skeleton

**Files:**
- Create: `ios/SampleApp/project.yml`
- Create: `ios/SampleApp/SampleApp/App.swift`
- Create: `ios/SampleApp/SampleApp/Info.plist`
- Create: `ios/SampleApp/SampleAppTests/PlaceholderTests.swift`

- [ ] **Step 1: Confirm XcodeGen installed**

```bash
xcodegen --version
```

Expected: prints version. If missing: `brew install xcodegen`.

- [ ] **Step 2: Look up latest Ory Swift SDK version**

```bash
gh release view --repo ory/sdk --json tagName --jq .tagName
```

Note the version string (e.g., `v1.18.0`). Use this exact value below as `<ORY_SDK_VERSION>`.

- [ ] **Step 3: Write `project.yml`**

Create `ios/SampleApp/project.yml` (substitute `<ORY_SDK_VERSION>` with the value from step 2):

```yaml
name: SampleApp
options:
  bundleIdPrefix: com.ory.kratosnativesamples
  deploymentTarget:
    iOS: "16.0"
settings:
  base:
    SWIFT_VERSION: "5.9"
    DEVELOPMENT_TEAM: ""
    CODE_SIGN_STYLE: "Automatic"
packages:
  OryKratosClient:
    url: https://github.com/ory/sdk
    exactVersion: <ORY_SDK_VERSION>
targets:
  SampleApp:
    type: application
    platform: iOS
    sources: [SampleApp]
    info:
      path: SampleApp/Info.plist
      properties:
        UILaunchScreen: {}
    dependencies:
      - package: OryKratosClient
    preBuildScripts:
      - name: Generate Secrets
        script: |
          REPO_ROOT="$SRCROOT/../.."
          "$REPO_ROOT/scripts/generate-secrets.sh"
        outputFiles:
          - $(SRCROOT)/SampleApp/Secrets.swift.generated
  SampleAppTests:
    type: bundle.unit-test
    platform: iOS
    sources: [SampleAppTests]
    dependencies:
      - target: SampleApp
  SampleAppUITests:
    type: bundle.ui-testing
    platform: iOS
    sources: [SampleAppUITests]
    dependencies:
      - target: SampleApp
```

- [ ] **Step 4: Write `App.swift`**

Create `ios/SampleApp/SampleApp/App.swift`:

```swift
import SwiftUI

@main
struct SampleApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Ory Kratos native samples — placeholder")
                .padding()
        }
    }
}
```

- [ ] **Step 5: Write `Info.plist`**

Create `ios/SampleApp/SampleApp/Info.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>SampleApp</string>
  <key>CFBundleDisplayName</key>
  <string>Ory Kratos Sample</string>
  <key>CFBundleIdentifier</key>
  <string>com.ory.kratosnativesamples.SampleApp</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
</dict>
</plist>
```

- [ ] **Step 6: Write a placeholder test**

Create `ios/SampleApp/SampleAppTests/PlaceholderTests.swift`:

```swift
import XCTest
@testable import SampleApp

final class PlaceholderTests: XCTestCase {
    func test_appLoads() {
        XCTAssertTrue(true, "scaffolding compiles")
    }
}
```

Create `ios/SampleApp/SampleAppUITests/PlaceholderUITests.swift`:

```swift
import XCTest

final class PlaceholderUITests: XCTestCase {
    func test_appLaunches() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Ory Kratos native samples — placeholder"].waitForExistence(timeout: 5))
    }
}
```

- [ ] **Step 7: Generate the Xcode project**

```bash
cp .env.example .env
./scripts/generate-secrets.sh
cd ios/SampleApp && xcodegen generate && cd ../..
```

Expected: prints `Loaded project ... Created project at ios/SampleApp/SampleApp.xcodeproj`.

- [ ] **Step 8: Build the app**

```bash
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp -destination 'platform=iOS Simulator,name=iPhone 15' \
  build | tail -20
```

Expected: `BUILD SUCCEEDED`.

- [ ] **Step 9: Run the placeholder unit test**

```bash
xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
  -scheme SampleApp -destination 'platform=iOS Simulator,name=iPhone 15' \
  -only-testing:SampleAppTests | tail -10
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 10: Commit**

```bash
git add ios/SampleApp/project.yml ios/SampleApp/SampleApp/App.swift \
        ios/SampleApp/SampleApp/Info.plist \
        ios/SampleApp/SampleAppTests/PlaceholderTests.swift \
        ios/SampleApp/SampleAppUITests/PlaceholderUITests.swift
git commit -m "feat(ios): scaffold XcodeGen project with pinned Ory SDK"
```

---

### Task 7: Android Gradle project skeleton

**Files:**
- Create: `android/SampleApp/settings.gradle.kts`, `build.gradle.kts`
- Create: `android/SampleApp/gradle/libs.versions.toml`
- Create: `android/SampleApp/app/build.gradle.kts`
- Create: `android/SampleApp/app/src/main/AndroidManifest.xml`
- Create: `android/SampleApp/app/src/main/java/com/ory/sample/MainActivity.kt`
- Create: `android/SampleApp/app/src/test/java/com/ory/sample/PlaceholderTest.kt`
- Create: `android/SampleApp/local.properties.example`

- [ ] **Step 1: Look up latest Ory Kotlin SDK version**

```bash
curl -s https://search.maven.org/solrsearch/select?q=g:sh.ory.kratos+a:client \
  | jq -r '.response.docs[0].latestVersion'
```

Note the version (e.g., `1.4.4`). Use as `<ORY_KOTLIN_VERSION>` below.

If the artifact coordinates differ (Ory has used multiple Maven groups historically), confirm via
`https://central.sonatype.com/search?q=ory+kratos+client` and adjust the `client` line in `libs.versions.toml`.

- [ ] **Step 2: Write `gradle/libs.versions.toml`**

Create `android/SampleApp/gradle/libs.versions.toml` (substitute version):

```toml
[versions]
agp = "8.5.2"
kotlin = "2.0.0"
compose-bom = "2024.09.02"
ory-kratos = "<ORY_KOTLIN_VERSION>"

[libraries]
androidx-core-ktx = { group = "androidx.core", name = "core-ktx", version = "1.13.1" }
androidx-lifecycle-runtime-ktx = { group = "androidx.lifecycle", name = "lifecycle-runtime-ktx", version = "2.8.4" }
androidx-activity-compose = { group = "androidx.activity", name = "activity-compose", version = "1.9.2" }
compose-bom = { group = "androidx.compose", name = "compose-bom", version.ref = "compose-bom" }
compose-ui = { group = "androidx.compose.ui", name = "ui" }
compose-material3 = { group = "androidx.compose.material3", name = "material3" }
ory-kratos-client = { group = "sh.ory.kratos", name = "client", version.ref = "ory-kratos" }
junit = { group = "junit", name = "junit", version = "4.13.2" }
androidx-test-junit = { group = "androidx.test.ext", name = "junit", version = "1.2.1" }

[plugins]
android-application = { id = "com.android.application", version.ref = "agp" }
kotlin-android = { id = "org.jetbrains.kotlin.android", version.ref = "kotlin" }
compose-compiler = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
```

- [ ] **Step 3: Write `settings.gradle.kts`**

Create `android/SampleApp/settings.gradle.kts`:

```kotlin
pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories { google(); mavenCentral() }
}
rootProject.name = "SampleApp"
include(":app")
```

- [ ] **Step 4: Write root `build.gradle.kts`**

Create `android/SampleApp/build.gradle.kts`:

```kotlin
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.kotlin.android)      apply false
    alias(libs.plugins.compose.compiler)    apply false
}
```

- [ ] **Step 5: Write `app/build.gradle.kts`**

Create `android/SampleApp/app/build.gradle.kts`:

```kotlin
import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.compose.compiler)
}

val localProps = Properties().apply {
    val f = rootProject.file("local.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "com.ory.sample"
    compileSdk = 34
    defaultConfig {
        applicationId = "com.ory.sample"
        minSdk = 28
        targetSdk = 34
        versionCode = 1
        versionName = "0.1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("String", "ORY_SDK_URL", "\"${localProps.getProperty("ory.sdk.url", "")}\"")
        buildConfigField("String", "GOOGLE_ANDROID_CLIENT_ID", "\"${localProps.getProperty("google.android.client.id", "")}\"")
    }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

// Generate local.properties from .env before configuration if missing.
gradle.projectsLoaded {
    val props = rootProject.file("local.properties")
    if (!props.exists()) {
        val env = rootProject.file("../../.env")
        if (env.exists()) {
            exec {
                commandLine("bash", "../../scripts/generate-secrets.sh")
            }
        }
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.ory.kratos.client)
    testImplementation(libs.junit)
    androidTestImplementation(libs.androidx.test.junit)
}
```

- [ ] **Step 6: Write `AndroidManifest.xml`**

Create `android/SampleApp/app/src/main/AndroidManifest.xml`:

```xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <application
        android:label="Ory Kratos Sample"
        android:theme="@android:style/Theme.Material.Light.NoActionBar">
        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
```

- [ ] **Step 7: Write `MainActivity.kt`**

Create `android/SampleApp/app/src/main/java/com/ory/sample/MainActivity.kt`:

```kotlin
package com.ory.sample

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { Placeholder() }
    }
}

@Composable
fun Placeholder() {
    Text("Ory Kratos native samples — placeholder")
}
```

- [ ] **Step 8: Write a placeholder unit test**

Create `android/SampleApp/app/src/test/java/com/ory/sample/PlaceholderTest.kt`:

```kotlin
package com.ory.sample

import org.junit.Assert.assertTrue
import org.junit.Test

class PlaceholderTest {
    @Test fun scaffoldingCompiles() { assertTrue(true) }
}
```

- [ ] **Step 9: Write `local.properties.example`**

Create `android/SampleApp/local.properties.example`:

```
sdk.dir=/Users/YOU/Library/Android/sdk
ory.sdk.url=https://example.projects.oryapis.com
google.android.client.id=
apple.client.id=
```

- [ ] **Step 10: Add Gradle wrapper**

```bash
cd android/SampleApp
gradle wrapper --gradle-version 8.10.2 --distribution-type all
cd ../..
```

Expected: creates `gradlew`, `gradlew.bat`, `gradle/wrapper/`.

- [ ] **Step 11: Build + test**

```bash
./scripts/generate-secrets.sh
cd android/SampleApp && ./gradlew assembleDebug test --console=plain && cd ../..
```

Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 12: Commit**

```bash
git add android/SampleApp/settings.gradle.kts android/SampleApp/build.gradle.kts \
        android/SampleApp/app/build.gradle.kts android/SampleApp/gradle/libs.versions.toml \
        android/SampleApp/app/src/main/AndroidManifest.xml \
        android/SampleApp/app/src/main/java/com/ory/sample/MainActivity.kt \
        android/SampleApp/app/src/test/java/com/ory/sample/PlaceholderTest.kt \
        android/SampleApp/local.properties.example \
        android/SampleApp/gradlew android/SampleApp/gradlew.bat \
        android/SampleApp/gradle/wrapper/
git commit -m "feat(android): scaffold Gradle project with pinned Ory SDK"
```

---

### Task 8: GitHub Actions — iOS workflow

**Files:**
- Create: `.github/workflows/ios.yml`

- [ ] **Step 1: Write workflow**

Create `.github/workflows/ios.yml`:

```yaml
name: iOS

on:
  pull_request:
    paths: ['ios/**', 'scripts/**', '.github/workflows/ios.yml']
  push:
    branches: [main]

jobs:
  build:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4
      - name: Install XcodeGen
        run: brew install xcodegen
      - name: Write .env from secrets
        env:
          ORY_SDK_URL: ${{ secrets.ORY_SDK_URL }}
          ORY_WORKSPACE_API_KEY: ${{ secrets.ORY_WORKSPACE_API_KEY }}
          GOOGLE_IOS_CLIENT_ID: ${{ secrets.GOOGLE_IOS_CLIENT_ID }}
        run: |
          cat > .env <<EOF
          ORY_SDK_URL=$ORY_SDK_URL
          ORY_WORKSPACE_API_KEY=$ORY_WORKSPACE_API_KEY
          GOOGLE_IOS_CLIENT_ID=$GOOGLE_IOS_CLIENT_ID
          EOF
      - name: Generate secrets
        run: ./scripts/generate-secrets.sh
      - name: Generate Xcode project
        working-directory: ios/SampleApp
        run: xcodegen generate
      - name: Build
        run: |
          xcodebuild -project ios/SampleApp/SampleApp.xcodeproj \
            -scheme SampleApp \
            -destination 'platform=iOS Simulator,name=iPhone 15' \
            build
      - name: Unit tests
        run: |
          xcodebuild test -project ios/SampleApp/SampleApp.xcodeproj \
            -scheme SampleApp \
            -destination 'platform=iOS Simulator,name=iPhone 15' \
            -only-testing:SampleAppTests
```

- [ ] **Step 2: Commit**

```bash
git add .github/workflows/ios.yml
git commit -m "ci: add iOS build + test workflow"
```

---

### Task 9: GitHub Actions — Android + docs workflows + Renovate

**Files:**
- Create: `.github/workflows/android.yml`, `.github/workflows/docs.yml`
- Create: `.github/renovate.json`

- [ ] **Step 1: Write Android workflow**

Create `.github/workflows/android.yml`:

```yaml
name: Android

on:
  pull_request:
    paths: ['android/**', 'scripts/**', '.github/workflows/android.yml']
  push:
    branches: [main]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: '17' }
      - name: Write .env from secrets
        env:
          ORY_SDK_URL: ${{ secrets.ORY_SDK_URL }}
          GOOGLE_ANDROID_CLIENT_ID: ${{ secrets.GOOGLE_ANDROID_CLIENT_ID }}
        run: |
          cat > .env <<EOF
          ORY_SDK_URL=$ORY_SDK_URL
          GOOGLE_ANDROID_CLIENT_ID=$GOOGLE_ANDROID_CLIENT_ID
          EOF
      - name: Generate secrets
        run: ./scripts/generate-secrets.sh
      - name: Build + test
        working-directory: android/SampleApp
        run: ./gradlew assembleDebug test --console=plain
```

- [ ] **Step 2: Write docs workflow (no-op-friendly)**

Create `.github/workflows/docs.yml`:

```yaml
name: Docs

on:
  pull_request:
    paths: ['docs/**', '.github/workflows/docs.yml']

jobs:
  validate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Validate CodeFromRemote URLs
        run: |
          # No MDX flow pages exist yet; pass cleanly until milestone B/C land them.
          if ls docs/native/*.mdx 2>/dev/null; then
            echo "MDX files present — placeholder validator. Replace in milestones B/C."
          else
            echo "no flow MDX yet; nothing to validate"
          fi
```

- [ ] **Step 3: Write Renovate config**

Create `.github/renovate.json`:

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["config:recommended"],
  "rangeStrategy": "pin",
  "packageRules": [
    {
      "matchPackagePatterns": ["ory"],
      "groupName": "ory sdks",
      "labels": ["ory-sdk-bump"]
    }
  ]
}
```

- [ ] **Step 4: Commit**

```bash
git add .github/workflows/android.yml .github/workflows/docs.yml .github/renovate.json
git commit -m "ci: add Android + docs workflows and Renovate config"
```

---

### Task 10: Update README + final smoke

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Update README setup section**

Replace the `### Configure` section in `README.md` with:

```markdown
### Configure

1. Copy `.env.example` to `.env` and fill in the values you have so far
   (only `ORY_SDK_URL` is needed for the password flows).
2. Run `./scripts/bootstrap-dev-project.sh` once to provision an Ory dev
   project (or reuse an existing `ORY_PROJECT_ID`). Copy the printed
   `ORY_SDK_URL` and `ORY_PROJECT_ID` into `.env`.
3. Run `./scripts/generate-secrets.sh` — this writes
   `ios/SampleApp/SampleApp/Secrets.swift.generated` and
   `android/SampleApp/local.properties`. Both files are gitignored. The
   iOS Xcode build phase and Gradle `gradle.projectsLoaded` hook also
   call this script automatically, so a fresh checkout works after step 2.
4. Generate the Xcode project: `(cd ios/SampleApp && xcodegen generate)`.
```

- [ ] **Step 2: Run the full smoke**

```bash
./scripts/generate-secrets.sh
(cd ios/SampleApp && xcodegen generate)
xcodebuild -project ios/SampleApp/SampleApp.xcodeproj -scheme SampleApp \
  -destination 'platform=iOS Simulator,name=iPhone 15' build | tail -5
(cd android/SampleApp && ./gradlew assembleDebug test --console=plain) | tail -5
bats scripts/tests/
```

Expected: iOS `BUILD SUCCEEDED`, Android `BUILD SUCCESSFUL`, all bats tests pass.

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: update README setup steps for Plan A scaffolding"
```

---

## Self-Review Notes

**Spec coverage check:**
- ✅ Repo skeleton — Tasks 1, 6, 7
- ✅ `.env.example` + identity schema — Tasks 1, 2
- ✅ `bootstrap-dev-project.sh` — Task 5 (Google provider registration is documented as a follow-up step in milestone 2's Plan, not Plan A — this is correct because Plan A doesn't need Google secrets to validate)
- ✅ `generate-secrets.sh` — Task 3
- ✅ `check-no-secrets.sh` — Task 4 (note: not wired into a git hook here; doing that without surprising contributors is a Plan B/C concern)
- ✅ Pinned Ory SDKs (exact versions) — Tasks 6, 7
- ✅ Three CI workflows — Tasks 8, 9
- ✅ Renovate — Task 9

**Deferred to later plans (intentional):**
- Pre-commit hook wiring for `check-no-secrets.sh` (B/C, after we know what files contributors actually edit)
- `sync-docs.sh` (B/C — needs MDX to sync)
- `docs.yml` `CodeFromRemote` URL validator (B/C — needs MDX to validate)
- Renovate auto-merge / labels beyond grouping (post-launch)
- Espresso UI smoke (Plan C)
- XCUITest password-login smoke (Plan B — currently we have a placeholder UI test that just asserts launch text)

**Open items from spec carried forward:**
- "Apple Team ID handling for `ASAuthorizationAppleIDProvider`" — Plan for milestone 3.
- "Verification email delivery mechanism" — Plan for milestone 4.
