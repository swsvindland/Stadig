package dev.svindland.stadig.macro

import android.app.LocaleManager
import android.content.res.Configuration
import android.os.LocaleList
import android.os.ParcelFileDescriptor
import android.provider.Settings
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

/** The same at another [scale]. */
@Target(AnnotationTarget.FUNCTION)
annotation class TextAt(
    val scale: Float,
)

/** The phone in the language [tag], for the test this is on: a sheet's numbers go by it as its text does by [TwiceTheText]. From Android 13. */
@Target(AnnotationTarget.FUNCTION)
annotation class PhoneIn(
    val tag: String,
)

/** A phone on its side, [across] by [down] dp, for the test this is on. A small one without them. */
@Target(AnnotationTarget.FUNCTION)
annotation class OnItsSide(
    val across: Int = 800,
    val down: Int = 360,
)

/** An upright phone, [across] by [down] dp, for the test this is on. */
@Target(AnnotationTarget.FUNCTION)
annotation class Upright(
    val across: Int,
    val down: Int,
)

/** What an app has of a small upright phone with another beside it, 360 dp across and 390 down, for the test this is on. */
@Target(AnnotationTarget.FUNCTION)
annotation class InASplitScreen

/** The same with the other app's part the larger, 320 dp down. */
@Target(AnnotationTarget.FUNCTION)
annotation class InAShortSplitScreen

/**
 * Sets the phone as a test's [TwiceTheText], [TextAt], [PhoneIn], [OnItsSide], [Upright], [InASplitScreen] and [InAShortSplitScreen] say, and puts it
 * back after. It goes before the Compose rule, whose activity would be made again by the change. The language is set as the app's own, so
 * nothing else on the device changes.
 *
 * If a run is killed meanwhile: `adb shell settings put system font_scale 1.0`, and `adb shell wm size reset`.
 */
class PhoneRule : TestWatcher() {
    private companion object {
        /** More than the bars take of a phone's height, where the system leaves them out of it. */
        const val BARS = 100
    }

    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private var usualSize: Float? = null
    private var isInALanguage = false
    private var usualHeight: Int? = null

    override fun starting(description: Description) {
        val scale =
            2f.takeIf { description.getAnnotation(TwiceTheText::class.java) != null }
                ?: description.getAnnotation(TextAt::class.java)?.scale
        if (scale != null) {
            usualSize = context.resources.configuration.fontScale
            size(scale)
        }
        description.getAnnotation(PhoneIn::class.java)?.let {
            isInALanguage = true
            speak(LocaleList.forLanguageTags(it.tag))
            waitFor("The app hears of ${it.tag}") { locales[0].toLanguageTag() == it.tag }
        }
        description.getAnnotation(OnItsSide::class.java)?.let { turn(it.across, it.down) }
        description.getAnnotation(Upright::class.java)?.let {
            turnUpright(it.across, it.down)
        }
        if (description.getAnnotation(InASplitScreen::class.java) != null) {
            resize(360, 390)
            waitFor("The app has a part of the phone") { screenHeightDp <= 390 }
        }
        if (description.getAnnotation(InAShortSplitScreen::class.java) != null) {
            resize(360, 320)
            waitFor("The app has a small part of the phone") { screenHeightDp <= 320 }
        }
    }

    override fun finished(description: Description) {
        usualSize?.let(::size)
        if (isInALanguage) speak(LocaleList.getEmptyLocaleList())
        turnBack()
    }

    /** On its side as a test goes on, [across] by [down] dp. */
    fun turn(
        across: Int,
        down: Int,
    ) {
        resize(across, down)
        waitFor("The phone is on its side") {
            orientation == Configuration.ORIENTATION_LANDSCAPE && screenHeightDp <= down
        }
    }

    /** Upright as a test goes on, [across] by [down] dp. */
    fun turnUpright(
        across: Int,
        down: Int,
    ) {
        resize(across, down)
        waitFor("The phone is $across by $down") {
            screenWidthDp == across && screenHeightDp in down - BARS..down
        }
    }

    /** Upright again, as it is by itself. */
    fun turnBack() {
        val height = usualHeight ?: return
        shell("wm size reset")
        waitFor("The phone is as it was") { screenHeightDp == height }
        usualHeight = null
    }

    private fun resize(
        width: Int,
        height: Int,
    ) {
        if (usualHeight == null) usualHeight = context.resources.configuration.screenHeightDp
        val density = context.resources.displayMetrics.density
        shell("wm size ${(width * density).roundToInt()}x${(height * density).roundToInt()}")
    }

    private fun size(scale: Float) {
        val put = { shell("settings put system font_scale $scale") }
        put()
        waitFor("The text is $scale of its size") {
            // Android writes the size it has just passed on back to its settings (`Settings.System.putConfigurationForUser`). The one before
            // this can be written after it, and would stay.
            val set = Settings.System.getFloat(context.contentResolver, Settings.System.FONT_SCALE, 1f)
            if (fontScale != scale && set != scale) put()
            fontScale == scale
        }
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
