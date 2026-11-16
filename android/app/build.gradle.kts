import java.util.Locale
import java.util.Base64
import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.tasks.CacheableTask
import org.gradle.api.tasks.InputDirectory
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

/**
 * Copies and validates the ten source MP3 files into an Android raw-resource
 * directory. Android Gradle Plugin consumes this directory through the Variant
 * API, so generated resources are wired to resource merging correctly on AGP 9.
 */
@CacheableTask
abstract class GenerateQooutAdhanResourcesTask : DefaultTask() {
    @get:InputDirectory
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val sourceDirectory: DirectoryProperty

    @get:OutputDirectory
    abstract val outputDirectory: DirectoryProperty

    @TaskAction
    fun generateResources() {
        val expectedFiles = listOf(
            "quds_nour_al_din_hamza",
            "nasr_el_din_tobar",
            "makkah_ali_ahmed_molla",
            "quds_nagy_qazaz",
            "cairo_ahmed_hadad",
            "cairo_abdelbaset_abd_elsamad",
            "cairo_mohamed_refaat",
            "madinah_essam_bukhari",
            "cairo_mahmoud_kalil_elhosary",
            "cairo_mohamed_ali_elbana",
        )

        val source = sourceDirectory.get().asFile
        if (!source.isDirectory) {
            throw GradleException("Qoout adhan folder was not found: ${source.absolutePath}")
        }

        val audioFiles = source.listFiles()
            ?.filter { it.isFile && it.extension.equals("mp3", ignoreCase = true) }
            .orEmpty()
        val filesByResourceName = audioFiles.associateBy { file ->
            file.nameWithoutExtension.lowercase(Locale.ROOT)
                .replace(Regex("[^a-z0-9]+"), "_")
                .trim('_')
        }

        val missing = expectedFiles.filter { it !in filesByResourceName }
        val invalid = expectedFiles.filter { name ->
            val file = filesByResourceName[name]
            file == null || file.length() < 16_000L
        }
        if (missing.isNotEmpty() || invalid.isNotEmpty()) {
            val details = buildList {
                if (missing.isNotEmpty()) add("missing: ${missing.joinToString { "$it.mp3" }}")
                if (invalid.isNotEmpty()) add("empty/invalid: ${invalid.joinToString { "$it.mp3" }}")
            }.joinToString("; ")
            throw GradleException(
                "Qoout adhan resources are incomplete in ${source.absolutePath} ($details). " +
                    "Put the ten listed MP3 files directly inside the project-root azan folder, then rebuild."
            )
        }

        val output = outputDirectory.get().asFile
        if (output.exists() && !output.deleteRecursively()) {
            throw GradleException("Could not clean generated adhan resource directory: ${output.absolutePath}")
        }
        val rawDirectory = output.resolve("raw")
        if (!rawDirectory.mkdirs() && !rawDirectory.isDirectory) {
            throw GradleException("Could not create Android raw resource directory: ${rawDirectory.absolutePath}")
        }

        expectedFiles.forEach { resourceName ->
            val sourceFile = filesByResourceName.getValue(resourceName)
            sourceFile.copyTo(rawDirectory.resolve("$resourceName.mp3"), overwrite = true)
        }
        logger.lifecycle("Qoout: packaged ${expectedFiles.size} adhan MP3 resources for Android.")
    }
}

// The source folder is <project-root>/azan (next to db).
val syncQooutAdhanSounds = tasks.register<GenerateQooutAdhanResourcesTask>("syncQooutAdhanSounds") {
    group = "build setup"
    description = "Validate and prepare the ten Qoout adhan MP3 files as Android raw resources."
    sourceDirectory.set(rootProject.layout.projectDirectory.dir("../azan"))
    outputDirectory.set(layout.buildDirectory.dir("generated/qooutAdhan/res"))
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

// AGP 9 rejects Provider values in AndroidSourceSet.res.srcDir(). Register the
// task output with the Variant API instead. AGP automatically wires the task
// before resource merging for each variant (debug and release).
androidComponents {
    onVariants { variant ->
        variant.sources.res?.addGeneratedSourceDirectory(
            syncQooutAdhanSounds,
            GenerateQooutAdhanResourcesTask::outputDirectory,
        )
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
