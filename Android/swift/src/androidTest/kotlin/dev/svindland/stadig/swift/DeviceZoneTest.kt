package dev.svindland.stadig.swift

import android.system.Os
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.core.LiftCore
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.time.ZoneId

/** `TZ` reaching Foundation, in the test app's own process: it isn't the app's, so it starts the zone itself. */
@RunWith(AndroidJUnit4::class)
class DeviceZoneTest {
    @Before
    fun start() {
        DeviceZone.start(InstrumentationRegistry.getInstrumentation().targetContext, LiftSwift)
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
}
