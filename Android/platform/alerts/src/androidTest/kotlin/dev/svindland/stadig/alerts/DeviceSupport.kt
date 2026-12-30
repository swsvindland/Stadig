package dev.svindland.stadig.alerts

import android.content.Context
import android.os.ParcelFileDescriptor
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue

/** What the device tests share. */
internal object DeviceSupport {
    private val instrumentation get() = InstrumentationRegistry.getInstrumentation()
    val context: Context get() = instrumentation.targetContext

    fun shell(command: String): String {
        val output = instrumentation.uiAutomation.executeShellCommand(command)
        return ParcelFileDescriptor.AutoCloseInputStream(output).bufferedReader().use { it.readText() }
    }

    /** Where the apps call the module. */
    fun onMain(what: () -> Unit) = instrumentation.runOnMainSync(what)

    fun grant(permission: String) = instrumentation.uiAutomation.grantRuntimePermission(context.packageName, permission)

    /** Android posts and takes down in its own time. */
    fun waitUntil(
        what: String,
        timeoutMillis: Long = 5_000,
        isSo: () -> Boolean,
    ) {
        val until = System.currentTimeMillis() + timeoutMillis
        while (!isSo() && System.currentTimeMillis() < until) Thread.sleep(50)
        assertTrue(what, isSo())
    }
}
