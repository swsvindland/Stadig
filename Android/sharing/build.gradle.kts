// How the two Android apps read each other's shared files, and nobody else does: the provider each app serves its own
// through, the reader of the other's, and the link that hands Swift what differs. It carries bytes: it decodes none of
// them, and it calls no Swift, because a process may be started only to serve a file.
plugins {
    id("stadig.android-library")
}

android {
    namespace = "dev.svindland.stadig.sharing"

    defaultConfig {
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    // SharedLink logs a reading it gave up through android.util.Log, which the unit tests' stub jar would throw on.
    testOptions {
        unitTests.isReturnDefaultValues = true
    }

    sourceSets {
        // The lists of files as Swift's ContractTests write them (shared-files.json).
        getByName("test") {
            resources.directories.add(rootDir.resolve("bridge/Contract").path)
        }
    }
}

dependencies {
    // SharedLink's signature names a scope, and PeerFiles' a flow.
    api(libs.kotlinx.coroutines.android)

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)

    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.junit)
}
