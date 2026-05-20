allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// C: drive is full — redirect all build output to D: drive.
val newBuildDir: Directory = rootProject.layout.buildDirectory
    .dir("D:/flutter_builds/thermal_print").get()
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
