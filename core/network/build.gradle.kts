plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
    alias(libs.plugins.hilt)
}

android {
    namespace = "gg.hydralauncher.mobile.core.network"
    compileSdk = libs.versions.compileSdk.get().toInt()

    defaultConfig {
        minSdk = libs.versions.minSdk.get().toInt()
        // Hydra API and hosted sign-in page (desktop MAIN_VITE_API_URL / MAIN_VITE_AUTH_URL).
        // Staging by default: direct messages only exist there for now. Build with
        // `-Phydra.env=production` for the production API and sign-in.
        val production = providers.gradleProperty("hydra.env").orNull == "production"
        val apiUrl = if (production) "https://hydra-api-us-east-1.losbroxas.org/" else "https://api-staging.hydralauncher.gg/"
        val authUrl = if (production) "https://auth.hydralauncher.gg" else "https://auth-staging.hydralauncher.gg"
        buildConfigField("String", "HYDRA_API_URL", "\"$apiUrl\"")
        buildConfigField("String", "STEAM_STORE_URL", "\"https://store.steampowered.com/\"")
        buildConfigField("String", "STEAM_WEB_API_URL", "\"https://api.steampowered.com/\"")
        buildConfigField("String", "HYDRA_AUTH_URL", "\"$authUrl\"")
    }

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    api(libs.kotlinx.serialization.json)
    api(libs.okhttp)
    implementation(libs.retrofit)
    implementation(libs.retrofit.kotlinx.serialization)
    implementation(libs.okhttp.logging)
    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.hilt.android)
    ksp(libs.hilt.compiler)

    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)
}
