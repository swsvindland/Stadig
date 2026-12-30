package dev.svindland.stadig.macro

import android.content.Intent
import android.os.SystemClock
import android.view.KeyEvent
import android.view.WindowInsets.Type
import android.view.WindowManager.LayoutParams
import androidx.activity.ComponentActivity
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test

/**
 * FOR THE TRY ONLY: where setup's Continue is, moment by moment, as the weight's keyboard comes and goes: closed as a test closes it, and by
 * Back as a person does. Always red: it says what it saw. All in pixels of the window.
 */
private class SetupsFoot(
    private val rule: ComposeTestRule,
) {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    private fun node(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode()

    private fun SemanticsNode.inWindow(): String {
        val top = layoutInfo.coordinates.positionInWindow().y
        return "${top.toInt()}-${(top + size.height).toInt()}"
    }

    private fun asks(): String {
        var said = ""
        val page = node("onboarding.continue")
        rule.runOnUiThread {
            val root = (page.root as ViewRootForTest).view.rootView
            val asks = root.layoutParams as LayoutParams
            val insets = root.rootWindowInsets
            val (top, foot) = insets.getInsets(Type.statusBars()).top to insets.getInsets(Type.navigationBars()).bottom
            said = "mode ${asks.softInputMode.toString(16)} fits ${asks.fitInsetsTypes.toString(16)} bars $top+$foot dpi " +
                "${root.resources.configuration.densityDpi} density ${root.resources.displayMetrics.density}"
        }
        return said
    }

    private fun look(): String {
        val button = node("onboarding.continue")
        val field = node("onboarding.weight")
        var window = ""
        rule.runOnUiThread {
            val page = (button.root as ViewRootForTest).view
            val slid = -IntArray(2).also(page.rootView::getLocationInWindow)[1]
            val top = IntArray(2).also(page::getLocationInWindow)[1]
            val keyboard = page.rootView.rootWindowInsets.getInsets(Type.ime()).bottom
            window = "kb $keyboard slid $slid page $top-${top + page.height} of ${page.rootView.height}"
        }
        return "$window Continue ${button.inWindow()} weight ${field.inWindow()}"
    }

    /** Each different look from now until nothing has changed for [still] ms, and at least [least] ms. The middle of many is left out. */
    private fun watch(
        least: Long,
        still: Long = 1_500,
    ): String {
        val seen = mutableListOf(look())
        val from = SystemClock.uptimeMillis()
        var changed = from
        while (SystemClock.uptimeMillis() - from < least || SystemClock.uptimeMillis() - changed < still) {
            if (SystemClock.uptimeMillis() - from > 20_000) break
            SystemClock.sleep(30)
            val now = look()
            if (now != seen.last()) {
                seen += now
                changed = SystemClock.uptimeMillis()
            }
        }
        val few = if (seen.size <= 5) seen else seen.take(3) + "..${seen.size}.." + seen.takeLast(2)
        return few.joinToString(" > ")
    }

    /** From About you, whose goal is there. */
    fun say() {
        rule.onNodeWithTag("onboarding.goal.leaner").performScrollTo().performClick()
        rule.waitUntil("Continue goes on", READY_MILLIS) {
            runCatching { rule.onNodeWithTag("onboarding.continue").assertIsEnabled() }.isSuccess
        }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.continue").performClick()
        rule.waitUntil("The weight", READY_MILLIS) {
            rule.onAllNodesWithTag("onboarding.weight").fetchSemanticsNodes().isNotEmpty()
        }
        rule.letADoubleTapPass()
        val said = mutableListOf(asks(), "BEFORE ${watch(1_000)}")
        rule.onNodeWithTag("onboarding.weight").performClick()
        said += "UP ${watch(6_000)}"
        rule.onNodeWithTag("onboarding.weight").performTextInput("180")
        said += "TYPED ${watch(1_000)}"
        Espresso.closeSoftKeyboard()
        said += "CLOSED ${watch(4_000)}"
        rule.onNodeWithTag("onboarding.weight").performClick()
        said += "UP AGAIN ${watch(6_000)}"
        instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        said += "BACK ${watch(4_000)}"
        fail("READ ${said.joinToString(" | ")}")
    }
}

/** FOR THE TRY ONLY: in the window of the app's own activity. */
class SetupsFootTryTest {
    @get:Rule
    val rule = createEmptyComposeRule()

    @Test
    fun inTheAppsOwnActivity() {
        val app = InstrumentationRegistry.getInstrumentation().targetContext
        val arguments = arrayOf("-inMemoryStore", "-onboardingStep", "about")
        val intent = Intent(app, MainActivity::class.java).putExtra("args", arguments)
        ActivityScenario.launch<MainActivity>(intent).use {
            rule.waitUntil("About you", READY_MILLIS) {
                rule.onAllNodesWithTag("onboarding.goal.leaner").fetchSemanticsNodes().isNotEmpty()
            }
            SetupsFoot(rule).say()
        }
    }
}

/** FOR THE TRY ONLY: in the window that TargetsSheetTest had. */
class BareFootTryTest {
    @get:Rule(order = 0)
    val app = ModelRule()

    @get:Rule(order = 1)
    val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun inABareActivity() {
        val parsed = LaunchArguments.parse(listOf("-onboardingStep", "about"), debug = true)
        rule.setContent { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
        rule.waitUntil("About you", READY_MILLIS) {
            rule.onAllNodesWithTag("onboarding.goal.leaner").fetchSemanticsNodes().isNotEmpty()
        }
        SetupsFoot(rule).say()
    }
}
