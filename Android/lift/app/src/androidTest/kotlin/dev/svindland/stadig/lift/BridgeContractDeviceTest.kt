package dev.svindland.stadig.lift

import dev.svindland.stadig.lift.core.SampleSession
import dev.svindland.stadig.lift.shared.LoadKind
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.RealSessionBridge
import dev.svindland.stadig.lift.shared.SessionScreen
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The contract's third check, after Swift's ContractTests and the JVM's ContractTest: the JSON that Swift on Android
 * writes, from a real session in the app's own process, decodes strictly into Kotlin's types, every screen of it.
 */
class BridgeContractDeviceTest {
    @Test
    fun theSessionScreenDecodesStrictlyOnDevice() =
        runBlocking {
            // On SwiftThread, as the app calls it.
            withContext(SwiftThread.dispatcher) {
                val bridge = RealSessionBridge { arena -> SampleSession.init(START, ZONE, arena) }
                try {
                    val screens = mutableListOf(bridge.screen().decoded())
                    var calls = 0L
                    while (!screens.last().isComplete && calls < 200) {
                        calls += 1
                        screens += bridge.log(Rating.JustRight, START + calls * 90_000).decoded()
                    }
                    val last = screens.last()
                    assertTrue("The session never completed", last.isComplete)
                    assertNull(last.prompt)
                    assertEquals(last.total, last.done)
                    // SampleSessionTests.loadsCrossAsKinds counts the same: kinds, nulls and numbers crossed as
                    // Swift wrote them.
                    val loads = screens.mapNotNull { it.prompt?.load }
                    assertEquals(
                        mapOf(LoadKind.External to 12, LoadKind.Pick to 3, LoadKind.None to 12),
                        loads.groupingBy { it.kind }.eachCount(),
                    )
                    assertEquals(15, loads.count { it.amount == null })
                    assertEquals(12, loads.count { it.amount != null })
                } finally {
                    bridge.close()
                }
            }
        }

    /** Every result must be Ok: a Failed here is Swift's JSON failing to decode, or Swift saying no. */
    private fun BridgeResult<SessionScreen>.decoded(): SessionScreen =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A screen didn't cross: $problem (RealSessionBridge logs why)")
        }

    private companion object {
        /** 10 December 2025, 21:53 in Oslo, as in the Swift tests. */
        const val START = 1_765_400_000_000L
        const val ZONE = "Europe/Oslo"
    }
}
