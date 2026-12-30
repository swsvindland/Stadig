package dev.svindland.stadig.macro

import android.content.res.Configuration
import android.os.LocaleList
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isHeading
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.resolve
import dev.svindland.stadig.macro.plan.PlanContent
import dev.svindland.stadig.macro.plan.PlanPage
import dev.svindland.stadig.macro.plan.PlanTaps
import dev.svindland.stadig.macro.shared.MacroChangePlanViewModel
import dev.svindland.stadig.macro.shared.MacroEnergies
import dev.svindland.stadig.macro.shared.MacroFinishLineViewModel
import dev.svindland.stadig.macro.shared.MacroLifeModeViewModel
import dev.svindland.stadig.macro.shared.MacroNextPhase
import dev.svindland.stadig.macro.shared.MacroNextWeek
import dev.svindland.stadig.macro.shared.MacroOffer
import dev.svindland.stadig.macro.shared.MacroOffers
import dev.svindland.stadig.macro.shared.MacroPhaseChip
import dev.svindland.stadig.macro.shared.MacroPlanScreen
import dev.svindland.stadig.macro.shared.MacroPlanSheetsViewModel
import dev.svindland.stadig.macro.shared.MacroPlanState
import dev.svindland.stadig.macro.shared.MacroPlanViewModel
import dev.svindland.stadig.macro.shared.MacroRangeBar
import dev.svindland.stadig.macro.shared.MacroStartPlanViewModel
import dev.svindland.stadig.macro.shared.MacroTargetsViewModel
import dev.svindland.stadig.macro.shared.MacroVerdicts
import dev.svindland.stadig.macro.shared.plan
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.Locale

/** Plan on a device, over the real Swift core with the sample person: the assessment, a plan to start, and the plan in force. */
class PlanPageTest {
    @get:Rule(order = 0)
    val app = ModelRule()

    @get:Rule(order = 1)
    val rule = createAndroidComposeRule<ComponentActivity>()

    private val screen by lazy { StateRestorationTester(rule) }

    /** The page over the sample person, with [seed] besides. */
    private fun open(
        vararg seed: String,
        fontScale: Float = 1f,
        width: Int? = null,
    ) {
        app.seed("-seedSampleData", *seed)
        val viewModel = MacroPlanViewModel(app.model)
        val starting = MacroStartPlanViewModel(app.model)
        val changing = MacroChangePlanViewModel(app.model)
        val sheets = MacroPlanSheetsViewModel(app.model, SavedStateHandle())
        val targets = MacroTargetsViewModel(app.model, SavedStateHandle())
        val finishLine = MacroFinishLineViewModel(app.model, SavedStateHandle())
        val life = MacroLifeModeViewModel(app.model, SavedStateHandle())
        show(fontScale, width) {
            PlanPage(viewModel, starting, changing, sheets, targets, finishLine, life, onOpenCheckIns = {})
        }
        waitFor("plan.place")
    }

    /** What Swift sends for the sample person, with [seed] besides. */
    private fun sent(vararg seed: String): MacroPlanScreen {
        app.seed("-seedSampleData", *seed)
        return (runBlocking { app.model.plan() } as BridgeResult.Ok).value
    }

    private fun show(
        page: MacroPlanScreen,
        fontScale: Float = 1f,
        width: Int? = null,
        direction: LayoutDirection = LayoutDirection.Ltr,
        problem: BridgeProblem? = null,
        taps: PlanTaps = taps(),
    ) = show(fontScale, width, direction) {
        PlanContent(MacroPlanState(page, problem), sent = null, held = emptySet(), taps)
    }

