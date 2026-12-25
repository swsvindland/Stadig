package dev.svindland.stadig.macro

import android.app.LocaleManager
import android.content.res.Configuration
import android.os.LocaleList
import android.os.ParcelFileDescriptor
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue
import org.junit.rules.TestWatcher
import org.junit.runner.Description
import kotlin.math.roundToInt

/**
 * The phone's text at twice its size, for the test this is on. A sheet is a window of its own: it goes by the phone's settings, and not by
 * the density that a test gives the page behind it.
 */
@Target(AnnotationTarget.FUNCTION)
annotation class TwiceTheText

/** The phone in the language [tag], for the test this is on: a sheet's numbers go by it as its text does by [TwiceTheText]. From Android 13. */
@Target(AnnotationTarget.FUNCTION)
annotation class PhoneIn(
    val tag: String,
)

/** A small phone on its side, 360 dp tall, for the test this is on. */
@Target(AnnotationTarget.FUNCTION)
annotation class OnItsSide

/**
 * Sets the phone as a test's [TwiceTheText], [PhoneIn] and [OnItsSide] say, and puts it back after. It goes before the Compose rule, whose activity
 * would be made again by the change. The language is set as the app's own, so nothing else on the device changes.
 *
 * If a run is killed meanwhile: `adb shell settings put system font_scale 1.0`, and `adb shell wm size reset`.
 */
class PhoneRule : TestWatcher() {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var usualSize: Float? = null
    private var isInALanguage = false
    private var isOnItsSide = false

    override fun starting(description: Description) {
        if (description.getAnnotation(TwiceTheText::class.java) != null) {
            usualSize = context.resources.configuration.fontScale
            size(2f)
        }
        description.getAnnotation(PhoneIn::class.java)?.let {
            isInALanguage = true
            speak(LocaleList.forLanguageTags(it.tag))
            waitFor("The app hears of ${it.tag}") { locales[0].toLanguageTag() == it.tag }
        }
        if (description.getAnnotation(OnItsSide::class.java) != null) {
            isOnItsSide = true
            val density = context.resources.displayMetrics.density
            shell("wm size ${(800 * density).roundToInt()}x${(360 * density).roundToInt()}")
            waitFor("The phone is on its side") { orientation == Configuration.ORIENTATION_LANDSCAPE }
        }
    }

    override fun finished(description: Description) {
        usualSize?.let(::size)
        if (isInALanguage) speak(LocaleList.getEmptyLocaleList())
        if (isOnItsSide) {
            shell("wm size reset")
            waitFor("The phone is upright") { orientation == Configuration.ORIENTATION_PORTRAIT }
        }
    }

    private fun size(scale: Float) {
        shell("settings put system font_scale $scale")
        waitFor("The text is $scale of its size") { fontScale == scale }
    }

    private fun shell(command: String) {
        val output = instrumentation.uiAutomation.executeShellCommand(command)
        ParcelFileDescriptor.AutoCloseInputStream(output).use { val _ = it.readBytes() }
    }

    private fun speak(languages: LocaleList) {
        context.getSystemService(LocaleManager::class.java).applicationLocales = languages
    }

    /** By the device's clock: there's no page yet, and no test's clock. */
    private fun waitFor(
        what: String,
        condition: Configuration.() -> Boolean,
    ) {
        val end = System.currentTimeMillis() + 15_000
        while (!context.resources.configuration.condition()) {
            assertTrue("$what within 15 seconds", System.currentTimeMillis() < end)
            Thread.sleep(50)
        }
    }
}
