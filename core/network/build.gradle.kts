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
        // Production Hydra API, same host the desktop launcher ships with.
        buildConfigField("String", "HYDRA_API_URL", "\"https://hydra-api-us-east-1.losbroxas.org/\"")
        buildConfigField("String", "STEAM_STORE_URL", "\"https://store.steampowered.com/\"")
        // Hosted sign-in / sign-up page (desktop MAIN_VITE_AUTH_URL).
        buildConfigField("String", "HYDRA_AUTH_URL", "\"https://auth.hydralauncher.gg\"")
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
