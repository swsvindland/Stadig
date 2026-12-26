package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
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
                    val area = assertNotNull(request.choice)
                    stored = stored.copy(focus = if (request.on == true) stored.focus + area else stored.focus - area)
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
            assertTrue(stored.conditioning || fake.settingCalls.size == 1, "Swift hasn't answered")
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
