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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.click
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.macro.plan.PlanContent
import dev.svindland.stadig.macro.plan.PlanTaps
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroChangingPlan
import dev.svindland.stadig.macro.shared.MacroEnergies
import dev.svindland.stadig.macro.shared.MacroOffer
import dev.svindland.stadig.macro.shared.MacroOffers
import dev.svindland.stadig.macro.shared.MacroPhaseChip
import dev.svindland.stadig.macro.shared.MacroPlanChange
import dev.svindland.stadig.macro.shared.MacroPlanChanges
import dev.svindland.stadig.macro.shared.MacroPlanDecision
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
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicBoolean

/** The real Swift bridge, noting each change to the plan and each start, whose answer can wait. */
private class Changes(
    private val real: MacroAppBridge,
) : MacroAppBridge by real {
    val sent = CopyOnWriteArrayList<MacroPlanChange>()
    val started = CopyOnWriteArrayList<MacroPlanStart>()
    val failsAChange = AtomicBoolean(false)

    /** An answer waits for it, with the change saved by then. */
    @Volatile
    var hold: CompletableDeferred<Unit>? = null

    override suspend fun changePlan(
        request: MacroPlanChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        sent += request
        if (failsAChange.getAndSet(false)) return BridgeResult.Failed(BridgeProblem.Storage)
        return real.changePlan(request, nowMillis, zoneId).also { hold?.await() }
    }

    override suspend fun startPlan(
        request: MacroPlanStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        started += request
        return real.startPlan(request, nowMillis, zoneId).also { hold?.await() }
    }
}

/**
 * What there is to decide about a running plan, over its phase. The goals, the decision and the change the week's check-in found are the
 * sample person's, over the real Swift core. How that last card is laid out goes by one made here.
 */
class PlanChangesTest {
    private lateinit var bridge: Changes

    @get:Rule(order = 0)
    val app = ModelRule { real -> Changes(real).also { bridge = it } }

    @get:Rule(order = 1)
    val rule = createComposeRule()

    /** The app on its Plan tab, over the sample person with [seed] besides, once [shows] is there. */
    private fun open(
        vararg seed: String,
        shows: String,
    ) {
        app.seed("-seedSampleData", *seed)
        val arguments = LaunchArguments.parse(listOf("-tab", "plan"), debug = true)
        show { RootScreen(app.model, arguments, clock = { app.now }) }
        waitFor(shows)
        rule.letADoubleTapPass()
    }

    /** What Swift sends for the sample person now. */
    private fun read(): MacroPlanScreen = (runBlocking { app.model.plan() } as BridgeResult.Ok).value

    private fun sent(vararg seed: String): MacroPlanScreen {
        app.seed("-seedSampleData", *seed)
        return read()
    }

    private fun show(
        page: MacroPlanScreen,
        taps: PlanTaps,
        fontScale: Float = 1f,
        width: Int? = null,
    ) = show(fontScale, width) { PlanContent(MacroPlanState(page, null), sent = null, held = emptySet(), taps) }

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

