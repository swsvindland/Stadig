package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertEquals

/** What the real bridge does once it is closed: no call reaches Swift, whose session the close freed. */
class RealSessionBridgeTest {
    @Test
    fun aClosedBridgeFailsWithoutTouchingSwift() =
        runBlocking {
            val opened = AtomicInteger()
            val bridge =
                RealSessionBridge {
                    opened.incrementAndGet()
                    error("no Swift on the JVM")
                }
            closeOnSwift(bridge)

            assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), bridge.screen())
            assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), bridge.log(Rating.Easy, 0))
            assertEquals(0, opened.get())
        }

    @Test
    fun closingTwiceDoesNothing() =
        runBlocking {
            val bridge = RealSessionBridge { error("no Swift on the JVM") }
            closeOnSwift(bridge)
            closeOnSwift(bridge)
        }

    private suspend fun closeOnSwift(bridge: SessionBridge) = withContext(SwiftThread.dispatcher) { bridge.close() }
}
