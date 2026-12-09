import java.util.Base64
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val updateConfigSource = rootProject.file("../lib/update_config.dart").readText()
val defaultUpdateUrl = Regex("defaultValue: '([^']+)'").find(updateConfigSource)?.groupValues?.get(1)
    ?: throw GradleException("Missing update manifest URL in update_config.dart")
val updateUrl = (project.findProperty("dart-defines") as? String).orEmpty().split(',')
    .mapNotNull { runCatching { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }.getOrNull() }
    .firstOrNull { it.startsWith("QOOUT_UPDATE_MANIFEST_URL=") }
    ?.substringAfter('=') ?: defaultUpdateUrl

android {
    namespace = "com.example.dhikr_app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    buildFeatures { buildConfig = true }
    defaultConfig {
        buildConfigField("String", "QOOUT_UPDATE_MANIFEST_URL", "\"" + updateUrl + "\"")
        applicationId = "com.qoout.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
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
