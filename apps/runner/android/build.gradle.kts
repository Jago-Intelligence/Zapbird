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
subprojects {
    // sentry_flutter asks for Kotlin language 1.6, which this Kotlin no longer compiles.
    if (project.name == "sentry_flutter") {
        afterEvaluate {
            tasks.configureEach {
                if (name.startsWith("compile") && name.endsWith("Kotlin")) {
                    val options = javaClass.getMethod("getCompilerOptions").invoke(this)
                    for (property in listOf("getLanguageVersion", "getApiVersion")) {
                        val holder = options.javaClass.getMethod(property).invoke(options)
                        val value = Class.forName("org.jetbrains.kotlin.gradle.dsl.KotlinVersion")
                            .getField("KOTLIN_2_0").get(null)
                        holder.javaClass.getMethod("set", Any::class.java).invoke(holder, value)
                    }
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
