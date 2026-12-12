package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertEquals

/** What the real bridge does once it is closed: no call reaches Swift, whose session the close freed. */
class RealSessionBridgeTest {
    @Test
    fun aClosedBridgeFailsWithoutTouchingSwift() {
        val opened = AtomicInteger()
        val bridge =
            RealSessionBridge {
                opened.incrementAndGet()
                error("no Swift on the JVM")
            }
        bridge.close()

        assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), bridge.screen())
        assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), bridge.log(Rating.Easy, 0))
        assertEquals(0, opened.get())
    }

    @Test
    fun closingTwiceDoesNothing() {
        val bridge = RealSessionBridge { error("no Swift on the JVM") }
        bridge.close()
        bridge.close()
    }
}
