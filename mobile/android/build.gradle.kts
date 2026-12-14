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

// Modules (ex. Start.io) compilés avec un Android récent : leur bibliothèque l'exige.
subprojects {
    val fixSdk = {
        val a = extensions.findByName("android")
        if (a != null && name != "app") a.withGroovyBuilder { "compileSdkVersion"(36) }
    }
    if (state.executed) fixSdk() else afterEvaluate { fixSdk() }
}
