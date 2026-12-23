package dev.svindland.stadig.swift

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.core.LiftCoreError
import dev.svindland.stadig.lift.core.SampleSession
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.swift.swiftkit.core.SwiftArena

/**
 * LiftEngine's live session called from Kotlin on a device, through the classes jextract generates: the bridge end to
 * end. The session and its numbers are the Swift tests' (Android/bridge/Tests/LiftCoreTests). The screen crosses as
 * JSON; this module has no Lift types, so it reads it with org.json, and :lift:app's BridgeContractDeviceTest decodes
 * it into them.
 */
@RunWith(AndroidJUnit4::class)
class SampleSessionBridgeTest {
    // The garbage collector frees what Swift allocated for these objects once nothing refers to them.
    private val arena = SwiftArena.ofAuto()

    /** Names the core, as the app does: a call's typed error is read through it (unknownRatingIsATypedResult). */
    @Before
    fun start() {
        SwiftProcess.start(InstrumentationRegistry.getInstrumentation().targetContext, RefusableSwift)
    }

    private fun session(): SampleSession = SampleSession.init(START, ZONE, arena)

    /** Every screen, logging each set with one rating a minute and a half after the last: SampleSessionTests.run. */
    private fun run(
        session: SampleSession,
        rating: String,
    ): List<JSONObject> {
        val screens = mutableListOf(JSONObject(session.screen()))
        var calls = 0L
        while (screens.last().has("prompt") && calls < 200) {
            calls += 1
            screens += JSONObject(session.log(rating, START + calls * 90_000))
        }
        return screens
    }

    @Test
    fun runsToCompletionOnDevice() {
        val screens = run(session(), "green")
        val first = screens.first()
        val last = screens.last()
        assertTrue(first.getString("title").isNotEmpty())
        assertFalse(first.getBoolean("isComplete"))
        assertTrue(last.getBoolean("isComplete"))
        assertTrue(screens.size < 200)
        assertEquals(last.getInt("total"), last.getInt("done"))
        val prompts = screens.filter { it.has("prompt") }.map { it.getJSONObject("prompt") }
        assertEquals(last.getInt("total"), prompts.size)
        assertTrue(prompts.all { it.getString("exerciseName").isNotEmpty() && it.getInt("targetReps") > 0 })
        assertTrue(
            prompts.all { prompt ->
                val position = prompt.getJSONObject("position")
                position.getInt("number") in 1..position.getInt("count")
            },
        )
    }

    @Test
    fun unknownRatingThrowsInKotlin() {
        val session = session()
        val before = session.screen()
        val error = assertThrows(LiftCoreError::class.java) { session.log("purple", START + 90_000) }
        assertEquals(LiftCoreError.Discriminator.UNKNOWNRATING, error.discriminator)
        assertEquals("purple", error.asUnknownRating.get().arg0)
        // Nothing was logged: the same screen, byte for byte.
        assertEquals(before, session.screen())
        assertEquals(0, JSONObject(session.screen()).getInt("done"))
    }

    @Test
    fun unknownRatingIsATypedResult() {
        val session = session()
        // What every app's bridge does with it: a problem a screen can say, never a throw.
        val result = bridgeCall("SampleSessionBridgeTest") { session.log("purple", START + 90_000) }
        assertEquals(BridgeResult.Failed(BridgeProblem.InvalidInput), result)
        assertEquals(BridgeResult.Ok(session.screen()), bridgeCall("SampleSessionBridgeTest") { session.screen() })
    }

    @Test
    fun loadsCrossAsKinds() {
        val prompts = run(session(), "green").mapNotNull { it.optJSONObject("prompt")?.getJSONObject("load") }
        // SampleSessionTests.loadsCrossAsKinds counts the same: 14 external, 4 to pick, and 10 of exercises that take
        // no load; 14 sets with no number, 14 with one. Swift leaves a nil amount out, as BridgeJson expects.
        assertEquals(
            mapOf("external" to 14, "pick" to 4, "none" to 10),
            prompts.groupingBy { it.getString("kind") }.eachCount(),
        )
        assertEquals(14, prompts.count { !it.has("amount") })
        assertEquals(14, prompts.count { it.has("amount") })
        assertTrue(prompts.all { it.getString("unit") == "kg" })
        val first = prompts.first()
        assertEquals("external", first.getString("kind"))
        assertEquals(20.0, first.getDouble("amount"), 0.0)
    }

    private companion object {
        /** 10 December 2025, 21:53 in Oslo, as in the Swift tests. */
        const val START = 1_765_400_000_000L
        const val ZONE = "Europe/Oslo"
    }
}
