allprojects {
    repositories {
        google()
        mavenCentral()
        // Required for the QuickJS Android artifact used by the extension
        // JavaScriptEngine (com.github.zhanghai.quickjs-java).
        maven("https://jitpack.io")
    }
}

val newBuildDir = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
