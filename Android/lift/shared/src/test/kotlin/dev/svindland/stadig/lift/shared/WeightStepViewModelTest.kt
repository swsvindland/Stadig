package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Weight steps over a fake that refuses what Swift does: anything that isn't a number over 0, up to 100. */
@OptIn(ExperimentalCoroutinesApi::class)
class WeightStepViewModelTest {
    private val dispatcher = StandardTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake = world.fake
    private val golden =
        golden<WeightStepScreen>(
            "weight-step-screen.json",
        ).copy(own = null, refused = false, done = null)
    private var own: Double? = null
    private val handle = SavedStateHandle()

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        fake.weightStepNow = { BridgeResult.Ok(answer(it)) }
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    private fun answer(request: WeightStepRequest): WeightStepScreen {
        val step = request.text?.toDoubleOrNull()?.takeIf { it > 0 && it <= 100 }
        val refused = request.action == "save" && step == null
        if (request.action != "show" && !refused) {
            own = step
            world.revision += 1
        }
        return golden.copy(
            own = own,
            refused = refused,
            done =
                world.status().takeIf {
                    request.action != "show" &&
                        !refused
                },
        )
    }

    private fun open() = WeightStepViewModel(world.model, handle).also { it.open(LEG_PRESS) }

    @Test
    fun aRefusedNumberStaysOpen() =
        runTest(dispatcher) {
            val dialog = open()
            advanceUntilIdle()
            dialog.type("0")
            dialog.save("0")
            advanceUntilIdle()
            val sheet = assertNotNull(dialog.state.value)
            assertTrue(assertNotNull(sheet.screen).answer.refused && !sheet.done && !sheet.saving)
            assertNull(own)
            dialog.type("20")
            dialog.save("20")
            advanceUntilIdle()
            assertEquals(20.0, own)
            assertTrue(assertNotNull(dialog.state.value).done)
            dialog.close()
            assertNull(dialog.state.value)
        }

    @Test
    fun aDoubleTapSavesOnce() =
        runTest(dispatcher) {
            val dialog = open()
            advanceUntilIdle()
            repeat(2) { dialog.save("20") }
            advanceUntilIdle()
            dialog.save("20")
            advanceUntilIdle()
            assertEquals(1, fake.weightStepCalls.count { it.action == "save" })
        }

    @Test
    fun theGymsOwnComesBack() =
        runTest(dispatcher) {
            own = 20.0
            val dialog = open()
            advanceUntilIdle()
            dialog.reset()
            advanceUntilIdle()
            assertNull(own)
            assertEquals(WeightStepRequest("reset", LEG_PRESS, null), fake.weightStepCalls.last())
        }

    @Test
    fun aRecreateKeepsWhatWasTyped() =
        runTest(dispatcher) {
            open().type("2")
            advanceUntilIdle()
            val again =
                WeightStepViewModel(world.model, SavedStateHandle(handle.keys().associateWith { handle.get<Any>(it) }))
            advanceUntilIdle()
            assertEquals(LEG_PRESS to "2", assertNotNull(again.state.value?.screen).let { it.exerciseID to it.typed })
        }

    /** What the dialog shows is what's saved: 20 failed, and then 25 was typed. */
    @Test
    fun whatIsTypedAfterAFailureIsWhatIsTriedAgain() =
        runTest(dispatcher) {
            for (first in listOf("save", "reset")) {
                own = 20.0
                val dialog = open()
                advanceUntilIdle()
                fake.weightStepNow = { if (it.action == first) FAILED else BridgeResult.Ok(answer(it)) }
                if (first == "save") dialog.type("40")
                if (first == "save") dialog.save("40") else dialog.reset()
                advanceUntilIdle()
                fake.weightStepNow = { BridgeResult.Ok(answer(it)) }
                dialog.type("25")
                advanceUntilIdle()
                assertNotNull(dialog.state.value?.problem).again()
                advanceUntilIdle()
                assertEquals(25.0, own, "After a $first")
                dialog.close()
            }
        }

    /** It would be shown, and go with the dialog without being saved. After a failure what was typed before is still there. */
    @Test
    fun nothingIsTypedWhileItsSaveIsOut() =
        runTest(dispatcher) {
            val dialog = open()
            advanceUntilIdle()
            for (fails in listOf(true, false)) {
                dialog.type("40")
                advanceUntilIdle()
                val hold = CompletableDeferred<Unit>()
                fake.sheetHold = hold
                fake.weightStepNow = { if (fails) FAILED else BridgeResult.Ok(answer(it)) }
                dialog.save("40")
                advanceUntilIdle()
                dialog.type("25")
                advanceUntilIdle()
                assertEquals("40", assertNotNull(dialog.state.value?.screen).typed)
                assertEquals("40", handle["stepsTyped"])
                hold.complete(Unit)
                advanceUntilIdle()
                assertEquals("40", assertNotNull(dialog.state.value?.screen).typed)
                fake.weightStepNow = { BridgeResult.Ok(answer(it)) }
            }
            assertEquals(40.0, own)
            assertTrue(assertNotNull(dialog.state.value).done)
        }

    /** With nothing typed since, it's the same again. */
    @Test
    fun aFailedResetIsTriedAgainAsOne() =
        runTest(dispatcher) {
            own = 20.0
            val dialog = open()
            advanceUntilIdle()
            dialog.type("40")
            advanceUntilIdle()
            fake.weightStepNow = { FAILED }
            dialog.reset()
            advanceUntilIdle()
            fake.weightStepNow = { BridgeResult.Ok(answer(it)) }
            assertNotNull(dialog.state.value?.problem).again()
            advanceUntilIdle()
            assertNull(own)
        }

    /** The menu's row isn't dead for the rest of the session. */
    @Test
    fun oneThatCouldNotBeReadIsAskedForAgain() =
        runTest(dispatcher) {
            fake.weightStepNow = { FAILED }
            val dialog = open()
            advanceUntilIdle()
            world.model.dismiss(assertNotNull(world.model.problem.value))
            fake.weightStepNow = { BridgeResult.Ok(answer(it)) }
            dialog.open(LEG_PRESS)
            advanceUntilIdle()
            assertEquals(LEG_PRESS, assertNotNull(dialog.state.value?.screen).exerciseID)
            assertNull(world.model.problem.value)
        }

    /** The second is said as the first was, though it's the same number. */
    @Test
    fun eachRefusedSaveCounts() =
        runTest(dispatcher) {
            val dialog = open()
            advanceUntilIdle()
            dialog.type("101")
            advanceUntilIdle()
            assertEquals(0, assertNotNull(dialog.state.value?.screen).refusals)
            for (times in 1..2) {
                dialog.save("101")
                advanceUntilIdle()
                assertEquals(times, assertNotNull(dialog.state.value?.screen).refusals)
            }
        }

    /** Closed, there's nothing to come back to, and another exercise's can be opened. */
    @Test
    fun closedItIsGone() =
        runTest(dispatcher) {
            val dialog = open()
            advanceUntilIdle()
            dialog.close()
            assertTrue(handle.keys().isEmpty())
            dialog.open("chest-press")
            advanceUntilIdle()
            assertEquals(
                "chest-press",
                dialog.state.value
                    ?.screen
                    ?.exerciseID,
            )
        }

    private companion object {
        const val LEG_PRESS = "leg-press"
        val FAILED = BridgeResult.Failed(BridgeProblem.Storage)
    }
}
