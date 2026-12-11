package dev.svindland.stadig.swift

import androidx.test.ext.junit.runners.AndroidJUnit4
import dev.svindland.stadig.lift.core.LiftCoreError
import dev.svindland.stadig.lift.core.SampleSession
import dev.svindland.stadig.lift.core.SetPrompt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.swift.swiftkit.core.SwiftArena

/**
 * LiftEngine's live session called from Kotlin on a device, through the classes jextract generates: the bridge
 * end to end. The session and its numbers are the Swift tests' (Android/bridge/Tests/LiftCoreTests).
 */
@RunWith(AndroidJUnit4::class)
class SampleSessionBridgeTest {
    // The garbage collector frees what Swift allocated for these objects once nothing refers to them.
    private val arena = SwiftArena.ofAuto()

    private fun session(): SampleSession = SampleSession.init(START, ZONE, arena)

    /** Every set's prompt, logging each with one rating a minute and a half after the last: SampleSessionTests.run. */
    private fun run(
        session: SampleSession,
        rating: String,
    ): List<SetPrompt> {
        val prompts = mutableListOf<SetPrompt>()
        var prompt = session.current(arena)
        var calls = 0L
        while (prompt.isPresent && calls < 200) {
            prompts += prompt.get()
            calls += 1
            prompt = session.log(rating, START + calls * 90_000, arena)
        }
        return prompts
    }

    @Test
    fun runsToCompletionOnDevice() {
        val session = session()
        assertTrue(session.title.isNotEmpty())
        assertFalse(session.isComplete)
        val prompts = run(session, "green")
        assertTrue(session.isComplete)
        assertFalse(session.current(arena).isPresent)
        assertTrue(prompts.size < 200)
        assertTrue(prompts.all { it.exerciseName.isNotEmpty() && it.targetReps > 0 })
        assertTrue(prompts.all { it.setNumber >= 1 && it.setNumber <= it.setCount })
        assertEquals(session.setsTotal, session.setsDone)
        assertEquals(prompts.size, session.setsTotal)
    }

    @Test
    fun unknownRatingThrowsInKotlin() {
        val session = session()
        val before = session.current(arena).get()
        val error = assertThrows(LiftCoreError::class.java) { session.log("purple", START + 90_000, arena) }
        assertEquals(LiftCoreError.Discriminator.UNKNOWNRATING, error.discriminator)
        assertEquals("purple", error.asUnknownRating.get().arg0)
        // Nothing was logged: the same set is still next.
        assertEquals(0, session.setsDone)
        val after = session.current(arena).get()
        assertEquals(before.exerciseName, after.exerciseName)
        assertEquals(before.setNumber, after.setNumber)
        assertEquals(before.isWarmup, after.isWarmup)
    }

    @Test
    fun optionalLoadCrossesTheBridge() {
        val prompts = run(session(), "green")
        // SampleSessionTests.runsToCompletion counts the same: 15 sets with no load, 12 with one.
        assertEquals(15, prompts.count { !it.loadKg.isPresent })
        assertEquals(12, prompts.count { it.loadKg.isPresent })
        val first = prompts.first()
        assertTrue(first.isWarmup)
        assertEquals(20.0, first.loadKg.asDouble, 0.0)
    }

    private companion object {
        /** 10 December 2025, 21:53 in Oslo, as in the Swift tests. */
        const val START = 1_765_400_000_000L
        const val ZONE = "Europe/Oslo"
    }
}
