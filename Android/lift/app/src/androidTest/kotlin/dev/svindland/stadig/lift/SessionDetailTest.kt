package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.navigation3.runtime.NavKey
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.HistoryRowView
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.PartView
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SessionDetailScreen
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
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/** The real Swift bridge, except that a session can't be read while a test says so, and is [made] into what no launch has. */
private class DetailMade(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val failing = AtomicBoolean(false)

    @Volatile
    var made: (SessionDetailScreen) -> SessionDetailScreen = { it }

    override suspend fun sessionDetail(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SessionDetailScreen> {
        if (failing.get()) return BridgeResult.Failed(BridgeProblem.Storage)
        val answer = real.sessionDetail(sessionId, nowMillis, zoneId)
        return if (answer is BridgeResult.Ok) BridgeResult.Ok(made(answer.value)) else answer
    }
}

/** A finished session in full on a device, from the real Swift, and the ways to it. Plan's is in PlanPageTest. */
class SessionDetailTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = DetailMade(RealLiftAppBridge("", "", inMemory = true))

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

    private fun seed(vararg flags: String) {
        val arguments = LaunchArguments.parse(flags.toList(), debug = true)
        runBlocking { model.debugSession(checkNotNull(arguments.debugSession)) }
    }

    /** The sample lifter's newest session, and what Swift has of it. */
    private fun newest(): Pair<HistoryRowView, SessionDetailScreen> =
        runBlocking {
            val history = (model.history(60) as BridgeResult.Ok).value
            val row = history.months.flatMap { it.rows }.first { it.kind == "session" }
            row to (model.sessionDetail(row.id) as BridgeResult.Ok).value
        }

    private fun host(
        initial: List<NavKey>,
        first: String,
        fontScale: Float = 1f,
        width: Dp? = null,
    ) {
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

    /** A tap that's meant, not the second of two, on the first of its kind, scrolled to. */
    private fun tap(tag: String) {
        val node = rule.onAllNodesWithTag(tag)[0]
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        rule.letADoubleTapPass()
        node.performClick()
        rule.waitForIdle()
    }

    @Test
    fun everySetIsThere() {
        seed("-seedSampleData")
        val (row, detail) = newest()
        host(listOf(ProgressKey, HistoryKey), first = "history.session")
        tap("history.session")
        waitFor("sessionDetail.set")
        assertEquals(detail.exercises.sumOf { it.sets.size }, count("sessionDetail.set"))
        val page = rule.drawn("sessionDetail.screen")
        assertTrue(page, page.startsWith("HISTORY · "))
        for (exercise in detail.exercises) assertTrue(exercise.name, exercise.name in page)
        assertTrue(page, row.title in page)
        val figures = rule.drawn("sessionDetail.figures")
        assertTrue(figures, figures.startsWith("${detail.minutes} min minutes ${detail.workSets} work set"))
        assertFalse("It was done on this phone", "recorded on" in figures)
        tap("sessionDetail.back")
        waitFor("history.session")
    }

    @Test
    fun aDropSetReadsOnOneLine() {
        seed("-seedSampleData")
        val (row, _) = newest()
        bridge.made = { detail ->
            val exercise = detail.exercises.first()
            val set = exercise.sets.first { it.number != null }
            val drops = listOf(PartView(7, 40.0, load = null, guess = false))
            detail.copy(exercises = listOf(exercise.copy(sets = listOf(set.copy(line = set.line.copy(parts = drops))))))
        }
        host(listOf(ProgressKey, HistoryKey, SessionDetailKey(row.id, DetailFrom.HISTORY)), first = "sessionDetail.set")
        val set = rule.drawn("sessionDetail.set")
        assertTrue(set, " → 40 × 7" in set)
        rule.assertUncut("sessionDetail.set")
        val value = rule.onNode(hasText(" → 40 × 7", substring = true), useUnmergedTree = true).fetchSemanticsNode()
        val layouts = mutableListOf<TextLayoutResult>()
        val read = value.config[SemanticsActions.GetTextLayoutResult].action
        assertTrue("The layout can be read", read?.invoke(layouts) == true)
        assertEquals(set, 1, layouts.single().lineCount)
    }

    /** Over the summary, which is as it was behind it. */
    @Test
    fun theSummarysEverySetOpensIt() {
        runBlocking { model.skipOnboarding() }
        seed("-startSession", "-sessionAt", "summary")
        host(listOf(TodayKey), first = "summary.sets")
        val row = rule.drawn("summary.sets")
        assertTrue(row, Regex("""^Every set \d+ work sets? across \d+ exercises?$""").matches(row))
        tap("summary.sets")
        waitFor("sessionDetail.set")
        val page = rule.drawn("sessionDetail.screen")
        assertFalse(page, "HISTORY" in page)
        assertTrue(page, "Every set" in page)
        tap("sessionDetail.back")
        waitFor("summary.done")
        tap("summary.done")
        waitFor("today.screen")
    }

    /** From an old list. */
    @Test
    fun aDeletedSessionSaysSo() {
        seed("-seedSampleData")
        val gone = SessionDetailKey("00000000-0000-4000-8000-000000000000", DetailFrom.HISTORY)
        host(listOf(ProgressKey, HistoryKey, gone), first = "sessionDetail.deleted")
        assertEquals("This session was deleted.", rule.drawn("sessionDetail.screen"))
    }

    @Test
    fun aSessionThatCantBeReadSaysSo() {
        seed("-seedSampleData")
        val (row, _) = newest()
        bridge.failing.set(true)
        host(
            listOf(ProgressKey, HistoryKey, SessionDetailKey(row.id, DetailFrom.HISTORY)),
            first = "sessionDetail.retry",
        )
        assertEquals("Couldn't load this session.", rule.drawn("sessionDetail.problem"))
        bridge.failing.set(false)
        tap("sessionDetail.retry")
        waitFor("sessionDetail.set")
        assertFalse(exists("sessionDetail.retry"))
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        seed("-seedSampleData")
        val (row, _) = newest()
        host(
            listOf(ProgressKey, HistoryKey, SessionDetailKey(row.id, DetailFrom.HISTORY)),
            first = "sessionDetail.set",
            fontScale = 2f,
            width = 320.dp,
        )
        rule.assertTextsUncut("sessionDetail.figures")
        rule.assertTextsUncut("sessionDetail.felt")
        for (set in 0 until count("sessionDetail.set")) rule.assertUncut("sessionDetail.set", set)
    }

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
