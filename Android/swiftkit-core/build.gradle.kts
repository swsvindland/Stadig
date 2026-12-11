// swiftkit-core: the Java half of swift-java, the classes the Java that jextract generates calls (SwiftArena,
// JNISwiftInstance, SwiftError). swift-java doesn't publish it to Maven Central (its README says it isn't yet),
// so it's compiled here from the swift-java checkout that Android/bridge/Package.resolved pins: the same
// revision as the jextract that wrote the Java calling it, so the two can't drift. It's a plain Java library
// because two of its annotations carry JDK Flight Recorder labels (jdk.jfr), which compile against the JDK
// but not against android.jar; Android never reads them.
plugins {
    `java-library`
}

val sources = layout.buildDirectory.dir("generated/swiftkit-core")

val swiftKitCoreSources =
    tasks.register<Exec>("swiftKitCoreSources") {
        description = "Copies swiftkit-core's sources out of the pinned swift-java checkout."
        inputs.file(rootProject.file("bridge/Package.resolved"))
        inputs.file(rootProject.file("../Scripts/android-versions.env"))
        outputs.dir(sources)
        commandLine(rootProject.file("../Scripts/android.sh"), "android_swiftkit_sources", sources.get().asFile)
    }

sourceSets {
    main {
        java.srcDir(files(sources.map { it.dir("java") }).builtBy(swiftKitCoreSources))
        resources.srcDir(files(sources.map { it.dir("resources") }).builtBy(swiftKitCoreSources))
    }
}

tasks.withType<JavaCompile>().configureEach {
    // Java 17, as the Android modules compile.
    options.release = 17
    // swift-java's code, compiled as it comes: its unchecked casts are its own, so javac's note about them goes.
    options.compilerArgs.add("-Xlint:-unchecked")
}
