plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.muse.phonecontrol.companion"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.muse.phonecontrol.companion"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "0.1.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    // Deliberately minimal: AndroidX core + Kotlin stdlib only.
    // No third-party libraries, so the project builds offline once
    // these two artifacts (and the Gradle plugins) are cached.
    implementation("androidx.core:core-ktx:1.13.1")
    implementation(kotlin("stdlib"))
}
