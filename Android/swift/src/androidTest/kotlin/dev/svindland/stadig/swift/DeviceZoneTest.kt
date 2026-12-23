package dev.svindland.stadig.swift

import android.system.Os
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.core.LiftApp
import dev.svindland.stadig.lift.core.LiftCore
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.time.ZoneId
import java.util.TimeZone

/** `TZ` reaching Foundation, in the test app's own process: it isn't the app's, so it starts the zone itself. */
@RunWith(AndroidJUnit4::class)
class DeviceZoneTest {
    @Before
    fun start() {
        DeviceZone.start(InstrumentationRegistry.getInstrumentation().targetContext, RefusableSwift)
    }

    @After
    fun putTheZoneBack() {
        runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
    }

    @Test
    fun startSetsTZFromThePhonesZone() {
        assertEquals(ZoneId.systemDefault().id, runBlocking { withContext(SwiftThread.dispatcher) { Os.getenv("TZ") } })
        val swiftsZone = runBlocking { withContext(SwiftThread.dispatcher) { LiftCore.systemZoneChanged() } }
        assertTrue(
            "Swift says $swiftsZone, the phone ${ZoneId.systemDefault().id}",
            sameZone(ZoneId.systemDefault().id, swiftsZone),
        )
    }

    @Test
    fun utcGoesByAnyOfItsNames() {
        assertTrue(sameZone("UTC", "GMT"))
        assertTrue(sameZone("Etc/UTC", "UTC"))
        assertTrue(sameZone("Asia/Tokyo", "Asia/Tokyo"))
        assertFalse(sameZone("UTC", "Europe/London"))
    }

    /** Foundation says "GMT" for a phone set to UTC, where Java says "UTC" or "Etc/UTC": one zone. */
    private fun sameZone(
        a: String,
        b: String,
    ): Boolean {
        val utc = setOf("UTC", "Etc/UTC", "GMT", "Etc/GMT", "UCT", "Etc/UCT", "Zulu", "Etc/Zulu")
        return a == b || (a in utc && b in utc)
    }

    @Test
    fun aChangedZoneReachesSwift() {
        assertEquals("Asia/Tokyo", runBlocking { DeviceZone.apply("Asia/Tokyo") })
        assertEquals("Asia/Tokyo", DeviceZone.zone.value)
    }

    /** Nobody has to set a zone for there to be one: the start asks Swift, and what it says is the zone from then on. */
    @Test
    fun startNormalizesThroughSwift() {
        val said = runBlocking { withTimeout(30_000) { DeviceZone.zone.filterNotNull().first() } }
        val swiftsZone = runBlocking { withContext(SwiftThread.dispatcher) { LiftCore.systemZoneChanged() } }
        assertEquals(swiftsZone, said)
    }

    /** A zone newer than Foundation's tables: what goes with a call is the zone Foundation fell back to, which it knows. */
    @Test
    fun anUnknownZoneReadsAsFoundationsOwn() =
        runBlocking {
            val foundations = DeviceZone.apply("Mars/Olympus")
            assertNotEquals("Mars/Olympus", foundations)
            assertEquals(foundations, DeviceZone.zone.value)
            val app = SwiftHandle(open = { arena -> LiftApp.init("", true, arena) })
            try {
                val status = swiftCall("DeviceZoneTest") { app.use { it.statusJSON(NOW, foundations) } }
                assertTrue("$foundations: $status", status is BridgeResult.Ok)
            } finally {
                withContext(SwiftThread.dispatcher) { app.close() }
            }
        }

    /** A zone the phone isn't in, whichever one runs this. */
    private fun elsewhereThan(phones: String) = if (phones == "Asia/Tokyo") "Europe/Oslo" else "Asia/Tokyo"

    /** What a read on coming back relies on after the process slept through a change: once the check has ended, the zone is the phone's. */
    @Test
    fun aCheckHasEndedOnceTheZoneIsThePhones() {
        val phones = runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
        val elsewhere = elsewhereThan(phones)
        // A zone this process has and the phone doesn't, as after a flight whose broadcast never came.
        assertEquals(elsewhere, runBlocking { DeviceZone.apply(elsewhere) })
        runBlocking { DeviceZone.check().join() }
        assertEquals(phones, DeviceZone.zone.value)
        assertEquals(phones, runBlocking { withContext(SwiftThread.dispatcher) { LiftCore.systemZoneChanged() } })
    }

    /** `TZ` was set before Swift refused the change, so a check that went by it would find nothing left to do. */
    @Test
    fun aChangeSwiftRefusedIsTriedAgainByTheNextCheck() {
        val phones = runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
        val elsewhere = elsewhereThan(phones)
        assertEquals(elsewhere, runBlocking { DeviceZone.apply(elsewhere) })

        RefusableSwift.refusals.set(1)
        runBlocking { DeviceZone.check().join() }
        assertEquals("Refused: the zone is still what Swift last said", elsewhere, DeviceZone.zone.value)

        runBlocking { DeviceZone.check().join() }
        assertEquals(phones, DeviceZone.zone.value)
    }

    /** The same the other way: `TZ` is the zone that was refused, so going back to the last good one is a change too. */
    @Test
    fun aRefusedChangeLeavesTheZoneBeforeItToBeAppliedAgain() {
        val phones = runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
        RefusableSwift.refusals.set(1)
        val refused = runCatching { runBlocking { DeviceZone.apply(elsewhereThan(phones)) } }
        assertTrue(refused.isFailure)

        runBlocking { DeviceZone.check().join() }
        assertEquals(phones, DeviceZone.zone.value)
        assertEquals(ZoneId.systemDefault().id, runBlocking { withContext(SwiftThread.dispatcher) { Os.getenv("TZ") } })
    }

    /** A check made as the zone's broadcast arrives: the JVM's default can still be the zone before, which it mustn't put back. */
    @Test
    fun aCheckAsksThePhoneNotTheJvmsDefault() {
        val phones = runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
        val before = TimeZone.getDefault()
        try {
            TimeZone.setDefault(TimeZone.getTimeZone(elsewhereThan(phones)))
            runBlocking { DeviceZone.check().join() }
            assertEquals(phones, DeviceZone.zone.value)
        } finally {
            TimeZone.setDefault(before)
        }
    }

    private companion object {
        /** 12 December 2026, 10:00 in Oslo. */
        const val NOW = 1_797_066_000_000L
    }
}
