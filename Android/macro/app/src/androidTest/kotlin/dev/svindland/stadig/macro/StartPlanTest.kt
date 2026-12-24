package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.macro.plan.PlanContent
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroOffers
import dev.svindland.stadig.macro.shared.MacroPlanResult
import dev.svindland.stadig.macro.shared.MacroPlanScreen
import dev.svindland.stadig.macro.shared.MacroPlanStart
import dev.svindland.stadig.macro.shared.MacroPlanState
import dev.svindland.stadig.macro.shared.plan
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/** The real Swift bridge, except for a start that's told to fail, or whose answer waits. */
private class Starts(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val sent = CopyOnWriteArrayList<MacroPlanStart>()
    val failsOne = AtomicBoolean(false)

    /** A start's answer waits for it, with the plan in force by then. */
    @Volatile
    var hold: CompletableDeferred<Unit>? = null

    override suspend fun startPlan(
        request: MacroPlanStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        sent += request
        if (failsOne.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.startPlan(request, nowMillis, zoneId).also { hold?.await() }
    }
}

/** Starting a plan from Plan, over the real Swift core with the sample person, whose assessment is over. */
class StartPlanTest {
    private lateinit var bridge: Starts

    @get:Rule(order = 0)
    val app = ModelRule { real -> Starts(real).also { bridge = it } }

    @get:Rule(order = 1)
    val rule = createComposeRule()

    /** The app on its Plan tab, over the sample person with [seed] besides. */
    private fun open(vararg seed: String) {
        app.seed("-seedSampleData", *seed)
        val arguments = LaunchArguments.parse(listOf("-tab", "plan"), debug = true)
        show { RootScreen(app.model, arguments, clock = { app.now }) }
        waitFor("plan.start")
        rule.letADoubleTapPass()
    }

    /** What Swift sends for the sample person. */
    private fun sent(vararg seed: String): MacroPlanScreen {
        app.seed("-seedSampleData", *seed)
        return (runBlocking { app.model.plan() } as BridgeResult.Ok).value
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
            MacroTheme {
                Box(if (width == null) Modifier else Modifier.width(width.dp).fillMaxHeight()) { content() }
            }
        }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil(timeoutMillis = READY_MILLIS) { exists(tag) }

    private fun isSaid(words: String) = rule.onAllNodesWithText(words).fetchSemanticsNodes().isNotEmpty()

    private fun bounds(tag: String): Rect = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

    /** The page scrolled so that its Start is in sight, and in the app clear of the tab's composer, which the page goes under. */
    private fun start(): SemanticsNodeInteraction {
        val start = rule.onNodeWithTag("plan.start").performScrollTo()
        val composer = rule.onAllNodesWithTag("tab.composer").fetchSemanticsNodes().firstOrNull() ?: return start
        val under = bounds("plan.start").bottom - composer.boundsInRoot.top
        if (under > 0) {
            rule
                .onNodeWithTag(
                    "plan.screen",
                ).performSemanticsAction(SemanticsActions.ScrollBy) { val _ = it(0f, under) }
            rule.waitForIdle()
        }
        return start
    }

    // MARK: In the app

    @Test
    fun startingShowsThePlan() {
        open()
        start().assertTextEquals("Start cut")
        rule.onNodeWithTag("plan.start").performTouchInput {
            click()
            advanceEventTime(60)
            click()
        }
        waitFor("plan.currentPhase")
        rule.waitUntil { !exists("plan.offer") }
        rule.onNodeWithTag("plan.currentPhase").assertTextEquals("Cut")
        rule.onNodeWithTag("plan.week").assertTextEquals("week 1 of 15")
        assertEquals("A double tap is a start", 1, bridge.sent.size)
        assertTrue("The page says it", !exists("toast") && !exists("root.problem"))
    }

    /** Dimmed in its place, and what's tapped there meanwhile starts nothing. */
    @Test
    fun startHoldsItsPlaceWhileItRuns() {
        open()
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        start().assertIsEnabled()
        val before = bounds("plan.start")
        rule.onNodeWithTag("plan.start").performClick()
        rule.waitUntil(timeoutMillis = READY_MILLIS) { bridge.sent.size == 1 }
        rule.onNodeWithTag("plan.start").assertIsNotEnabled()
        assertEquals(before, bounds("plan.start"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.start").performTouchInput { click() }
        rule.waitForIdle()
        assertEquals(1, bridge.sent.size)
        hold.complete(Unit)
        waitFor("plan.currentPhase")
    }

    @Test
    fun startingTakesThePlaceOfTheirOwnTargets() {
        open("-seedOwnTargets")
        rule.onNodeWithTag("plan.kcal").performScrollTo().assertTextEquals("2,100 kcal a day")
        assertTrue(isSaid(GIVES_WAY))
        start().performClick()
        waitFor("plan.currentPhase")
        rule.waitUntil { !exists("plan.offer") }
        rule.onNodeWithTag("plan.kcal").assertTextEquals("2,250 kcal a day")
        assertTrue(!exists("plan.ownTargets") && !isSaid(GIVES_WAY))
    }

    /** The page was read yesterday. Its offer isn't there any more, and today's is, to be looked at and started. */
    @Test
    fun yesterdaysOfferIsSaidToHaveChanged() {
        open()
        app.now += TimeUnit.DAYS.toMillis(1)
        start().performClick()
        rule.waitUntil(timeoutMillis = READY_MILLIS) { isSaid(CHANGED) }
        assertTrue("There's nothing to try again", !exists("root.tryAgain") && !exists("plan.currentPhase"))

        rule.waitUntil(timeoutMillis = READY_MILLIS) {
            rule.onAllNodesWithTag("plan.start").fetchSemanticsNodes().isNotEmpty() && isEnabled("plan.start")
        }
        rule.letADoubleTapPass()
        start().performClick()
        waitFor("plan.currentPhase")
        rule.waitUntil { !isSaid(CHANGED) }
        assertEquals(
            2,
            bridge.sent
                .map { it.offer }
                .distinct()
                .size,
        )
        assertEquals(
            2,
            bridge.sent
                .map { it.action }
                .distinct()
                .size,
        )
    }

    private fun isEnabled(tag: String) = runCatching { rule.onNodeWithTag(tag).assertIsEnabled() }.isSuccess

    @Test
    fun aStartThatFailsIsSaidAndTriedAgain() {
        open()
        bridge.failsOne.set(true)
        start().performClick()
        waitFor("root.problem")
        rule.onNodeWithText("Couldn't finish starting the plan").assertExists()
        rule.waitUntil { isEnabled("plan.start") }
        assertTrue(!exists("plan.currentPhase"))

        rule.letADoubleTapPass()
        rule.onNodeWithTag("root.tryAgain").performClick()
        waitFor("plan.currentPhase")
        rule.waitUntil { !exists("root.problem") }
        assertEquals(2, bridge.sent.size)
        assertEquals("The same start", 1, bridge.sent.distinct().size)
    }

    /** Tried again from Today a day later, the offer is gone, and no plan is there to stand as it does today. */
    @Test
    fun aRefusalSaysThePlanIsHereOnlyWhereItIs() {
        open()
        bridge.failsOne.set(true)
        start().performClick()
        waitFor("root.tryAgain")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.today").performClick()
        waitFor("today.screen")
        app.now += TimeUnit.DAYS.toMillis(1)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("root.tryAgain").performClick()
        rule.waitUntil(timeoutMillis = READY_MILLIS) { isSaid(CHANGED_ELSEWHERE) }
        assertTrue(!isSaid(CHANGED) && !exists("root.tryAgain"))

        rule.letADoubleTapPass()
        rule.onNodeWithTag("tab.plan").performClick()
        waitFor("plan.start")
        rule.waitUntil { isSaid(CHANGED) }
        assertTrue(!isSaid(CHANGED_ELSEWHERE))
    }

    // MARK: On the page

    /** Another offer comes to where the tapped one was: the second tap of a double tap mustn't start what nobody has read. */
    @Test
    fun aDoubleTapDoesntStartTheNextOffer() {
        val page = sent()
        val offer = page.recommendation!!
        var now by mutableStateOf(offer)
        val started = mutableListOf<String>()
        show {
            PlanContent(
                MacroPlanState(page.copy(recommendation = now), null),
                sent = null,
                onRetry = {},
                onStart = {
                    started += it
                    now = offer.copy(id = "another")
                },
            )
        }
        start()
        val place = bounds("plan.start")
        start().performClick()
        rule.waitForIdle()
        assertEquals(place, bounds("plan.start"))
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(listOf(offer.id), started)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(listOf(offer.id, "another"), started)
    }

    /** What's said of a failed read goes, and its button with it: Start comes up to where the finger is. */
    @Test
    fun aDoubleTapOnTryAgainDoesntStartThePlan() {
        val page = sent()
        var problem by mutableStateOf<BridgeProblem?>(BridgeProblem.Storage)
        val started = mutableListOf<String>()
        show {
            PlanContent(
                MacroPlanState(page, problem),
                sent = null,
                onRetry = { problem = null },
                onStart = started::add,
            )
        }
        // The two are a page apart here, so it's pressed without going to it.
        start()
        rule.onNodeWithTag("plan.retry").performSemanticsAction(SemanticsActions.OnClick)
        rule.waitUntil { !exists("plan.retry") }
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(emptyList<String>(), started)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(listOf(page.recommendation!!.id), started)
    }

    /** The plan after one that's over is on the same card, over what's left of the old one. */
    @Test
    fun whatComesAfterAFinishedPlanStartsToo() {
        val page = sent()
        val next = page.recommendation!!.copy(id = "next", kind = MacroOffers.FINISHED, givesWay = true)
        val started = mutableListOf<String>()
        show {
            PlanContent(
                MacroPlanState(page.copy(canReplan = true, recommendation = null, next = next), null),
                sent = null,
                onRetry = {},
                onStart = started::add,
            )
        }
        start().assertTextEquals("Start cut")
        val sentence = rule.onNodeWithText(GIVES_WAY).fetchSemanticsNode().boundsInRoot
        assertTrue("It's read before the button", sentence.bottom <= bounds("plan.start").top)
        rule.onNodeWithTag("plan.start").performClick()
        assertEquals(listOf("next"), started)
    }

    @Test
    fun anEarlyLookHasNothingToStart() {
        val page = sent()
        val early = page.recommendation!!.copy(kind = MacroOffers.EARLY)
        show {
            PlanContent(
                MacroPlanState(page.copy(recommendation = early), null),
                sent = null,
                onRetry = {},
                onStart = {},
                onChoose = {},
            )
        }
        assertTrue(exists("plan.offer") && !exists("plan.start") && !exists("plan.choosePhase"))
    }

    /** Neither has a sheet to open yet, so the app hands the page nothing for them (`nothingHereDoesNothing`). */
    @Test
    fun choosingAndPlanningAgainAreThereForAPageThatCan() {
        val page = sent()
        val offer = page.recommendation!!
        var hasPlan by mutableStateOf(false)
        val asked = mutableListOf<String>()
        show {
            PlanContent(
                MacroPlanState(page.copy(canReplan = hasPlan, next = offer), null),
                sent = null,
                onRetry = {},
                onStart = {},
                onChoose = asked::add,
                onReplan = { asked += "replan" },
            )
        }
        rule.onNodeWithTag("plan.choosePhase").performScrollTo().assertTextEquals("Choose a different phase")
        assertTrue(bounds("plan.start").bottom <= bounds("plan.choosePhase").top)
        rule.onNodeWithTag("plan.choosePhase").assertHeightIsAtLeast(48.dp).performClick()
        assertEquals(listOf(offer.id), asked)

        assertTrue("There's no plan to plan again", !exists("plan.menu"))
        hasPlan = true
        waitFor("plan.menu")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.menu").performScrollTo().performClick()
        rule.onNodeWithTag("plan.replan").assertTextEquals("Replan…").performClick()
        rule.waitUntil { !exists("plan.replan") }
        assertEquals(listOf(offer.id, "replan"), asked)
    }

    /** Every phase there is, the longest names among them. */
    @Test
    fun atTwiceTheFontTheButtonsAreWhole() {
        val page = sent()
        val offer = page.recommendation!!.copy(givesWay = true)
        var label by mutableStateOf("Cut")
        show(fontScale = 2f, width = 320) {
            val phase = offer.phases[0].copy(label = label)
            PlanContent(
                MacroPlanState(page.copy(canReplan = true, next = offer.copy(phases = listOf(phase))), null),
                sent = null,
                onRetry = {},
                onStart = {},
                onChoose = {},
                onReplan = {},
            )
        }
        val aLine = start().fetchSemanticsNode().size.height
        for (name in listOf("Maintenance", "Reverse diet", "Lean bulk")) {
            label = name
            rule.waitForIdle()
            start().assertTextEquals("Start ${name.lowercase()}")
            rule.assertNothingIsCut(atLeast = 8)
        }
        label = "Reverse diet"
        rule.waitForIdle()
        assertTrue("It grows", start().fetchSemanticsNode().size.height > aLine)
        val title = rule.onNodeWithText("Plan").fetchSemanticsNode().boundsInRoot
        assertTrue("The menu stands clear of the title", title.right <= bounds("plan.menu").left)
    }

    private companion object {
        const val GIVES_WAY = "Starting it uses the plan's targets in place of your own."
        const val CHANGED = "This plan has changed since you opened it. Here it is as it stands today."
        const val CHANGED_ELSEWHERE = "This plan has changed since you opened it."
    }
}
