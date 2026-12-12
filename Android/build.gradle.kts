import org.gradle.api.tasks.JavaExec

plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.android.library) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.kotlin.serialization) apply false
    id("stadig.allowed-groups") apply false
}

// Every module gets the allowed-groups check, so a later app or Wear module can't leave it out.
subprojects {
    apply(plugin = "stadig.allowed-groups")
}

// The Kotlin formatter: ktlint's command line, resolved into a configuration of its own so it is
// never on a module's classpath, and so never in the app (checkAllowedGroups looks at what ships).
val ktlint =
    configurations.create("ktlint") {
        isCanBeConsumed = false
        isCanBeResolved = true
    }

dependencies {
    ktlint(libs.ktlint) {
        artifact { classifier = "all" }
    }
}

// ktlint's parser touches sun.misc.Unsafe, and JDK 23+ warns about it on every run. The flag that allows it
// doesn't exist before JDK 23 (a JDK 17 refuses to start with it), so it goes only to a JVM that has it.
fun JavaExec.unsafeMemoryAccessAllowed() {
    if (JavaVersion.current().isCompatibleWith(JavaVersion.VERSION_23)) jvmArgs("--sun-misc-unsafe-memory-access=allow")
}

// bridge/.build is SwiftPM's, with swift-java's checkout and its own Gradle files in it.
val ktlintSources = listOf("**/*.kt", "**/*.kts", "!**/build/**", "!.gradle/**", "!.kotlin/**", "!bridge/.build/**")

tasks.register<JavaExec>("ktlintCheck") {
    group = "verification"
    description = "Checks every Kotlin file's formatting."
    classpath = ktlint
    mainClass = "com.pinterest.ktlint.Main"
    unsafeMemoryAccessAllowed()
    args(ktlintSources)
}

tasks.register<JavaExec>("ktlintFormat") {
    group = "formatting"
    description = "Rewrites every Kotlin file to the formatter's style."
    classpath = ktlint
    mainClass = "com.pinterest.ktlint.Main"
    unsafeMemoryAccessAllowed()
    args(listOf("--format") + ktlintSources)
}

// build-logic is an included build, so its tests run only when something asks.
tasks.register("buildLogicTest") {
    group = "verification"
    description = "Runs build-logic's tests."
    dependsOn(gradle.includedBuild("build-logic").task(":test"))
}
