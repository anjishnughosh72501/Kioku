import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.anjishnughosh72501.kioku"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlin {
        compilerOptions {
            jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
    }

    defaultConfig {
        applicationId = "io.github.anjishnughosh72501.kioku"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val keystorePropertiesFile = rootProject.file("key.properties")
    val keystoreProperties = Properties()
    if (keystorePropertiesFile.exists()) {
        keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { path -> file(path) }
                storePassword = keystoreProperties.getProperty("storePassword")
            } else if (System.getenv("KIOKU_KEY_ALIAS") != null) {
                keyAlias = System.getenv("KIOKU_KEY_ALIAS")
                keyPassword = System.getenv("KIOKU_KEY_PASSWORD")
                storeFile = System.getenv("KIOKU_KEYSTORE_FILE")?.let { path -> file(path) }
                storePassword = System.getenv("KIOKU_STORE_PASSWORD")
            } else if (gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }) {
                throw GradleException(
                    "FATAL: Release signing config missing. Provide android/key.properties or CI secrets (KIOKU_KEY_ALIAS, KIOKU_KEY_PASSWORD, KIOKU_KEYSTORE_FILE, KIOKU_STORE_PASSWORD). Debug key fallback is disabled."
                )
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}
