package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals

/** When the app model asks Swift what shows outside the window, and hands it on: after each write, and before the app is gone. */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroTellsOutsideTest {
    private val fake = FakeMacroAppBridge()
    private val zone = MutableStateFlow<String?>(OSLO)
    private var inFront = true

    /** What the window was told, by the revision, and "forget". */
    private val told = mutableListOf<String>()

    /** The window is busy with what it was told until this is complete. */
    private var busy = CompletableDeferred(Unit)

    private val window =
        object : MacroOutsideWindow {
            override suspend fun take(outside: MacroOutside) {
                busy.await()
                told += "${outside.revision}"
            }

            override suspend fun forget() {
                told += "forget"
            }
        }

    private fun status(revision: Long) =
        BridgeResult.Ok(
            MacroAppStatus(onboarded = true, revision, analysis = 1, today = "2026-12-14", supplements = true),
        )

    private fun answers(vararg revisions: Long) =
        revisions.forEach { fake.outsideAnswers += BridgeResult.Ok(OutsideFixtures.EMPTY.copy(revision = it)) }

    private fun TestScope.model(): MacroAppModel {
        fake.statusAnswers += status(1)
        return MacroAppModel(
            fake,
            { NOW + currentTime },
            zone,
            {},
            CoroutineScope(StandardTestDispatcher(testScheduler)),
            outside = window,
            inFront = { inFront },
        )
    }

    /** What a write does to the status. */
    private fun TestScope.moveTo(
        model: MacroAppModel,
        revision: Long,
    ) {
        fake.statusAnswers += status(revision)
        model.refresh()
        runCurrent()
    }

    /** Whatever has changed meanwhile: the day, the zone or, by an update of the app, the words. */
    @Test
    fun theFirstReadTells() =
        runTest {
            answers(1)
            val model = model()
            advanceUntilIdle()
            assertEquals(listOf("1"), told)
            assertEquals(listOf(OSLO), fake.outsideCalls.map { it.zoneId })
            // The same again, each minute, asks for nothing.
            moveTo(model, 1)
            advanceUntilIdle()
            assertEquals(1, fake.outsideCalls.size)
        }

    @Test
    fun aRunOfTapsTellsOnceASecondAfterTheLast() =
        runTest {
            answers(3)
            val model = model()
            runCurrent()
            for (revision in 2L..3) {
                advanceTimeBy(900)
                moveTo(model, revision)
            }
            advanceTimeBy(999)
            assertEquals(emptyList(), fake.outsideCalls)
            advanceUntilIdle()
            assertEquals(listOf("3"), told)
            assertEquals(listOf(CallMoment(NOW + 2_800, OSLO)), fake.outsideCalls)
        }

    /** Android can end the process as soon as the app is left. */
    @Test
    fun leavingTellsAtOnce() =
        runTest {
            answers(1, 2)
            val model = model()
            advanceUntilIdle()
            moveTo(model, 2)
            // One of two windows beside each other: the app is still there.
            model.leavesTheFront()
            runCurrent()
            assertEquals(listOf("1"), told)
            inFront = false
            model.leavesTheFront()
            runCurrent()
            assertEquals(listOf("1", "2"), told)
        }

    /** A write that gets through once the app has been left. */
    @Test
    fun behindOtherAppsNothingWaits() =
        runTest {
            answers(1, 2)
            val model = model()
            advanceUntilIdle()
            inFront = false
            moveTo(model, 2)
            assertEquals(listOf("1", "2"), told)
        }

    @Test
    fun anotherZoneTells() =
        runTest {
            answers(1, 1)
            val model = model()
            advanceUntilIdle()
            zone.value = "America/New_York"
            advanceUntilIdle()
            assertEquals(listOf(OSLO, "America/New_York"), fake.outsideCalls.map { it.zoneId })
            assertEquals(MacroAppState.Ready(status(1).value), model.state.value)
        }

    /** A reminder that's been written down as given has to be given, whatever else is tapped. */
    @Test
    fun whatsBegunIsDone() =
        runTest {
            answers(1, 2)
            busy = CompletableDeferred()
            val model = model()
            advanceUntilIdle()
            moveTo(model, 2)
            advanceUntilIdle()
            assertEquals(emptyList(), told)
            busy.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf("1", "2"), told)
        }

    /** Nobody is told of it: what's there stays, and the next tap asks again. */
    @Test
    fun aFailureLeavesWhatsThere() =
        runTest {
            fake.outsideAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            answers(2)
            val model = model()
            advanceUntilIdle()
            assertEquals(emptyList(), told)
            assertEquals(null, model.problem.value)
            moveTo(model, 2)
            advanceUntilIdle()
            assertEquals(listOf("2"), told)
        }

    /** The status is the one it was, so nothing but the opening says to ask. Once is enough. */
    @Test
    fun afterAFailureOpeningTheAppAsksAgain() =
        runTest {
            fake.outsideAnswers += BridgeResult.Failed(BridgeProblem.Storage)
            answers(1)
            val model = model()
            advanceUntilIdle()
            repeat(2) {
                moveTo(model, 1)
                advanceUntilIdle()
            }
            assertEquals(listOf("1"), told)
            assertEquals(2, fake.outsideCalls.size)
        }

    /** The status can be the same after an erase as before it, and there's something else to tell all the same. */
    @Test
    fun eraseForgetsAndThenTells() =
        runTest {
            answers(1, 0)
            val model = model()
            advanceUntilIdle()
            fake.eraseAnswers += status(1)
            model.debugErase()
            advanceUntilIdle()
            assertEquals(listOf("1", "forget", "0"), told)
        }

    @Test
    fun aRestoreForgetsAndThenTells() =
        runTest {
            answers(1, 7)
            val model = model()
            advanceUntilIdle()
            fake.restoreAnswers += BridgeResult.Ok(DataFixtures.RESTORED)
            model.restoreBackup("/cache/restore/picked")
            advanceUntilIdle()
            assertEquals(listOf("1", "forget", "7"), told)
        }

    /** The records are as they were. Its status is another one, so it's told as after any write. */
    @Test
    fun aRefusedRestoreForgetsNothing() =
        runTest {
            answers(1, 2)
            val model = model()
            advanceUntilIdle()
            fake.restoreAnswers += BridgeResult.Ok(DataFixtures.REFUSED)
            model.restoreBackup("/cache/restore/picked")
            advanceUntilIdle()
            assertEquals(listOf("1", "2"), told)
        }

    @Test
    fun aClosedModelTellsNothing() =
        runTest {
            val model = model()
            runCurrent()
            model.close()
            advanceUntilIdle()
            assertEquals(emptyList(), fake.outsideCalls)
        }

    private companion object {
        const val OSLO = "Europe/Oslo"
        const val NOW = 1_797_249_600_000
    }
}
