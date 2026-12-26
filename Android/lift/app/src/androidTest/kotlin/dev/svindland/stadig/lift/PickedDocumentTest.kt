package dev.svindland.stadig.lift

import android.content.ContentProvider
import android.content.ContentResolver
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.files.Document
import dev.svindland.stadig.files.DocumentWriter
import dev.svindland.stadig.files.PickedDocument
import dev.svindland.stadig.files.SaveResult
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.io.FileNotFoundException
import java.util.UUID
import kotlin.concurrent.thread

/** Documents as another app may hand them over: real files and pipes, behind a provider that says what it takes. */
class PickedDocumentTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val folder = File(context.cacheDir, "documents-test-${UUID.randomUUID()}").also { check(it.mkdirs()) }
    private val bytes = ByteArray(200_000) { (it % 251).toByte() }
    private val made = File(folder, "made").also { it.writeBytes(bytes) }

    @After
    fun tidy() {
        folder.deleteRecursively()
    }

    /** Opens what's at [open] for each of the ways it's asked for, which are kept in [asked]. */
    private class Provider(
        private val delete: () -> Unit = {},
        private val open: (mode: String) -> ParcelFileDescriptor,
    ) : ContentProvider() {
        val asked = mutableListOf<String>()

        override fun openFile(
            uri: Uri,
            mode: String,
        ): ParcelFileDescriptor {
            asked += mode
            return open(mode)
        }

        /** Only to be deleted. */
        override fun call(
            method: String,
            arg: String?,
            extras: Bundle?,
        ): Bundle? = null.also { delete() }

        override fun onCreate() = true

        override fun getType(uri: Uri): String? = null

        override fun query(
            uri: Uri,
            projection: Array<String>?,
            selection: String?,
            selectionArgs: Array<String>?,
            sortOrder: String?,
        ): Cursor? = null

        override fun insert(
            uri: Uri,
            values: ContentValues?,
        ): Uri? = null

        override fun delete(
            uri: Uri,
            selection: String?,
            selectionArgs: Array<String>?,
        ) = 0

        override fun update(
            uri: Uri,
            values: ContentValues?,
            selection: String?,
            selectionArgs: Array<String>?,
        ) = 0
    }

    private fun document(provider: Provider) = PickedDocument(ContentResolver.wrap(provider), ADDRESS)

    private fun open(
        file: File,
        mode: String,
    ) = ParcelFileDescriptor.open(file, ParcelFileDescriptor.parseMode(mode))

    private fun save(document: Document) = runBlocking { DocumentWriter().save(made, document) }

    @Test
    fun aLongerOldFileIsCutShort() {
        val there = File(folder, "there").also { it.writeBytes(ByteArray(bytes.size + 50_000) { 7 }) }
        assertEquals(SaveResult.Saved, save(document(Provider { open(there, it) })))
        assertArrayEquals(bytes, there.readBytes())
    }

    /** Some take only one of the two ways of saying that what was there goes. */
    @Test
    fun aProviderThatRefusesOneWayIsAskedTheOther() {
        val there = File(folder, "there").also { it.writeBytes(ByteArray(bytes.size + 50_000) { 7 }) }
        for (refusal in listOf(FileNotFoundException(), IllegalArgumentException(), UnsupportedOperationException())) {
            val provider = Provider { mode -> if (mode == "wt") throw refusal else open(there, mode) }
            assertEquals(SaveResult.Saved, save(document(provider)))
            assertEquals(listOf("wt", "rwt", "r"), provider.asked)
        }
        assertArrayEquals(bytes, there.readBytes())
    }

    /** A cloud's folder hands over a pipe, which has no disk to be put on. */
    @Test
    fun aPipeThatCantBeFlushedIsFine() {
        val there = File(folder, "there")
        var arriving: Thread? = null
        val provider =
            Provider { mode ->
                if (mode == "r") {
                    checkNotNull(arriving).join()
                    open(there, mode)
                } else {
                    val (read, write) = ParcelFileDescriptor.createPipe()
                    arriving =
                        thread {
                            ParcelFileDescriptor.AutoCloseInputStream(read).use { from ->
                                there.outputStream().use(from::copyTo)
                            }
                        }
                    write
                }
            }
        assertEquals(SaveResult.Saved, save(document(provider)))
        assertArrayEquals(bytes, there.readBytes())
    }

    /** Asked to delete it, this one does nothing and says nothing. What's left of it is looked for, and said. */
    @Test
    fun oneThatLosesTheEndIsNotSaved() {
        val there = File(folder, "there")
        val provider =
            Provider { mode ->
                if (mode == "r") there.writeBytes(there.readBytes().copyOf(bytes.size - 1))
                open(there, mode)
            }
        assertEquals(SaveResult.NotSaved(partLeft = true), save(document(provider)))
    }

    /** On a full phone the file goes, and then its app can't write that down. Nobody is to look for what isn't there. */
    @Test
    fun oneThatFailsOnceItsDeletedIsGone() {
        val there = File(folder, "there")
        val provider =
            Provider(delete = { check(!there.delete()) { "The disk is full" } }) { mode ->
                if (mode == "r" && there.exists()) there.writeBytes(ByteArray(3))
                open(there, mode)
            }
        assertEquals(SaveResult.NotSaved(partLeft = false), save(document(provider)))
    }

    /**
     * The permission goes with the document, so being refused after the deletion means it's gone, also when that failed at the end, as
     * Android's own Downloads does on a full phone. Being refused the deletion doesn't, nor does anything else that isn't an answer.
     */
    @Test
    fun oneThatCantBeAskedForMayStillBeThere() {
        fun saved(
            asked: RuntimeException,
            deleted: RuntimeException? = null,
        ): SaveResult {
            var isAsked = false
            val there = File(folder, "there")
            val provider =
                Provider(
                    delete = {
                        isAsked = true
                        if (deleted != null) throw deleted
                    },
                ) { mode ->
                    if (isAsked) throw asked
                    if (mode == "r") there.writeBytes(ByteArray(3))
                    open(there, mode)
                }
            return save(document(provider))
        }
        val refused = SecurityException()
        val full = IllegalStateException("The disk is full")
        assertEquals("deleted", SaveResult.NotSaved(partLeft = false), saved(refused))
        assertEquals("deleted, and failed", SaveResult.NotSaved(partLeft = false), saved(refused, full))
        assertEquals("never deleted", SaveResult.NotSaved(partLeft = true), saved(refused, refused))
        assertEquals("no answer", SaveResult.NotSaved(partLeft = true), saved(full))
    }

    private companion object {
        val ADDRESS: Uri = Uri.parse("content://documents.test/one")
    }
}
