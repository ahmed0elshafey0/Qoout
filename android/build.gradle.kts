import org.gradle.api.tasks.compile.JavaCompile

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// Keep Android plugin Java compilation aligned with the app's Java 17 target.
// Configure tasks lazily and directly: do not use afterEvaluate here. With the
// Flutter subproject evaluation ordering (evaluationDependsOn(":app")), some
// subprojects may already be evaluated when this block runs. Registering an
// afterEvaluate callback at that point throws:
// "Cannot run Project.afterEvaluate(Action) when the project is already evaluated."
// configureEach applies to existing matching tasks and tasks registered later.
subprojects {
    tasks.withType<JavaCompile>().configureEach {
        sourceCompatibility = JavaVersion.VERSION_17.toString()
        targetCompatibility = JavaVersion.VERSION_17.toString()
    }
}
