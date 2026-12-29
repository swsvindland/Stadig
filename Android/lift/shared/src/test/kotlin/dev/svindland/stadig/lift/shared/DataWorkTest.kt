package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.files.AppFiles
import dev.svindland.stadig.files.Contents
import dev.svindland.stadig.files.Document
import dev.svindland.stadig.files.DocumentWriter
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CancellationException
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
import kotlin.test.assertIs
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
    private val cache by lazy { folder.newFolder("cache") }
    private val files by lazy { AppFiles(cache, kept = folder.newFolder("kept"), dispatcher) }
    private val writer = DocumentWriter(dispatcher)

    /** As the picker makes it, and empty, unless it [had] something. */
    private class Kept(
        had: String = "",
        private val deletes: Boolean = true,
        private val loses: Int = 0,
        private val said: Long? = null,
        private val opens: () -> Unit = {},
        private val writes: () -> Unit = {},
        private val reads: () -> Unit = {},
    ) : Document {
        var bytes: ByteArray? = had.encodeToByteArray()

        override fun contents() = Contents(bytes?.size?.toLong(), isFile = true)

        override fun saidSize() = said

        override fun hasRoomFor(bytes: Long) = true

        override fun openToWrite(): OutputStream {
            opens()
            bytes = ByteArray(0)
            return object : ByteArrayOutputStream() {
                override fun write(
                    from: ByteArray,
                    start: Int,
                    count: Int,
                ) {
                    writes()
                    super.write(from, start, count)
                }

                override fun close() {
                    bytes = toByteArray().let { it.copyOf(it.size - loses) }
                }
            }
        }

        override fun openToRead(): InputStream? {
            reads()
            return bytes?.inputStream()
        }

        var askedToGo = false

        override fun delete() = deletes.also { askedToGo = true }
    }

    private class Unread(
        private val open: () -> InputStream?,
    ) : Document by Kept() {
        override fun openToRead() = open()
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

    private fun tables(
        vararg names: String,
        day: Int = 16,
    ) {
        val place = File(files.exportFolder(), "Stadig Lift Export 2026-12-$day").also { it.mkdirs() }
        val made = names.map { name -> CSVFileView(name, File(place, name).also { it.writeText(name) }.path) }
        fake.csvAnswers += BridgeResult.Ok(CSVMade(made))
    }

    private fun restored(refused: String? = null) {
        if (refused == null) world.revision += 1
        fake.restoreAnswers += BridgeResult.Ok(RestoreAnswer(refused, records = 3, world.status()))
    }

    private val cached get() =
        cache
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
            data.read(files)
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
                data.restore(files, Kept("picked"))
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
            data.restore(files, Unread { null })
            advanceUntilIdle()
            assertEquals(DataMessage.Restored(STORAGE), shown().message)
            data.restore(files, Unread { throw SecurityException() })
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
                data.restore(files, Kept("picked"))
                advanceUntilIdle()
                assertEquals(DataMessage.Restored(answer).takeUnless { opens }, shown().message)
                data.read(files)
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
            data.restore(files, Kept("picked"))
            advanceUntilIdle()
            assertTrue(data.restoring.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertFalse(data.restoring.value)
            data.restore(files, Unread { null })
            advanceUntilIdle()
            assertFalse(data.restoring.value)
        }

    /** While the file is still coming in, from a cloud say, a session can be started as before. Then it would be started over what comes. */
    @Test
    fun onlySwiftsPartOfARestoreReplacesWhatThereIs() =
        runTest(dispatcher) {
            open()
            var comingIn: Pair<Boolean, Boolean>? = null
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            fake.restoreAnswers += STORAGE
            data.restore(files, Kept("picked", reads = { comingIn = data.restoring.value to data.replacing.value }))
            advanceUntilIdle()
            assertEquals(true to false, comingIn)
            assertTrue(data.replacing.value)
            hold.complete(Unit)
            advanceUntilIdle()
            assertFalse(data.replacing.value)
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

    /** The person tapped last week's in Android's picker and said to replace it. There's nothing to replace it with. */
    @Test
    fun whatCantBeMadeLeavesAnOldOneAsItWas() =
        runTest(dispatcher) {
            open()
            fake.backupAnswers += STORAGE
            val document = Kept(had = "last week's")
            data.saveBackup(files, writer, document)
            advanceUntilIdle()
            assertFalse(document.askedToGo)
            assertEquals("last week's", document.bytes?.decodeToString())
            assertEquals(DataMessage.NotMade(Made.BACKUP), shown().message)
        }

    @Test
    fun anOldOneThatsLostIsSaid() =
        runTest(dispatcher) {
            open()
            backup()
            data.saveBackup(files, writer, Kept(had = "last week's", loses = 1))
            advanceUntilIdle()
            assertEquals(DataMessage.NotSaved(Made.BACKUP, partLeft = false, oldGone = true), shown().message)
        }

    /** Two pickers can be open, by two quick taps. The second makes a file too, and nothing is ever put in it. */
    @Test
    fun aSaveThatsDroppedLeavesNoEmptyFile() =
        runTest(dispatcher) {
            open()
            backup("all of it")
            val hold = CompletableDeferred<Unit>()
            fake.sheetHold = hold
            val first = Kept()
            data.saveBackup(files, writer, first)
            advanceUntilIdle()
            val empty = Kept()
            val old = Kept(had = "last week's")
            // The same again too, which has nothing in it yet.
            for (document in listOf(empty, old, first)) data.saveBackup(files, writer, document)
            hold.complete(Unit)
            advanceUntilIdle()
            assertEquals(listOf(false, true, false), listOf(first, empty, old).map { it.askedToGo })
            assertEquals("all of it", first.bytes?.decodeToString())
            assertEquals(DataMessage.Saved(Made.BACKUP), shown().message)
        }

    /** The app can be ended as it writes, and what's there then has a good backup's name. */
    @Test
    fun whatWasCutOffIsSaidNextTime() =
        runTest(dispatcher) {
            open()
            backup()
            var noted: String? = null
            val look = { noted = files.wasSaving() }
            data.saveBackup(files, writer, Kept(opens = look))
            advanceUntilIdle()
            assertEquals("BACKUP", noted)
            assertNull(files.wasSaving())
            tables("sets.csv")
            data.saveTables(files, writer) { Kept(opens = look) }
            advanceUntilIdle()
            assertEquals("TABLES", noted)
            assertNull(files.wasSaving())
            data.read(files)

            files.noteSaving("TABLES")
            repeat(2) {
                data.lookBack(files)
                advanceUntilIdle()
                assertEquals(DataMessage.CutOff(Made.TABLES), shown().message)
            }
            data.read(files)
            data.lookBack(files)
            advanceUntilIdle()
            assertNull(shown().message)
        }

    /** What's there can be whole: last week's, before the first byte, or the new one while it's read again. So nothing's said against it. */
    @Test
    fun whereverItWasCutOffTheFileMayBeWhole() =
        runTest(dispatcher) {
            open()
            backup("today's")
            // Nothing after it runs, as when Android ends the app.
            val ended = { throw CancellationException("The app was ended") }
            val documents =
                mapOf(
                    "last week's" to Kept("last week's", opens = ended),
                    "" to Kept("last week's", writes = ended),
                    "today's" to Kept("last week's", reads = ended),
                )
            for ((has, document) in documents) {
                data.saveBackup(files, writer, document)
                advanceUntilIdle()
                assertEquals(has, document.bytes?.decodeToString())
                assertNull(shown().message)
                data.lookBack(files)
                advanceUntilIdle()
                assertEquals(DataMessage.CutOff(Made.BACKUP), shown().message, "With $has")
                assertEquals("BACKUP", files.wasSaving())
                data.read(files)
                advanceUntilIdle()
                assertNull(files.wasSaving())
            }
        }

    /** Nobody has read of it yet, and the app can be ended with the words on the screen. */
    @Test
    fun aPartThatsLeftIsNotedUntilItsRead() =
        runTest(dispatcher) {
            open()
            backup()
            data.saveBackup(files, writer, Kept(deletes = false, loses = 1))
            advanceUntilIdle()
            assertEquals("BACKUP", files.wasSaving())
            data.read(files)
            advanceUntilIdle()
            assertNull(files.wasSaving())
            // One that couldn't be made is no part of anything.
            fake.backupAnswers += STORAGE
            world.moveOn()
            data.saveBackup(files, writer, Kept())
            advanceUntilIdle()
            assertNull(files.wasSaving())
            // With something else to say first, it's said the next time.
            files.noteSaving("BACKUP")
            data.lookBack(files)
            advanceUntilIdle()
            assertEquals(DataMessage.NotMade(Made.BACKUP), shown().message)
            data.read(files)
            data.lookBack(files)
            advanceUntilIdle()
            assertEquals(DataMessage.CutOff(Made.BACKUP), shown().message)
        }

    /** A backup and the CSV files can both have been cut off: each is said, and what becomes of one says nothing of the other. */
    @Test
    fun eachIsNotedForItself() =
        runTest(dispatcher) {
            open()
            backup()

            fun noted() = Made.entries.filter { File(folder.root, "kept/saving.$it").exists() }
            for (what in Made.entries) files.noteSaving(what.name)
            val said =
                Made.entries.map {
                    data.lookBack(files)
                    advanceUntilIdle()
                    val message = assertIs<DataMessage.CutOff>(shown().message)
                    data.read(files)
                    advanceUntilIdle()
                    assertFalse(message.what in noted())
                    message.what
                }
            assertEquals(Made.entries.toSet(), said.toSet())
            assertEquals(emptyList(), noted())
            for (what in Made.entries) files.noteSaving(what.name)
            data.saveBackup(files, writer, Kept())
            advanceUntilIdle()
            assertEquals(DataMessage.Saved(Made.BACKUP), shown().message)
            assertEquals(listOf(Made.TABLES), noted())
        }

    /** Each is of the records as they were, and has all the photos. */
    @Test
    fun aNewOneTakesTheOldOnesPlaceInTheCache() =
        runTest(dispatcher) {
            open()
            for (day in listOf(16, 17)) {
                backup(day = day)
                data.makeBackup(files)
                advanceUntilIdle()
            }
            assertEquals(listOf("Stadig Lift 2026-12-17.liftbackup"), cached)
            for ((day, name) in mapOf(16 to "sets.csv", 17 to "cardio.csv")) {
                tables(name, day = day)
                data.makeTables(files)
                advanceUntilIdle()
            }
            assertEquals(setOf("Stadig Lift 2026-12-17.liftbackup", "cardio.csv"), cached.toSet())
        }

    /** The one that's made is of the records as they are by then. The other isn't, and isn't offered beside it. */
    @Test
    fun oneThatsMadeAfterAnEditDoesntBringTheOtherBack() =
        runTest(dispatcher) {
            open()
            backup()
            data.makeBackup(files)
            advanceUntilIdle()
            world.moveOn()
            tables("sets.csv")
            data.makeTables(files)
            advanceUntilIdle()
            assertNull(shown().backup)
            assertEquals(1, shown().tables.size)
            world.moveOn()
            backup()
            data.makeBackup(files)
            advanceUntilIdle()
            assertNotNull(shown().backup)
            assertEquals(emptyList(), shown().tables)
        }

    @Test
    fun whatsTooBigIsNoBackup() =
        runTest(dispatcher) {
            open()
            data.restore(files, Kept("picked"), limit = 5)
            advanceUntilIdle()
            assertEquals(DataMessage.NoBackup, shown().message)
            assertEquals(emptyList(), fake.restoreCalls)
            assertEquals(emptyList(), cached)
            restored()
            data.restore(files, Kept("picked"), limit = 6)
            advanceUntilIdle()
            assertEquals(1, fake.restoreCalls.size)
        }

    /** A cloud that loses its connection ends the file there, and the person would take a good backup for a bad one. */
    @Test
    fun aFileThatCameInPartIsntCalledABadOne() =
        runTest(dispatcher) {
            open()

            suspend fun said(size: Long?): DataMessage? {
                data.restore(files, Kept("picked", said = size))
                advanceUntilIdle()
                return shown().message
            }
            val refusal = "This file isn't a Stadig backup."
            for ((size, isShort) in listOf(null to false, 5L to false, 6L to false, 7L to true)) {
                restored(refused = refusal)
                val refused = BridgeResult.Ok(RestoreAnswer(refusal, records = 3, world.status()))
                assertEquals(DataMessage.Restored(if (isShort) STORAGE else refused), said(size), "$size")
            }
            // A size that's wrong keeps no good one out.
            restored()
            val answer = said(7) as DataMessage.Restored
            assertNull((answer.result as BridgeResult.Ok).value.refused)
        }

    @Test
    fun aPhoneWithNoFilesAppIsSaid() =
        runTest(dispatcher) {
            open()
            data.hasNoFilesApp()
            assertEquals(DataMessage.NoFilesApp, shown().message)
        }
}
