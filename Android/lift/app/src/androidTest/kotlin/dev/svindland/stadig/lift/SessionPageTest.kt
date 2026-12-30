package dev.svindland.stadig.lift

import android.os.SystemClock
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.exercise.ExerciseKey
import dev.svindland.stadig.lift.session.SessionContent
import dev.svindland.stadig.lift.session.SessionPage
import dev.svindland.stadig.lift.shared.Chip
import dev.svindland.stadig.lift.shared.DebugSession
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiveSessionScreen
import dev.svindland.stadig.lift.shared.LiveSessionState
import dev.svindland.stadig.lift.shared.LiveSessionViewModel
import dev.svindland.stadig.lift.shared.LiveView
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.RowState
import dev.svindland.stadig.lift.shared.SessionActions
import dev.svindland.stadig.lift.shared.SessionRequest
import dev.svindland.stadig.lift.shared.SetLineView
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference

/** The real Swift bridge, except that session answers, when told to, fail: the one case a real store won't make on cue. */
private class FailsNextSession(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    /** While set, every session answer fails: the page asks more than once (its first `show`, and the model's first status). */
    val failing = AtomicBoolean(false)

    /** While set, the next request of this kind fails, once. */
    val failOnce = AtomicReference<String?>(null)

    /** What the ones that fail fail with. */
    @Volatile
    var problem = BridgeProblem.Storage

    /** What an answer is made into: how a page looks where the plan would have to be a certain one, or every set logged. */
    @Volatile
    var made: (LiveView) -> LiveView = { it }

    override suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen> =
        if (failing.get() || failOnce.compareAndSet(request.action, null)) {
            BridgeResult.Failed(problem)
        } else {
            val answer = real.session(request, nowMillis, zoneId)
            if (answer is BridgeResult.Ok) {
                BridgeResult.Ok(
                    answer.value.copy(live = answer.value.live?.let(made)),
                )
            } else {
                answer
            }
        }
}

/**
 * The session's page on a device, over the real Swift app model in memory: a started session on Today's back stack, and the page
 * alone where a test needs a failing bridge or a larger font.
 */
class SessionPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: LiftAppModel? = null
    private var bridge: FailsNextSession? = null

    /** The phone's clock stopped at a moment, for what goes by how long after another a tap comes; null while it runs. */
    @Volatile
    private var stoppedAt: Long? = null

    private fun clock(): Long = stoppedAt ?: System.currentTimeMillis()

    @After
    fun letGo() {
        model?.close()
        scope.cancel()
    }

    /** An onboarded model with a session started (`-skipOnboarding -startSession`, `-sessionAt` as given), over the real bridge. */
    private fun built(sessionAt: String? = null): LiftAppModel {
        val wrapped = FailsNextSession(RealLiftAppBridge("", "", inMemory = true))
        bridge = wrapped
        val made =
            LiftAppModel(
                wrapped,
                ::clock,
                DeviceZone.zone,
                { DeviceZone.check().join() },
                scope,
                RestAlarm.None,
                { true },
            )
        model = made
        runBlocking {
            made.skipOnboarding()
            made.debugSession(
                DebugSession(
                    seedSampleData = false,
                    outOfStep = false,
                    strengthBlock = false,
                    forgotClass = false,
                    askRecovery = false,
                    startSession = true,
                    sessionAt = sessionAt,
                    gymSauna = false,
                    macro = null,
                    sharedProfile = false,
                ),
            )
        }
        return made
    }

    /** The whole main screen over the started session: Today with the session's page on it. */
    private fun hostMain(
        sessionAt: String? = null,
        wide: Boolean = false,
    ) {
        val made = built(sessionAt)
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                // A screen wider than the phone's: 900 dp, centred on the window, which is as wide as an unfolded phone or a tablet.
                val frame = if (wide) Modifier.requiredWidth(900.dp).fillMaxHeight().testTag("wide") else Modifier
                Box(frame) { MainScreen(made, LaunchArguments.NONE, initial = listOf(TodayKey, SessionKey)) }
            }
        }
        waitFor("session.exerciseName")
    }

    /** The page alone, with a session view model of its own, so a test can have the bridge fail under it or the text be large. */
    private fun hostPage(
        failFirst: Boolean = false,
        fontScale: Float? = null,
        sessionAt: String? = null,
        phone: State<Phone>? = null,
        showing: (LiveView) -> LiveView = { it },
    ) {
        val made = built(sessionAt)
        checkNotNull(bridge).made = showing
        if (failFirst) checkNotNull(bridge).failing.set(true)
        rule.setContent {
            val base = LocalDensity.current
            val on = phone?.value
            CompositionLocalProvider(
                LocalDensity provides
                    Density(on?.density ?: base.density, on?.fontScale ?: fontScale ?: base.fontScale),
            ) {
                StadigTheme(accent = Ink.lift) {
                    val session =
                        viewModel {
                            LiveSessionViewModel(
                                made,
                                createSavedStateHandle(),
                                ::clock,
                                SystemClock::elapsedRealtime,
                            )
                        }
                    Box(if (on == null) Modifier else Modifier.requiredWidth(on.width.dp)) {
                        SessionPage(
                            session,
                            onMinimize = {},
                            onExercise = {},
                        )
                    }
                }
            }
        }
        waitFor("session.screen")
    }

    private fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    // The first call loads the Swift libraries: a slow emulator takes a while.
    private fun waitFor(
        tag: String,
        timeout: Long = 30_000,
    ) = rule.waitUntil(timeoutMillis = timeout) { exists(tag) }

    private fun words(
        tag: String,
        index: Int = 0,
    ): String =
        rule
            .onAllNodesWithTag(tag)[index]
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.Text)
            ?.joinToString { it.text }
            .orEmpty()

    private fun progress(): Float =
        checkNotNull(
            rule
                .onNodeWithTag(
                    "session.strip",
                ).fetchSemanticsNode()
                .config
                .getOrNull(SemanticsProperties.ProgressBarRangeInfo),
        ).current

    @Test
    fun thePageShowsTheFirstLift() {
        hostMain()
        rule.onNodeWithTag("session.screen").assertExists()
        assertTrue("The session has a title", words("session.title").isNotBlank())
        assertTrue("The first exercise has a name", words("session.exerciseName").isNotBlank())
        rule.assertTitle("session.exerciseName", 32)
        assertTrue("The eyebrow names what it is", words("session.eyebrow").isNotBlank())
        rule.onNodeWithTag("session.strip").assertExists()
        // A running clock in minutes and seconds, and the place in the session.
        assertTrue(
            "The clock reads ${words("session.clock")}",
            Regex("""^(\d+:)?\d+:\d\d$""").matches(words("session.clock")),
        )
        assertTrue(
            "The place reads ${words("session.place")}",
            Regex("""^exercise 1 of \d+$""").matches(words("session.place")),
        )
        rule.onNodeWithTag("session.minimize").assertExists()
        rule.onNodeWithTag("session.options").assertExists()
        // The dock's place is at the bottom.
        rule.onNodeWithTag("session.dock").assertExists()
    }

    @Test
    fun theColumnIsNoWiderThan560dp() {
        hostMain(wide = true)
        val screen = rule.onNodeWithTag("session.screen").fetchSemanticsNode().boundsInRoot
        val frame = rule.onNodeWithTag("wide").fetchSemanticsNode().boundsInRoot
        val limit = with(rule.density) { 560.dp.toPx() }
        val one = with(rule.density) { 1.dp.toPx() }
        assertTrue("The frame is ${frame.width} px, not wider than the column's cap $limit", frame.width > limit + one)
        assertTrue("The column is ${screen.width} px wide, over the $limit px cap", screen.width <= limit + 1f)
        assertTrue("The column is ${screen.width} px wide, not the cap $limit", screen.width >= limit - 1f)
        assertTrue(
            "The column's centre ${screen.center.x} is not the frame's ${frame.center.x}",
            kotlin.math.abs(screen.center.x - frame.center.x) <= one,
        )
    }

    @Test
    fun backMinimizesAndTodayResumes() {
        hostMain()
        val title = words("session.title")
        val exercise = words("session.exerciseName")
        Espresso.pressBack()
        // The session keeps running: Today says so, with its name, and offers Resume.
        waitFor("today.resumeSession")
        assertFalse("The page went", exists("session.screen"))
        assertEquals(title, words("today.heroTitle"))
        rule.onNodeWithTag("today.resumeSession").performClick()
        waitFor("session.exerciseName")
        assertEquals(title, words("session.title"))
        assertEquals("It is the same session, at the same lift", exercise, words("session.exerciseName"))
    }

    @Test
    fun aFailedSaveKeepsTheCorrectionOpenWithItsProblem() {
        hostMain(sessionAt = "rest")
        waitFor("session.loggedSet")
        rule.onAllNodesWithTag("session.loggedSet")[0].performScrollTo().performClick()
        waitFor("editSet.save")
        checkNotNull(bridge).failOnce.set(SessionActions.EDIT_SAVE)
        rule.onNodeWithTag("editSet.save").performClick()
        // The sheet is still there, says what went wrong and offers Try again.
        waitFor("editSet.problem")
        val said = context.getString(R.string.root_write_problem)
        assertEquals("That it wasn't saved", 1, rule.onAllNodesWithText(said).fetchSemanticsNodes().size)
        assertTrue("The correction is still open", exists("editSet.save"))
        assertTrue("Try again is in the sheet", exists("editSet.retry"))
        // And on screen: a sheet that went down before the answer would still be composed, but out of sight.
        rule.onNodeWithTag("editSet.retry").assertIsDisplayed()
        rule.onNodeWithTag("editSet.save").assertIsDisplayed()
        // Saving again works: the correction closes.
        rule.onNodeWithTag("editSet.save").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { !exists("editSet.save") }
        assertFalse("The problem went", exists("editSet.problem"))
    }

    /** What Swift has no meaning for it refuses however often it's sent, so the sheet offers to put the words away, and stays. */
    @Test
    fun aSaveThatCantWorkIsPutAway() {
        hostMain(sessionAt = "rest")
        waitFor("session.loggedSet")
        rule.onAllNodesWithTag("session.loggedSet")[0].performScrollTo().performClick()
        waitFor("editSet.save")
        checkNotNull(bridge).problem = BridgeProblem.InvalidInput
        checkNotNull(bridge).failOnce.set(SessionActions.EDIT_SAVE)
        rule.onNodeWithTag("editSet.save").performClick()
        waitFor("editSet.dismiss")
        assertFalse("Try again would do nothing", exists("editSet.retry"))
        rule.onNodeWithTag("editSet.dismiss").performClick()
        rule.waitUntil("The words go", 10_000) { !exists("editSet.problem") }
        rule.onNodeWithTag("editSet.save").assertIsDisplayed()
        rule.onNodeWithTag("editSet.cancel").performClick()
        rule.waitUntil("The page has nothing to say", 10_000) { !exists("editSet.sheet") }
        assertFalse(exists("session.dismiss"))
        // The page says what's its own the same way. It takes no tap the moment a sheet has gone from over it.
        rule.letADoubleTapPass()
        checkNotNull(bridge).failOnce.set(SessionActions.EDIT_OPEN)
        rule.onAllNodesWithTag("session.loggedSet")[0].performScrollTo().performClick()
        waitFor("session.dismiss")
        assertFalse(exists("session.retry"))
        rule.onNodeWithTag("session.dismiss").performClick()
        rule.waitUntil("The page's words go", 10_000) { !exists("session.dismiss") }
        assertTrue(exists("session.exerciseName"))
    }

    private fun isTyping(tag: String): Boolean =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .contains(SemanticsActions.SetText)

    /**
     * A correction's sheet goes down before Swift is told it was cancelled. When that fails the sheet is gone all the same, as Discard's
     * question is, with the page to use and one Try again on it; and the numbers it was cancelled with don't come back.
     */
    private fun assertAFailedCancelLeavesThePage(
        sheet: String,
        number: String,
        open: () -> Unit,
    ) {
        val waysOut =
            mapOf<String, () -> Unit>(
                "Cancel" to { rule.onNodeWithTag("$sheet.cancel").performClick() },
                "Back" to { Espresso.pressBack() },
                "Cancel with a number half typed" to {
                    rule.onNodeWithTag("$sheet.$number.entry").performClick()
                    rule.waitUntil(timeoutMillis = 10_000) { isTyping("$sheet.$number.entry") }
                    rule.onNodeWithTag("$sheet.$number.entry").performTextReplacement("9")
                    rule.onNodeWithTag("$sheet.cancel").performClick()
                },
            )
        for ((name, leave) in waysOut) {
            open()
            waitFor("$sheet.save")
            val before = rule.drawn("$sheet.$number.entry")
            rule.onNodeWithTag("$sheet.$number.plus").performScrollTo().performClick()
            rule.waitUntil(timeoutMillis = 10_000) { rule.drawn("$sheet.$number.entry") != before }
            checkNotNull(bridge).failOnce.set(SessionActions.EDIT_CANCEL)
            leave()
            waitFor("session.retry")
            rule.waitUntil("$name: the sheet is gone from over the page", 10_000) { !exists("$sheet.sheet") }
            val said = context.getString(R.string.session_problem)
            assertEquals("$name: said once", 1, rule.onAllNodesWithText(said).fetchSemanticsNodes().size)
            rule.letADoubleTapPass()
            rule.onNodeWithTag("session.retry").performClick()
            rule.waitUntil("$name: it's put right", 10_000) { !exists("session.retry") }
            assertFalse("$name: the sheet stays away", exists("$sheet.sheet"))
            open()
            waitFor("$sheet.save")
            assertEquals("$name: the change was cancelled", before, rule.drawn("$sheet.$number.entry"))
            rule.onNodeWithTag("$sheet.cancel").performClick()
            rule.waitUntil(timeoutMillis = 10_000) { !exists("$sheet.sheet") }
            rule.letADoubleTapPass()
        }
    }

    /** Trying that again would only read the session, with the set still in it, so there's nothing to try: they see it, and do it again. */
    @Test
    fun anUndoThatFailedIsSaidAsNotSaved() {
        hostMain(sessionAt = "rest")
        waitFor("rest.undo")
        checkNotNull(bridge).failOnce.set(SessionActions.UNDO)
        rule.letADoubleTapPass()
        rule.onNodeWithTag("rest.undo").performClick()
        waitFor("session.dismiss")
        assertEquals(
            1,
            rule.onAllNodesWithText("That wasn't saved. Check the session.").fetchSemanticsNodes().size,
        )
        assertFalse("There's nothing to try again", exists("session.retry"))
        val undone = hasContentDescription(" undone", substring = true)
        assertEquals("Not said to be undone", 0, rule.onAllNodes(undone).fetchSemanticsNodes().size)
        assertTrue("It's still logged", exists("session.loggedSet"))
        rule.onNodeWithTag("session.dismiss").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { !exists("session.dismiss") }
        rule.onNodeWithTag("rest.undo").performClick()
        // The set is open again, and the rest that's left is the one before it.
        rule.waitUntil("The set is taken back", 10_000) { !exists("session.loggedSet") }
        rule.waitUntil("It's said now", 10_000) { rule.onAllNodes(undone).fetchSemanticsNodes().isNotEmpty() }
    }

    @Test
    fun aFailedCancelOfASetLeavesThePage() {
        hostMain(sessionAt = "rest")
        assertAFailedCancelLeavesThePage("editSet", "reps") {
            waitFor("session.loggedSet")
            rule.onAllNodesWithTag("session.loggedSet")[0].performScrollTo().performClick()
        }
    }

    @Test
    fun aFailedCancelOfACardioPieceLeavesThePage() {
        hostMain(sessionAt = "cardio")
        waitFor("logger.done")
        val piece = words("session.exerciseName")
        rule.onNodeWithTag("logger.done").performClick()
        waitFor("cardio.ratingJustRight")
        // Swift takes a tap in the question's first half second as the second tap on Done.
        Thread.sleep(700)
        rule.onNodeWithTag("cardio.ratingJustRight").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { !exists("cardio.ratingJustRight") }
        // The last of the session stays on the page; one with more after it is opened from the list.
        if (!exists("session.correctCardio")) {
            val rows = rule.onAllNodesWithTag("session.exercise")
            rows[rows.fetchSemanticsNodes().indices.first { words("session.exercise", it).startsWith(piece) }]
                .performScrollTo()
                .performClick()
        }
        assertAFailedCancelLeavesThePage("editCardio", "amount") {
            waitFor("session.correctCardio")
            rule.onNodeWithTag("session.correctCardio").performScrollTo().performClick()
        }
    }

    @Test
    fun aFailedPullShowsTryAgain() {
        hostPage(failFirst = true)
        waitFor("session.retry")
        assertFalse("There is no screen to show yet", exists("session.exerciseName"))
        // The store is back: Try again asks again and gets the session.
        checkNotNull(bridge).failing.set(false)
        rule.onNodeWithTag("session.retry").performClick()
        waitFor("session.exerciseName")
        assertFalse("The problem went with the answer", exists("session.retry"))
    }

    @Test
    fun skipExerciseMovesOn() {
        hostMain()
        val first = words("session.exerciseName")
        rule.onNodeWithTag("session.options").performClick()
        waitFor("session.skipExercise")
        rule.onNodeWithTag("session.skipExercise").performClick()
        rule.waitUntil(timeoutMillis = 10_000) {
            exists("session.exerciseName") &&
                words("session.exerciseName") != first
        }
        assertNotEquals(first, words("session.exerciseName"))
        assertTrue("The place moved on", words("session.place").startsWith("exercise 2 of"))
    }

    /** The second of two quick taps is held with nothing new to say of it, so the page stays as it was. Then the set is skipped, not logged. */
    @Test
    fun aSetSkippedAfterAHeldTapIsntSaidToBeLogged() {
        hostPage(sessionAt = "set")
        waitFor("logger.load.entry")
        val first = words("session.exerciseName")
        stoppedAt = System.currentTimeMillis()
        rule.onNodeWithTag("logger.load.entry").performClick()
        rule.onNodeWithTag("logger.load.entry").performTextReplacement("82,5,0")
        repeat(2) { rule.onNodeWithTag("logger.ratingOrange").performSemanticsAction(SemanticsActions.OnClick) }
        waitFor("logger.load.error")
        rule.onNodeWithTag("session.options").performClick()
        waitFor("session.skipExercise")
        rule.onNodeWithTag("session.skipExercise").performClick()
        rule.waitUntil(timeoutMillis = 10_000) {
            exists("session.exerciseName") && words("session.exerciseName") != first
        }
        rule.waitForIdle()
        val said = rule.onNodeWithTag("session.announcement").fetchSemanticsNode().config
        assertEquals(
            "Skipping it says nothing of a set",
            "That isn't a number Stadig Lift can use. It stays as it was.",
            said.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(),
        )
    }

    @Test
    fun aNewSessionsStripIsEmpty() {
        hostMain()
        assertEquals("Nothing is done yet", 0f, progress(), 0f)
    }

    @Test
    fun theStripCountsProgress() {
        // A session a set into its rest: some of it done, and never more than all.
        hostMain(sessionAt = "rest")
        val done = progress()
        assertTrue("A set logged moves the strip, not $done", done > 0f && done <= 1f)
    }

    /** The dock is tall then. */
    @Test
    fun theNameIsSmallerWhileResting() {
        hostMain(sessionAt = "rest")
        waitFor("session.exerciseName")
        rule.assertTitle("session.exerciseName", 28)
    }

    @Test
    fun atTwiceTheFontNothingIsCutOff() {
        hostPage(fontScale = 2f)
        waitFor("session.exerciseName")
        for (tag in listOf("session.title", "session.eyebrow", "session.exerciseName")) assertUncut(tag)
        // The first set row, scrolled to: its words, its number and its chip all inside the screen.
        val rowTag = if (exists("session.setRow")) "session.setRow" else "session.loggedSet"
        rule.onAllNodesWithTag(rowTag)[0].performScrollTo()
        assertUncut(rowTag)
    }

    @Test
    fun atTwiceTheFontTheLoggerIsNotCutOff() {
        hostPage(fontScale = 2f, sessionAt = "set")
        waitFor("logger.panel")
        // The dock scrolls when large text makes it tall: each part is scrolled to before it is looked at.
        for (tag in listOf(
            "logger.header",
            "logger.load.entry",
            "logger.reps.entry",
            "logger.ratingOrange",
            "logger.ratingGreen",
            "logger.ratingRed",
        )) {
            assertUncut(tag)
        }
        // The set's number in the list above, in its pill (its text is cleared from semantics, so its place is what is read).
        assertPillShown("session.setNumber")
    }

    @Test
    fun atTwiceTheFontTheRestIsNotCutOff() {
        hostPage(fontScale = 2f, sessionAt = "rest")
        waitFor("rest.clock")
        for (tag in listOf(
            "rest.eyebrow",
            "rest.clock",
            "rest.length",
            "rest.less",
            "rest.more",
            "rest.skip",
            "rest.next",
        )) {
            if (!exists(tag)) continue
            assertUncut(tag)
        }
        assertTrue("The countdown is in the dock", exists("rest.clock"))
        assertPillShown("session.setNumber")
    }

    /** Its ratings are one row's menu there, as iOS's are at its largest sizes: the buttons would push the page off the screen. */
    @Test
    fun atTwiceTheFontTheMobilityTestIsNotCutOff() {
        hostPage(fontScale = 2f, sessionAt = "mobility-test")
        waitFor("mobilityTest.ratings")
        assertFalse("The buttons are the menu's instead", exists("mobilityTest.rating0"))
        // Taller than the page's room over the dock, where the phone's own bar has three buttons.
        rule.assertTextsUncut("session.instructions")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("mobilityTest.hurt").performScrollTo().performClick()
        waitFor("mobilityTest.needsResult")
        for (tag in listOf(
            "mobilityTest.heading",
            "mobilityTest.ratings",
            "mobilityTest.hurt",
            "mobilityTest.needsResult",
            "mobilityTest.save",
        )) {
            assertUncut(tag)
        }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("mobilityTest.ratings").performScrollTo().performClick()
        waitFor("mobilityTest.ratings.2")
        rule.onNodeWithTag("mobilityTest.ratings.2").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { words("mobilityTest.ratings") == "Result, Mostly clean" }
        assertUncut("mobilityTest.ratings")
        // The dash takes the pick back.
        rule.letADoubleTapPass()
        rule.onNodeWithTag("mobilityTest.ratings").performClick()
        waitFor("mobilityTest.ratings.none")
        rule.onNodeWithTag("mobilityTest.ratings.none").performClick()
        rule.waitUntil(timeoutMillis = 10_000) { words("mobilityTest.ratings") == "Result, —" }
    }

    @Test
    fun atTwiceTheFontAHoldIsNotCutOff() {
        hostPage(fontScale = 2f, sessionAt = "mobility-hold")
        waitFor("mobilityTest.start")
        assertUncut("mobilityTest.start")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("mobilityTest.start").performScrollTo().performClick()
        waitFor("mobilityTest.clock")
        assertUncut("mobilityTest.clock")
        assertUncut("mobilityTest.stop")
        rule.letADoubleTapPass()
        rule.onNodeWithTag("mobilityTest.stop").performScrollTo().performClick()
        waitFor("mobilityTest.held")
        for (tag in listOf("mobilityTest.held", "mobilityTest.again", "mobilityTest.save")) assertUncut(tag)
    }

    @Test
    fun atTwiceTheFontAnExerciseLookedAtIsNotCutOff() {
        // A name with as long a word as any in front, which the bar has to have room for.
        hostPage(
            fontScale = 2f,
            sessionAt = "rest",
            showing = { live ->
                live.copy(
                    look = live.look?.let { it.copy(back = it.back.copy(name = "Conventional Deadlift")) },
                )
            },
        )
        waitFor("rest.clock")
        rule.onAllNodesWithTag("session.exercise")[2].performScrollTo().performClick()
        waitFor("session.backToCurrent")
        for (tag in listOf("session.exerciseName", "session.doNow", "session.doNowNote", "session.backToCurrent")) {
            assertUncut(tag)
        }
        // The dock is out of the way of its sets, and the bar keeps the rest's countdown.
        assertFalse("The dock is folded away", exists("session.dock"))
        val said = rule.drawn("session.backToCurrent")
        assertTrue("The bar has no countdown: $said", Regex("""\d+:\d\d""").containsMatchIn(said))
        assertUncut("session.exercise", index = 2)
        rule.onNodeWithTag("session.backToCurrent").performClick()
        waitFor("session.dock")
        assertTrue("The rest is as it was", exists("rest.clock"))
    }

    @Test
    fun atTwiceTheFontASetWithDropsIsNotCutOff() = dropsAreNotCut(fontScale = 2f)

    /** The longest is too wide for a narrow phone at any text size, with a rating beside it. */
    @Test
    fun aSetWithDropsIsNotCutOff() = dropsAreNotCut(fontScale = 1f)

    @Test
    fun atTwiceTheFontAnOrdinarySetIsOneLine() = ordinarySetsAreOneLine(2f)

    /** A rep-out has the longest chip, and gives it the line under its own where there isn't room for both. */
    @Test
    fun anOrdinarySetIsOneLineAndNotMadeSmall() = ordinarySetsAreOneLine(1f, 1.3f)

    /** [lines] in every place a row has: done with a rating beside them, up next, and to come, as a rep-out, with the longest chip. */
    private fun withSets(
        live: LiveView,
        lines: List<SetLineView>,
    ): LiveView {
        val focus = live.focus ?: return live
        val row =
            focus.sets.first().copy(
                warmup = false,
                fast = false,
                note = null,
                chip = null,
                rating = null,
                ratingLabel = null,
            )
        val done = row.copy(state = RowState.Logged, editable = true)
        val rows =
            listOf(
                done.copy(rating = "orange", ratingLabel = "Just right"),
                done.copy(rating = "red", ratingLabel = "Missed"),
                row.copy(state = RowState.UpNext, editable = false),
                row.copy(state = RowState.Open, editable = false, chip = Chip.AsManyAsYouCan),
            )
        val sets =
            rows
                .flatMap { of ->
                    lines.map { of.copy(line = it.copy(plus = of.chip != null)) }
                }.mapIndexed { index, set ->
                    set.copy(setID = "$index", number = index + 1)
                }
        return live.copy(focus = focus.copy(warmups = null, sets = sets))
    }

    /** The third exercise looked at: another one's sets have the page to themselves, without the dock. */
    private fun lookAtTheThird() {
        waitFor("rest.clock")
        rule.onAllNodesWithTag("session.exercise")[2].performScrollTo().performClick()
        waitFor("session.backToCurrent")
        rule.waitUntil("the dock is folded away", 10_000) { !exists("session.dock") }
    }

    private fun dropsAreNotCut(fontScale: Float) {
        hostPage(fontScale = fontScale, sessionAt = "rest", showing = { withSets(it, DROP_SETS) })
        lookAtTheThird()
        for ((tag, count) in listOf("session.loggedSet" to 4, "session.setRow" to 4)) {
            assertEquals(count, rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size)
            for (index in 0 until count) {
                assertEquals("The drops are said", 2, rule.drawn(tag, index).count { it == '→' })
                rule.assertTextsUncut(tag, index)
                val value = value(tag, index)
                val starts = (1 until value.lineCount).map { value.layoutInput.text[value.getLineStart(it)] }
                assertEquals("A line starts at a drop", emptyList<Char>(), starts.filter { it != '→' })
            }
        }
    }

    /** Every one of [EVERYDAY_SETS] in every row, on each phone: whole, on one line, and no smaller than [leastFigure]. */
    private fun ordinarySetsAreOneLine(vararg scales: Float) {
        val phone = mutableStateOf(Phone(320, 1f, scales.first()))
        hostPage(sessionAt = "rest", phone = phone, showing = { withSets(it, EVERYDAY_SETS) })
        lookAtTheThird()
        val wrong = mutableListOf<String>()
        for (on in phones(*scales)) {
            phone.value = on
            rule.waitForIdle()
            for (tag in listOf("session.loggedSet", "session.setRow")) {
                val count = 2 * EVERYDAY_SETS.size
                assertEquals(count, rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size)
                for (index in 0 until count) {
                    val value = value(tag, index)
                    val said = value.layoutInput.text.text
                    if (value.lineCount > 1) wrong += "$on, $tag $index: ${brokenWords(value).ifEmpty { listOf(said) }}"
                    if (isCut(value)) wrong += "$on, $tag $index: '$said' is cut"
                    if (!isAtLeast(value, leastFigure(on.fontScale))) wrong += "$on, $tag $index: '$said' is small"
                }
            }
        }
        assertEquals("", wrong.joinToString("\n"))
    }

    /** How the set's value, the one text of the row with a "×", is laid out. */
    private fun value(
        tag: String,
        index: Int,
    ): TextLayoutResult {
        val laidOut = mutableListOf<TextLayoutResult>()

        fun walk(node: SemanticsNode) {
            val read = node.config.getOrNull(SemanticsActions.GetTextLayoutResult)?.action
            if (read != null) assertTrue("A text's layout can be read", read(laidOut))
            node.children.forEach(::walk)
        }
        walk(rule.onAllNodesWithTag(tag, useUnmergedTree = true)[index].fetchSemanticsNode())
        return laidOut.single { '×' in it.layoutInput.text }
    }

    /** A session can hold the same exercise twice: the page has arrived when it shows the item tapped, not one with its name. */
    @Test
    fun theExerciseAskedForIsKnownByItsItem() {
        val made = built("rest")

        fun screen(look: String?): LiveSessionScreen {
            val request = SessionRequest.of(SessionActions.LOOK).copy(look = look)
            return (runBlocking { made.session(request) } as BridgeResult.Ok).value
        }
        val start = screen(null)
        val live = checkNotNull(start.live)
        val name = checkNotNull(live.focus).name
        val twin = live.others[2]
        val rows = live.others.map { if (it.itemID == twin.itemID) it.copy(name = name) else it }

        fun state(screen: LiveSessionScreen) =
            LiveSessionState(
                screen = screen,
                problem = null,
                unsaved = false,
                lost = false,
                finishing = false,
                ended = null,
            )
        val shown = mutableStateOf(state(start.copy(live = live.copy(others = rows))))
        rule.setContent {
            StadigTheme(accent = Ink.lift) {
                SessionContent(
                    state = shown.value,
                    send = {},
                    onRetry = {},
                    onDismissProblem = {},
                    onMinimize = {},
                    onExercise = {},
                    finish = { _, _, _ -> },
                    swapOptions = { _, _ -> BridgeResult.Failed(BridgeProblem.Unexpected) },
                    look = {},
                )
            }
        }
        waitFor("session.exerciseName")
        rule.onAllNodesWithTag("session.exercise")[2].performScrollTo().performClick()
        rule.waitForIdle()
        assertFalse("Nothing has arrived yet", exists("session.showing"))
        val answer = screen(twin.itemID)
        val there = checkNotNull(answer.live)
        shown.value =
            state(answer.copy(live = there.copy(focus = there.focus?.copy(name = name), others = rows)))
        waitFor("session.showing")
    }

    /** What is only Compose's, the drop whose weight is open, is there on the way back too: iOS keeps its dock while it's folded. */
    @Test
    fun theDockIsAsItWasAfterBeingFoldedAway() {
        hostPage(fontScale = 2f, sessionAt = "drop-set")
        waitFor("logger.part.1.weight")
        rule.onNodeWithTag("logger.part.1.weight", useUnmergedTree = true).performScrollTo().performClick()
        waitFor("logger.part.1.load.entry")
        // The first exercise is done by here, and the one with the drops is in front.
        rule.onAllNodesWithTag("session.exercise")[0].performScrollTo().performClick()
        waitFor("session.backToCurrent")
        assertFalse("The dock is folded away", exists("session.dock"))
        rule.onNodeWithTag("session.backToCurrent").performClick()
        waitFor("session.dock")
        assertTrue("The drop's weight is still open", exists("logger.part.1.load.entry"))
    }

    /** The root's message can come while a number is being typed, and leave no room for the dock: the number is entered first. */
    @Test
    fun aNumberHalfTypedIsKeptWhenAMessageFoldsTheDock() {
        val message = mutableIntStateOf(0)
        val made = built("set")
        rule.setContent {
            val base = LocalDensity.current
            // The phone's 640 points as 853, where the dock and another exercise's sets have room, until a message takes some.
            CompositionLocalProvider(
                LocalDensity provides Density(base.density * 0.75f, base.fontScale),
                LocalMessageHeight provides message.intValue,
            ) {
                StadigTheme(accent = Ink.lift) {
                    SessionPage(
                        viewModel {
                            LiveSessionViewModel(
                                made,
                                createSavedStateHandle(),
                                ::clock,
                                SystemClock::elapsedRealtime,
                            )
                        },
                        onMinimize = {},
                        onExercise = {},
                    )
                }
            }
        }
        waitFor("logger.load.entry")
        rule.onAllNodesWithTag("session.exercise")[2].performScrollTo().performClick()
        waitFor("session.backToCurrent")
        rule.onNodeWithTag("logger.load.entry").performClick()
        rule.onNodeWithTag("logger.load.entry").performTextReplacement("77.5")
        message.intValue = 200
        rule.waitUntil(timeoutMillis = 10_000) { !exists("session.dock") }
        message.intValue = 0
        waitFor("logger.load.entry")
        rule.waitUntil("The load is what was typed", 10_000) {
            rule.drawn("logger.load.entry").startsWith("77.5")
        }
    }

    // The ways to an exercise's page.

    /** The session with nothing but the exercises' pages over it. */
    private fun hostWithExercises(
        sessionAt: String? = null,
        fontScale: Float? = null,
        prepare: (LiftAppModel) -> Unit = {},
    ): ExerciseHost {
        val made = built(sessionAt)
        prepare(made)
        val host = ExerciseHost(made, ::clock)
        rule.setContent { host.Pages(TodayKey, SessionKey, fontScale = fontScale) }
        waitFor("session.exerciseName")
        rule.letADoubleTapPass()
        return host
    }

    /** What the rest's clock says, as seconds. */
    private fun restLeft(): Int {
        val (minutes, seconds) = words("rest.clock").split(":").map(String::toInt)
        return minutes * 60 + seconds
    }

    private fun assertOpened(
        host: ExerciseHost,
        id: String,
    ) {
        waitFor("library.name")
        rule.waitUntil(10_000) { !exists("session.screen") }
        assertEquals(listOf(TodayKey, SessionKey, ExerciseKey(id)), rule.runOnIdle { host.stack.toList() })
    }

    /** Closed as a finger closes it: Minimize is in the same place under it, and the second tap of a double one mustn't leave the session. */
    private fun close(host: ExerciseHost) {
        rule.doubleTapInPlace("library.close", within = "host") { exists("session.screen") }
        rule.waitUntil(10_000) { !exists("library.detail") }
        assertEquals("The session was minimized", 0, host.minimized)
        assertEquals(listOf(TodayKey, SessionKey), host.stack.toList())
    }

    @Test
    fun aboutOpensOverTheSessionAndCloses() {
        val host = hostWithExercises(sessionAt = "rest")
        waitFor("rest.clock")
        val exercise = words("session.exerciseName")
        val before = restLeft()
        rule.onNodeWithTag("session.options").performClick()
        waitFor("session.aboutExercise")
        assertEquals("About this exercise", words("session.aboutExercise"))
        val first =
            rule
                .onNodeWithTag("session.aboutExercise")
                .fetchSemanticsNode()
                .positionInRoot.y
        assertTrue(
            "It's the menu's first",
            first <
                rule
                    .onNodeWithTag("session.swap")
                    .fetchSemanticsNode()
                    .positionInRoot.y,
        )
        rule.onNodeWithTag("session.aboutExercise").performClick()
        waitFor("library.name")
        assertEquals(exercise, words("library.name"))
        assertFalse("The first page closes", exists("library.back"))
        // Time passes on the phone's own clock, and the rest goes on under the page.
        Thread.sleep(1_500)
        // A substitute goes back to the one it stands in for, and that one still closes.
        rule.letADoubleTapPass()
        rule.onNodeWithTag("library.substitutes").performScrollTo()
        rule.onAllNodesWithTag("library.substitute")[0].performClick()
        waitFor("library.back")
        rule.waitUntil(10_000) { !exists("library.close") }
        rule.letADoubleTapPass()
        rule.onNodeWithTag("library.back").performClick()
        waitFor("library.close")
        close(host)
        waitFor("rest.clock")
        val after = restLeft()
        assertTrue("The rest went from $before to $after seconds", after in 1..<before)
        assertEquals("The same exercise is in front", exercise, words("session.exerciseName"))
    }

    /** Each row's menu has it last, for its own exercise. */
    @Test
    fun aRowsMenuTellsAboutItsExercise() {
        val host = hostWithExercises(sessionAt = "rest")
        val row = words("session.exercise", 2)
        rule.onAllNodesWithTag("session.itemOptions")[2].performScrollTo().performClick()
        waitFor("session.aboutExercise")
        val about =
            rule
                .onNodeWithTag("session.aboutExercise")
                .fetchSemanticsNode()
                .positionInRoot.y
        assertTrue(
            "It's the menu's last",
            about >
                rule
                    .onNodeWithTag("session.skipExercise")
                    .fetchSemanticsNode()
                    .positionInRoot.y,
        )
        rule.onNodeWithTag("session.aboutExercise").performClick()
        waitFor("library.name")
        assertTrue("$row opened ${words("library.name")}", row.startsWith(words("library.name")))
        rule.letADoubleTapPass()
        close(host)
    }

    /** A drill in front of you: the exercise the session starts with, swapped for one that has steps. */
    private fun LiftAppModel.swapInADrill() {
        fun send(request: SessionRequest) = (runBlocking { session(request) } as BridgeResult.Ok).value
        val front = checkNotNull(send(SessionRequest.of(SessionActions.SHOW)).live?.focus)
        val swap = SessionRequest.of(SessionActions.SWAP, itemID = front.itemID, exerciseID = "wall-slides")
        assertEquals("wall-slides-2", send(swap).live?.focus?.howTo)
    }

    @Test
    fun theStillOpensTheDrill() {
        val host = hostWithExercises { it.swapInADrill() }
        val still = rule.onNodeWithTag("session.howTo")
        assertEquals(RowWords(listOf("How to do Wall Slides")), rule.rowWords("session.howTo"))
        val place = still.fetchSemanticsNode().boundsInRoot
        val side = with(rule.density) { 72.dp.toPx() }
        assertEquals("72 dp across", side, place.width, 1f)
        assertEquals("72 dp down", side, place.height, 1f)
        val name = rule.onNodeWithTag("session.exerciseName").fetchSemanticsNode().boundsInRoot
        assertTrue("$place is beside the name at $name", place.left >= name.right && place.top < name.bottom)
        still.performClick()
        assertOpened(host, "wall-slides")
        rule.letADoubleTapPass()
        close(host)
    }

    @Test
    fun atTwiceTheFontTheStillIsUnderTheName() {
        hostWithExercises(fontScale = 2f) { it.swapInADrill() }
        // The still may be past the page's edge, so by where it's laid out.
        val place = unclipped(rule.onNodeWithTag("session.howTo").fetchSemanticsNode())
        val name = unclipped(rule.onNodeWithTag("session.exerciseName").fetchSemanticsNode())
        assertTrue("$place is under the name at $name", place.top >= name.bottom)
        assertUncut("session.exerciseName")
    }

    /** The rest after a set of the drill itself, which is in front of you all the while. */
    @Test
    fun noStillWhileResting() {
        hostWithExercises { it.swapInADrill() }
        waitFor("session.howTo")
        rule.onNodeWithTag("logger.ratingGreen").performScrollTo().performClick()
        waitFor("rest.clock")
        rule.waitUntil(10_000) { !exists("session.howTo") }
        assertEquals("Wall Slides", words("session.exerciseName"))
        rule.letADoubleTapPass()
        rule.onNodeWithTag("rest.skip").performScrollTo().performClick()
        waitFor("session.howTo")
    }

    /** Wall Slides to use the rest for, whatever the day has. */
    private fun withAFiller(live: LiveView): LiveView {
        val rest = live.dock.rest ?: return live
        return live.copy(dock = live.dock.copy(rest = rest.copy(filler = "Wall Slides", fillerID = "wall-slides")))
    }

    @Test
    fun useTheRestOpensTheDrill() {
        val host = hostWithExercises(sessionAt = "rest") { checkNotNull(bridge).made = ::withAFiller }
        waitFor("rest.filler")
        assertEquals(RowWords(listOf("Use the rest", "Wall Slides")), rule.rowWords("rest.filler"))
        rule.onNodeWithTag("rest.filler").performScrollTo().performClick()
        assertOpened(host, "wall-slides")
        assertTrue(exists("library.steps"))
        rule.letADoubleTapPass()
        close(host)
        waitFor("rest.clock")
    }

    /** The last exercise stays on the page once every set is done, and the menu is the session's alone, as on iOS. */
    @Test
    fun theMenuHasNoExerciseOnceEverySetIsDone() {
        hostWithExercises(sessionAt = "rest") { checkNotNull(bridge).made = { it.copy(options = null) } }
        rule.onNodeWithTag("session.options").performClick()
        waitFor("session.finishNow")
        assertTrue("An exercise shows", exists("session.exerciseName"))
        assertFalse(exists("session.aboutExercise"))
    }

    private fun assertUncut(
        tag: String,
        index: Int = 0,
    ) = rule.assertUncut(tag, index)

    /**
     * A node with no text of its own (the pill's content, inside its padding), whole inside the screen and not clipped by what
     * holds it, brought into view first.
     */
    private fun assertPillShown(tag: String) {
        val root = rule.onRoot(useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val found = rule.onAllNodesWithTag(tag, useUnmergedTree = true)[0]
        if (isScrolled(found.fetchSemanticsNode())) found.performScrollTo()
        val node = found.fetchSemanticsNode()
        assertInside(tag, node.boundsInRoot, root)
        assertFalse(
            "$tag is clipped by what holds it (${node.boundsInRoot} of ${unclipped(node)})",
            isClippedByAncestor(node),
        )
        assertTrue("$tag has a size, not ${node.size}", node.size.width > 0 && node.size.height > 0)
    }
}
