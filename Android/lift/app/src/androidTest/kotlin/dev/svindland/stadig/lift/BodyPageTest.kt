package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onChildren
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.body.BodyContent
import dev.svindland.stadig.lift.body.OnBody
import dev.svindland.stadig.lift.body.ProportionsContent
import dev.svindland.stadig.lift.shared.BodyScreen
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.MeasurementRequest
import dev.svindland.stadig.lift.shared.MeasurementScreen
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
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
import java.util.concurrent.atomic.AtomicLong

/** The real Swift, with an answer about Body as a test makes it, and a Save of a check-in that fails when it's told to. */
private class BodyMade(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    @Volatile
    var made: (BodyScreen) -> BodyScreen = { it }

    @Volatile
    var nextSaveFails = false

    override suspend fun measurement(
        request: MeasurementRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MeasurementScreen> {
        if (!request.save || !nextSaveFails) return real.measurement(request, nowMillis, zoneId)
        nextSaveFails = false
        return BridgeResult.Failed(BridgeProblem.Storage)
    }

    override suspend fun body(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BodyScreen> {
        val answer = real.body(nowMillis, zoneId)
        return if (answer is BridgeResult.Ok) BridgeResult.Ok(made(answer.value)) else answer
    }
}

/** Body on a device, in the whole app: the sample lifter's on Wednesday 16 December 2026, from the real Swift. */
class BodyPageTest {
    @get:Rule
    val keyboard = KeyboardRule()

    @get:Rule
    val rule = createComposeRule()

    @get:Rule
    val reader = ReaderRule()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val bridge = BodyMade(RealLiftAppBridge("", "", inMemory = true))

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
    private val restoring = StateRestorationTester(rule)

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    private fun host(
        fontScale: Float = 1f,
        width: Dp? = null,
        seeded: Boolean = true,
        flags: List<String> = listOf("-tab", "body"),
        first: String = "body.addMeasurements",
    ) {
        val all = listOf("-uiTesting") + flags
        val arguments = LaunchArguments.parse(if (seeded) all + "-seedSampleData" else all, debug = true)
        runBlocking { if (seeded) model.debugSession(checkNotNull(arguments.debugSession)) else model.skipOnboarding() }
        restoring.setContent {
            val base = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(base.density, fontScale)) {
                StadigTheme(accent = Ink.lift) {
                    Box(if (width == null) Modifier else Modifier.requiredWidth(width)) {
                        RootScreen(model, arguments)
                    }
                }
            }
        }
        waitFor(first)
        rule.letADoubleTapPass()
    }

    /** The sample lifter's, for a test that hosts the page's content by itself. */
    private fun sample(): BodyScreen {
        val seeded = LaunchArguments.parse(listOf("-seedSampleData"), debug = true).debugSession
        return runBlocking {
            model.debugSession(checkNotNull(seeded))
            (model.body() as BridgeResult.Ok).value
        }
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(tag: String) = rule.waitUntil("$tag is there", 30_000) { exists(tag) }

    private fun waitForNo(tag: String) = rule.waitUntil("$tag is gone", 10_000) { !exists(tag) }

    /** Body's list makes only the rows in sight. */
    private fun reach(tag: String) = rule.listIn("body.screen").performScrollToNode(hasTestTag(tag))

    private fun tap(tag: String) {
        val node = rule.onAllNodesWithTag(tag)[0]
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        rule.letADoubleTapPass()
        node.performClick()
        rule.waitForIdle()
    }

    /** What a reader has of the newest check-in's row. */
    private fun newest(): String {
        reach("body.measurement")
        return rule.rowWords("body.measurement").words.joinToString(" ")
    }

    @Test
    fun aCheckInAppearsAtTheTop() {
        host()
        val before = newest()
        tap("body.addMeasurements")
        waitFor("measurements.waist")
        // Written with no keyboard, which Save would be on its way up over.
        rule.onNodeWithTag("measurements.waist").performSemanticsAction(SemanticsActions.SetText) {
            check(it(AnnotatedString("81.5")))
        }
        tap("measurements.save")
        waitForNo("measurements.waist")
        rule.waitUntil("It's at the top", 10_000) { newest() != before }
        assertTrue(newest(), newest().endsWith("waist 81.5 cm"))
        rule.listIn("body.screen").performScrollToIndex(0)
        assertEquals("LAST CHECK-IN TODAY", rule.drawn("body.lastCheckIn"))
        assertTrue(rule.drawn("body.waist").contains("81.5 cm"))
        assertTrue("With its line", exists("body.waistLine"))
    }

    @Test
    fun aDeletedOneComesBackWithUndo() {
        host()
        val before = newest()
        rule.onAllNodesWithTag("body.measurement")[0].performTouchInput { longClick() }
        waitFor("body.menu.delete")
        assertFalse("Nothing yet", exists("toast"))
        tap("body.menu.delete")
        waitFor("toast")
        assertFalse(before == newest())
        tap("toast.undo")
        rule.waitUntil("It's back", 10_000) { newest() == before }
    }

    /**
     * What couldn't be read goes from over the check-ins, one of them is deleted, it's put back, and there's a new one: each moves those
     * under it, and the second tap is on another by then.
     */
    @Test
    fun theSecondTapOnRowsThatMovedOpensNothing() {
        val sample = sample()
        val first = sample.checkIns.first()
        val screen =
            sample.copy(
                physique = null,
                waistToHeight = null,
                waist = null,
                tape = emptyList(),
                proportions = null,
                checkIns = List(6) { first.copy(id = "row $it") },
            )
        var state by mutableStateOf(PageState(screen, BridgeProblem.Storage))
        var away by mutableStateOf(emptySet<String>())
        val moves =
            listOf(
                { state = PageState(screen, null) },
                { away = setOf("row 0") },
                { away = emptySet() },
                { state = PageState(screen.copy(checkIns = listOf(first.copy(id = "newer")) + screen.checkIns), null) },
            )
        val opened = mutableListOf<String?>()
        val onBody =
            OnBody(
                measure = {
                    opened += it
                    moves.getOrNull(opened.size - 1)?.invoke()
                },
            )
        rule.setContent { StadigTheme(accent = Ink.lift) { BodyContent(state, away, onBody) } }
        for (taps in 1..moves.size) {
            rule.doubleTapInPlace("body.measurement", within = "body.screen", index = 3) { opened.size >= taps }
            assertEquals("$opened", taps, opened.size)
        }
    }

    /** The page alone, with two check-ins, each of which goes as soon as it's deleted. */
    private fun aloneWithTwo() {
        val screen = sample()
        val two = PageState(screen.copy(checkIns = screen.checkIns.take(2)), null)
        var away by mutableStateOf(emptySet<String>())
        rule.setContent {
            StadigTheme(accent = Ink.lift) { BodyContent(two, away, OnBody(delete = { away = away + it })) }
        }
        reach("body.measurement")
    }

    private fun row() = rule.onAllNodesWithTag("body.measurement")[0]

    /** Deletes the newest as a reader does, by its action. */
    private fun delete() {
        val actions = row().fetchSemanticsNode().config[SemanticsActions.CustomActions]
        rule.runOnUiThread { assertTrue(actions.single().action()) }
        rule.waitForIdle()
    }

    /** The next one has it, and with none left what there is to do here. */
    @Test
    fun theFocusOfACheckInThatGoesStaysOnThePage() {
        InstrumentationRegistry.getInstrumentation().setInTouchMode(false)
        aloneWithTwo()
        row().performSemanticsAction(SemanticsActions.RequestFocus)
        delete()
        row().assertIsFocused()
        delete()
        rule.onNodeWithTag("body.addMeasurements").assertIsFocused()
    }

    @Test
    fun aReadersFocusStaysOnThePageToo() {
        reader.turn(on = true)
        aloneWithTwo()
        reader.goTo(row())
        delete()
        rule.waitUntil("It's on the next", 5_000) { reader.isOn(row()) }
        delete()
        rule.waitUntil("It's on Add check-in", 5_000) { reader.isOn(rule.onNodeWithTag("body.addMeasurements")) }
    }

    /** A line with its days under it is one thing. Apart, TalkBack had the line before everything else on the page, its title too. */
    @Test
    fun aReaderHasTheWaistsLineAsOneThing() {
        host()
        reach("body.waist")
        rule.onNodeWithTag("body.waistLine").onChildren().assertCountEquals(0)
    }

    /** How far over the foot of what scrolls the oldest check-in ends, with the page at its end. */
    private fun roomAtTheEnd(): Float {
        val page = rule.listIn("body.screen")
        page.performSemanticsAction(SemanticsActions.ScrollBy) { scroll -> val _ = scroll(0f, 10_000f) }
        rule.waitForIdle()
        val oldest = rule.onAllNodesWithTag("body.measurement").onLast().fetchSemanticsNode()
        return page.fetchSemanticsNode().boundsInRoot.bottom - oldest.boundsInRoot.bottom
    }

    /** The message stays until it's answered with a reader on, and what's under it is off the page for the reader. */
    @Test
    fun aReadersFocusIsClearOfTheMessageAtTheEnd() {
        reader.turn(on = true)
        host()
        roomAtTheEnd()
        val rows = rule.onAllNodesWithTag("body.measurement")
        val last = rows.fetchSemanticsNodes().lastIndex
        reader.goTo(rows[last])
        val actions = rows[last].fetchSemanticsNode().config[SemanticsActions.CustomActions]
        rule.runOnUiThread { assertTrue(actions.single().action()) }
        waitFor("toast")
        rule.waitUntil("It's on the one before", 5_000) { reader.isOn(rows[last - 1]) }
        val over =
            rule
                .onNodeWithTag("toast")
                .fetchSemanticsNode()
                .boundsInRoot.top
        assertTrue("It's over the message", rows[last - 1].fetchSemanticsNode().boundsInRoot.bottom <= over)
    }

    @Test
    fun withoutAReaderThePageHasNoMoreRoom() {
        host()
        val room = roomAtTheEnd()
        reader.turn(on = true)
        rule.waitUntil("There's more with a reader", 5_000) { roomAtTheEnd() > room + 60 }
        reader.turn(on = false)
        rule.waitUntil("And as much as before without", 5_000) { roomAtTheEnd() == room }
    }

    /** From its own sheet too, which goes down. */
    @Test
    fun theSheetDeletesIt() {
        host()
        val before = newest()
        tap("body.measurement")
        waitFor("measurements.delete")
        tap("measurements.delete")
        waitForNo("measurements.save")
        waitFor("toast")
        assertFalse(before == newest())
    }

    /** A reader has no long press to find: the row says it can be deleted. */
    @Test
    fun aRowIsAButtonThatCanBeDeleted() {
        host()
        newest()
        val row = rule.rowWords("body.measurement")
        assertEquals("$row", Role.Button to true, row.role to row.pressed)
        val actions =
            rule
                .onAllNodesWithTag("body.measurement")[0]
                .fetchSemanticsNode()
                .config
                .getOrNull(SemanticsActions.CustomActions)
                .orEmpty()
        assertEquals(listOf("Delete"), actions.map { it.label })
    }

    @Test
    fun proportionsOpen() {
        host()
        reach("body.proportions")
        tap("body.proportions")
        waitFor("body.ratios")
        tap("body.back")
        waitForNo("body.ratios")
        waitFor("body.proportions")
    }

    /** The tape's sheet over Proportions is Body's own: that page can go, and what wasn't saved is said still, with its Try again. */
    @Test
    fun aSaveThatFailedOnProportionsIsTriedAgainFromBody() {
        host(seeded = false, flags = listOf("-tab", "body", "-proportions"), first = "body.proportionsAdd")
        tap("body.proportionsAdd")
        waitFor("measurements.waist")
        // Written with no keyboard, which Save would be on its way up over.
        rule.onNodeWithTag("measurements.waist").performSemanticsAction(SemanticsActions.SetText) {
            check(it(AnnotatedString("32")))
        }
        bridge.nextSaveFails = true
        tap("measurements.save")
        waitFor("measurements.problem")
        tap("measurements.cancel")
        waitForNo("measurements.sheet")
        tap("body.back")
        waitForNo("body.proportionsAdd")
        waitFor("root.problem")
        tap("root.tryAgain")
        waitForNo("root.problem")
        rule.waitUntil("It's saved", 10_000) { "waist 32 in" in newest() }
    }

    /** The waist has its line all the same, as on iOS. */
    @Test
    fun aCheckInWithNoWaistSaysSo() {
        val sample = sample()
        val none = sample.copy(proportions = sample.proportions?.copy(waist = null, waistChange = null))
        rule.setContent { StadigTheme(accent = Ink.lift) { ProportionsContent(PageState(none, null), {}, {}, {}) } }
        val readings =
            rule.onAllNodesWithTag("body.reading").fetchSemanticsNodes().map { reading ->
                reading.config[SemanticsProperties.Text].map { it.text }.filter(String::isNotEmpty)
            }
        assertEquals(listOf("Waist", "—"), readings.last())
    }

    @Test
    fun physiqueOnYourShapeOpensBody() {
        host(flags = listOf("-tab", "progress", "-yourShape"), first = "progress.scorePhysique")
        tap("progress.scorePhysique")
        waitFor("body.physique")
        assertFalse("It's Body's tab, and no page over Progress", exists("progress.shapePage"))
        assertTrue(rule.rowWords("tab.body").selected == true)
    }

    /** The sample lifter was measured two days ago, so it's a new one's. */
    @Test
    fun todaysMeasureStepOpensBody() {
        host(seeded = false, flags = listOf("-tab", "today"), first = "today.actionMeasure")
        tap("today.actionMeasure")
        waitFor("body.addMeasurements")
    }

    /** A new lifter's says what the page is for by what there is to do on it. */
    @Test
    fun nothingYet() {
        host(seeded = false)
        for (tag in listOf("body.physique", "body.waist", "body.latest", "body.measurement", "body.lastCheckIn")) {
            assertFalse(tag, exists(tag))
        }
    }

    /** With no marks there's no scale to draw the waist on. The number and the sentence say it still. */
    @Test
    fun aWaistWithNoMarksHasNoChart() {
        bridge.made = { screen -> screen.copy(waist = screen.waist?.copy(marks = emptyList())) }
        host()
        reach("body.waist")
        assertTrue(exists("body.waistSentence"))
        assertFalse(exists("body.waistLine"))
    }

    @Test
    fun aRotationKeepsThePlace() {
        host()
        reach("body.proportions")
        tap("body.proportions")
        waitFor("body.ratios")
        restoring.emulateSavedInstanceStateRestore()
        waitFor("body.ratios")
        Espresso.pressBack()
        waitFor("body.proportions")
    }

    @Test
    fun atTwiceTheFontNothingIsCut() {
        host(fontScale = 2f, width = 320.dp)
        for (tag in listOf(
            "body.physique",
            "body.waistToHeight",
            "body.waist",
            "body.latest",
            "body.proportions",
            "body.measurement",
        )) {
            reach(tag)
            rule.assertUncut(tag)
        }
        rule.assertTextsUncut("body.addMeasurements")
        reach("body.proportions")
        tap("body.proportions")
        waitFor("body.ratios")
        rule.assertTextsUncut("body.proportionsPage")
    }

    private companion object {
        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
