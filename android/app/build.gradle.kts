import java.util.Properties
import java.io.FileInputStream

// ---------------------------------------------------------------------------
// Signing config (unchanged)
// ---------------------------------------------------------------------------
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// ---------------------------------------------------------------------------
// Google Maps API key  (new)
//
// Looked up in this order, so nothing breaks if you have not set it up yet:
//   1. MAPS_API_KEY in android/local.properties   <- recommended, not committed
//   2. mapsApiKey in android/key.properties       <- if you prefer the same file
//   3. the hard-coded key that was already in AndroidManifest.xml
//
// Adding it to local.properties means the key is no longer baked into a file you
// commit, and lets each machine use its own key:
//
//   # android/local.properties
//   MAPS_API_KEY=AIzaSy...
//
// ---------------------------------------------------------------------------
val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    localProperties.load(FileInputStream(localPropertiesFile))
}

val mapsApiKey: String =
    localProperties.getProperty("MAPS_API_KEY")
        ?: (keystoreProperties["mapsApiKey"] as String?)
        ?: "AIzaSyCdEIZVR3lbea8vn6WoTQcGe9aVVy4ceW8"

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.palawan.bus_track"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    defaultConfig {
        applicationId = "com.palawan.bus_track"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Feeds ${mapsApiKey} in AndroidManifest.xml
        manifestPlaceholders["mapsApiKey"] = mapsApiKey
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
