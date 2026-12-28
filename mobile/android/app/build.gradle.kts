import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val privateKeys = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.exists()) signingFile.inputStream().use { privateKeys.load(it) }

// FirebaseInitProvider runs before Dart. Use the same build inputs as the
// Flutter client, without copying a production configuration into test builds.
val defines = providers.gradleProperty("dart-defines").orNull.orEmpty()
    .split(',').filter { it.isNotEmpty() }
    .map { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }
    .associate { it.substringBefore('=') to it.substringAfter('=', "") }
val useEmulator = !defines["A3_EMULATOR"].isNullOrBlank()

android {
    namespace = "com.tienes.lop12a3"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    buildFeatures { resValues = true }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.tienes.lop12a3"
        if (useEmulator) {
            applicationIdSuffix = ".demo"
            resValue("string", "google_app_id", "1:123456789:android:0123456789abcdef")
            resValue("string", "google_api_key", "demo-only-key")
            resValue("string", "gcm_defaultSenderId", "123456789")
            resValue("string", "project_id", "demo-lop12a3")
        } else if (!defines["A3_ANDROID_APP"].isNullOrBlank()) {
            resValue("string", "google_app_id", defines.getValue("A3_ANDROID_APP"))
            resValue("string", "google_api_key", defines.getValue("A3_ANDROID_KEY"))
            resValue("string", "gcm_defaultSenderId", defines.getValue("A3_SENDER"))
            resValue("string", "project_id", defines.getValue("A3_PROJECT"))
        }
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (signingFile.exists()) {
            create("distribution") {
                keyAlias = privateKeys.getProperty("keyAlias")
                keyPassword = privateKeys.getProperty("keyPassword")
                storeFile = rootProject.file(privateKeys.getProperty("storeFile"))
                storePassword = privateKeys.getProperty("storePassword")
            }
        }
    }
    buildTypes {
        release {
            if (signingFile.exists()) signingConfig = signingConfigs.getByName("distribution")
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
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.media3:media3-transformer:1.9.2")
}
