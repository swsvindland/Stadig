package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroChangingPlan
import dev.svindland.stadig.macro.shared.MacroPlanChange
import dev.svindland.stadig.macro.shared.MacroPlanChanges
import dev.svindland.stadig.macro.shared.MacroPlanResult
import dev.svindland.stadig.macro.shared.MacroTodayMore
import dev.svindland.stadig.macro.shared.MacroTodayState
import dev.svindland.stadig.macro.shared.MacroUpNextItem
import dev.svindland.stadig.macro.shared.MacroUpNextKinds
import dev.svindland.stadig.macro.shared.todayMore
import dev.svindland.stadig.macro.today.TodayContent
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList

/** The real Swift bridge, noting each change to the plan, whose answer can wait. */
private class HeldChanges(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val sent = CopyOnWriteArrayList<MacroPlanChange>()

    @Volatile
    var hold: CompletableDeferred<Unit>? = null

    override suspend fun changePlan(
        request: MacroPlanChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        sent += request
        return real.changePlan(request, nowMillis, zoneId).also { hold?.await() }
    }
}

/** What the plan has to say in Up next, over the real Swift core. */
class UpNextPlanTest {
    private lateinit var bridge: HeldChanges

    @get:Rule(order = 0)
    val app = ModelRule { HeldChanges(it).also { changes -> bridge = changes } }

    @get:Rule(order = 1)
    val rule = createComposeRule()

    /** The app on Today for the sample person with [seed], once the row's [button] is there and takes a tap. */
    private fun open(
        seed: String,
        button: String,
    ) {
        app.seed("-seedSampleData", seed)
        val arguments = LaunchArguments.parse(emptyList(), debug = true)
        show { RootScreen(app.model, arguments, clock = { app.now }) }
        waitFor(button)
        rule.letADoubleTapPass()
    }

