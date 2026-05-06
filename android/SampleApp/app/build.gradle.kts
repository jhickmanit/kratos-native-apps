import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)
    alias(libs.plugins.kotlin.serialization)
}

val localProps = Properties().apply {
    val f = rootProject.file("local.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "com.ory.sample"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.ory.sample"
        minSdk = 28
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("String", "ORY_SDK_URL", "\"${localProps.getProperty("ory.sdk.url", "")}\"")
        buildConfigField("String", "ORY_PROJECT_API_KEY", "\"${localProps.getProperty("ory.project.api.key", "")}\"")
        buildConfigField("String", "GOOGLE_WEB_CLIENT_ID", "\"${localProps.getProperty("google.web.client.id", "")}\"")
        buildConfigField("String", "GOOGLE_PROVIDER_ID", "\"${localProps.getProperty("google.provider.id", "")}\"")
    }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlin { jvmToolchain(17) }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.material3)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.okhttp)
    implementation(libs.androidx.security.crypto)
    implementation(libs.androidx.credentials)
    implementation(libs.androidx.credentials.play.services.auth)
    implementation(libs.googleid)
    testImplementation(libs.junit)
    androidTestImplementation(libs.androidx.test.junit)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4) {
        // Exclude broken Espresso on API 36; replaced below with a version that supports it.
        exclude(group = "androidx.test.espresso", module = "espresso-core")
    }
    // espresso-core 3.7.0-alpha04 — keep Compose's Espresso-idling link but with API 36 support.
    androidTestImplementation("androidx.test.espresso:espresso-core:3.7.0-alpha04")
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}
