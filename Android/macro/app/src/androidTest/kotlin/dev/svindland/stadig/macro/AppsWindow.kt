package dev.svindland.stadig.macro

import android.view.WindowManager.LayoutParams
import androidx.activity.ComponentActivity
import androidx.activity.enableEdgeToEdge
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.runner.lifecycle.ActivityLifecycleCallback
import androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry
import androidx.test.runner.lifecycle.Stage
import org.junit.rules.ExternalResource

/**
 * Has a test's bare activity ask for the window that the app's own has by its manifest and its `onCreate`: the whole screen, which stays
 * where it is as the keyboard comes up. It goes before the Compose rule. That's asked for before the window is put up: Android 12 keeps to
 * what a window asked for then, and slides one that asks later up from the keyboard by itself.
 *
 * It's for the page's own keyboard. A sheet is a window of its own, and Material has that ask for itself.
 */
class AppsWindow : ExternalResource() {
    /** Held here, since the registry holds it weakly. */
    private val asks =
        ActivityLifecycleCallback { activity, stage ->
            if (stage == Stage.CREATED && activity is ComponentActivity) {
                activity.enableEdgeToEdge()
                @Suppress("DEPRECATION")
                activity.window.setSoftInputMode(LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
            }
        }

    override fun before() =
        onTheMainThread { ActivityLifecycleMonitorRegistry.getInstance().addLifecycleCallback(asks) }

    override fun after() =
        onTheMainThread { ActivityLifecycleMonitorRegistry.getInstance().removeLifecycleCallback(asks) }

    private fun onTheMainThread(does: () -> Unit) = InstrumentationRegistry.getInstrumentation().runOnMainSync(does)
}
