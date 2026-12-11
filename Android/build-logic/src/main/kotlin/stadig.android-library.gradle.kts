import com.android.build.api.dsl.LibraryExtension
import dev.svindland.stadig.buildlogic.configureAndroidModule

// What every Android library module shares (AndroidModule.kt has the common part, which the application plugin
// uses too). A module applies this in place of com.android.library and adds only its own (its namespace, its
// dependencies).
pluginManager.apply("com.android.library")

extensions.configure<LibraryExtension> {
    configureAndroidModule(this)
}
