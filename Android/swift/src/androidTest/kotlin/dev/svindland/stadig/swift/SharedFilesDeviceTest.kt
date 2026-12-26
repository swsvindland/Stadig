package dev.svindland.stadig.swift

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.core.LiftApp
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.util.UUID

/**
 * Stadig Macro's files through the real LiftCore on Android: the bytes go over, Swift's own file calls make the folder and
 * replace a file in it, and a launch that keeps nothing takes away what an earlier one left. What Swift makes of them is
 * `LiftAppSharedTests`' (Android/bridge).
 */
@RunWith(AndroidJUnit4::class)
class SharedFilesDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.noBackupFilesDir, "shared-test-${UUID.randomUUID()}")

    @After
    fun deleteTheFolder() {
        folder.deleteRecursively()
    }

    private fun trips(day: String): ByteArray =
        """
        {"schemaVersion":2,"writtenBy":"macroTrack","writtenAt":$NOW,"payload":[{"id":"32A4EB31-5FD7-41BE-A614-048F496AE840",
        "kind":{"vacation":{}},"start":"2026-12-19","end":"$day","createdBy":"macroTrack","updatedAt":$NOW}]}
        """.trimIndent().toByteArray()

    @Test
    fun aFileFromStadigMacroIsTakenOnceAndRead() =
        runBlocking {
            val shared = File(folder, "shared")
            val app =
                SwiftHandle(open = { arena ->
                    LiftApp.init(File(folder, "lift.sqlite").path, shared.path, false, arena)
                })
            withContext(SwiftThread.dispatcher) {
                try {
                    val before = app.use { it.statusJSON(NOW, OSLO) }
                    assertFalse("Nothing is written before somebody is set up", shared.exists())
                    val file = trips("2026-12-25")
                    assertTrue(app.use { it.takeShared(PATH, file, NOW) })
                    assertFalse(app.use { it.takeShared(PATH, file, NOW) })
                    assertEquals(file.decodeToString(), File(shared, PATH).readText())
                    assertTrue(app.use { it.readSharedJSON(NOW, OSLO) } != before)
                    assertEquals(0L, app.use { it.sharedWrites() })
                } finally {
                    app.close()
                }
            }
        }

    @Test
    fun whatALaunchThatKeptNothingLeftIsTakenAway() =
        runBlocking {
            val left = File(context.cacheDir, "stadig-lift-shared/${Int.MAX_VALUE}-left")
            assertTrue(left.mkdirs())
            val app = SwiftHandle(open = { arena -> LiftApp.init("", File(folder, "shared").path, true, arena) })
            withContext(SwiftThread.dispatcher) {
                try {
                    assertTrue(app.use { it.takeShared(PATH, trips("2026-12-25"), NOW) })
                    assertFalse(left.exists())
                    assertFalse(folder.exists())
                } finally {
                    app.close()
                }
            }
        }

    private companion object {
        const val PATH = "core/life-modes.json"

        /** Wednesday 2026-12-16 11:00 UTC. */
        const val NOW = 1_797_418_800_000L
        const val OSLO = "Europe/Oslo"
    }
}
