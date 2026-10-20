import java.util.Properties
import java.io.FileInputStream

// Signing credentials live in android/key.properties, which is
// gitignored and never committed. Absent that file the build falls
// back to the debug key so day-to-day work still runs - but a
// debug-signed bundle is rejected by Play, so a real release needs the
// file present.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKey = keystorePropertiesFile.exists()

if (hasReleaseKey) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

plugins {
    id("com.android.application")
    // The Google Services (Firebase) plugin was removed: this project
    // has no firebase dependency, no Firebase code, and no
    // google-services.json - it uses Supabase. The leftover plugin
    // failed every Android build with "File google-services.json is
    // missing". Re-add it alongside a real google-services.json if
    // Firebase is ever adopted.
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.batasari.app"

    // permission_handler v13 requires compileSdk 37.
    //
    // Google now publishes the platform only under a versioned name
    // ("android-37.0"), while AGP resolves the plain "android-37".
    // The SDK folder was copied to that name so the target resolves;
    // remove that copy once AGP understands the 37.x naming.
    compileSdk = 37

    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (trip update notifications) uses
        // java.time on older Android versions.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Permanent. Play rejects com.example, and an application id
        // cannot be changed once the app is published.
        applicationId = "com.batasari.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "Batasari"

        // A second copy of the app, "Batasari Video", that installs next
        // to the one from Play - for recording Play's foreground-service
        // video without touching the closed-testing app (Lokesh, 20 Oct
        // 2026). Built with:
        //   flutter build apk --android-project-arg=videoCopy=true
        if (project.hasProperty("videoCopy")) {
            applicationIdSuffix = ".video"
            manifestPlaceholders["appLabel"] = "Batasari Video"
        }
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                // Debug-signed builds install fine by sideloading but
                // Play refuses them. Create key.properties to sign
                // properly - see docs/RELEASE.md.
                signingConfigs.getByName("debug")
            }

            // Code shrinking (R8) is on since 1.0.10 (Oct 2026): Play asks
            // for it, and each bundle then carries its mapping file so
            // crash reports read as real class names.
            //
            // R8 strips classes only reached by reflection; the keep
            // rules for those are in proguard-rules.pro. Razorpay's are
            // there too, though the Android app doesn't take payments
            // (Premium is bought on the website - Play's rules).
            // Check every release on Play's internal testing track first
            // (its pre-launch report) before it reaches testers.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
