package dev.svindland.stadig.lift

import android.database.sqlite.SQLiteDatabase
import android.system.Os
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.core.SampleSession
import dev.svindland.stadig.lift.shared.HistoryScreen
import dev.svindland.stadig.lift.shared.Rating
import dev.svindland.stadig.lift.shared.RealSessionBridge
import dev.svindland.stadig.lift.shared.RealStoreBridge
import dev.svindland.stadig.lift.shared.SessionScreen
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.DeviceZone
import dev.svindland.stadig.swift.SwiftThread
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.time.ZoneId
import java.util.UUID

/**
 * Stadig Lift's store in the app's own process, as LiftApplication sets it up (SwiftProcess): a finished session saved
 * through Swift's RecordDatabase into a file under noBackupFilesDir and read back as the history, decoded strictly
 * (the history contract's device-side check, after Swift's ContractTests and the JVM's ContractTest); the day it was
 * done kept through a change of zone; and a newer app's file refused and left alone. Each test has a file of its own,
 * deleted afterwards, so the app's own lift.sqlite is never touched.
 */
@RunWith(AndroidJUnit4::class)
class LiftStoreDeviceTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val file = File(context.noBackupFilesDir, "lift-test-${UUID.randomUUID()}.sqlite")

    @After
    fun putTheZoneBackAndDeleteTheFile() {
        runBlocking { DeviceZone.apply(ZoneId.systemDefault().id) }
        for (suffix in listOf("", "-wal", "-shm", "-journal")) File(file.path + suffix).delete()
    }

    @Test
    fun aFinishedSessionIsInTheHistoryAfterReopening() =
        runBlocking {
            withContext(SwiftThread.dispatcher) {
                val store = RealStoreBridge(file.path)
                val session = sampleSession(START, OSLO)
                val history =
                    try {
                        assertEquals(HistoryScreen(sessions = emptyList()), store.history().ok())
                        val title = run(session, START).title
                        store.finish(session, START + HOUR).ok().also { history ->
                            val row = history.sessions.single()
                            assertEquals(title, row.title)
                            // 21:53 in Oslo, and LiftStoreTests' count: the three lifts' warm-ups and work sets.
                            assertEquals("2025-12-10", row.day)
                            assertEquals(15, row.sets)
                        }
                    } finally {
                        session.close()
                        store.close()
                    }
                // Closed, it fails without reaching Swift, whose store the close freed.
                assertEquals(BridgeResult.Failed(BridgeProblem.Unexpected), store.history())

                val reopened = RealStoreBridge(file.path)
                try {
                    assertEquals(history, reopened.history().ok())
                } finally {
                    reopened.close()
                }
            }
        }

    @Test
    fun aSessionFinishedInTokyoStaysOnItsDay() =
        runBlocking {
            // 2026-06-09 20:00 UTC: already the 10th in Tokyo, still the 9th in Los Angeles.
            val tokyo = DeviceZone.apply("Asia/Tokyo")
            assertEquals("Asia/Tokyo", tokyo)
            withContext(SwiftThread.dispatcher) {
                val store = RealStoreBridge(file.path)
                val session = sampleSession(TOKYO_START, tokyo)
                try {
                    run(session, TOKYO_START)
                    val finished = store.finish(session, TOKYO_START + HOUR).ok()
                    assertEquals(listOf("2026-06-10"), finished.sessions.map { it.day })
                } finally {
                    session.close()
                    store.close()
                }
            }

            assertEquals("America/Los_Angeles", DeviceZone.apply("America/Los_Angeles"))
            withContext(SwiftThread.dispatcher) {
                val reopened = RealStoreBridge(file.path)
                try {
                    val read = reopened.history().ok()
                    assertEquals(listOf("2026-06-10"), read.sessions.map { it.day })
                } finally {
                    reopened.close()
                }
            }
        }

    @Test
    fun aNewerDatabaseIsReportedNotOpened() =
        runBlocking {
            // A newer Stadig Lift's file, made with the platform's own SQLite (test code only): the two SQLites must
            // agree on the file format for Swift to read the version this one wrote.
            SQLiteDatabase.openOrCreateDatabase(file, null).use { it.version = 2 }
            val before = file.readBytes()

            val result =
                withContext(SwiftThread.dispatcher) {
                    val store = RealStoreBridge(file.path)
                    try {
                        store.history()
                    } finally {
                        store.close()
                    }
                }

            assertEquals(BridgeResult.Failed(BridgeProblem.NewerData), result)
            assertEquals(before.size.toLong(), file.length())
            assertArrayEquals(before, file.readBytes())
        }

    @Test
    fun theAppPointsTMPDIRAtItsCache() {
        // Read on SwiftThread, where every setenv after the first runs: Bionic's getenv elsewhere can race it.
        val tmpdir = runBlocking { withContext(SwiftThread.dispatcher) { Os.getenv("TMPDIR") } }
        assertEquals(context.cacheDir.path, tmpdir)
        assertTrue("$tmpdir isn't a folder", File(tmpdir).isDirectory)
    }

    /** The sample session over a confined arena of its own, which the bridge closes. */
    private fun sampleSession(
        startMillis: Long,
        zone: String,
    ) = RealSessionBridge { arena -> SampleSession.init(startMillis, zone, arena) }

    /** Logs every set a minute and a half apart from [startMillis] (SampleSessionTests.run): the last screen. */
    private suspend fun run(
        session: RealSessionBridge,
        startMillis: Long,
    ): SessionScreen {
        var screen = session.screen().ok()
        var calls = 0L
        while (!screen.isComplete && calls < 200) {
            calls += 1
            screen = session.log(Rating.Easy, startMillis + calls * 90_000).ok()
        }
        assertTrue("The session never completed", screen.isComplete)
        return screen
    }

    /** Every result must be Ok: a Failed is Swift saying no, or its JSON failing to decode (the bridges log why). */
    private fun <T> BridgeResult<T>.ok(): T =
        when (this) {
            is BridgeResult.Ok -> value
            is BridgeResult.Failed -> error("A call into Swift failed: $problem")
        }

    private companion object {
        /** 10 December 2025, 21:53 in Oslo, as in the Swift tests. */
        const val START = 1_765_400_000_000L
        const val OSLO = "Europe/Oslo"

        /** LiftStoreTests' Tokyo session: 2026-06-09 20:00 UTC. */
        const val TOKYO_START = 1_781_035_200_000L
        const val HOUR = 3_600_000L
    }
}
