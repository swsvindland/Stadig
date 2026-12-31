package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.AppProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Settings over a fake that keeps what it's told as Swift does. */
@OptIn(ExperimentalCoroutinesApi::class)
class SettingsViewModelTest {
    private val dispatcher = StandardTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake

    /** What Swift has: no focus, the switches on. */
    private var stored =
        golden<SettingsScreen>("settings-screen.json").copy(
            conditioning = true,
            supersets = true,
            focus = emptyList(),
            focusFull = false,
        )

    private lateinit var settings: SettingsViewModel
    private val shown get() = assertNotNull(settings.state.value.screen)
    private val asked get() = fake.log.count { it == "settings" }

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.settingsNow = { BridgeResult.Ok(stored) }
        fake.settingNow = { request ->
            when (request.name) {
                "conditioning" -> {
                    stored = stored.copy(conditioning = request.on == true)
                }

                "supersets" -> {
                    stored = stored.copy(supersets = request.on == true)
                }

                "focus" -> {
                    // One over the limit is answered as any other, with nothing changed.
                    val area = assertNotNull(request.choice)
                    val picked = if (request.on == true) stored.focus + area else stored.focus - area
                    if (picked.size <= stored.focusLimit) {
                        stored = stored.copy(focus = picked, focusFull = picked.size == stored.focusLimit)
                    }
                }
            }
            world.saved()
        }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun TestScope.open() {
        settings = SettingsViewModel(world.model)
        world.show(this, settings.state)
        advanceUntilIdle()
    }

    @Test
    fun aTapShowsAtOnce() =
        runTest(dispatcher) {
            open()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            settings.set("conditioning", false)
            advanceUntilIdle()
            assertFalse(shown.conditioning)
            assertEquals(1, asked, "Swift hasn't answered, or it would have been read again")
            hold.complete(Unit)
            advanceUntilIdle()
            assertFalse(shown.conditioning)
            // From here on it's Swift's: a change made elsewhere shows.
            stored = stored.copy(conditioning = true)
            world.moveOn()
            advanceUntilIdle()
            assertTrue(shown.conditioning)
        }

    @Test
    fun aFailurePutsItBack() =
        runTest(dispatcher) {
            open()
            fake.settingAnswers += STORAGE
            settings.set("conditioning", false)
            assertEquals(1, asked)
            advanceUntilIdle()
            assertTrue(shown.conditioning)
            assertNotNull(world.model.problem.value).again()
            advanceUntilIdle()
            assertFalse(shown.conditioning, "Tried again from the root")
            assertNull(world.model.problem.value)
        }

    @Test
    fun twoSettingsAreBothSent() =
        runTest(dispatcher) {
            open()
            settings.set("conditioning", false)
            settings.set("supersets", false)
            settings.focus("chest", true)
            settings.focus("back", true)
            advanceUntilIdle()
            val sent = fake.settingCalls.map { listOfNotNull(it.name, it.choice, it.on) }
            assertEquals(
                listOf(
                    listOf("conditioning", false),
                    listOf("supersets", false),
                    listOf("focus", "chest", true),
                    listOf("focus", "back", true),
                ),
                sent,
            )
            assertEquals(stored, shown)
        }

