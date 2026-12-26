package dev.svindland.stadig.files

import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Rule
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Saving over documents that lose bytes, refuse and throw, as another app's can. */
class DocumentWriterTest {
    @get:Rule
    val folder = TemporaryFolder()

    private val bytes = ByteArray(70_000) { (it % 251).toByte() }

    private fun made(name: String = "made"): File = folder.newFile(name).also { it.writeBytes(bytes) }

    private val TestScope.writer get() = DocumentWriter(StandardTestDispatcher(testScheduler))

    /** As it's picked: made by the picker, and empty, when nothing is said. */
    private suspend fun TestScope.save(
        file: File,
        to: Document,
    ) = writer.save(file, writer.pick(to))

    /** [keeps] is what stays of what's written to it, and [ends] what happens as it's closed. */
    private class Kept(
        private var there: ByteArray? = ByteArray(0),
        private val looks: (ByteArray?) -> Contents = { Contents(it?.size?.toLong(), isFile = true) },
        private val hasRoom: Boolean = true,
        private val opens: Boolean = true,
        private val pieces: Int = Int.MAX_VALUE,
        private val goes: () -> Boolean = { true },
        private val ends: () -> Unit = {},
        private val keeps: (ByteArray) -> ByteArray = { it },
    ) : Document {
        val bytes get() = there
        val did = mutableListOf<String>()

        override fun contents(): Contents = looks(there)

        override fun saidSize(): Long? = null

        override fun hasRoomFor(bytes: Long) = hasRoom

        override fun openToWrite(): OutputStream? {
            did += "open"
            if (!opens) return null
            there = ByteArray(0)
            return object : ByteArrayOutputStream() {
                override fun close() {
                    there = keeps(toByteArray())
                    ends()
                }
            }
        }

        override fun openToRead(): InputStream? =
            there?.let { bytes ->
                object : ByteArrayInputStream(bytes) {
                    override fun read(
                        into: ByteArray,
                        from: Int,
                        most: Int,
                    ) = super.read(into, from, minOf(most, pieces))
                }
            }

        override fun delete(): Boolean {
            did += "delete"
            return goes().also { if (it) there = null }
        }
    }

    @Test
    fun whatIsSavedIsWhatWasMade() =
        runTest {
            val document = Kept()
            assertEquals(SaveResult.Saved, save(made(), document))
            assertContentEquals(bytes, document.bytes)
        }

    /** Another app hands it over in pieces of its own, and one can end where a piece of ours does. */
    @Test
    fun howItComesBackDoesntMatter() =
        runTest {
            assertEquals(SaveResult.Saved, save(made(), Kept(pieces = 1_000)))
            val whole = folder.newFile("whole").also { it.writeBytes(bytes.copyOf(64 * 1024)) }
            assertEquals(SaveResult.Saved, save(whole, Kept()))
            assertEquals(SaveResult.NotSaved(partLeft = false), save(whole, Kept(keeps = { it + 0 })))
        }

    /** In Android's picker a tap on last week's backup gives that one, once the person has said that it's to be replaced. */
    @Test
    fun onlyWhatWasEmptyIsDeletedUnwritten() =
        runTest {
            val old = byteArrayOf(1, 2, 3)

            suspend fun left(document: Kept) = document.also { assertTrue(writer.letGo(writer.pick(it))) }.bytes
            assertEquals(null, left(Kept()))
            assertContentEquals(old, left(Kept(old)))
            // Nor what nobody can tell of: an app can say that one is empty for not knowing.
            assertContentEquals(old, left(Kept(old, looks = { Contents.UNKNOWN })))
            assertContentEquals(old, left(Kept(old, looks = { throw SecurityException() })))
            assertContentEquals(old, left(Kept(old, looks = { Contents(bytes = 0, isFile = false) })))
            assertFalse(writer.letGo(writer.pick(Kept(goes = { false }))))
        }

