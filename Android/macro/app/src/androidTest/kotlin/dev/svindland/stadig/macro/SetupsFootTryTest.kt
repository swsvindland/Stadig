package dev.svindland.stadig.macro

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.SystemClock
import android.view.KeyEvent
import android.view.WindowInsets.Type
import android.view.WindowManager.LayoutParams
import androidx.activity.ComponentActivity
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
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
 * FOR THE TRY ONLY: where setup's Continue is, moment by moment, as the weight's keyboard comes and goes: closed as a test closes it, by the
 * phone's own Back, and by a key's. Always red: it says what it saw, whatever goes wrong on the way. All in pixels of the window.
 */
private class SetupsFoot(
    private val rule: ComposeTestRule,
) {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()

    private val said = mutableListOf<String>()

    private fun nodes(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes()

    /** What there is of setup's, by its tags. */
    private fun page(): String =
        rule
            .onAllNodes(
                SemanticsMatcher("setup's") {
                    it.config.getOrNull(SemanticsProperties.TestTag)?.startsWith("onboarding.") ==
                        true
                },
            ).fetchSemanticsNodes()
            .joinToString { it.config[SemanticsProperties.TestTag].removePrefix("onboarding.") }

    private fun SemanticsNode.inWindow(): String {
        val top = layoutInfo.coordinates.positionInWindow().y
        return "${top.toInt()}-${(top + size.height).toInt()}"
    }

    private fun asks(): String {
        var said = ""
        val page = nodes("onboarding.continue").single()
        rule.runOnUiThread {
            val root = (page.root as ViewRootForTest).view.rootView
            val asks = root.layoutParams as LayoutParams
            val insets = root.rootWindowInsets
            val (top, foot) = insets.getInsets(Type.statusBars()).top to insets.getInsets(Type.navigationBars()).bottom
            said = "mode ${asks.softInputMode.toString(16)} fits ${asks.fitInsetsTypes.toString(16)} bars $top+$foot"
        }
        return said
    }

    private fun look(): String {
        val button = nodes("onboarding.continue").singleOrNull() ?: return "NO CONTINUE but ${page()}"
        val field = nodes("onboarding.weight").singleOrNull()
        var window = ""
        rule.runOnUiThread {
            val page = (button.root as ViewRootForTest).view
            val slid = -IntArray(2).also(page.rootView::getLocationInWindow)[1]
            val top = IntArray(2).also(page::getLocationInWindow)[1]
            val keyboard =
                page.rootView.rootWindowInsets
                    .getInsets(Type.ime())
                    .bottom
            window = "kb $keyboard slid $slid page $top-${top + page.height} of ${page.rootView.height}"
        }
        val weight =
            field?.run { inWindow() + if (config.getOrNull(SemanticsProperties.Focused) == true) " focused" else "" }
                ?: "GONE, there's ${page()}"
        return "$window Continue ${button.inWindow()} weight $weight"
    }

    /** Each different look from now until nothing has changed for 1.5 s, and at least [least] ms. The middle of many is left out. */
    private fun watch(least: Long): String {
        val seen = mutableListOf(look())
        val from = SystemClock.uptimeMillis()
        var changed = from
        while (SystemClock.uptimeMillis() - from < least || SystemClock.uptimeMillis() - changed < 1_500) {
            if (SystemClock.uptimeMillis() - from > 20_000) break
            SystemClock.sleep(30)
            val now = look()
            if (now != seen.last()) {
                seen += now
                changed = SystemClock.uptimeMillis()
            }
        }
        val few = if (seen.size <= 4) seen else seen.take(2) + "..${seen.size}.." + seen.takeLast(2)
        return "${few.joinToString(" > ")} phone's ${isKeyboardUp()}"
    }

    /** What's to be seen after [does]. False when the weight has gone from the page, or it went wrong. */
    private fun step(
        name: String,
        least: Long = 4_000,
        does: () -> Unit,
    ): Boolean {
        val went =
            runCatching {
                does()
                watch(least)
            }
        said +=
            "$name ${went.getOrElse {
                "THREW ${it.javaClass.simpleName} ${it.message?.take(
                    160,
                )}, there's ${runCatching(::page).getOrNull()}"
            }}"
        return went.isSuccess && runCatching { nodes("onboarding.weight").isNotEmpty() }.getOrDefault(false)
    }

    private fun tap() {
        rule.onNodeWithTag("onboarding.weight").performClick()
    }

    /** From About you, whose goal is there. */
    fun say() {
        rule.onNodeWithTag("onboarding.goal.leaner").performScrollTo().performClick()
        rule.waitUntil("Continue goes on", READY_MILLIS) {
            runCatching { rule.onNodeWithTag("onboarding.continue").assertIsEnabled() }.isSuccess
        }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("onboarding.continue").performClick()
        rule.waitUntil("The weight", READY_MILLIS) { nodes("onboarding.weight").isNotEmpty() }
        rule.letADoubleTapPass()
        said += asks()
        val _ =
            step("BEFORE", 1_000) {} &&
                step("TAP") { tap() } &&
                step("TYPED", 1_000) { rule.onNodeWithTag("onboarding.weight").performTextInput("180") } &&
                step("CLOSED") { Espresso.closeSoftKeyboard() } &&
                step("TAP 2") { tap() } &&
                step(
                    "BACK",
                ) { instrumentation.uiAutomation.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK) } &&
                step("TAP 3") { tap() } &&
                step("KEY BACK") { instrumentation.sendKeyDownUpSync(KeyEvent.KEYCODE_BACK) }
        fail("READ ${said.joinToString(" | ")}")
    }
}

private fun ComposeTestRule.waitForAboutYou() =
    waitUntil(
        "About you",
        READY_MILLIS,
    ) { onAllNodesWithTag("onboarding.goal.leaner").fetchSemanticsNodes().isNotEmpty() }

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
            rule.waitForAboutYou()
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
        rule.waitForAboutYou()
        SetupsFoot(rule).say()
    }
}

/** FOR THE TRY ONLY: in the window that TargetsSheetTest has now. */
class AskedFootTryTest {
    @get:Rule(order = 0)
    val app = ModelRule()

    @get:Rule(order = 1)
    val appsWindow = AppsWindow()

    @get:Rule(order = 2)
    val rule = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun inTheAppsWindow() {
        val parsed = LaunchArguments.parse(listOf("-onboardingStep", "about"), debug = true)
        rule.setContent { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
        rule.waitForAboutYou()
        SetupsFoot(rule).say()
    }
}
