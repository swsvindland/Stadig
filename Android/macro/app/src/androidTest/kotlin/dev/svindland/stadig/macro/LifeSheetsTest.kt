package dev.svindland.stadig.macro

import android.os.SystemClock
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.test.espresso.Espresso
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroFinishLineSave
import dev.svindland.stadig.macro.shared.MacroLifeKinds
import dev.svindland.stadig.macro.shared.MacroLifeSave
import dev.svindland.stadig.macro.shared.MacroPlanResult
import dev.svindland.stadig.macro.shared.MacroPlanScreen
import dev.svindland.stadig.macro.shared.plan
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

/** The real bridge, with a save that fails when a test asks for one. */
private class Saves(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val failsASave = AtomicBoolean(false)
    val lines = CopyOnWriteArrayList<MacroFinishLineSave>()
    val lives = CopyOnWriteArrayList<MacroLifeSave>()

    override suspend fun saveFinishLine(
        save: MacroFinishLineSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        lines += save
        if (failsASave.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.saveFinishLine(save, nowMillis, zoneId)
    }

    override suspend fun saveLifeMode(
        save: MacroLifeSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        lives += save
        if (failsASave.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.saveLifeMode(save, nowMillis, zoneId)
    }
}

/** The finish line and the life modes, set on Plan over the real Swift core. Its day is Wednesday, December 16, 2026. */
class LifeSheetsTest {
    private lateinit var bridge: Saves

    @get:Rule(order = 0)
    val app = ModelRule { real -> Saves(real).also { bridge = it } }

    @get:Rule(order = 1)
    val phone = PhoneRule()

    @get:Rule(order = 2)
    val rule = createComposeRule()

    /** Plan, of the sample person as [seeds] have them. */
    private fun open(
        vararg seeds: String,
        shows: String = "settings.startLifeMode",
        sheet: String? = null,
    ) {
        app.seed("-seedSampleData", *seeds)
        val asked = if (sheet == null) emptyList() else listOf("-sheet", sheet)
        val parsed = LaunchArguments.parse(listOf("-tab", "plan") + asked, debug = true)
        rule.setContent { MacroTheme { RootScreen(app.model, parsed, clock = { app.now }) } }
        waitFor(shows)
        rule.letADoubleTapPass()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil { exists(tag) }

    private fun waitUntilGone(tag: String) = waitUntil { !exists(tag) }

    private fun press(tag: String) = rule.onNodeWithTag(tag).performScrollTo().performClick()

    private fun onPlan(tag: String) = rule.reachOnPlan(tag).performClick()

    private fun twice(tag: String) =
        rule.onNodeWithTag(tag).performTouchInput {
            repeat(2) {
                down(center)
                up()
                advanceEventTime(60)
            }
        }

    private fun words(tag: String): String =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            .orEmpty()
            .joinToString { it.text }

    private fun plan(): MacroPlanScreen = runBlocking { app.model.plan() as BridgeResult.Ok }.value

    /** Starts one from the menu, and has its sheet up. */
    private fun start(choice: String) {
        onPlan("settings.startLifeMode")
        waitFor("settings.lifeMode.$choice")
        rule.onNodeWithTag("settings.lifeMode.$choice").performClick()
        waitFor("lifeMode.start")
        rule.letADoubleTapPass()
    }

    /** Picks [day], as the calendar says it to a reader, for the [date] of the sheet. */
    private fun pick(
        date: String,
        day: String,
    ) {
        press("lifeMode.$date")
        waitFor("lifeMode.$date.calendar")
        rule.letADoubleTapPass()
        rule.onNode(hasText(day, substring = true)).performClick()
        rule.onNodeWithTag("lifeMode.$date.ok").performClick()
        waitUntilGone("lifeMode.$date.calendar")
        rule.letADoubleTapPass()
    }

    /** Has the finish line's sheet up, with its keyboard, which comes by itself. */
    private fun openTheLine() {
        onPlan("plan.finishLine")
        waitFor("finishLine.field")
        rule.waitForTheKeyboard("finishLine.sheet")
        rule.letADoubleTapPass()
    }

    /** With it up on a small phone there's less in sight of the finish line's sheet than its largest text is tall. */
    private fun closeTheKeyboard() {
        val foot = {
            rule
                .onNodeWithTag("finishLine.sheet")
                .fetchSemanticsNode()
                .boundsInWindow.bottom
        }
        val above = foot()
        var last = above
        Espresso.closeSoftKeyboard()
        waitUntil {
            SystemClock.sleep(SETTLES)
            val now = foot()
            (now > above && now == last).also { last = now }
        }
    }

    /** Types a waist, and waits until Swift has said whether it [canBeSet]. */
    private fun type(
        waist: String,
        canBeSet: Boolean,
    ) {
        rule.onNodeWithTag("finishLine.field").performTextReplacement(waist)
        waitUntil {
            val save = rule.onNodeWithTag("finishLine.save")
            runCatching { if (canBeSet) save.assertIsEnabled() else save.assertIsNotEnabled() }.isSuccess
        }
    }

    // Life

    @Test
    fun startAndEndAnIllness() {
        open("-seedPlan")
        val before = plan().targets?.kcal
        start("ill")
        assertFalse("It runs until it's better", exists("lifeMode.end"))
        assertFalse("There's nothing to end yet", exists("lifeMode.endToday"))
        twice("lifeMode.save")
        waitUntilGone("lifeMode.sheet")
        waitFor("settings.lifeMode")
        assertEquals("One period", 1, bridge.lives.size)
        assertEquals("Illness, ongoing", words("settings.lifeMode"))
        waitUntil { plan().targets?.kcal != before }
        rule.letADoubleTapPass()
        onPlan("settings.lifeMode")
        waitFor("lifeMode.endToday")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("lifeMode.endToday").performClick()
        waitUntilGone("lifeMode.sheet")
        // Today is in it still.
        waitUntil { words("settings.lifeMode") == "Illness, until Wed, Dec 16" }
        rule.letADoubleTapPass()
        onPlan("settings.lifeMode")
        waitFor("lifeMode.delete")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("lifeMode.delete").performScrollTo().performClick()
        waitUntilGone("lifeMode.sheet")
        waitUntilGone("settings.lifeMode")
        assertEquals(before, plan().targets?.kcal)
    }

    @Test
    fun aVacationShowsOnToday() {
        open("-seedPlan")
        start("vacation")
        rule.onNodeWithTag("lifeMode.save").performClick()
        waitUntilGone("lifeMode.sheet")
        waitUntil { exists("settings.lifeMode") && words("settings.lifeMode") == "Vacation, until Tue, Dec 22" }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.today").performClick()
        waitUntil { exists("today.date") && "Vacation" in words("today.date") }
    }

    /** The calendar has no day before the start for the end, and a start past the end takes it along. */
    @Test
    fun theEndCantComeBeforeTheStart() {
        open(sheet = "lifeMode", shows = "lifeMode.end")
        pick("start", "December 28, 2026")
        waitUntil { "Mon, Dec 28" in words("lifeMode.end") }
        press("lifeMode.end")
        waitFor("lifeMode.end.calendar")
        rule.onNode(hasText("December 27, 2026", substring = true)).assertIsNotEnabled()
        rule.onNode(hasText("December 28, 2026", substring = true)).assertIsEnabled()
        rule.letADoubleTapPass()
        rule.onNodeWithTag("lifeMode.end.cancel").performClick()
        waitUntilGone("lifeMode.end.calendar")
        rule.letADoubleTapPass()
        pick("end", "December 31, 2026")
        waitUntil { "Thu, Dec 31" in words("lifeMode.end") }
        rule.onNodeWithTag("lifeMode.save").performClick()
        waitUntilGone("lifeMode.sheet")
        assertEquals(listOf("2026-12-31"), plan().life?.map { it.end })
        waitFor("settings.lifeMode")
        rule.letADoubleTapPass()
        onPlan("settings.lifeMode")
        waitFor("lifeMode.delete")
        assertFalse("It hasn't begun", exists("lifeMode.endToday"))
    }

    @Test
    fun anIllnessCanHaveAnEnd() {
        open()
        start("ill")
        press("lifeMode.openEnded")
        waitFor("lifeMode.end")
        rule.onNodeWithTag("lifeMode.save").performClick()
        waitUntilGone("lifeMode.sheet")
        val life = checkNotNull(plan().life).single()
        assertEquals(MacroLifeKinds.ILLNESS, life.kind)
        assertTrue("The day that was shown", life.end != null)
    }

    @Test
    fun aSaveThatFailsIsSaidInTheSheet() {
        open()
        start("crunch")
        bridge.failsASave.set(true)
        rule.onNodeWithTag("lifeMode.save").performClick()
        waitFor("lifeMode.problem")
        rule.onNodeWithTag("lifeMode.problem").assertTextEquals("Couldn't finish saving your choice")
        assertFalse("The root is behind it", exists("root.problem"))
        rule.letADoubleTapPass()
        press("lifeMode.tryAgain")
        waitUntilGone("lifeMode.sheet")
        waitFor("settings.lifeMode")
        assertEquals(1, plan().life?.size)
    }

    // The finish line

    @Test
    fun setAFinishLineAndGoBack() {
        open("-seedFinishLine", shows = "plan.finishLine")
        val standard = "Finish line · 83 cm · Default, 0.46 of your height: where cutting stops"
        assertEquals(standard, words("plan.finishLine"))
        openTheLine()
        assertFalse("It's the default already", exists("finishLine.default"))
        type("8", canBeSet = false)
        type("86", canBeSet = true)
        twice("finishLine.save")
        waitUntilGone("finishLine.sheet")
        waitUntil { words("plan.finishLine") == "Finish line · 86 cm, Your own: where cutting stops" }
        assertEquals(1, bridge.lines.size)
        rule.letADoubleTapPass()
        openTheLine()
        press("finishLine.default")
        waitUntilGone("finishLine.sheet")
        waitUntil { words("plan.finishLine") == standard }
    }

    /** The keyboard comes by itself, so nobody has put the caret anywhere: it's after the number that's there. */
    @Test
    fun whatsTypedGoesOnFromTheNumber() {
        open("-seedFinishLine", shows = "plan.finishLine")
        openTheLine()
        rule.onNodeWithTag("finishLine.field").performTextInput(".5")
        rule.onNodeWithTag("finishLine.field").assert(hasText("83.5"))
        waitUntil { runCatching { rule.onNodeWithTag("finishLine.save").assertIsEnabled() }.isSuccess }
        rule.onNodeWithTag("finishLine.save").performClick()
        waitUntilGone("finishLine.sheet")
        waitUntil { "83.5 cm" in words("plan.finishLine") }
    }

    /** On a keyboard with keys, Enter is Save, and nothing where Save is off. */
    @Test
    fun enterSavesTheFinishLine() {
        open("-seedFinishLine", shows = "plan.finishLine")
        openTheLine()
        type("8", canBeSet = false)
        rule.onNodeWithTag("finishLine.field").performKeyInput { pressKey(Key.Enter) }
        rule.waitForIdle()
        assertEquals(0, bridge.lines.size)
        type("86", canBeSet = true)
        rule.onNodeWithTag("finishLine.field").performKeyInput { pressKey(Key.Enter) }
        waitUntilGone("finishLine.sheet")
        waitUntil { "86 cm" in words("plan.finishLine") }
        assertEquals(1, bridge.lines.size)
    }

    // Their size

    @Test
    @TwiceTheText
    fun atTwiceTheFontNothingIsCut() {
        open("-seedFinishLine", shows = "plan.finishLine")
        openTheLine()
        closeTheKeyboard()
        rule.assertNothingIsCut(atLeast = 6, sheet = "finishLine.sheet")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("finishLine.cancel").performClick()
        waitUntilGone("finishLine.sheet")
        rule.letADoubleTapPass()
        start("ill")
        press("lifeMode.openEnded")
        waitFor("lifeMode.end")
        rule.assertNothingIsCut(atLeast = 9, sheet = "lifeMode.sheet")
    }

    @Test
    @OnItsSide
    fun onItsSideTheFinishLineCanBeSaved() {
        open("-seedFinishLine", shows = "plan.finishLine")
        openTheLine()
        type("86", canBeSet = true)
        rule
            .onNodeWithTag("finishLine.save")
            .performScrollTo()
            .assertIsDisplayed()
            .performClick()
        waitUntilGone("finishLine.sheet")
        waitUntil { "86 cm" in words("plan.finishLine") }
    }

    private companion object {
        /** The sheet stands once it's where it was this long ago. */
        const val SETTLES = 100L
    }
}
