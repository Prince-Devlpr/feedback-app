import java.io.File

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// `google-services.json` is not committed (it names a specific Firebase
// project and is listed in .gitignore). Applying the plugin only when the file
// is present means the project still builds and the UI can be reviewed
// without Firebase credentials — Google Sign-In then reports that it is not
// configured instead of the build failing outright. See README.md.
val googleServicesFile = File(projectDir, "google-services.json")
val hasFirebaseConfig = googleServicesFile.exists()
if (hasFirebaseConfig) {
    apply(plugin = "com.google.gms.google-services")
} else {
    logger.warn(
        "google-services.json not found in android/app — building without " +
            "Firebase. Google Sign-In will be unavailable at runtime. " +
            "See README.md."
    )
}

android {
    namespace = "com.remoteward.feedback_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.feedback"
        // 24 is the floor for local_auth's BiometricPrompt. Below that there
        // is no system biometric API to gate the export with.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        debug {
            // Keep debug on the same applicationId as google-services.json (`com.feedback`).
        }
        release {
            // Replace with a real signing config before distributing. The
            // debug keys are used here only so `flutter run --release` works
            // for review; a debug-signed build is not shippable.
            signingConfig = signingConfigs.getByName("debug")

            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    // `flutter build apk --debug` must never produce a debuggable release.
    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

flutter {
    source = "../.."
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}
