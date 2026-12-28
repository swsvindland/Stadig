package dev.svindland.stadig.lift

import android.os.ParcelFileDescriptor
import android.os.SystemClock
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue

/**
 * Sets the phone's text at [scale], and waits until the app has it. Android passes a new size on in its own time: a page opened before that
 * is drawn at the old one, and made again under the test when the new one comes.
 *
 * If a run is killed meanwhile: `adb shell settings put system font_scale 1.0`.
 */
internal fun setTextSize(scale: Float) {
    val phone = InstrumentationRegistry.getInstrumentation()
    val output = phone.uiAutomation.executeShellCommand("settings put system font_scale $scale")
    val said = ParcelFileDescriptor.AutoCloseInputStream(output).use { it.readBytes().decodeToString() }
    assertEquals("It says nothing", "", said)
    val resources = phone.targetContext.resources
    val end = SystemClock.uptimeMillis() + 15_000
    while (resources.configuration.fontScale != scale) {
        assertTrue(
            "The text is at ${resources.configuration.fontScale} and not $scale",
            SystemClock.uptimeMillis() < end,
        )
        SystemClock.sleep(20)
    }
}
