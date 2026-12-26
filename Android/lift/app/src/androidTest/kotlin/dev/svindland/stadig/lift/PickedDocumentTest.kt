package dev.svindland.stadig.lift

import android.content.ContentProvider
import android.content.ContentResolver
import android.content.ContentValues
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.ParcelFileDescriptor
import android.os.ProxyFileDescriptorCallback
import android.os.storage.StorageManager
import android.system.ErrnoException
import android.system.OsConstants
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.files.Contents
import dev.svindland.stadig.files.Document
import dev.svindland.stadig.files.DocumentWriter
import dev.svindland.stadig.files.PickedDocument
import dev.svindland.stadig.files.SaveResult
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.io.FileNotFoundException
import java.io.RandomAccessFile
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

    /** Opens what's at [open] for each of the ways it's asked for, which are kept in [asked]. [row] is what it says of it, if anything. */
    private class Provider(
        private val delete: () -> Unit = {},
        private val row: () -> Cursor? = { null },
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
        ): Cursor? = row()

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

    private fun save(document: Document) =
        runBlocking { DocumentWriter().let { writer -> writer.save(made, writer.pick(document)) } }

    /** One row with [value] in its only column. */
    private fun row(value: Any) = MatrixCursor(arrayOf("one")).apply { addRow(arrayOf(value)) }

    /** Fails as a disk does that takes what's written, and gives it back from memory. */
    private inner class FailingDisk(
        private val errno: Int,
    ) : ProxyFileDescriptorCallback() {
        private var there = ByteArray(0)

        override fun onGetSize() = there.size.toLong()

        override fun onRead(
            offset: Long,
            size: Int,
            data: ByteArray,
        ): Int {
            val some = minOf(size, there.size - offset.toInt()).coerceAtLeast(0)
            there.copyInto(data, 0, offset.toInt(), offset.toInt() + some)
            return some
        }

        override fun onWrite(
            offset: Long,
            size: Int,
            data: ByteArray,
        ): Int {
            there = there.copyOf(maxOf(there.size, offset.toInt() + size))
            data.copyInto(there, offset.toInt(), 0, size)
            return size
        }

        override fun onFsync() = throw ErrnoException("fsync", errno)

        override fun onRelease() {}
    }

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
            assertEquals(listOf("wt", "rwt", "r"), provider.asked.dropWhile { it == "r" })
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
            var isWritten = false
            val there = File(folder, "there").also { it.writeBytes(ByteArray(0)) }
            val provider =
                Provider(
                    delete = {
                        isAsked = true
                        if (deleted != null) throw deleted
                    },
                ) { mode ->
                    if (isAsked) throw asked
                    if (mode != "r") {
                        isWritten = true
                    } else if (isWritten) {
                        there.writeBytes(ByteArray(3))
                    }
                    open(there, mode)
                }
            return save(document(provider))
        }
        val refused = SecurityException()
        val full = IllegalStateException("The disk is full")
        assertEquals("deleted", SaveResult.NotSaved(partLeft = false), saved(refused))
        assertEquals("deleted, and failed", SaveResult.NotSaved(partLeft = false), saved(refused, full))
        assertEquals("never deleted", SaveResult.NotSaved(partLeft = true), saved(refused, refused))
        val cannot = UnsupportedOperationException()
        assertEquals("can't delete", SaveResult.NotSaved(partLeft = true), saved(refused, cannot))
        assertEquals("no answer", SaveResult.NotSaved(partLeft = true), saved(full))
    }

    /** An app says "not found" for anything that went wrong, offline too: it's the only failure it has a word for. */
    @Test
    fun oneItsAppStillHasIsThere() {
        fun saved(row: () -> Cursor?): SaveResult {
            var isAsked = false
            val there = File(folder, "there").also { it.writeBytes(ByteArray(0)) }
            val delete = {
                isAsked = true
                error("Offline")
            }
            val provider =
                Provider(delete, row) { mode ->
                    if (isAsked) throw FileNotFoundException()
                    if (mode == "r" && there.length() > 0) there.writeBytes(ByteArray(3))
                    open(there, mode)
                }
            return save(document(provider))
        }
        assertEquals(SaveResult.NotSaved(partLeft = true), saved { row("one") })
        assertEquals(SaveResult.NotSaved(partLeft = true), saved { error("Offline") })
        assertEquals(SaveResult.NotSaved(partLeft = false), saved { MatrixCursor(arrayOf("one")) })
        assertEquals(SaveResult.NotSaved(partLeft = false), saved { null })
    }

    @Test
    fun whatItHasIsLookedAt() {
        val there = File(folder, "there")

        fun had(
            row: Cursor? = null,
            open: (String) -> ParcelFileDescriptor = { open(there, it) },
        ) = document(Provider(row = { row }, open = open)).contents()
        assertEquals("not there", Contents.UNKNOWN, had())
        there.writeBytes(ByteArray(0))
        assertEquals(Contents(bytes = 0, isFile = true), had())
        there.writeBytes(ByteArray(3))
        assertEquals("the file knows best", Contents(bytes = 3, isFile = true), had(row(0L)))
        assertEquals("shut", Contents(bytes = 5, isFile = false), had(row(5L)) { throw SecurityException() })
        // A cloud's. That it's empty is only its app's word.
        val pipe = { _: String -> ParcelFileDescriptor.createPipe().also { it[1].close() }[0] }
        assertEquals("a pipe", Contents(bytes = 0, isFile = false), had(row(0L), pipe))
    }

    /** Refused as it's opened, last week's is still last week's. */
    @Test
    fun anOldOneThatWontOpenStays() {
        val there = File(folder, "there").also { it.writeText("last week's") }
        val provider =
            Provider(delete = { there.delete() }) { mode ->
                if (mode != "r") throw SecurityException()
                open(there, mode)
            }
        assertEquals(SaveResult.NotSaved(partLeft = false), save(document(provider)))
        assertEquals("last week's", there.readText())
    }

    /** What the old one takes up is there for the new one. */
    @Test
    fun roomIsAskedOfTheDisk() {
        val there = File(folder, "there").also { it.writeBytes(ByteArray(3)) }
        val document = document(Provider { open(there, it) })
        assertTrue(document.hasRoomFor(bytes.size.toLong()))
        assertFalse(document.hasRoomFor(MORE_THAN_A_PHONE_HAS))
        RandomAccessFile(there, "rw").use { it.setLength(MORE_THAN_A_PHONE_HAS) }
        assertTrue(document.hasRoomFor(MORE_THAN_A_PHONE_HAS))
        // Nobody can tell of a cloud, and it may well have it.
        val cloud = Provider { ParcelFileDescriptor.createPipe().also { it[1].close() }[0] }
        assertTrue(document(cloud).hasRoomFor(MORE_THAN_A_PHONE_HAS))
        assertTrue(document(Provider { throw FileNotFoundException() }).hasRoomFor(MORE_THAN_A_PHONE_HAS))
    }

    /** What's read back can come from memory, all of it, and be gone when the phone's turned off. */
    @Test
    fun aDiskThatRefusesTheFlushIsntSaved() {
        val thread = HandlerThread("disk").also { it.start() }
        val storage = checkNotNull(context.getSystemService(StorageManager::class.java))
        try {
            for ((errno, saved) in listOf(OsConstants.EINVAL to true, OsConstants.EIO to false)) {
                val disk = FailingDisk(errno)
                val provider =
                    Provider { mode ->
                        val way = ParcelFileDescriptor.parseMode(mode) and ParcelFileDescriptor.MODE_READ_WRITE
                        storage.openProxyFileDescriptor(way, disk, Handler(thread.looper))
                    }
                assertEquals("$errno", saved, save(document(provider)) == SaveResult.Saved)
            }
        } finally {
            val _ = thread.quitSafely()
        }
    }

    private companion object {
        const val MORE_THAN_A_PHONE_HAS = 1L shl 40
        val ADDRESS: Uri = Uri.parse("content://documents.test/one")
    }
}