    /** [content] on an American phone, at a font scale and, for a small phone, no wider than [width]. */
    private fun show(
        fontScale: Float = 1f,
        width: Int? = null,
        direction: LayoutDirection = LayoutDirection.Ltr,
        content: @Composable () -> Unit,
    ) = screen.setContent {
        val base = LocalConfiguration.current
        val phones = remember(base) { Configuration(base).apply { setLocales(LocaleList(Locale.US)) } }
        CompositionLocalProvider(
            LocalConfiguration provides phones,
            LocalDensity provides Density(LocalDensity.current.density, fontScale),
            LocalLayoutDirection provides direction,
        ) {
            MacroTheme {
                Box(if (width == null) Modifier else Modifier.width(width.dp).fillMaxHeight()) { content() }
            }
        }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = rule.waitUntil(timeoutMillis = READY_MILLIS) { exists(tag) }

    private fun words(node: SemanticsNode) =
        node.config
            .getOrNull(SemanticsProperties.Text)
            .orEmpty()
            .joinToString { it.text }

    /** What a screen reader hears of the node: its texts, in order. */
    private fun heard(tag: String): String {
        val node = rule.onNodeWithTag(tag).fetchSemanticsNode()
        assertEquals("$tag is said twice", null, node.config.getOrNull(SemanticsProperties.ContentDescription))
        return words(node)
    }

    /** All that's said in [tag], each thing a screen reader stops at by itself. */
    private fun saidIn(tag: String): List<String> {
        val within =
            SemanticsMatcher("in $tag") { node ->
                generateSequence(node) { it.parent }.any { it.config.getOrNull(SemanticsProperties.TestTag) == tag }
            }
        return rule
            .onAllNodes(within)
            .fetchSemanticsNodes()
            .map(::words)
            .filter { it.isNotEmpty() }
    }

    private fun headings() = rule.onAllNodes(isHeading()).fetchSemanticsNodes().map(::words)

    /** The year's phases by name, in its order. */
    private fun namesInTheYear(): List<SemanticsNode> {
        val names = hasText("Cut") or hasText("Lean bulk") or hasText("Maintenance")
        val inTheYear = names and hasAnyAncestor(hasTestTag("plan.year"))
        return rule.onAllNodes(inTheYear, useUnmergedTree = true).fetchSemanticsNodes()
    }

    /** Down the page, on it or under its foot. */
    private fun assertInOrder(vararg tags: String) {
        val tops =
            tags.associateWith {
                rule
                    .onNodeWithTag(it)
                    .fetchSemanticsNode()
                    .positionInRoot.y
            }
        assertEquals(tags.toList(), tags.sortedBy(tops::getValue))
    }

    private fun assertNone(vararg tags: String) = tags.forEach { assertTrue(it, !exists(it)) }

    // MARK: Before there's a plan

    @Test
    fun theAssessmentsPage() {
        open()
        assertEquals("Your plan", heard("plan.place"))
        assertEquals(listOf("Plan", "Assessment", MAINTENANCE, "Recommended", "Life"), headings())
        val assessment = saidIn("plan.assessment")
        val told = listOf("Assessment", "Day 21 of 21", EAT_AS_USUAL, "22 full days logged so far.")
        assertEquals(told, assessment.take(4))
        assertEquals("What it has learned, a line each, and their own instead", 8, assessment.size)
        assertEquals("Set my own targets", assessment.last())
        assertEquals(MAINTENANCE, heard("plan.maintenance"))
        assertEquals(
            listOf(
                "Recommended",
                "A cut at about 0.5% a week.",
                "Cut, 15 wk · −0.5%/wk",
                "Lean bulk, 5 wk · +0.25%/wk",
                "Cut, 15 wk · −0.5%/wk",
                "Cuts with a slow gain between them.",
                "Why?",
                "Start cut",
                "Choose a different phase",
            ),
            saidIn("plan.offer"),
        )
        assertInOrder("plan.assessment", "plan.maintenance", "plan.offer")
        assertNone("plan.targets", "plan.year", "plan.currentPhase", "plan.retry")
    }

    /** It runs under them all the same, and what to do meanwhile is another sentence. */
    @Test
    fun theAssessmentsPageOverTheirOwnTargets() {
        open("-seedOwnTargets")
        assertEquals(
            listOf(
                "2,100 kcal a day",
                "180 g, Protein",
                "210 g, Carbs",
                "60 g, Fat",
                "Your own, Since Nov 22. The assessment sets no calories; your maintenance is about 2,700 kcal so far.",
                "Back to eating as usual",
                "Trend −0.84 kg a week. Faster than your targets aim for.",
            ),
            saidIn("plan.targets"),
        )
        assertEquals(EAT_TO_YOUR_OWN, saidIn("plan.assessment")[2])
        assertInOrder("plan.targets", "plan.assessment", "plan.maintenance", "plan.offer")
        assertNone("plan.why", "plan.year", "plan.setOwnTargets")
    }

    @Test
    fun theFirstDaysPageHasAnEarlyLook() {
        runBlocking { app.model.skipOnboarding() }
        val viewModel = MacroPlanViewModel(app.model)
        val starting = MacroStartPlanViewModel(app.model)
        val changing = MacroChangePlanViewModel(app.model)
        val sheets = MacroPlanSheetsViewModel(app.model, SavedStateHandle())
        val targets = MacroTargetsViewModel(app.model, SavedStateHandle())
        val finishLine = MacroFinishLineViewModel(app.model, SavedStateHandle())
        val life = MacroLifeModeViewModel(app.model, SavedStateHandle())
        show { PlanPage(viewModel, starting, changing, sheets, targets, finishLine, life, onOpenCheckIns = {}) }
        waitFor("plan.place")
        assertEquals("Assessment · day 1 of 21", heard("plan.place"))
        assertEquals("Day 1 of 21", heard("plan.assessmentDay"))
        val offer = saidIn("plan.offer")
        assertEquals("Early look", offer.first())
        assertEquals("This firms up as the assessment finishes. Keep eating as usual until then.", offer.last())
    }

    // MARK: Under a plan

    @Test
    fun aRunningPlansPage() {
        open("-seedPlan")
        assertEquals("Dec 16 – Mar 28", heard("plan.place"))
        assertEquals(listOf("Plan", "Cut", "Your year", MAINTENANCE, "Life"), headings())
        assertEquals("week 1 of 15", heard("plan.week"))
        assertEquals("−0.5% a week", heard("plan.pace"))
        assertTrue("The rulers are one thing", "Week 1 of 15" in saidIn("plan.screen"))
        assertEquals(
            listOf(
                "2,250 kcal a day",
                "165 g, Protein",
                "240 g, Carbs",
                "70 g, Fat",
                "Trend −0.84 kg a week. Faster than planned.",
                "Why?",
            ),
            saidIn("plan.targets"),
        )
        assertEquals(
            listOf(
                "Your year",
                "To August",
                "Cut, Now · 15 weeks, Lean bulk, March, Cut, May",
                "Cuts with a slow gain between them.",
            ),
            saidIn("plan.year"),
        )
        assertEquals("Check-in Sunday, Targets adjust to your trend", heard("plan.checkIn"))
        assertInOrder("plan.currentPhase", "plan.targets", "plan.year", "plan.checkIn", "plan.maintenance")
        assertNone("plan.goalsChanged", "plan.decision", "plan.check")
        assertNone("plan.assessment", "plan.offer", "plan.nextPhase", "plan.nextWeek", "plan.ownTargets")
        assertNone("plan.finishLineProgress")
        assertTrue("Replan is beside the title", exists("plan.menu"))
    }

    @Test
    fun theirOwnTargetsOverAPlan() {
        open("-seedPlan", "-seedOwnTargets")
        assertEquals("2,100 kcal a day", heard("plan.kcal"))
        assertEquals("Your own, From today. The plan would set 2,250 kcal and 165 g protein.", heard("plan.ownTargets"))
        assertEquals("Trend −0.84 kg a week. Faster than your targets aim for.", heard("plan.trend"))
        assertEquals("Check-in Sunday, Learns your maintenance; keeps your targets", heard("plan.checkIn"))
        assertTrue(exists("plan.why"))
    }

    /** Protein alone has its own number, and no other's place. */
    @Test
    fun whoHasProteinAloneSeesNoOther() {
        val running = sent("-seedPlan")
        show(running.copy(targets = running.targets!!.copy(allMacros = false, protein = null)))
        assertEquals("– g, Protein", heard("plan.macro.protein"))
        assertNone("plan.macro.carbs", "plan.macro.fat")
    }

    /** What comes after a plan that has run out is over all that's left of it: its last phase and targets, and a year with no phases. */
    @Test
    fun aFinishedPlanIsFollowedByWhatComesNext() {
        val running = sent("-seedPlan")
        val next =
            MacroOffer(
                id = "next",
                kind = MacroOffers.FINISHED,
                checkIn = null,
                headline = "A cut at about 0.5% a week.",
                goals = null,
                phases = listOf(MacroPhaseChip("Cut", weeks = 15, percent = -0.5, MacroEnergies.DEFICIT)),
                arc = "Cuts with a slow gain between them.",
                reasons = listOf("Your goal is a leaner look."),
                confidence = null,
                givesWay = false,
            )
        show(
            running.copy(
                next = next,
                phase = running.phase!!.copy(label = "Maintenance", percent = null),
                year = running.year!!.copy(until = null, parts = emptyList()),
            ),
        )
        assertEquals("Plan finished", saidIn("plan.offer").first())
        assertEquals(listOf("Your year", running.year!!.arc), saidIn("plan.year"))
        assertInOrder("plan.offer", "plan.currentPhase", "plan.targets", "plan.year", "plan.maintenance")
    }

    /** Only a pace goes to the far end: a phase that holds weight has its week beside its name, as any has. */
    @Test
    fun theWeekStandsBesideThePhasesName() {
        val page = sent("-seedPlan")
        var percent by mutableStateOf(page.phase!!.percent)
        // Small enough for all three on a line on a small phone.
        show(fontScale = 0.8f) {
            PlanContent(
                MacroPlanState(
                    page.copy(phase = page.phase!!.copy(percent = percent)),
                    null,
                ),
                sent = null,
                held = emptySet(),
                taps(),
            )
        }

        fun bounds(tag: String) = rule.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot

        fun assertBesideTheName() {
            val gap = with(rule.density) { (bounds("plan.week").left - bounds("plan.currentPhase").right).toDp() }
            assertEquals(10f, gap.value, 1f)
        }
        assertBesideTheName()
        val inset = with(rule.density) { (bounds("plan.trend").left - bounds("plan.screen").left).toDp() }
        val end = with(rule.density) { (bounds("plan.screen").right - bounds("plan.pace").right).toDp() }
        assertEquals("The pace is at the far end", inset.value, end.value, 1f)

        percent = null
        rule.waitForIdle()
        assertNone("plan.pace")
        assertBesideTheName()
    }

    /** As iOS has them: on pace is good, off course is bad, and faster or slower is neither. */
    @Test
    fun theVerdictIsInItsColour() {
        val page = sent("-seedPlan")
        val targets = page.targets!!
        var verdict by mutableStateOf(MacroVerdicts.ON_PACE)
        var colours = emptyMap<String, Color>()
        show {
            val passable = Ink.words(Ink.ok).resolve()
            colours =
                mapOf(
                    MacroVerdicts.ON_PACE to Ink.words(Ink.good).resolve(),
                    MacroVerdicts.FASTER to passable,
                    MacroVerdicts.SLOWER to passable,
                    MacroVerdicts.OFF_COURSE to Ink.words(Ink.bad).resolve(),
                )
            val trend = targets.trend.copy(verdict = verdict)
            PlanContent(
                MacroPlanState(page.copy(targets = targets.copy(trend = trend)), null),
                sent = null,
                held = emptySet(),
                taps(),
            )
        }
        assertEquals("Each is told from the others", 3, colours.values.toSet().size)
        for ((name, colour) in colours) {
            verdict = name
            rule.waitForIdle()
            val line =
                rule
                    .onNodeWithTag("plan.trend")
                    .fetchSemanticsNode()
                    .config[SemanticsProperties.Text]
                    .single()
            val last = line.spanStyles.last()
            assertEquals(targets.trend.words, line.text.substring(last.start, last.end))
            assertEquals(name, colour, last.item.color)
        }
    }

    /** On a Sunday: next week's numbers, and the phase that Monday starts. */
    @Test
    fun whatMondayStarts() {
        val running = sent("-seedPlan")
        show(
            running.copy(
                phase = running.phase!!.copy(next = MacroNextPhase("Lean bulk", "2026-12-21")),
                targets = running.targets!!.copy(nextWeek = MacroNextWeek("2026-12-21", 2300, 180, 230, 60)),
            ),
        )
        assertEquals("Lean bulk from Monday", heard("plan.nextPhase"))
        assertEquals("From Monday: 2,300 kcal, 180 g protein, 230 g carbs, 60 g fat", heard("plan.nextWeek"))
    }

    @Test
    fun whyOpensAndStaysOpenThroughARecreate() {
        open("-seedPlan")
        val reasons = (runBlocking { app.model.plan() } as BridgeResult.Ok).value.targets!!.reasons

        fun shown() = saidIn("plan.targets").containsAll(reasons)

        fun state(): Pair<Boolean, Boolean> {
            val config = rule.onNodeWithTag("plan.why").fetchSemanticsNode().config
            return (SemanticsActions.Expand in config) to (SemanticsActions.Collapse in config)
        }
        assertTrue(reasons.isNotEmpty() && !shown())
        rule.onNodeWithTag("plan.why").assertWidthIsAtLeast(48.dp).assertHeightIsAtLeast(48.dp)
        assertEquals(true to false, state())
        rule.onNodeWithTag("plan.why").performScrollTo().performClick()
        rule.waitUntil { shown() }
        assertEquals(false to true, state())

        screen.emulateSavedInstanceStateRestore()
        waitFor("plan.why")
        assertTrue("It's open still", shown())
        rule.letADoubleTapPass()
        rule.onNodeWithTag("plan.why").performScrollTo().performClick()
        rule.waitUntil { !shown() }
    }

    /** Under a trend that takes two lines too, which reach further down than Why? beside them. */
    @Test
    fun theReasonsKeepClearOfTheTrend() {
        val page = sent("-seedPlan")
        show(page, width = 320)
        rule.onNodeWithTag("plan.why").performScrollTo().performClick()
        val reason = rule.onNodeWithText(page.targets!!.reasons.first())
        val trend = rule.onNodeWithTag("plan.trend").fetchSemanticsNode().boundsInRoot
        val gap = with(rule.density) { (reason.fetchSemanticsNode().boundsInRoot.top - trend.bottom).toDp() }
        assertTrue("$gap", gap >= 12.dp)
    }

    // MARK: Everywhere

    /** What has no page yet isn't there: everything that takes a tap changes what the page says, or asks for something. */
    private fun everyTapDoesSomething(
        page: MacroPlanScreen,
        taps: List<String>,
    ) {
        val asked = mutableListOf<String>()
        show(
            page,
            taps =
                taps(
                    start = { asked += it.id },
                    choose = asked::add,
                    replan = { asked += "replan" },
                    setTargets = { asked += "targets" },
                    usePlansTargets = { asked += "the plan's" },
                    startLife = asked::add,
                    openCheckIns = { asked += "check-ins" },
                ),
        )
        val all = rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsActions.OnClick))
        val tags = all.fetchSemanticsNodes().map { it.config.getOrNull(SemanticsProperties.TestTag) }
        assertEquals(taps, tags)
        for (tag in taps) {
            val before = saidIn("plan.screen") to asked.size
            rule.onNodeWithTag(tag).performScrollTo().performClick()
            rule.waitForIdle()
            if (tag == "plan.menu") rule.onNodeWithTag("plan.replan").performClick()
            if (tag == "settings.startLifeMode") rule.onNodeWithTag("settings.lifeMode.vacation").performClick()
            rule.waitForIdle()
            assertTrue(tag, saidIn("plan.screen") to asked.size != before)
        }
    }

    @Test
    fun nothingHereDoesNothing() =
        everyTapDoesSomething(
            sent("-seedOwnTargets"),
            listOf(
                "plan.adjust",
                "plan.usePlans",
                "plan.offer.why",
                "plan.start",
                "plan.choosePhase",
                "settings.startLifeMode",
            ),
        )

    @Test
    fun nothingUnderAPlanDoesNothing() =
        everyTapDoesSomething(
            sent("-seedPlan", "-seedOwnTargets"),
            listOf(
                "plan.menu",
                "plan.adjust",
                "plan.usePlans",
                "plan.why",
                "plan.checkIn",
                "settings.startLifeMode",
            ),
        )

    @Test
    fun aFailureKeepsThePageAndOffersToTryAgain() {
        var tries = 0
        show(sent("-seedPlan"), problem = BridgeProblem.Unexpected, taps = taps(retry = { tries += 1 }))
        assertTrue(saidIn("plan.screen").contains("Couldn't load Plan."))
        assertTrue(exists("plan.currentPhase"))
        rule.onNodeWithTag("plan.retry").performClick()
        rule.runOnIdle { assertEquals(1, tries) }
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        show(sent("-seedPlan", "-seedOwnTargets"), fontScale = 2f, width = 320)
        rule.onNodeWithTag("plan.why").performScrollTo().performClick()
        rule.assertNothingIsCut(atLeast = 30)
    }

    @Test
    fun atTwiceTheFontTheAssessmentIsWhole() {
        show(sent("-seedOwnTargets"), fontScale = 2f, width = 320)
        rule.onNodeWithTag("plan.offer.why").performScrollTo().performClick()
        rule.assertNothingIsCut(atLeast = 30)
    }

    /** Under one another from the same edge, each whole on its line. */
    private fun assertTheYearIsAList(vararg labels: String) {
        val names = namesInTheYear()
        assertEquals(labels.toList(), names.map(::words))
        assertEquals("From the same edge", 1, names.map { it.positionInRoot.x }.distinct().size)
        assertEquals("On a line each", 1, names.map { it.size.height }.distinct().size)
    }

    /** When a short phase starts has no room under its part of the line. */
    @Test
    fun atTwiceTheFontTheYearIsAList() {
        show(sent("-seedPlan"), fontScale = 2f, width = 320)
        assertTheYearIsAList("Cut", "Lean bulk", "Cut")
    }

    /** When it starts has room there and its name hasn't. */
    @Test
    fun aNameTooLongForItsPhaseMakesTheYearAList() {
        val page = sent("-seedPlan")
        val year = page.year!!
        val parts = year.parts.map { if (it.label == "Lean bulk") it.copy(label = "Maintenance") else it }
        show(page.copy(year = year.copy(parts = parts)), width = 320)
        assertTheYearIsAList("Cut", "Maintenance", "Cut")
    }

    /** "Week 1" runs on over the weeks without a label, as far as the one that has the next. */
    @Test
    fun aLongPhasesLabelsDontRunIntoEachOther() {
        val page = sent("-seedManagedCut")
        assertEquals("Week 4 of 15, by Swift", listOf(1, 4), page.phase!!.labels)
        var fontScale by mutableFloatStateOf(1f)
        show(width = 320) {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                PlanContent(
                    MacroPlanState(page, null),
                    sent = null,
                    held = emptySet(),
                    taps(),
                )
            }
        }

        fun label(text: String) =
            rule
                .onAllNodes(hasText(text) and hasAnyAncestor(hasTestTag("plan.screen")), useUnmergedTree = true)
                .fetchSemanticsNodes()
                .map { it.boundsInRoot }
        for ((scale, first) in listOf(1f to "WEEK 1", 1.5f to "1", 2f to "1")) {
            fontScale = scale
            rule.waitForIdle()
            assertTrue("$first at $scale", label(first).single().right <= label("4").single().left)
        }
    }

    @Test
    fun rightToLeftTheYearRunsTheOtherWay() {
        val page = sent("-seedPlan")
        show(page, direction = LayoutDirection.Rtl)
        val year = namesInTheYear()
        assertEquals(listOf("Cut", "Lean bulk", "Cut"), year.map(::words))
        // Where they stand, whether they're in sight or not: on a low phone they're further down the page.
        val rights = year.map { it.positionInRoot.x + it.size.width }
        assertEquals("From the right, as it's read", rights.sortedDescending(), rights)
        assertTrue(rights.distinct().size == rights.size)
    }

    /** The estimate's mark stands out of the range's bar, and the formula's is a quieter one in it. */
    @Test
    fun theRangeIsDrawnBothWays() {
        val page = sent("-seedPlan")
        val maintenance =
            page.maintenance!!.copy(
                bar = MacroRangeBar(low = 0.2, high = 0.9, value = 0.45, formula = 0.65),
            )
        var direction by mutableStateOf(LayoutDirection.Ltr)
        show {
            CompositionLocalProvider(LocalLayoutDirection provides direction) {
                PlanContent(
                    MacroPlanState(page.copy(maintenance = maintenance), null),
                    sent = null,
                    held = emptySet(),
                    taps(),
                )
            }
        }
        for (way in LayoutDirection.entries) {
            direction = way
            val card = rule.onNodeWithTag("plan.maintenance").performScrollTo()
            val pixels = card.captureToImage().toPixelMap()
            val corner = card.fetchSemanticsNode().boundsInRoot
            val ends =
                listOf("2,450", "2,950").map {
                    rule.onNodeWithText(it, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
                }
            val left = ends.minOf { it.left } - corner.left
            val width = ends.maxOf { it.right } - ends.minOf { it.left }
            val foot = ends.minOf { it.top } - corner.top

            fun at(
                share: Float,
                over: Dp,
            ): Color {
                val x = left + width * if (way == LayoutDirection.Ltr) share else 1 - share
                return pixels[x.toInt(), (foot - with(rule.density) { over.toPx() }).toInt()]
            }
            val inside = 13.dp
            val above = 21.5.dp
            val (outside, range, formula, value) = listOf(0.15f, 0.55f, 0.65f, 0.45f).map { at(it, inside) }
            assertEquals("$way", 4, setOf(outside, range, formula, value).size)
            assertEquals(
                "Up to its end, $way",
                listOf(range, range, outside),
                listOf(0.25f, 0.85f, 0.95f).map { at(it, inside) },
            )
            assertEquals(
                "Only the estimate's stands out, $way",
                listOf(
                    value,
                    at(0.55f, above),
                ),
                listOf(0.45f, 0.65f).map {
                    at(it, above)
                },
            )
        }
    }

    @Test
    fun backGoesFromPlanToToday() {
        app.seed("-seedSampleData", "-seedPlan")
        val arguments = LaunchArguments.parse(listOf("-tab", "plan"), debug = true)
        show { RootScreen(app.model, arguments, clock = { app.now }) }
        waitFor("plan.currentPhase")
        rule.onNodeWithTag("tab.plan").assertIsSelected()
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        waitFor("today.screen")
        rule.onNodeWithTag("tab.today").assertIsSelected()
    }

    private companion object {
        const val EAT_AS_USUAL =
            "Eat as you normally do, log it, and weigh in each morning. Nothing changes until the data says what your maintenance is."
        const val EAT_TO_YOUR_OWN =
            "Eat to your own targets, log it, and weigh in each morning. Your maintenance is learned all the same."

        /** The whole card, which is one thing to a screen reader. */
        const val MAINTENANCE =
            "Maintenance, Getting there, 2,700 kcal a day, From 16 complete days against your weight trend. " +
                "Likely between 2,450 and 2,950."
    }

    // MARK: For the try only

    private fun SemanticsNode.stands() =
        "${words(this)} at ${positionInRoot.x.toInt()},${positionInRoot.y.toInt()} size $size shows ${boundsInRoot.run { "$left,$top,$right,$bottom" }}"

    private fun page(): String {
        val page = rule.onNodeWithTag("plan.screen").fetchSemanticsNode()
        return "page ${page.boundsInRoot} year ${rule.onNodeWithTag("plan.year").fetchSemanticsNode().run { "$positionInRoot $size" }}"
    }

    /** FOR THE TRY ONLY, always red: where the year's names are, as the page opens and scrolled to. */
    @Test
    fun forTheTryWhereTheYearStands() {
        show(sent("-seedPlan"), direction = LayoutDirection.Rtl)
        val first = "${page()}: ${namesInTheYear().map { it.stands() }}"
        rule.onNodeWithTag("plan.year").performScrollTo()
        rule.waitForIdle()
        throw AssertionError("READ AT FIRST $first | SCROLLED ${page()}: ${namesInTheYear().map { it.stands() }}")
    }

    /** FOR THE TRY ONLY, always red: whether the long phase's labels are in sight where their edges are compared. */
    @Test
    fun forTheTryWhereTheLabelsStand() {
        val page = sent("-seedManagedCut")
        var fontScale by mutableFloatStateOf(1f)
        show(width = 320) {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                PlanContent(MacroPlanState(page, null), sent = null, held = emptySet(), taps())
            }
        }
        val said =
            listOf(1f, 1.5f, 2f).map { scale ->
                fontScale = scale
                rule.waitForIdle()
                val labels = hasText("WEEK 1") or hasText("1") or hasText("4")
                val nodes =
                    rule
                        .onAllNodes(labels and hasAnyAncestor(hasTestTag("plan.screen")), useUnmergedTree = true)
                        .fetchSemanticsNodes()
                "$scale ${nodes.map { it.stands() }}"
            }
        throw AssertionError("READ ${rule.onNodeWithTag("plan.screen").fetchSemanticsNode().boundsInRoot} ${said.joinToString(" | ")}")
    }
}
