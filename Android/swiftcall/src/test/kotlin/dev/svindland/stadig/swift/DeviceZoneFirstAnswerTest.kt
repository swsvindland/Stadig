package dev.svindland.stadig.swift

import android.content.BroadcastReceiver
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.IntentFilter
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import java.time.ZoneId
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** What [DeviceZone.zone] says before and after Swift's first answer, and who asks for it. The zone is the process's own. */
class DeviceZoneFirstAnswerTest {
    private val coreBefore = SwiftProcess.core
    private val logBefore = SwiftThread.failureLog
    private val reported = CopyOnWriteArrayList<Throwable>()
    private val asked = AtomicInteger(0)

    @BeforeTest
    fun startWithNoAnswer() {
        SwiftThread.failureLog = { reported += it }
        forget()
    }

    @AfterTest
    fun putEverythingBack() {
        forget()
        SwiftThread.failureLog = logBefore
        SwiftProcess.core = coreBefore
    }

    private fun forget() = runBlocking { withContext(SwiftThread.dispatcher) { DeviceZone.forget() } }

    private fun check() = runBlocking { DeviceZone.check().join() }

    private fun core(answer: () -> String) =
        object : SwiftCore {
            override fun systemZoneChanged(): String {
                asked.incrementAndGet()
                return answer()
            }

            override fun problem(failure: Exception): BridgeProblem? = null
        }

    /** An application as far as [DeviceZone.start] needs one. */
    private class Application : ContextWrapper(null) {
        override fun getApplicationContext(): Context = this

        override fun registerReceiver(
            receiver: BroadcastReceiver?,
            filter: IntentFilter?,
        ): Intent? = null
    }

    /** A process started only to serve a file goes through the start and no further: asking would load Swift for nothing. */
    @Test
    fun theFirstCheckAsks() {
        DeviceZone.start(Application(), core { "Etc/GMT" })
        // Behind whatever the start put on the Swift thread.
        runBlocking { withContext(SwiftThread.dispatcher) { } }
        assertEquals(0, asked.get(), "The start asks nothing")
        assertNull(DeviceZone.zone.value)

        check()
        assertEquals(1, asked.get())
        assertEquals("Etc/GMT", DeviceZone.zone.value)

        // From there a check has nothing to do until the phone's zone moves.
        check()
        assertEquals(1, asked.get())
    }

    /**
     * With a library that didn't load, a screen's call has to go and fail to have something to show: it waits for the zone, so
     * the zone can't stay null, however the first check failed.
     */
    @Test
    fun aFirstCheckThatFailsStillGivesAZone() {
        val failures =
            listOf(
                core { throw UnsatisfiedLinkError("no LiftCore") },
                core { throw NoClassDefFoundError("LiftCore") },
                core { throw IllegalStateException("Swift said no") },
                core { throw StackOverflowError() },
                // Nobody started one.
                null,
            )
        for (failing in failures) {
            forget()
            reported.clear()
            SwiftProcess.core = failing
            check()
            assertEquals(ZoneId.systemDefault().id, DeviceZone.zone.value)
            assertEquals(1, reported.size, "It is still logged: $reported")

            // The next check asks again, and what Swift says then is the zone.
            SwiftProcess.core = core { "Etc/GMT" }
            asked.set(0)
            check()
            assertEquals(1, asked.get())
            assertEquals("Etc/GMT", DeviceZone.zone.value)
        }
    }

    /** Two pages opening together: the second's check finds the first's answer. */
    @Test
    fun twoFirstChecksAskOnce() {
        SwiftProcess.core = core { "Etc/GMT" }
        runBlocking { listOf(DeviceZone.check(), DeviceZone.check()).forEach { it.join() } }
        assertEquals(1, asked.get())
        assertEquals("Etc/GMT", DeviceZone.zone.value)
    }

    @Test
    fun aChangeBeforeTheFirstCheckLoadsNothing() {
        SwiftProcess.core = core { "Etc/GMT" }
        runBlocking { DeviceZone.phoneMoved("Asia/Tokyo").join() }
        assertEquals(0, asked.get())
        assertNull(DeviceZone.zone.value)

        // From the first answer on, a change is told at once.
        check()
        SwiftProcess.core = core { "Asia/Tokyo" }
        runBlocking { DeviceZone.phoneMoved("Asia/Tokyo").join() }
        assertEquals(2, asked.get())
        assertEquals("Asia/Tokyo", DeviceZone.zone.value)
    }

    /** After a first check that failed there is a zone, though no answer: a change is told all the same. */
    @Test
    fun aChangeAfterAFirstCheckThatFailedIsTold() {
        SwiftProcess.core = core { throw IllegalStateException("Swift said no") }
        check()
        SwiftProcess.core = core { "Asia/Tokyo" }
        runBlocking { DeviceZone.phoneMoved("Asia/Tokyo").join() }
        assertEquals("Asia/Tokyo", DeviceZone.zone.value)
    }
}
