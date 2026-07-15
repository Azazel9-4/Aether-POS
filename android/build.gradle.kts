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

subprojects {
    // Wait until the Android Library plugin is applied to the module
    plugins.withId("com.android.library") {
        val androidExt = extensions.getByName("android")
        try {
            // Check if namespace is missing using reflection
            val namespace = androidExt.javaClass.getMethod("getNamespace").invoke(androidExt)
            if (namespace == null || namespace.toString().isEmpty()) {
                // Set the namespace to the plugin's group ID
                androidExt.javaClass.getMethod("setNamespace", String::class.java)
                    .invoke(androidExt, project.group.toString())
            }
        } catch (e: Exception) {
            // Ignore if methods are not found on older Gradle versions
        }
    }
}

