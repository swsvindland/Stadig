package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.ScoreChangeView
import dev.svindland.stadig.lift.shared.ScoreScreen
import dev.svindland.stadig.lift.shared.ShapeScreen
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

/** The real Swift bridge, except that a score can't be read while a test says so, and the shape is [made] into what no launch has. */
private class ShapeMade(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val scoreFails = AtomicBoolean(false)

    @Volatile
    var made: (ShapeScreen) -> ShapeScreen = { it }

    override suspend fun shape(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ShapeScreen> {
        val answer = real.shape(range, nowMillis, zoneId)
        return if (answer is BridgeResult.Ok) BridgeResult.Ok(made(answer.value)) else answer
    }

    override suspend fun score(
        stat: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ScoreScreen> =
        if (scoreFails.get()) BridgeResult.Failed(BridgeProblem.Storage) else real.score(stat, nowMillis, zoneId)
}

/** Your shape and each score's own page on a device: the sample lifter's on Wednesday 16 December 2026, from the real Swift. */
class ShapePageTest {
    @get:Rule
    val rule = createComposeRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = ShapeMade(RealLiftAppBridge("", "", inMemory = true))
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
        fontScale: Float = 1f,
        width: Dp? = null,
    ) {
        val arguments = LaunchArguments.parse(listOf("-seedSampleData"), debug = true)
        runBlocking { model.debugSession(checkNotNull(arguments.debugSession)) }
        rule.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale)) {
                StadigTheme(accent = Ink.lift) {
                    Box(if (width == null) Modifier else Modifier.requiredWidth(width)) {
                        MainScreen(
                            model,
                            LaunchArguments.NONE.copy(uiTesting = true),
                            initial = listOf(ProgressKey, ShapeKey),
                            clock = clock::get,
                        )
                    }
                }
            }
        }
        waitFor("progress.figure")
        rule.letADoubleTapPass()
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    /** A tap that's meant, not the second of two, on the thing scrolled to. */
    private fun tap(tag: String) {
        val node = rule.onAllNodesWithTag(tag)[0]
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        rule.letADoubleTapPass()
        node.performClick()
        rule.waitForIdle()
    }

    /** One element, that says each corner. */
    @Test
    fun theFigureSaysAllSix() {
        host()
        val figure = rule.rowWords("progress.figure")
        assertEquals(listOf("Your shape"), figure.words)
        val said = checkNotNull(figure.state)
        val names = listOf("Strength", "Endurance", "Agility", "Physique", "Vitality", "Discipline")
        assertEquals(said, names.toSet(), said.split(", ").map { it.substringBefore(" ") }.toSet())
        assertTrue(said, "Vitality not measured yet" in said)
    }

    /** Stadig Macro measures it: its row says so and opens nothing, and beside it is where to get the app. */
    @Test
    fun vitalityOffersStadigMacro() {
        host()
        val row = rule.rowWords("progress.scoreVitality")
        assertFalse("$row", row.pressed)
        assertEquals("Vitality. Not measured yet. Measured by Stadig Macro. Also free.", row.words.single())
        val get = rule.rowWords("progress.getMacro")
        assertEquals(listOf("Get it") to Role.Button, get.words to get.role)
        assertTrue(get.pressed)
    }

    /** Strength is the page under this one. Physique's is Body, which [BodyPageTest] opens. */
    @Test
    fun strengthGoesBack() {
        host()
        assertTrue(rule.rowWords("progress.scorePhysique").pressed)
        tap("progress.scoreStrength")
        waitFor("progress.strength")
        assertFalse(exists("progress.shapePage"))
    }

    /** With nothing from Health Connect: it says where the first of the heart's numbers comes from. */
    @Test
    fun enduranceOpens() {
        host()
        tap("progress.scoreEndurance")
        waitFor("progress.endurance")
        val page = rule.drawn("progress.scorePage")
        assertTrue(page, "Cardio a week" in page)
        for (word in listOf("VO₂ max", "From your watch", "Resting HR")) assertTrue(page, word in page)
        assertTrue("Its studies", "Sources" in page)
        tap("progress.back")
        waitFor("progress.figure")
    }

    /** Its rule is the plan's own, and no study's. */
    @Test
    fun disciplineHasNoSources() {
        host()
        tap("progress.scoreDiscipline")
        waitFor("progress.discipline")
        val page = rule.drawn("progress.scorePage")
        assertTrue(page, " planned in the last four weeks" in page)
        assertFalse(page, "Sources" in page)
    }

    @Test
    fun aScoreThatCantBeReadSaysSo() {
        host()
        bridge.scoreFails.set(true)
        tap("progress.scoreAgility")
        waitFor("progress.retry")
        assertFalse(exists("progress.agility"))
        bridge.scoreFails.set(false)
        tap("progress.retry")
        waitFor("progress.agility")
        assertFalse(exists("progress.retry"))
    }

    /** On a narrow phone, with the longest words there are. */
    @Test
    fun atTwiceTheFontNothingIsCut() {
        val since = ScoreChangeView(-12, "since", since = "2025-09-01", withYear = true)
        bridge.made = { shape ->
            val rows =
                shape.rows.map { row ->
                    if (row.line.score == null) row else row.copy(line = row.line.copy(change = since))
                }
            shape.copy(rows = rows)
        }
        host(fontScale = 2f, width = 320.dp)
        rule.assertTextsUncut("progress.shapePage")
        for (score in listOf("Endurance", "Agility", "Discipline")) {
            tap("progress.score$score")
            waitFor("progress.${score.lowercase()}")
            rule.assertTextsUncut("progress.scorePage")
            tap("progress.back")
            waitFor("progress.figure")
        }
    }

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
