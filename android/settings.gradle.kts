pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.1.0" apply false
    // Keep this declaration even with AGP built-in Kotlin enabled.
    // Flutter 3.47+ checks the Kotlin version on the build classpath; without
    // this line AGP 9.1 falls back to its bundled Kotlin 2.2.10, below Flutter's
    // minimum supported Kotlin version (2.2.20).
    id("org.jetbrains.kotlin.android") version "2.4.21" apply false
}

include(":app")
