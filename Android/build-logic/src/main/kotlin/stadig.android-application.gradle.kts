import com.android.build.api.dsl.ApplicationExtension
import dev.svindland.stadig.buildlogic.configureAndroidModule

// What every Android application module shares, on top of what the libraries do (AndroidModule.kt): the build
// every release gets, shrunk by R8. An app adds its own (its application id, version, namespace, dependencies).
pluginManager.apply("com.android.application")

extensions.configure<ApplicationExtension> {
    configureAndroidModule(this)

    buildTypes {
        release {
            // Smaller, and the first look at what R8 removes: each module's consumer rules say what it keeps.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }
}
