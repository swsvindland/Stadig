package dev.svindland.stadig.files

import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Rule
import org.junit.rules.TemporaryFolder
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

    /** [keeps] is what stays of what's written to it, and [ends] what happens as it's closed. */
    private class Kept(
        private var there: ByteArray? = null,
        private val opens: Boolean = true,
        private val goes: () -> Boolean = { true },
        private val ends: () -> Unit = {},
        private val keeps: (ByteArray) -> ByteArray = { it },
    ) : Document {
        val bytes get() = there

        override fun openToWrite(): OutputStream? {
            if (!opens) return null
            return object : ByteArrayOutputStream() {
                override fun close() {
                    there = keeps(toByteArray())
                    ends()
                }
            }
        }

        override fun openToRead(): InputStream? = there?.inputStream()

        override fun delete(): Boolean = goes().also { if (it) there = null }
    }

    @Test
    fun whatIsSavedIsWhatWasMade() =
        runTest {
            val document = Kept()
            assertEquals(SaveResult.Saved, writer.save(made(), document))
            assertContentEquals(bytes, document.bytes)
        }

    @Test
    fun anEmptyFileIsSavedToo() =
        runTest {
            assertEquals(SaveResult.Saved, writer.save(folder.newFile("empty"), Kept()))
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
                )
            for (keeps in wrong) {
                val document = Kept(keeps = keeps)
                assertEquals(
                    SaveResult.NotSaved(partLeft = false),
                    writer.save(made("made${wrong.indexOf(keeps)}"), document),
                )
                assertEquals(null, document.bytes)
            }
        }

    @Test
    fun oneThatFailsAsItsClosedIsNotSaved() =
        runTest {
            for (failure in listOf(IOException("full"), IllegalStateException("gone"))) {
                val document = Kept(ends = { throw failure })
                assertEquals(SaveResult.NotSaved(partLeft = false), writer.save(made(failure.message!!), document))
            }
        }

    @Test
    fun oneThatWontOpenIsNotSaved() =
        runTest {
            assertEquals(SaveResult.NotSaved(partLeft = false), writer.save(made(), Kept(opens = false)))
        }

    /** What's there under the file's name isn't the file, and the person is told. */
    @Test
    fun aPartThatWontGoIsSaid() =
        runTest {
            val stays = Kept(goes = { false }, keeps = { it.copyOf(10) })
            assertEquals(SaveResult.NotSaved(partLeft = true), writer.save(made("one"), stays))
            val throws = Kept(goes = { throw UnsupportedOperationException() }, keeps = { it.copyOf(10) })
            assertEquals(SaveResult.NotSaved(partLeft = true), writer.save(made("two"), throws))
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

    @Test
    fun oneThatsThereIsLeftAloneWhenAllAreSaved() =
        runTest {
            var deleted = false
            val document = Kept(goes = { true.also { deleted = true } })
            assertTrue(writer.save(made(), document) is SaveResult.Saved)
            assertFalse(deleted)
        }
}
