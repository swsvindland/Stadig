package dev.svindland.stadig.macro.swift

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.core.MacroCore
import dev.svindland.stadig.swift.DeviceZone
import dev.svindland.stadig.swift.SwiftProcess
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.time.ZoneId
import java.util.TimeZone

/** MacroCore loading on a device and following the zone, in the test app's own process, which starts Swift itself. */
@RunWith(AndroidJUnit4::class)
class MacroZoneTest {
    @Before
    fun start() {
        SwiftProcess.start(InstrumentationRegistry.getInstrumentation().targetContext, MacroSwift)
    }

    @After
    fun putTheZoneBack() {
        runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
    }

    @Test
    fun aChangedZoneReachesMacroCore() {
        assertEquals("Asia/Tokyo", runBlocking { DeviceZone.apply("Asia/Tokyo") })
        assertEquals("Asia/Tokyo", DeviceZone.zone.value)
        // Asked directly, not through DeviceZone: the core this process loaded has the zone too.
        val macrosZone = runBlocking { withContext(SwiftThread.dispatcher) { MacroCore.systemZoneChanged() } }
        assertEquals("Asia/Tokyo", macrosZone)
    }

    /** What `onResume` relies on after the process slept through a change: once the check has ended, the zone is the phone's. */
    @Test
    fun aCheckHasEndedOnceTheZoneIsThePhones() {
        val phones = runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
        val elsewhere = if (phones == "Asia/Tokyo") "Europe/Oslo" else "Asia/Tokyo"
        // A zone this process has and the phone doesn't, as after a flight whose broadcast never came.
        assertEquals(elsewhere, runBlocking { DeviceZone.apply(elsewhere) })
        runBlocking { DeviceZone.check().join() }
        assertEquals(phones, DeviceZone.zone.value)
        val macrosZone = runBlocking { withContext(SwiftThread.dispatcher) { MacroCore.systemZoneChanged() } }
        assertEquals(phones, macrosZone)
    }

    /**
     * A check made as the zone's broadcast arrives: the JVM's default can still be the zone before, and a check that believed it
     * would put that one back.
     */
    @Test
    fun aCheckAsksThePhoneNotTheJvmsDefault() {
        val phones = runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
        val before = TimeZone.getDefault()
        try {
            TimeZone.setDefault(TimeZone.getTimeZone(if (phones == "Asia/Tokyo") "Europe/Oslo" else "Asia/Tokyo"))
            runBlocking { DeviceZone.check().join() }
            assertEquals(phones, DeviceZone.zone.value)
        } finally {
            TimeZone.setDefault(before)
        }
    }
}
