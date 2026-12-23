package dev.svindland.stadig.swift

import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** What [DeviceZone.zone] says before and after Swift's first answer. The one JVM test of it, as the zone is the process's own. */
class DeviceZoneFirstAnswerTest {
    private val coreBefore = SwiftProcess.core

    @AfterTest
    fun putTheCoreBack() {
        SwiftProcess.core = coreBefore
    }

    private class Core(
        val answer: () -> String,
    ) : SwiftCore {
        override fun systemZoneChanged(): String = answer()

        override fun problem(failure: Exception): BridgeProblem? = null
    }

    /**
     * With a library that didn't load, a screen's call has to go and fail to have something to show: it waits for the zone, so
     * the zone can't stay null.
     */
    @Test
    fun aFirstAnswerThatFailedLeavesThePhonesOwnZoneAndIsAskedForAgain() =
        runBlocking {
            assertNull(DeviceZone.zone.value)

            val reported = CopyOnWriteArrayList<Throwable>()
            val logBefore = SwiftThread.failureLog
            SwiftThread.failureLog = { reported += it }
            try {
                SwiftProcess.core = Core { throw UnsatisfiedLinkError("no LiftCore") }
                SwiftThread.scope.launch { DeviceZone.askFirst("Europe/Oslo") }.join()
            } finally {
                SwiftThread.failureLog = logBefore
            }
            assertEquals("Europe/Oslo", DeviceZone.zone.value)
            assertTrue(reported.single() is UnsatisfiedLinkError, "It is still logged")

            // The next check asks again, and what Swift says then is the zone.
            var asked = 0
            SwiftProcess.core =
                Core {
                    asked += 1
                    "Etc/GMT"
                }
            DeviceZone.check().join()
            assertEquals(1, asked)
            assertEquals("Etc/GMT", DeviceZone.zone.value)

            // From there a check has nothing to do until the phone's zone moves.
            DeviceZone.check().join()
            assertEquals(1, asked)
        }
}
