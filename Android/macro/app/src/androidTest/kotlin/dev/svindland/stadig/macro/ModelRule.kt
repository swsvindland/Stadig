package dev.svindland.stadig.macro

import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.shared.CatalogPacks
import dev.svindland.stadig.macro.shared.MacroAppBridge
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroOutsideWindow
import dev.svindland.stadig.macro.shared.NoCatalogs
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.swift.DeviceZone
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.rules.ExternalResource
import java.io.File
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.UUID

/** The first call loads the Swift libraries: a slow emulator takes a while. */
const val READY_MILLIS = 60_000L

/**
 * The app's model over the real Swift core, in memory, at a time the test sets. [over] is for a test that has a call fail, or makes one
 * itself, [packs] for one that brings a big catalog, and [outside] for one of what shows outside the window. All of it goes with the test.
 */
class ModelRule(
    packs: CatalogPacks = NoCatalogs,
    outside: MacroOutsideWindow? = null,
    over: (MacroAppBridge) -> MacroAppBridge = { it },
) : ExternalResource() {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.noBackupFilesDir, "model-test-${UUID.randomUUID()}")
    private val catalog = CatalogFile(folder, "test") { context.assets.open("usda.db") }
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** Noon on Wednesday 16 December 2026, to begin with, by the clock of the device: the same day and hour in any zone. */
    @Volatile
    var now =
        LocalDateTime
            .of(2026, 12, 16, 12, 0)
            .atZone(ZoneId.systemDefault())
            .toInstant()
            .toEpochMilli()

    val model by lazy {
        val real = RealMacroAppBridge("", catalogPath = catalog::path, region = { "US" }, inMemory = true)
        MacroAppModel(
            bridge = over(real),
            clock = { now },
            zone = DeviceZone.zone,
            checkZone = { DeviceZone.check().join() },
            scope = scope,
            packs = packs,
            region = { "US" },
            outside = outside,
        )
    }

    /** Fills the store as a debug launch with these arguments does (`-seedSampleData` and what goes with it). */
    fun seed(vararg arguments: String) {
        val seed = checkNotNull(LaunchArguments.parse(arguments.toList(), debug = true).seed)
        runBlocking { model.debugSeed(seed) }
    }

    override fun after() {
        model.close()
        scope.cancel()
        folder.deleteRecursively()
    }
}
