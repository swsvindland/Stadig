package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertEquals

/**
 * What the real store does once it, or the session it is given, is closed: no call reaches Swift, whose objects the
 * close freed. A store that does open needs the library, so LiftStoreDeviceTest (:lift:app) covers that on a device.
 */
class RealStoreBridgeTest {
    private val storesOpened = AtomicInteger()
    private val sessionsOpened = AtomicInteger()

    private fun store() =
        RealStoreBridge {
            storesOpened.incrementAndGet()
            error("no Swift on the JVM")
        }

    private fun session() =
        RealSessionBridge {
            sessionsOpened.incrementAndGet()
            error("no Swift on the JVM")
        }

    @Test
    fun aClosedStoreFailsWithoutTouchingSwift() =
        runBlocking {
            val store = store()
            closeOnSwift { store.close() }

            assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), store.history())
            assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), store.finish(session(), 0))
            assertEquals(0, storesOpened.get())
            assertEquals(0, sessionsOpened.get())
        }

    @Test
    fun aClosedSessionCannotBeFinished() =
        runBlocking {
            val store = store()
            val session = session()
            closeOnSwift { session.close() }

            // The session's own check comes first, so the store isn't opened for a finish that can't happen.
            assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), store.finish(session, 0))
            assertEquals(0, storesOpened.get())
            assertEquals(0, sessionsOpened.get())
        }

    @Test
    fun closingTwiceDoesNothing() =
        runBlocking {
            val store = store()
            closeOnSwift { store.close() }
            closeOnSwift { store.close() }
        }

    private suspend fun closeOnSwift(close: () -> Unit) = withContext(SwiftThread.dispatcher) { close() }
}
