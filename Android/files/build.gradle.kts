// The files an app makes and takes in, the same for both: where they lie in the cache and when they go, writing one to a document the
// person picked and proving that it arrived, handing one to another app, and one piece of such work at a time. No Swift, and no words:
// what a file is, and what's said of it, is the app's.
plugins {
    id("stadig.android-library")
}

android {
    namespace = "dev.svindland.stadig.files"
}

dependencies {
    // FileProvider, which a file that's shared is read through. An app that shares names it in its manifest, and Compose brings it there
    // with what it needs: by itself it asks for older libraries than any app here ships.
    compileOnly(libs.androidx.core) { isTransitive = false }
    // FileWork's scope and its flow are in what the apps call.
    api(libs.kotlinx.coroutines.android)

    testImplementation(libs.junit)
    testImplementation(kotlin("test-junit"))
    testImplementation(libs.kotlinx.coroutines.test)
}