    /** Another app can put something in it between the pick and the save, and then it's what that one saved. */
    @Test
    fun whatWasFilledMeanwhileIsLeftAlone() =
        runTest {
            val answers =
                listOf<() -> Contents>(
                    { Contents(bytes = 9, isFile = true) },
                    { Contents.UNKNOWN },
                    { throw IOException("gone") },
                )
            for ((index, now) in answers.withIndex()) {
                fun filled(opens: Boolean): Kept {
                    var looks = 0
                    return Kept(looks = { if (looks++ == 0) Contents(0, isFile = true) else now() }, opens = opens)
                }
                val unmade = filled(opens = true)
                assertTrue(writer.letGo(writer.pick(unmade)))
                assertEquals(emptyList(), unmade.did.toList())
                val shut = filled(opens = false)
                assertEquals(SaveResult.NotSaved(partLeft = false), save(made("made$index"), shut))
                assertEquals(listOf("open"), shut.did.toList())
            }
        }

    /** It was the person's as it was picked, and nothing that the app has done since made it the app's. */
    @Test
    fun whatWasEmptiedMeanwhileIsLeftAlone() =
        runTest {
            fun emptied(opens: Boolean): Kept {
                var looks = 0
                return Kept(looks = { Contents(if (looks++ == 0) 9 else 0, isFile = true) }, opens = opens)
            }
            val unmade = emptied(opens = true)
            assertTrue(writer.letGo(writer.pick(unmade)))
            assertEquals(emptyList(), unmade.did.toList())
            val shut = emptied(opens = false)
            assertEquals(SaveResult.NotSaved(partLeft = false), save(made(), shut))
            assertEquals(listOf("open"), shut.did.toList())
        }

    /** What was there can't be put back, so it isn't emptied for nothing. */
    @Test
    fun anOldFileStaysUntilTheNewOneCanTakeItsPlace() =
        runTest {
            val old = byteArrayOf(1, 2, 3)
            val lost = made("lost").also { assertTrue(it.delete()) }
            val shut = Kept(old, opens = false)
            assertEquals(SaveResult.NotSaved(partLeft = false), save(made("one"), shut))
            val full = Kept(old, hasRoom = false)
            assertEquals(SaveResult.NotSaved(partLeft = false), save(made("two"), full))
            val unmade = Kept(old)
            assertEquals(SaveResult.NotSaved(partLeft = false), save(lost, unmade))
            for (document in listOf(shut, full, unmade)) assertContentEquals(old, document.bytes)
            assertEquals(
                listOf(listOf("open"), emptyList(), emptyList()),
                listOf(shut, full, unmade).map { it.did.toList() },
            )
            assertEquals(SaveResult.Saved, save(made("three"), Kept(old)))
        }

    /** The person had something there, and has nothing now. */
    @Test
    fun anOldFileThatsLostIsSaid() =
        runTest {
            val old = byteArrayOf(1, 2, 3)
            val gone = Kept(old, keeps = { it.copyOf(10) })
            assertEquals(SaveResult.NotSaved(partLeft = false, oldGone = true), save(made("one"), gone))
            val stays = Kept(old, goes = { false }, keeps = { it.copyOf(10) })
            assertEquals(SaveResult.NotSaved(partLeft = true), save(made("two"), stays))
        }

    /** The app can be ended at any time, and what's noted by then has to be so. */
    @Test
    fun whatsNotWholeIsToldOfBeforeItsThere() =
        runTest {
            suspend fun done(document: Kept): List<String> {
                val begins = { document.did += "begins" }
                val _ = writer.save(made(document.hashCode().toString()), writer.pick(document, begins), begins)
                return document.did
            }
            // The empty file is there already, by a backup's name.
            assertEquals(listOf("begins", "begins", "open"), done(Kept()))
            assertEquals(listOf("begins", "open"), done(Kept(byteArrayOf(1))))
            assertEquals(emptyList(), done(Kept(byteArrayOf(1), hasRoom = false)))
            var told = false
            val _ = writer.saveAll(listOf(made("table")), begins = { told = true }) { Kept().also { assertTrue(told) } }
        }

    @Test
    fun anEmptyFileIsSavedToo() =
        runTest {
            assertEquals(SaveResult.Saved, save(folder.newFile("empty"), Kept()))
        }

