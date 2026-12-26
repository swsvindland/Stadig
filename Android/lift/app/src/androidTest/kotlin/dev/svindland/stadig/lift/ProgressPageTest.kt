package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.navigation3.runtime.NavKey
import androidx.test.espresso.Espresso
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.STACKED_FONT_SCALE
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.ProgressScreen
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.ScoreChangeView
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/** The real Swift bridge, except that Progress can't be read while a test says so, and is [made] into what the sample lifter's isn't. */
private class ProgressFails(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val failing = AtomicBoolean(false)

    @Volatile
    var made: (ProgressScreen) -> ProgressScreen = { it }

    override suspend fun progress(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgressScreen> {
        if (failing.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        val answer = real.progress(range, nowMillis, zoneId)
        return if (answer is BridgeResult.Ok) BridgeResult.Ok(made(answer.value)) else answer
    }
}

/** Progress and the ratings on a device: the sample lifter's on Wednesday 16 December 2026, from the real Swift. */
class ProgressPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = ProgressFails(RealLiftAppBridge("", "", inMemory = true))

    /** Each call is a second after the last, so a newer write is newer. */
    private val clock = AtomicLong(NOON)
    private val model =
        LiftAppModel(
            bridge,
            { clock.addAndGet(1_000) },
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    private fun host(
        initial: List<NavKey> = listOf(ProgressKey),
        first: String = "progress.strength",
        fontScale: Float = 1f,
        width: Dp? = null,
        seeded: Boolean = true,
    ) {
        runBlocking {
            if (seeded) {
                val arguments = LaunchArguments.parse(listOf("-seedSampleData"), debug = true)
                model.debugSession(checkNotNull(arguments.debugSession))
            } else {
                model.skipOnboarding()
            }
        }
        rule.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale)) {
                StadigTheme(accent = Ink.lift) {
                    Box(if (width == null) Modifier else Modifier.requiredWidth(width)) {
                        MainScreen(
                            model,
                            LaunchArguments.NONE.copy(uiTesting = true),
                            initial = initial,
                            clock = clock::get,
                        )
                    }
                }
            }
        }
        waitFor(first)
        rule.letADoubleTapPass()
    }

    private fun count(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    private fun exists(tag: String) = count(tag) > 0

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    /** A tap that's meant, not the second of two, on the thing scrolled to. */
    private fun tap(
        tag: String,
        index: Int = 0,
    ) {
        val node = rule.onAllNodesWithTag(tag)[index]
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        rule.letADoubleTapPass()
        node.performClick()
        rule.waitForIdle()
    }

    private fun words(
        tag: String,
        index: Int = 0,
    ) = rule.rowWords(tag, index).words.joinToString(" ")

    @Test
    fun monthAndYearChangeWhatItSays() {
        host()
        rule.onNodeWithTag("progress.rangeMonth").assertIsSelected()
        val month = rule.drawn("progress.strengthChange") to words("progress.otherScores")
        assertTrue("$month", month.first.endsWith(" this month") && " this month" in month.second)
        tap("progress.rangeYear")
        rule.waitUntil("The year's numbers", 10_000) { rule.drawn("progress.strengthChange") != month.first }
        rule.onNodeWithTag("progress.rangeYear").assertIsSelected()
        val year = rule.drawn("progress.strengthChange") to words("progress.otherScores")
        assertNotEquals(month.second, year.second)
        assertFalse("$year", " this month" in year.second)
    }

    /** On Progress's own stack: Back is Progress, and Plan is as it was. */
    @Test
    fun aLiftOpensItsExercise() {
        host()
        val row = rule.rowWords("progress.lift")
        assertEquals(Role.Button, row.role)
        val name = row.words.single().substringBefore(":")
        assertTrue("$row", Regex("""^$name: score \d+, .+ kg estimated.*""").matches(row.words.single()))
        tap("progress.lift")
        waitFor("library.detail")
        waitFor("library.estimate")
        tap("library.back")
        waitFor("progress.strength")
        rule.onNodeWithTag("tab.progress").assertIsSelected()
        tap("tab.plan")
        waitFor("plan.block")
        assertFalse("Plan has no page over it", exists("library.detail"))
    }

    @Test
    fun theOtherScoresOpenYourShape() {
        host()
        val card = rule.rowWords("progress.otherScores")
        assertEquals("One button, that says all three", Role.Button, card.role)
        val said = card.words.single()
        for (score in listOf("Endurance: ", "Agility: ", "Discipline: ")) assertTrue(said, score in said)
        assertTrue(said, said.endsWith("Opens Your shape"))
        tap("progress.otherScores")
        waitFor("progress.shapePage")
        assertFalse("The bar is away", exists("tab.progress"))
    }

    @Test
    fun ratingsOpen() {
        host()
        val line = rule.drawn("progress.ratings")
        tap("progress.ratings")
        waitFor("progress.ratingsCard")
        val card = rule.drawn("progress.ratingsCard")
        assertTrue("$line, and $card", line.substringAfter("Your ratings ").substringBefore(" · ") in card)
        assertTrue(card, " checks so far. Machines are safer to take to failure" in card)
        tap("progress.back")
        waitFor("progress.ratings")
    }

    /** From Today's card, on the tab and not over Today. */
    @Test
    fun todaysScoresOpenProgress() {
        host(initial = listOf(TodayKey), first = "today.scores")
        val card = rule.rowWords("today.scores")
        assertEquals(Role.Button, card.role)
        for (score in listOf("Strength: ", "Endurance: ", "Agility: ", "Discipline: ")) {
            assertTrue("$card", score in card.words.single())
        }
        tap("today.scores")
        waitFor("progress.strength")
        rule.onNodeWithTag("tab.progress").assertIsSelected()
    }

    @Test
    fun backFromAPageKeepsTheTab() {
        host()
        tap("progress.shape")
        waitFor("progress.shapePage")
        Espresso.pressBack()
        waitFor("progress.strength")
        rule.onNodeWithTag("tab.progress").assertIsSelected()
        tap("progress.ratings")
        waitFor("progress.ratingsPage")
        Espresso.pressBack()
        waitFor("progress.strength")
        rule.onNodeWithTag("tab.progress").assertIsSelected()
        Espresso.pressBack()
        waitFor("today.screen")
    }

    /** A new lifter's lifts have no score, and nothing to open. */
    @Test
    fun aLiftWithNoScoreIsNoButton() {
        host(seeded = false)
        assertTrue(rule.drawn("progress.strength").startsWith("STRENGTH Scores appear once the main lifts have"))
        assertEquals(0, count("progress.lift"))
        val row = rule.rowWords("progress.unscoredLift")
        assertFalse("$row", row.pressed)
        assertTrue("$row", row.words.single().endsWith(", Not scored yet"))
    }

    @Test
    fun aProgressThatCantBeReadSaysSo() {
        bridge.failing.set(true)
        host(first = "progress.retry")
        assertFalse(exists("progress.strength"))
        bridge.failing.set(false)
        tap("progress.retry")
        waitFor("progress.strength")
        assertFalse(exists("progress.retry"))
    }

    /** On a narrow phone, with the longest words there are: every score moved since a month a year back. */
    @Test
    fun atTwiceTheFontNothingIsCut() {
        val since = ScoreChangeView(-12, "since", since = "2025-09-01", withYear = true)
        bridge.made = { screen ->
            val strength = checkNotNull(screen.strength)
            // The last of them as one that has never been done.
            val unscored =
                strength.lifts.last().copy(
                    exerciseID = null,
                    score = null,
                    fraction = null,
                    level = null,
                    estimate = null,
                    weakest = false,
                )
            screen.copy(
                strength =
                    strength.copy(
                        line = strength.line.copy(change = since),
                        lifts = strength.lifts.dropLast(1) + unscored,
                    ),
                others = screen.others.map { it.copy(change = since) },
            )
        }
        host(fontScale = 2f, width = 320.dp)
        rule.assertTextsUncut("progress.screen")
        for (row in 0 until count("progress.lift")) rule.assertUncut("progress.lift", row)
        tap("progress.ratings")
        waitFor("progress.ratingsCard")
        rule.assertTextsUncut("progress.ratingsPage")
    }

    /** Beside the title, where the range has the least room. */
    @Test
    fun theRangeFitsBesideTheTitle() {
        host(width = 320.dp)
        assertTheRangeIsWhole()
    }

    /** The largest text that still has the range beside the title. "Month" is wider than its half there, and shrinks to fit it. */
    @Test
    fun theRangeFitsInLargerText() {
        host(fontScale = STACKED_FONT_SCALE - 0.05f, width = 320.dp)
        assertTheRangeIsWhole()
    }

    private fun assertTheRangeIsWhole() {
        for (part in listOf("eyebrow", "rangeMonth", "rangeYear")) rule.assertTextsUncut("progress.$part")
    }

    /** Two of the names have "steady" under them there, and the third beside it. */
    @Test
    fun theSmallScoresStandOnOneLine() {
        bridge.made = { screen ->
            val steady = ScoreChangeView(0, "thisMonth", since = null, withYear = false)
            screen.copy(others = screen.others.map { it.copy(change = steady) })
        }
        host(width = 360.dp)
        val said = { node: SemanticsNode ->
            node.config.getOrNull(SemanticsProperties.Text)?.joinToString("") { it.text }
        }
        val numbers = mutableListOf<SemanticsNode>()

        fun walk(node: SemanticsNode) {
            if (said(node)?.toIntOrNull() != null) numbers += node
            node.children.forEach(::walk)
        }
        walk(rule.onNodeWithTag("progress.otherScores", useUnmergedTree = true).fetchSemanticsNode())
        assertEquals(3, numbers.size)
        val feet = numbers.map { unclipped(it).bottom }
        assertEquals("$feet", 1, feet.distinct().size)
    }

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
