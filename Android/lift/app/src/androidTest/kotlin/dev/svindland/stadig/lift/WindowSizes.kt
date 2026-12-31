package dev.svindland.stadig.lift

import android.os.ParcelFileDescriptor
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue
import org.junit.rules.ExternalResource
import kotlin.math.roundToInt

/** The windows every page is tried in, in dp, by the names `android-shot` has for them (`SIZE`, Scripts/android.sh). */
enum class WindowSize(
    val across: Int,
    val down: Int,
) {
    /** A phone on its side, and the smallest one. */
    Side(914, 411),
    SideSmall(640, 360),

    /** A phone unfolded, as wide as it's tall, and the widest of those that Android 12 gives this phone too. */
    Fold(788, 788),
    FoldSmall(640, 640),

    Tablet(1280, 800),
    TabletUpright(800, 1280),
}

/**
 * Gives the phone another size while a test runs, as a turn or a fold does, and its own back after. The density stays, since another one
 * has the activity made again. Android holds a size to a multiple of the screen there is: this checkout's emulator gives all of these, and
 * the one at Android 12, which allows twice each side, only [WindowSize.SideSmall] and [WindowSize.FoldSmall]. The others are to be had
 * there with [HALF_AS_SHARP].
 *
 * If a run is killed meanwhile: `adb shell wm size reset`, and `adb shell wm density reset`.
 */
class WindowSizes : ExternalResource() {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val resources = instrumentation.targetContext.resources
    private var usual: Pair<Int, Int>? = null
    private var sharper = false

    /** How sharp the phone is by itself. */
    val own = resources.displayMetrics.densityDpi

    fun resize(size: WindowSize) = resize(size.across, size.down)

    /** To a size that not every page is tried in, in dp. With [dpi] it's that sharp too, so nothing of the app may be open then. */
    fun resize(
        across: Int,
        down: Int,
        dpi: Int? = null,
    ) {
        if (usual == null) usual = now()
        if (dpi != null) {
            sharper = true
            shell("wm density $dpi")
            waitFor("$dpi dpi") { resources.displayMetrics.densityDpi == dpi }
        }
        val density = resources.displayMetrics.density
        shell("wm size ${(across * density).roundToInt()}x${(down * density).roundToInt()}")
        waitFor("$across by $down") { (isAcross, isDown) ->
            isAcross in across - BARS..across && isDown in down - BARS..down
        }
    }

    override fun after() {
        val before = usual ?: return
        shell("wm size reset")
        if (sharper) shell("wm density reset")
        waitFor("The phone's own size") { it == before }
    }

    private fun now() = resources.configuration.run { screenWidthDp to screenHeightDp }

    private fun waitFor(
        what: String,
        isIt: (Pair<Int, Int>) -> Boolean,
    ) {
        val end = System.nanoTime() + 15_000_000_000
        while (!isIt(now())) {
            assertTrue("$what within 15 seconds, not ${now()}", System.nanoTime() < end)
            Thread.sleep(50)
        }
    }

    private fun shell(command: String) {
        val output = instrumentation.uiAutomation.executeShellCommand(command)
        ParcelFileDescriptor.AutoCloseInputStream(output).use { val _ = it.readBytes() }
    }

    companion object {
        /** As many dots to an inch as give each window at Android 12 too. None is less than 400 dp a side by that: Android has no smaller screen. */
        const val HALF_AS_SHARP = 80

        /** More than the bars take of a side, where the system leaves them out: of the height, or of the width with the buttons there. */
        private const val BARS = 100
    }
}