    /** Each says nothing of it as it's written, and is found out as it's read again. */
    @Test
    fun aDocumentThatIsntWhatWasMadeIsNotSaved() =
        runTest {
            val wrong =
                listOf<(ByteArray) -> ByteArray>(
                    { it.copyOf(it.size - 1) },
                    { it + 0 },
                    { ByteArray(0) },
                    { all -> all.copyOf().also { it[it.size / 2] = (it[it.size / 2] + 1).toByte() } },
                    { all -> all.copyOf().also { it[it.size - 1] = (it[it.size - 1] + 1).toByte() } },
                )
            for (keeps in wrong) {
                val document = Kept(keeps = keeps)
                assertEquals(
                    SaveResult.NotSaved(partLeft = false),
                    save(made("made${wrong.indexOf(keeps)}"), document),
                )
                assertEquals(null, document.bytes)
            }
        }

    @Test
    fun oneThatFailsAsItsClosedIsNotSaved() =
        runTest {
            for (failure in listOf(IOException("full"), IllegalStateException("gone"))) {
                val document = Kept(ends = { throw failure })
                assertEquals(SaveResult.NotSaved(partLeft = false), save(made(failure.message!!), document))
            }
        }

    @Test
    fun oneThatWontOpenIsNotSaved() =
        runTest {
            assertEquals(SaveResult.NotSaved(partLeft = false), save(made(), Kept(opens = false)))
        }

    /** What's there under the file's name isn't the file, and the person is told. */
    @Test
    fun aPartThatWontGoIsSaid() =
        runTest {
            val stays = Kept(goes = { false }, keeps = { it.copyOf(10) })
            assertEquals(SaveResult.NotSaved(partLeft = true), save(made("one"), stays))
            val throws = Kept(goes = { throw UnsupportedOperationException() }, keeps = { it.copyOf(10) })
            assertEquals(SaveResult.NotSaved(partLeft = true), save(made("two"), throws))
        }

    /** Some of the files would be taken for all of them. */
    @Test
    fun oneThatFailsTakesTheOthersWithIt() =
        runTest {
            val files = listOf(made("a"), made("b"), made("c"))
            val documents = listOf(Kept(goes = { false }), Kept(), Kept(keeps = { ByteArray(3) }))
            val result = writer.saveAll(files) { documents[files.indexOf(it)] }
            assertEquals(SaveResult.NotSaved(partLeft = true), result)
            assertEquals(null, documents[1].bytes)
            assertEquals(null, documents[2].bytes)
        }

    @Test
    fun aFolderThatTakesNoMoreIsNotSaved() =
        runTest {
            val first = Kept()
            var asked = 0
            val result = writer.saveAll(listOf(made("a"), made("b"), made("c"))) { first.takeIf { asked++ == 0 } }
            assertEquals(SaveResult.NotSaved(partLeft = false), result)
            assertEquals(2, asked)
            assertEquals(null, first.bytes)
        }

    /** Android asks a folder for a new file, and an app may give one that's there. */
    @Test
    fun anOldOneThatAFolderGivesIsLeftAlone() =
        runTest {
            val old = byteArrayOf(1, 2, 3)
            val files = listOf(made("a"), made("b"))
            for (looks in listOf<(ByteArray?) -> Contents>({ Contents(3, isFile = true) }, { Contents.UNKNOWN })) {
                val documents = listOf(Kept(), Kept(old, looks, opens = false))
                val result = writer.saveAll(files) { documents[files.indexOf(it)] }
                assertEquals(SaveResult.NotSaved(partLeft = false), result)
                assertEquals(null, documents[0].bytes)
                assertContentEquals(old, documents[1].bytes)
            }
            val full = Kept(old, hasRoom = false)
            assertEquals(SaveResult.NotSaved(partLeft = false), writer.saveAll(files.take(1)) { full })
            assertEquals(emptyList(), full.did.toList())
            assertContentEquals(old, full.bytes)
            // Once it's been written over, what's in it is no more than a part of what was to be saved.
            val written = Kept(old, { Contents.UNKNOWN }, keeps = { it.copyOf(10) })
            assertEquals(SaveResult.NotSaved(partLeft = false), writer.saveAll(files.take(1)) { written })
            assertEquals(null, written.bytes)
        }

    @Test
    fun oneThatsThereIsLeftAloneWhenAllAreSaved() =
        runTest {
            var deleted = false
            val document = Kept(goes = { true.also { deleted = true } })
            assertTrue(save(made(), document) is SaveResult.Saved)
            assertFalse(deleted)
        }
}
