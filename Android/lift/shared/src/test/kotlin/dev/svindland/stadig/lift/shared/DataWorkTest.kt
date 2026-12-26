package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.files.AppFiles
import dev.svindland.stadig.files.Document
import dev.svindland.stadig.files.DocumentWriter
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Rule
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The person's files over a bridge that puts them where Swift would, and documents in memory. */
@OptIn(ExperimentalCoroutinesApi::class)
class DataWorkTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val dispatcher = StandardTestDispatcher()
    private val world = PlanWorld(dispatcher)
    private val fake get() = world.fake
    private val data get() = world.model.data
    private val files by lazy { AppFiles(folder.root) }
    private val writer = DocumentWriter(dispatcher)

    private class Kept(
        private val deletes: Boolean = true,
        private val loses: Int = 0,
    ) : Document {
        var bytes: ByteArray? = null

        override fun openToWrite(): OutputStream =
            object : ByteArrayOutputStream() {
                override fun close() {
                    bytes = toByteArray().let { it.copyOf(it.size - loses) }
                }
            }

        override fun openToRead(): InputStream? = bytes?.inputStream()

        var askedToGo = false

        override fun delete() = deletes.also { askedToGo = true }
    }

    private suspend fun shown() = data.state.first()

    private fun TestScope.open() {
        checkNotNull(world.model)
        advanceUntilIdle()
    }

    /** Swift's next backup. It's there before it's asked for, so one that's made in another's place is of another [day]. */
    private fun backup(
        words: String = "a backup",
        day: Int = 16,
    ): BackupMade {
        val file = File(files.backupFolder(), "Stadig Lift 2026-12-$day.liftbackup").also { it.writeText(words) }
        val made = BackupMade(file.path, file.name, file.length(), records = 3, photos = 0)
        fake.backupAnswers += BridgeResult.Ok(made)
        return made
    }

    private fun tables(vararg names: String) {
        val place = File(files.exportFolder(), "Stadig Lift Export 2026-12-16").also { it.mkdirs() }
        val made = names.map { name -> CSVFileView(name, File(place, name).also { it.writeText(name) }.path) }
        fake.csvAnswers += BridgeResult.Ok(CSVMade(made))
    }

    private fun restored(refused: String? = null) {
        if (refused == null) world.revision += 1
        fake.restoreAnswers += BridgeResult.Ok(RestoreAnswer(refused, records = 3, world.status()))
    }

    private val cached get() =
        folder.root
            .walk()
            .filter { it.isFile }
            .map { it.name }
            .toList()

    @Test
    fun twoTapsMakeOneBackup() =
        runTest(dispatcher) {
            open()
            val made = backup()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            repeat(2) { data.makeBackup(files) }
            advanceUntilIdle()
            assertTrue(shown().working)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(files.backupFolder().path), fake.backupCalls)
            assertEquals(DataState(working = false, made, tables = emptyList(), message = null), shown())
        }

    @Test
    fun aBackupIsSavedAndSaidToBe() =
        runTest(dispatcher) {
            open()
            backup("all of it")
            data.makeBackup(files)
            advanceUntilIdle()
            val document = Kept()
            data.saveBackup(files, writer, document)
            advanceUntilIdle()
            assertEquals("all of it", document.bytes?.decodeToString())
            assertEquals(DataMessage.Saved(Made.BACKUP), shown().message)
            data.read()
            assertNull(shown().message)
            assertEquals(1, fake.backupCalls.size)
        }

    @Test
    fun notSavedIsSaid() =
        runTest(dispatcher) {
            open()
            backup()
            data.makeBackup(files)
            advanceUntilIdle()
            for (goes in listOf(true, false)) {
                data.saveBackup(files, writer, Kept(deletes = goes, loses = 1))
                advanceUntilIdle()
                assertEquals(DataMessage.NotSaved(Made.BACKUP, partLeft = !goes), shown().message)
            }
        }

    /** Android empties a cache whenever it likes, and ends an app that's behind the picker. */
    @Test
    fun aFileTheCacheLostIsMadeAgain() =
        runTest(dispatcher) {
            open()
            backup("old").let { made ->
                data.makeBackup(files)
                advanceUntilIdle()
                assertTrue(File(made.path).delete())
            }
            backup("new", day = 17)
            val document = Kept()
            data.saveBackup(files, writer, document)
            advanceUntilIdle()
            assertEquals("new", document.bytes?.decodeToString())
        }

    /** An app handed the address of nothing may send an empty file, or say nothing at all. */
    @Test
    fun whatTheCacheLostIsMadeAgainAndNotShared() =
        runTest(dispatcher) {
            open()
            val shared = mutableListOf<String>()
            val share = { given: List<File> -> shared += given.map { it.readText() } }
            backup("old")
            data.makeBackup(files)
            advanceUntilIdle()
            tables("sets.csv", "tests.csv")
            data.makeTables(files)
            advanceUntilIdle()
            assertTrue(File(checkNotNull(shown().backup).path).delete())
            assertTrue(File(shown().tables.last().path).delete())
            backup("new", day = 17)
            tables("cardio.csv")
            repeat(2) {
                data.shareBackup(files, share)
                advanceUntilIdle()
                data.shareTables(files, share)
                advanceUntilIdle()
                if (it == 0) assertEquals(emptyList(), shared)
            }
            assertEquals(listOf("new", "cardio.csv"), shared)
        }

    @Test
    fun anEditPutsTheRowBack() =
        runTest(dispatcher) {
            open()
            backup("old")
            tables("sets.csv")
            data.makeBackup(files)
            advanceUntilIdle()
            data.makeTables(files)
            advanceUntilIdle()
            assertNotNull(shown().backup)
            assertEquals(listOf("sets.csv"), shown().tables.map { it.name })
            world.moveOn()
            advanceUntilIdle()
            assertNull(shown().backup)
            assertEquals(emptyList(), shown().tables)
            // Saved from a picker that was up meanwhile it's of the records as they are.
            backup("new")
            val document = Kept()
            data.saveBackup(files, writer, document)
            advanceUntilIdle()
            assertEquals("new", document.bytes?.decodeToString())
        }

    /** A set logged while it's being made may not be in it, so it isn't offered as today's. */
    @Test
    fun whatIsLoggedMeanwhilePutsTheRowBack() =
        runTest(dispatcher) {
            open()
            for (make in listOf(data::makeBackup, data::makeTables)) {
                backup()
                tables("sets.csv")
                val hold = CompletableDeferred<Unit>()
                fake.sheetHold = hold
                make(files)
                advanceUntilIdle()
                world.moveOn()
                advanceUntilIdle()
                hold.complete(Unit)
                advanceUntilIdle()
                assertEquals(DataState.NOTHING, shown())
            }
        }

    @Test
    fun whatCouldntBeMadeIsSaidAndTheOldOnesGo() =
        runTest(dispatcher) {
            open()
            tables("sets.csv", "sessions.csv")
            data.makeTables(files)
            advanceUntilIdle()
            fake.csvAnswers += STORAGE
            data.makeTables(files)
            advanceUntilIdle()
            assertEquals(emptyList(), shown().tables)
            assertEquals(DataMessage.NotMade(Made.TABLES), shown().message)
            fake.backupAnswers += STORAGE
            data.makeBackup(files)
            advanceUntilIdle()
            assertEquals(DataMessage.NotMade(Made.BACKUP), shown().message)
        }

    @Test
    fun everyTableIsSavedOrNone() =
        runTest(dispatcher) {
            open()
            tables("sets.csv", "sessions.csv")
            data.makeTables(files)
            advanceUntilIdle()
            val documents = mutableMapOf<String, Kept>()
            data.saveTables(files, writer) { name -> Kept().also { documents[name] = it } }
            advanceUntilIdle()
            assertEquals(setOf("sets.csv", "sessions.csv"), documents.keys)
            assertEquals(DataMessage.Saved(Made.TABLES), shown().message)
            data.saveTables(files, writer) { name -> Kept().takeIf { name == "sets.csv" } }
            advanceUntilIdle()
            assertEquals(DataMessage.NotSaved(Made.TABLES, partLeft = false), shown().message)
        }

    /** Good, refused and failed. What was made of the records before goes with the first. */
    @Test
    fun theRestoreCopyIsAlwaysRemoved() =
        runTest(dispatcher) {
            open()
            for (then in listOf("in", "refused", "failed")) {
                backup()
                data.makeBackup(files)
                advanceUntilIdle()
                when (then) {
                    "in" -> restored()
                    "refused" -> restored(refused = "This file isn't a Stadig backup.")
                    else -> fake.restoreAnswers += STORAGE
                }
                data.restore(files, dispatcher) { "picked".byteInputStream() }
                advanceUntilIdle()
                assertTrue(shown().message is DataMessage.Restored, then)
                val left = if (then == "in") emptyList() else listOf("Stadig Lift 2026-12-16.liftbackup")
                assertEquals(left, cached, then)
                assertEquals(then != "in", shown().backup != null, then)
            }
            assertEquals(3, fake.restoreCalls.size)
        }

    @Test
    fun aFileThatCantBeReadChangesNothing() =
        runTest(dispatcher) {
            open()
            data.restore(files, dispatcher) { null }
            advanceUntilIdle()
            assertEquals(DataMessage.Restored(STORAGE), shown().message)
            data.restore(files, dispatcher) { throw SecurityException() }
            advanceUntilIdle()
            assertEquals(DataMessage.Restored(STORAGE), shown().message)
            assertEquals(emptyList(), fake.restoreCalls)
        }

    @Test
    fun anEraseLeavesNoFiles() =
        runTest(dispatcher) {
            open()
            backup()
            data.makeBackup(files)
            advanceUntilIdle()
            fake.eraseAnswers += BridgeResult.Ok(world.status().copy(onboarded = false, revision = 9))
            data.erase(files)
            advanceUntilIdle()
            assertEquals(emptyList(), cached)
            assertNull(shown().backup)
        }

    /** A setup in it opens the app, and that's answer enough. With none in it the welcome stays, and has to say something. */
    @Test
    fun aRestoreOnTheWelcomeSaysNothingOnceItOpensTheApp() =
        runTest(dispatcher) {
            fake.statusOf = { world.status().copy(onboarded = false) }
            open()
            for (opens in listOf(false, true)) {
                world.revision += 1
                val status = world.status().copy(onboarded = opens)
                val answer = BridgeResult.Ok(RestoreAnswer(refused = null, records = 3, status))
                fake.restoreAnswers += answer
                data.restore(files, dispatcher) { "picked".byteInputStream() }
                advanceUntilIdle()
                assertEquals(DataMessage.Restored(answer).takeUnless { opens }, shown().message)
                data.read()
            }
        }

    /** From the pick until it's answered, whichever way: what failed before isn't tried again meanwhile. */
    @Test
    fun aRestoreIsUnderWayUntilItsAnswered() =
        runTest(dispatcher) {
            open()
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            fake.restoreAnswers += STORAGE
            data.restore(files, dispatcher) { "picked".byteInputStream() }
            advanceUntilIdle()
            assertTrue(data.restoring.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertFalse(data.restoring.value)
            data.restore(files, dispatcher) { null }
            advanceUntilIdle()
            assertFalse(data.restoring.value)
        }

    /** The picker makes the file, empty, before the app has anything to put in it. */
    @Test
    fun whatCantBeMadeLeavesNoEmptyFile() =
        runTest(dispatcher) {
            open()
            for (goes in listOf(true, false)) {
                fake.backupAnswers += STORAGE
                val document = Kept(deletes = goes)
                data.saveBackup(files, writer, document)
                advanceUntilIdle()
                assertTrue(document.askedToGo)
                val said =
                    if (goes) {
                        DataMessage.NotMade(
                            Made.BACKUP,
                        )
                    } else {
                        DataMessage.NotSaved(Made.BACKUP, partLeft = true)
                    }
                assertEquals(said, shown().message)
            }
        }
}
