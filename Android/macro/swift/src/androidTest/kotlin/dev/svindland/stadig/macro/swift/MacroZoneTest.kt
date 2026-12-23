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
}
