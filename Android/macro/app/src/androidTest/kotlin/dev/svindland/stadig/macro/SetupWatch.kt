package dev.svindland.stadig.macro

import android.view.View
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.test.ComposeTimeoutException
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.shared.MacroOnboardingViewModel

/**
 * What setup was doing when a wait ran out, for the failure to say: a timeout alone doesn't tell a tap that never reached its
 * button from an answer Swift never gave. (It was the tap: aimed at Continue as the keyboard came, it landed where the button
 * had been.) [page] and [setup] are asked on the main thread, and may have nothing to give.
 */
class SetupWatch(
    private val rule: ComposeTestRule,
    private val page: () -> View?,
    private val setup: () -> MacroOnboardingViewModel?,
) {
    private var lastTap = "none"

    /** Notes where the button [tag] is as it's about to be tapped. */
    fun aimingAt(tag: String) {
        lastTap = "$tag, ${where(tag)}"
    }

    /** Runs [wait], and has a timeout say where things stood. */
    fun explaining(wait: () -> Unit) =
        try {
            wait()
        } catch (timeout: ComposeTimeoutException) {
            throw AssertionError("${timeout.message}\n${now()}", timeout)
        }

    private fun now(): String {
        val state = onMain { setup()?.state?.value }
        return """
            setup: step ${state?.screen?.step}, busy ${state?.busy}, problem ${state?.problem}, weight '${state?.answers?.weightText}'
            now: ${where("onboarding.continue")}
            the last tap was aimed at: $lastTap
            """.trimIndent()
    }

    private fun where(tag: String) = "$tag at ${bounds(tag)}, the keyboard ${keyboard()}px"

    /** Where [tag] is on the page: none when it isn't there. */
    fun bounds(tag: String): List<Rect> = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().map { it.boundsInRoot }

    /** How tall the keyboard over the page is, as the system last said: 0 without one, null without a page. */
    fun keyboard(): Int? =
        onMain {
            val insets = page()?.let(ViewCompat::getRootWindowInsets)
            insets?.getInsets(WindowInsetsCompat.Type.ime())?.bottom
        }

    private fun <T> onMain(read: () -> T?): T? {
        var value: T? = null
        InstrumentationRegistry.getInstrumentation().runOnMainSync { value = read() }
        return value
    }
}