    private fun node(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode()

    private fun words(node: SemanticsNode) =
        node.config
            .getOrNull(SemanticsProperties.Text)
            .orEmpty()
            .joinToString { it.text }

    private fun spoken(tag: String) = node(tag).config[SemanticsProperties.ContentDescription].single()

    private fun headings() = rule.onAllNodes(isHeading()).fetchSemanticsNodes().map(::words)

    private fun assertInOrder(vararg tags: String) =
        assertEquals(tags.toList(), tags.sortedBy { node(it).positionInRoot.y })

    private fun doubleTap(tag: String) =
        rule.onNodeWithTag(tag).performScrollTo().performTouchInput {
            click()
            advanceEventTime(60)
            click()
        }

    // MARK: Over the real core

    @Test
    fun otherGoalsOfferReplan() {
        open("-seedGoalsChanged", shows = "plan.goalsReplan")
        assertEquals(
            "Goals changed, Planned for Leaner; your goals are now Bigger and stronger.",
            words(node("plan.goalsChanged")),
        )
        assertEquals("Plan", headings().first())
        assertEquals(words(node("plan.goalsChanged")), headings()[1])
        assertEquals("Replan. Plans again for your goals now", spoken("plan.goalsReplan"))
        assertInOrder("plan.goalsChanged", "plan.goalsReplan", "plan.currentPhase")
        rule.onNodeWithTag("plan.goalsReplan").performClick()
        waitFor("replan.goals")
        rule.onNodeWithTag("replan.sheet").assert(SemanticsMatcher.expectValue(SemanticsProperties.PaneTitle, "Replan"))
    }

    /** What the data decided, and to cut on all the same. The card stays through the week, to say what was. */
    @Test
    fun keepCuttingFromPlan() {
        open("-seedCutDecision", shows = "plan.keepCutting")
        val decided = checkNotNull(read().decision)
        assertEquals("${decided.title}, ${decided.detail}", words(node("plan.decision")))
        assertEquals("Keep cutting. Cuts for one more block", spoken("plan.keepCutting"))
        assertInOrder("plan.decision", "plan.keepCutting", "plan.currentPhase")

        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        doubleTap("plan.keepCutting")
        rule.waitUntil { bridge.sent.isNotEmpty() }
        rule.onNodeWithTag("plan.keepCutting").assertIsNotEnabled()
        hold.complete(Unit)
        rule.waitUntil(timeoutMillis = READY_MILLIS) { !exists("plan.keepCutting") }
        val kept = checkNotNull(read().decision)
        assertFalse(kept.keepCutting)
        assertEquals("${kept.title}, ${kept.detail}", words(node("plan.decision")))
        val only = bridge.sent.single()
        assertEquals(
            MacroChangingPlan(MacroPlanChanges.KEEP_CUTTING, decided.plan),
            MacroChangingPlan(only.kind, only.of),
        )
        assertFalse("There's nothing to say", exists("toast") || exists("root.problem"))
    }

    /** One button right after the other, each with a double tap: the first is what was answered. */
    private fun answerTheCheck(
        first: String,
        then: String,
    ): MacroOffer {
        open("-seedPlanCheck", shows = first)
        val check = checkNotNull(read().check)
        val hold = CompletableDeferred<Unit>().also { bridge.hold = it }
        doubleTap(first)
        doubleTap(then)
        rule.waitUntil { bridge.sent.size + bridge.started.size > 0 }
        for (tag in listOf(first, then)) rule.onNodeWithTag(tag).assertIsNotEnabled()
        hold.complete(Unit)
        rule.waitUntil(timeoutMillis = READY_MILLIS) { !exists("plan.check") }
        assertEquals(null, read().check)
        assertFalse("There's no failure to say", exists("root.problem"))
        return check
    }

    @Test
    fun keepMyPlanKeepsIt() {
        val check = answerTheCheck("plan.keepPlan", then = "plan.useUpdated")
        val only = bridge.sent.single()
        assertEquals(
            MacroChangingPlan(MacroPlanChanges.KEEP_PLAN, checkNotNull(check.checkIn)),
            MacroChangingPlan(only.kind, only.of),
        )
        assertEquals(0, bridge.started.size)
        assertFalse("There's nothing to say", exists("toast"))
    }

    @Test
    fun useTheUpdatedPlanStartsIt() {
        val check = answerTheCheck("plan.useUpdated", then = "plan.keepPlan")
        val only = bridge.started.single()
        assertEquals(check.id to null, only.offer to only.choice)
        assertEquals(0, bridge.sent.size)
    }

    /** One is instead of the other, so once it's used there's nothing left to keep, and no Try again for it. */
    @Test
    fun usingItEndsWhatKeepingThePlanCouldnt() {
        open("-seedPlanCheck", shows = "plan.keepPlan")
        bridge.failsAChange.set(true)
        rule.onNodeWithTag("plan.keepPlan").performScrollTo().performClick()
        waitFor("root.problem")
        rule.letADoubleTapPass()
        doubleTap("plan.useUpdated")
        rule.waitUntil(timeoutMillis = READY_MILLIS) { !exists("plan.check") && !exists("root.problem") }
        assertEquals(1, bridge.started.size)
    }

    // MARK: The change the check-in found

    private fun check(
        id: String = "the check",
        givesWay: Boolean = false,
    ) = MacroOffer(
        id = id,
        kind = MacroOffers.CHECK,
        checkIn = "week of $id",
        headline = "Gaining faster than planned: 0.25% a week from here.",
        goals = null,
        phases = listOf(MacroPhaseChip("Lean bulk", weeks = 8, percent = 0.25, MacroEnergies.SURPLUS)),
        arc = null,
        reasons = listOf("Your weight is up 0.6% a week."),
        confidence = null,
        givesWay = givesWay,
    )

    @Test
    fun theCheckOffersToUseItOrKeepThePlan() {
        val started = mutableListOf<MacroOffer>()
        val changed = mutableListOf<MacroChangingPlan>()
        show(sent("-seedPlan").copy(check = check(givesWay = true)), taps(start = started::add, change = changed::add))
        assertTrue("Plan check" in headings())
        assertInOrder(
            "plan.check",
            "plan.check.phases",
            "plan.check.why",
            "plan.useUpdated",
            "plan.keepPlan",
            "plan.currentPhase",
        )
        assertEquals("Keep my plan. Asked again at next week's check-in", spoken("plan.keepPlan"))
        rule.onNodeWithTag("plan.useUpdated").performScrollTo().performClick()
        assertEquals(listOf("the check" to "week of the check"), started.map { it.id to it.checkIn })
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.keepPlan").performScrollTo().performClick()
        assertEquals(listOf(MacroChangingPlan(MacroPlanChanges.KEEP_PLAN, "week of the check")), changed)
    }

    /** Using it and keeping the plan are one instead of the other, so a tap on either holds both, and no other card's. */
    @Test
    fun aTapOnOneHoldsBoth() {
        val decision = MacroPlanDecision("the plan", "After this week", "5 weeks of slow gain.", keepCutting = true)
        val page = sent("-seedPlan").copy(check = check(), decision = decision)
        var using by mutableStateOf<String?>(null)
        var held by mutableStateOf(emptySet<MacroChangingPlan>())
        show { PlanContent(MacroPlanState(page, null), using, held, taps()) }

        fun assertHeld(vararg tags: String) {
            rule.waitForIdle()
            for (tag in listOf("plan.useUpdated", "plan.keepPlan", "plan.keepCutting")) {
                rule.onNodeWithTag(tag).let { if (tag in tags) it.assertIsNotEnabled() else it.assertIsEnabled() }
            }
        }
        assertHeld()
        using = "the check"
        assertHeld("plan.useUpdated", "plan.keepPlan")
        using = null
        held = setOf(MacroChangingPlan(MacroPlanChanges.KEEP_PLAN, "week of the check"))
        assertHeld("plan.useUpdated", "plan.keepPlan")
        held = setOf(MacroChangingPlan(MacroPlanChanges.KEEP_CUTTING, "the plan"))
        assertHeld("plan.keepCutting")
    }

    /** The card goes as the page reads itself again, and what comes in its place is under the finger by the second tap. */
    @Test
    fun aDoubleTapDoesntReachWhatTakesItsPlace() {
        val changed = mutableListOf<String>()
        val page = sent("-seedPlan")
        var now by mutableStateOf(check())
        show {
            val change = { it: MacroChangingPlan ->
                changed += it.of
                now = check("another")
            }
            PlanContent(
                MacroPlanState(page.copy(check = now), null),
                sent = null,
                held = emptySet(),
                taps(change = change),
            )
        }
        doubleTap("plan.keepPlan")
        rule.waitForIdle()
        assertEquals(listOf("week of the check"), changed)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.keepPlan").performClick()
        assertEquals(listOf("week of the check", "week of another"), changed)
    }

    /** The same for a card that goes: the one under it comes up. */
    @Test
    fun aDoubleTapDoesntReachWhatComesUp() {
        val pressed = mutableListOf<String>()
        val decision = MacroPlanDecision("the plan", "After this week", "5 weeks of slow gain.", keepCutting = true)
        val page = sent("-seedPlan")
        var goals by mutableStateOf<String?>(decision.detail)
        show {
            PlanContent(
                // The two cards are as tall as each other, so the second's button comes to where the first's was.
                MacroPlanState(page.copy(goals = goals, decision = decision), null),
                sent = null,
                held = emptySet(),
                taps(
                    replan = {
                        pressed += "replan"
                        goals = null
                    },
                    change = { pressed += it.kind },
                ),
            )
        }
        val was = node("plan.goalsReplan").boundsInRoot
        doubleTap("plan.goalsReplan")
        rule.waitForIdle()
        assertTrue("It's under the finger", node("plan.keepCutting").boundsInRoot.contains(was.center))
        assertEquals(listOf("replan"), pressed)
    }

    /** The decision's card is shorter without its button, and what's under it comes up by as much. */
    @Test
    fun aDoubleTapOnKeepCuttingDoesntUseTheUpdatedPlan() {
        val pressed = mutableListOf<String>()
        val page = sent("-seedPlan").copy(check = check())
        var decision by mutableStateOf(
            MacroPlanDecision("the plan", "After this week", "5 weeks of slow gain.", keepCutting = true),
        )
        show {
            PlanContent(
                MacroPlanState(page.copy(decision = decision), null),
                sent = null,
                held = emptySet(),
                taps(
                    start = { pressed += it.id },
                    change = {
                        pressed += it.kind
                        decision = decision.copy(keepCutting = false)
                    },
                ),
            )
        }
        rule.onNodeWithTag("plan.keepCutting").performClick()
        rule.onNodeWithTag("plan.useUpdated").performClick()
        assertEquals(listOf(MacroPlanChanges.KEEP_CUTTING), pressed)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.useUpdated").performClick()
        assertEquals(listOf(MacroPlanChanges.KEEP_CUTTING, "the check"), pressed)
    }

    /** They want some 415 dp, so a phone has one over the other. Words at 0.6 of their size are what fits them on a line on one. */
    @Test
    fun theTwoButtonsShareALineWhereTheyFit() {
        val page = sent("-seedPlan").copy(check = check())
        var fontScale by mutableStateOf(0.6f)
        show {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                PlanContent(MacroPlanState(page, null), sent = null, held = emptySet(), taps())
            }
        }

        fun bounds() = node("plan.useUpdated").boundsInRoot to node("plan.keepPlan").boundsInRoot
        val (use, keep) = bounds()
        assertEquals(use.top, keep.top, 0.5f)
        assertEquals(8f, with(rule.density) { (keep.left - use.right).toDp() }.value, 0.5f)
        assertTrue("What's to be done is the wider", use.width > keep.width)

        fontScale = 2f
        rule.waitForIdle()
        val (over, under) = bounds()
        assertEquals(8f, with(rule.density) { (under.top - over.bottom).toDp() }.value, 0.5f)
        assertEquals(over.width, under.width, 0.5f)
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        val decision = MacroPlanDecision("the plan", "After this week", "5 weeks of slow gain.", keepCutting = true)
        val page = sent("-seedGoalsChanged").copy(check = check(givesWay = true), decision = decision)
        show(page, taps(), fontScale = 2f, width = 320)
        rule.assertNothingIsCut(atLeast = 30)
    }
}