    private fun show(
        fontScale: Float = 1f,
        width: Int? = null,
        content: @Composable () -> Unit,
    ) = rule.setContent {
        val base = LocalConfiguration.current
        val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(Locale.US)) } }
        CompositionLocalProvider(
            LocalConfiguration provides phones,
            LocalDensity provides Density(LocalDensity.current.density, fontScale),
        ) {
            MacroTheme { Box(if (width == null) Modifier else Modifier.width(width.dp).fillMaxHeight()) { content() } }
        }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitUntil(condition: () -> Boolean) = rule.waitUntil(timeoutMillis = READY_MILLIS, condition)

    private fun waitFor(tag: String) = waitUntil { exists(tag) }

    private fun tap(tag: String) {
        val node = if (exists("today.screen")) rule.reachOnToday(tag) else rule.onNodeWithTag(tag).performScrollTo()
        node.performClick()
    }

    private fun bounds(tag: String): Rect = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    private fun heard(tag: String): String {
        val config = rule.onNodeWithTag(tag).fetchSemanticsNode().config
        return config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString()
            ?: config.getOrNull(SemanticsProperties.Text).orEmpty().joinToString { it.text }
    }

    private fun more(): MacroTodayMore = (runBlocking { app.model.todayMore() } as BridgeResult.Ok).value

    private fun row(kind: String): MacroUpNextItem? = more().upNext.firstOrNull { it.kind == kind }

    // MARK: The week's check-in

    /** The third answer puts it away, and until then a chip turns as it's tapped. */
    @Test
    fun answerAllThreeOnTodayAndItsPutAway() {
        open("-seedManagedCut", "checkIn.hunger.some")
        val row = checkNotNull(row(MacroUpNextKinds.CHECK_IN))
        val at = more().upNext.indexOf(row)
        val words = heard("today.upNext.$at.words")
        assertTrue(words, words.startsWith("Weekly check-in") && words.endsWith(checkNotNull(row.detail)))
        tap("checkIn.hunger.some")
        tap("checkIn.tiredness.fine")
        for (chip in listOf("hunger.some", "tiredness.fine")) rule.onNodeWithTag("checkIn.$chip").assertIsSelected()
        waitUntil { row(MacroUpNextKinds.CHECK_IN)?.questions?.questions?.count { it.chosen != null } == 2 }
        rule.onNodeWithTag("checkIn.hunger.some").assertIsSelected()
        tap("checkIn.keepGoing.yes")
        waitUntil { !exists("checkIn.keepGoing.yes") }
        assertEquals(null, row(MacroUpNextKinds.CHECK_IN))
        assertFalse("There's nothing to say of it", exists("toast") || exists("root.problem"))
    }

    @Test
    fun gotItPutsItAway() {
        app.seed("-seedSampleData", "-seedManagedCut")
        val row = checkNotNull(row(MacroUpNextKinds.CHECK_IN))
        val button = "today.upNext.${more().upNext.indexOf(row)}.action"
        open("-seedManagedCut", button)
        assertEquals("Put the check-in away", heard(button))
        tap(button)
        waitUntil { !exists("checkIn.hunger.some") }
        assertEquals(listOf(MacroPlanChanges.GOT_IT), bridge.sent.map { it.kind })
    }

    // MARK: What was found and decided

    @Test
    fun keepingThePlanTakesTheCardAndTheRowAway() {
        open("-seedPlanCheck", "today.upNext.0.action")
        assertEquals("Review the plan change", heard("today.upNext.0.action"))
        tap("today.upNext.0.action")
        waitFor("plan.keepPlan")
        rule.letADoubleTapPass()
        tap("plan.keepPlan")
        waitUntil { !exists("plan.check") }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.today").performClick()
        waitFor("today.screen")
        waitUntil {
            row(MacroUpNextKinds.PLAN_CHECK) == null &&
                !(exists("today.upNext.0.action") && heard("today.upNext.0.action").startsWith("Review"))
        }
    }

    /** The button takes no other tap until the page has read what it did, and then there's only the plan to look at. */
    @Test
    fun keepCuttingFromToday() {
        open("-seedCutDecision", "upNext.keepCutting")
        val row = checkNotNull(row(MacroUpNextKinds.DECISION))
        assertEquals("${row.title}. ${row.detail}", heard("upNext.decision"))
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        tap("upNext.keepCutting")
        waitUntil { bridge.sent.isNotEmpty() }
        rule.onNodeWithTag("upNext.keepCutting").assertIsNotEnabled()
        hold.complete(Unit)
        waitUntil { !exists("upNext.keepCutting") }
        assertEquals(
            listOf(MacroChangingPlan(MacroPlanChanges.KEEP_CUTTING, checkNotNull(row.of))),
            bridge.sent.map { MacroChangingPlan(it.kind, it.of) },
        )
        assertEquals("See the plan", heard("today.upNext.0.action"))
        rule.letADoubleTapPass()
        tap("today.upNext.0.action")
        waitFor("plan.screen")
    }

    /** With the new goal in it, and under the sheet the goals have changed. */
    @Test
    fun changeGoalOpensReplan() {
        open("-seedFinishLine", "upNext.changeGoal")
        tap("upNext.changeGoal")
        waitFor("replan.use")
        assertEquals(listOf(MacroPlanChanges.CHANGE_GOAL), bridge.sent.map { it.kind })
        rule.letADoubleTapPass()
        rule.onNodeWithTag("replan.cancel").performClick()
        waitUntil { !exists("replan.sheet") }
        waitFor("upNext.goalsChanged")
        assertFalse(exists("upNext.changeGoal"))
        rule.letADoubleTapPass()
        tap("today.upNext.0.action")
        waitFor("replan.use")
    }

    @Test
    fun notNowTakesTheOfferAway() {
        open("-seedFinishLine", "upNext.notNow")
        assertEquals("Not now: keep your goals as they are", heard("upNext.notNow"))
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        tap("upNext.notNow")
        waitUntil { bridge.sent.isNotEmpty() }
        // One is instead of the other.
        rule.onNodeWithTag("upNext.notNow").assertIsNotEnabled()
        rule.onNodeWithTag("upNext.changeGoal").assertIsNotEnabled()
        hold.complete(Unit)
        waitUntil { !exists("upNext.notNow") }
        assertFalse(exists("upNext.decision") || exists("replan.sheet"))
    }

    // MARK: Its size

    /** Two buttons are under the words, and what the plan has to say is whole. */
    @Test
    fun twoButtonsGoUnderTheWords() {
        app.seed("-seedSampleData", "-seedFinishLine")
        page(fontScale = 1f, MacroUpNextKinds.DECISION)
        val (words, change, not) = listOf("upNext.decision", "upNext.changeGoal", "upNext.notNow").map(::bounds)
        assertTrue(words.bottom <= change.top + 0.5f && change.top == not.top && change.right < not.left)
        rule.assertNothingIsCut(atLeast = 20)
    }

    @Test
    fun theQuestionsAreWholeAtTwiceTheFont() {
        app.seed("-seedSampleData", "-seedManagedCut")
        page(fontScale = 2f, MacroUpNextKinds.CHECK_IN)
        assertTrue(bounds("checkIn.hunger.some").bottom <= bounds("checkIn.hunger.aLot").top + 0.5f)
        rule.assertNothingIsCut(atLeast = 20)
    }

    /** Today on a small phone, with this row alone: the week's check-in may be cut to two lines, as on iOS. */
    private fun page(
        fontScale: Float,
        kind: String,
    ) {
        val screen = (runBlocking { app.model.today() } as BridgeResult.Ok).value
        val more = more().let { it.copy(upNext = listOf(checkNotNull(row(kind)))) }
        show(fontScale, width = 320) {
            TodayContent(MacroTodayState(screen, null, more), emptySet(), emptyMap(), todayTaps())
        }
        waitFor("today.upNext")
    }
}
