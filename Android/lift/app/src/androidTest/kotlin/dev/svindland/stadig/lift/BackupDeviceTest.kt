package dev.svindland.stadig.lift

import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.util.UUID

/** Backups through the real Swift in the app's process, over a store's file of the test's own: the ones LiftEngine's tests keep. */
class BackupDeviceTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val folder = File(instrumentation.targetContext.noBackupFilesDir, "backup-test-${UUID.randomUUID()}")
    private val bridges = mutableListOf<RealLiftAppBridge>()

    @After
    fun tidy() {
        folder.deleteRecursively()
    }

    private fun bridge(name: String): RealLiftAppBridge {
        val place = File(folder, name).also { check(it.mkdirs()) }
        return RealLiftAppBridge(
            File(place, "lift.sqlite").path,
            File(place, "shared").path,
            inMemory = false,
        ).also(bridges::add)
    }

    /** The kept backup called [name], with [changed] made of its text, where Swift can read it. */
    private fun kept(
        name: String,
        changed: (String) -> String = { it },
    ): File {
        val text =
            instrumentation.context.assets
                .open(name)
                .use { it.readBytes().decodeToString() }
        return File(folder, "picked-${UUID.randomUUID()}").also { it.writeText(changed(text)) }
    }

    private fun <Value> BridgeResult<Value>.ok(): Value = (this as BridgeResult.Ok).value

    private fun RealLiftAppBridge.restore(file: File) = runBlocking { restoreBackup(file.path, MOMENT, OSLO).ok() }

    @Test
    fun anIPhonesBackupRestores() {
        val bridge = bridge("one")
        val answer = bridge.restore(kept("ios.liftbackup"))
        assertNull(answer.refused)
        assertEquals(16, answer.records)
        assertTrue(checkNotNull(answer.status).onboarded)
        runBlocking {
            assertTrue("Its sessions are in History", bridge.history(50, MOMENT, OSLO).ok().sessions > 0)
            assertNotNull("Its block is on Plan", bridge.plan(MOMENT, OSLO).ok().block)
        }
    }

    /**
     * The bytes the iPhone's tests restore, whichever phone wrote what was restored here. The app keeps a day's scores as it reads the
     * records, and shares what it makes of them with Stadig Macro, so its own has the scores of the day it's made and those files too,
     * which LiftEngine leaves to the apps. They're added once.
     */
    @Test
    fun androidsBackupIsTheGoldenAndWhatTheAppMakes() {
        for (name in listOf("ios.liftbackup", "android.liftbackup")) {
            val one = bridge("one-$name").also { it.restore(kept(name)) }
            val made = one.backup("made-$name")
            val own = File(made.path).readText()
            val golden = kept("android.liftbackup").readText()
            assertEquals(name, listOf("score-day 2026-11-06"), (records(own) - records(golden).keys).values.toList())
            val (goldenRecords, goldenFiles) = parts(golden)
            val (ownRecords, ownFiles) = parts(own)
            val same = goldenRecords.commonPrefixWith(ownRecords)
            assertEquals(
                "$name: the rest of its records",
                goldenRecords,
                same + ownRecords.takeLast(goldenRecords.length - same.length),
            )
            assertEquals("$name: the files that came", goldenFiles, ownFiles.filterKeys(goldenFiles::containsKey))
            assertEquals("$name: its own files", MADE_HERE, ownFiles.keys - goldenFiles.keys)
            assertEquals(1, made.photos)
            val other = bridge("other-$name")
            assertEquals(made.records, other.restore(File(made.path)).records)
            assertEquals("$name: made again that day", own, File(other.backup("again-$name").path).readText())
        }
    }

    private fun RealLiftAppBridge.backup(name: String) =
        runBlocking {
            makeBackup(File(folder, name).path, MOMENT, OSLO).ok()
        }

    /** Each record's kind and the day it's of, by its id. */
    private fun records(backup: String): Map<String, String> {
        val all = JSONObject(backup).getJSONArray("records")
        return (0 until all.length()).map(all::getJSONObject).associate {
            it.getString("uuid") to "${it.getString("kind")} ${it.optJSONObject("payload")?.optString("day")}"
        }
    }

    /** A backup's text up to the files the apps share, and each of those by its path. */
    private fun parts(backup: String): Pair<String, Map<String, String>> {
        val files = JSONObject(backup).getJSONObject("shared")
        val records = backup.substringBefore("\n  \"shared\" : {", missingDelimiterValue = "")
        assertTrue("It has its files last", records.isNotEmpty())
        return records to files.keys().asSequence().associateWith { files.getJSONObject(it).toString() }
    }

    /** Each is refused in Swift's words, and nobody is set up by it. */
    @Test
    fun whatIsNoBackupOfThisAppsChangesNothing() {
        val bridge = bridge("one")
        val others =
            mapOf(
                "This backup is from Stadig Macro. Restore it there." to
                    kept("ios.liftbackup") { it.replace("\"app\" : \"liftTrack\"", "\"app\" : \"macroTrack\"") },
                "This backup was made by a newer version of the app. Update the app, then restore it." to
                    kept("ios.liftbackup") { it.replace("\"formatVersion\" : 1", "\"formatVersion\" : 2") },
                "This file isn't a Stadig backup." to
                    File(folder, "picture").also { it.writeBytes(byteArrayOf(-1, -40, -1, -32, 0, 16, 74, 70)) },
            )
        for ((words, file) in others) {
            val answer = bridge.restore(file)
            assertEquals(words, answer.refused)
            assertEquals(0, answer.records)
            assertFalse(runBlocking { bridge.status(MOMENT, OSLO).ok() }.onboarded)
        }
    }

    private companion object {
        /** When LiftEngine's tests write the one that's kept. */
        const val MOMENT = 1_794_000_000_000L
        const val OSLO = "Europe/Oslo"

        /** What Stadig Lift publishes for Stadig Macro, beside the profile and the trips both apps write. */
        val MADE_HERE = setOf("apps/liftTrack/scores.json", "apps/liftTrack/summary.json", "core/calendar.json")
    }
}