    @Test
    fun theLastTapOnOneWins() =
        runTest(dispatcher) {
            open()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            settings.set("conditioning", false)
            advanceUntilIdle()
            settings.set("conditioning", true)
            settings.set("conditioning", false)
            settings.set("conditioning", true)
            advanceUntilIdle()
            assertTrue(shown.conditioning)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(false, true), fake.settingCalls.map { it.on })
            assertTrue(shown.conditioning && stored.conditioning)
        }

    /** Settings can be open on two tabs of a wide window. A tap that's on its way already is one tap, and each page hears how it went. */
    @Test
    fun theSameTapOnTwoPagesIsOverOnBoth() =
        runTest(dispatcher) {
            open()
            val other = SettingsViewModel(world.model)
            world.show(this, other.state)
            advanceUntilIdle()
            val hold = CompletableDeferred<Unit>()
            // The first is out by then. Of the other, this page has two on their way, and only one of them goes.
            fake.sheetHold = hold
            settings.set("conditioning", false)
            advanceUntilIdle()
            other.set("conditioning", false)
            fake.sheetHold = hold
            settings.set("supersets", false)
            advanceUntilIdle()
            settings.set("supersets", true)
            other.set("supersets", false)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("conditioning", "supersets"), fake.settingCalls.map { it.name })
            assertEquals(stored, shown)
            // From here on it's Swift's on both: a change made elsewhere shows.
            stored = stored.copy(conditioning = true, supersets = true)
            world.moveOn()
            advanceUntilIdle()
            assertEquals(stored, shown)
            assertEquals(stored, other.state.value.screen)
        }

    /** What was tapped here first didn't stay, and nothing else would tell this page so. */
    @Test
    fun theOtherPagesTapIsWhatStaysOnBoth() =
        runTest(dispatcher) {
            open()
            val other = SettingsViewModel(world.model)
            world.show(this, other.state)
            advanceUntilIdle()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            settings.set("supersets", false)
            advanceUntilIdle()
            other.set("supersets", true)
            assertEquals(listOf(false, true), listOf(shown, other.state.value.screen).map { it?.supersets })
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(false, true), fake.settingCalls.map { it.on })
            assertEquals(stored, shown)
            assertEquals(stored, other.state.value.screen)
        }

    /** Neither page goes on showing it. It's one failure to the person, and one tap when it's tried again. */
    @Test
    fun aFailureIsOverOnBothPagesAndSaidOnce() =
        runTest(dispatcher) {
            open()
            val other = SettingsViewModel(world.model)
            world.show(this, other.state)
            val said = mutableListOf<AppProblem>()
            backgroundScope.launch { world.model.problem.collect { if (it != null) said += it } }
            advanceUntilIdle()
            val both = { listOf(shown, assertNotNull(other.state.value.screen)).map { it.conditioning } }
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            fake.settingAnswers += STORAGE
            settings.set("conditioning", false)
            advanceUntilIdle()
            other.set("conditioning", false)
            advanceUntilIdle()
            assertEquals(listOf(false, false), both())
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(true, true), both())
            said.single().again()
            advanceUntilIdle()
            assertEquals(listOf(false, false), both(), "Tried again from the root")
            assertEquals(2, fake.settingCalls.size)
            assertNull(world.model.problem.value)
            assertEquals(1, said.size)
        }

    @Test
    fun itAsksAgainWhenTheRevisionMoves() =
        runTest(dispatcher) {
            open()
            assertEquals(1, asked)
            stored = stored.copy(mobility = !stored.mobility)
            world.moveOn()
            advanceUntilIdle()
            assertEquals(2, asked)
            assertEquals(stored, shown)
        }

    /** The cards are full as soon as the second is tapped, so a third can't be on its way with it. */
    @Test
    fun theFocusFillsAtOnce() =
        runTest(dispatcher) {
            open()
            fake.sheetHold = CompletableDeferred()
            settings.focus("shoulders", true)
            settings.focus("chest", true)
            advanceUntilIdle()
            assertEquals(shown.focusAreas.map { it.id }.filter { it == "chest" || it == "shoulders" }, shown.focus)
            assertTrue(shown.focusFull)
            settings.focus("chest", false)
            advanceUntilIdle()
            assertEquals(listOf("shoulders"), shown.focus)
            assertFalse(shown.focusFull)
        }

    /** Swift takes no third area. One picked in another's place can't get there before that one has gone. */
    @Test
    fun areasGoInTheOrderTheyWereTapped() =
        runTest(dispatcher) {
            stored = stored.copy(focus = listOf("shoulders"))
            open()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            settings.focus("chest", true)
            advanceUntilIdle()
            settings.focus("chest", false)
            settings.focus("back", true)
            advanceUntilIdle()
            assertEquals(setOf("shoulders", "back"), shown.focus.toSet())
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(setOf("shoulders", "back"), stored.focus.toSet())
            assertEquals(stored, shown)
        }

    /** It's saved, whatever becomes of the read after it. */
    @Test
    fun aSavedOneStaysWhenTheReadAfterItFails() =
        runTest(dispatcher) {
            open()
            fake.settingsNow = { STORAGE }
            settings.set("conditioning", false)
            advanceUntilIdle()
            assertFalse(stored.conditioning)
            assertNotNull(settings.state.value.problem)
            assertFalse(shown.conditioning)
            fake.settingsNow = { BridgeResult.Ok(stored) }
            settings.retry()
            advanceUntilIdle()
            assertNull(settings.state.value.problem)
            assertEquals(stored, shown)
        }

    /** Plan's menu and this page send the same tap, so the two can't go past each other. */
    @Test
    fun prioritiseIsPlansOwnTap() =
        runTest(dispatcher) {
            open()
            val was = shown.autoPrioritise
            settings.prioritise(!was)
            advanceUntilIdle()
            assertEquals(listOf(NO_ANSWER.copy(action = "prioritise", on = !was)), fake.planTapCalls)
            assertTrue(fake.settingCalls.isEmpty())
        }
}
