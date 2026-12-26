package dev.svindland.stadig.files

import android.content.ContentResolver
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

/** What a document had when the app got it. */
data class Contents(
    /** Null when nobody can say. */
    val bytes: Long?,
    /** Whether the file itself told. What an app says of a document of its own can be old, or nothing for not knowing. */
    val isFile: Boolean,
) {
    /** By the file's own word, and nobody else's. */
    val isEmpty get() = isFile && bytes == 0L

    companion object {
        val UNKNOWN = Contents(bytes = null, isFile = false)
    }
}

/** A document of another app's that the person picked. Any of it can fail in any way, since it's that app's code that runs. */
interface Document {
    fun contents(): Contents

    /** How many bytes it has by its app's word, which can be wrong. Null when it doesn't say. */
    fun saidSize(): Long?

    /** Whether [bytes] fit where it lies once what it has is gone. Also when that can't be told, as of a cloud's. */
    fun hasRoomFor(bytes: Long): Boolean

    /**
     * From its start, with nothing after what's written: what it had is gone. Closing it has all of it where it stays, as far as that can
     * be asked for.
     */
    fun openToWrite(): OutputStream?

    fun openToRead(): InputStream?

    /** False when it's still there, or may be. */
    fun delete(): Boolean
}

/** The document at [uri], as `CreateDocument` and `OpenDocument` answer one. */
class PickedDocument(
    private val resolver: ContentResolver,
    private val uri: Uri,
) : Document {
    override fun contents(): Contents {
        // A pipe has no size of its own.
        val size = asked { resolver.openFileDescriptor(uri, "r")?.use { it.statSize } } ?: -1L
        return if (size >= 0) Contents(size, isFile = true) else Contents(saidSize(), isFile = false)
    }

    override fun saidSize(): Long? =
        asked {
            resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { row ->
                if (row.moveToFirst() && !row.isNull(0)) row.getLong(0) else null
            }
        }

    override fun hasRoomFor(bytes: Long): Boolean =
        asked {
            resolver.openFileDescriptor(uri, "r")?.use { file ->
                val old = Os.fstat(file.fileDescriptor)
                val disk = Os.fstatvfs(file.fileDescriptor)
                // A file that its app makes up as it's read has no disk to ask.
                if (!OsConstants.S_ISREG(old.st_mode) || disk.f_blocks == 0L) return@use null
                val blocks = { size: Long -> (size + disk.f_frsize - 1) / disk.f_frsize }
                blocks(bytes) <= disk.f_bavail + blocks(old.st_size)
            }
        } ?: true

    override fun openToWrite(): OutputStream? {
        val opened =
            try {
                resolver.openFileDescriptor(uri, "wt")
            } catch (_: FileNotFoundException) {
                null
            } catch (_: IllegalArgumentException) {
                null
            } catch (_: UnsupportedOperationException) {
                null
            }
        // Some providers take only one of the two ways of saying that what was there goes.
        return (opened ?: resolver.openFileDescriptor(uri, "rwt"))?.let(::Synced)
    }

    override fun openToRead(): InputStream? = resolver.openInputStream(uri)

    /**
     * By a look afterwards, whatever it was answered: an app that doesn't know what it was asked says nothing and deletes nothing, and one
     * on a full phone deletes it and fails after that.
     */
    override fun delete(): Boolean =
        isGone(
            try {
                if (DocumentsContract.deleteDocument(resolver, uri)) Deletion.DONE else Deletion.FAILED
            } catch (_: SecurityException) {
                Deletion.REFUSED
            } catch (_: UnsupportedOperationException) {
                Deletion.REFUSED
            } catch (_: FileNotFoundException) {
                Deletion.FAILED
            } catch (_: RuntimeException) {
                Deletion.FAILED
            },
        )

    /** What its app made of being asked to delete it. */
    private enum class Deletion { DONE, FAILED, REFUSED }

    /**
     * What can't be asked for may still be there. But the permission to a document goes with it, so one that this app was allowed to delete
     * and is refused now is gone, whatever failed after that: that's how Android's own Downloads leaves it on a full phone.
     */
    private fun isGone(after: Deletion): Boolean =
        try {
            resolver.openFileDescriptor(uri, "r")?.close()
            false
        } catch (_: FileNotFoundException) {
            // Said for anything that went wrong too, by an app that's offline, say.
            after == Deletion.DONE || !isListed()
        } catch (_: SecurityException) {
            after != Deletion.REFUSED
        } catch (_: IOException) {
            false
        } catch (_: RuntimeException) {
            false
        }

    /** Whether its app still has it among its documents, as far as it says. */
    private fun isListed(): Boolean =
        try {
            val id = arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            resolver.query(uri, id, null, null, null)?.use { it.count > 0 } ?: false
        } catch (_: RuntimeException) {
            true
        }
}

/** Null for one that can't be asked, or that fails. */
private inline fun <Answer> asked(question: () -> Answer?): Answer? =
    try {
        question()
    } catch (_: IOException) {
        null
    } catch (_: ErrnoException) {
        null
    } catch (_: RuntimeException) {
        null
    }

/** A folder the person picked (`OpenDocumentTree`), for as long as the app runs: no lasting permission is taken for it. */
class PickedFolder(
    private val resolver: ContentResolver,
    private val tree: Uri,
) {
    /** A new one: the folder's app is to leave another by that name as it is, and give this one a number. Not every app does. */
    fun create(
        name: String,
        type: String,
    ): Document? {
        val folder = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        return DocumentsContract.createDocument(resolver, folder, type, name)?.let { PickedDocument(resolver, it) }
    }
}

/** On the disk before it's closed, where it's a real file. A cloud's is a pipe, which can't be asked. */
private class Synced(
    private val file: ParcelFileDescriptor,
) : ParcelFileDescriptor.AutoCloseOutputStream(file) {
    private var closed = false

    @Throws(IOException::class)
    override fun close() {
        if (closed) return
        closed = true
        try {
            Os.fsync(file.fileDescriptor)
        } catch (failure: ErrnoException) {
            // That's what a pipe says, and what arrived there is read again all the same. A disk that has refused it can still have it read
            // back, from memory, and lose it.
            if (failure.errno != OsConstants.EINVAL) throw IOException("It isn't on the disk", failure)
        } finally {
            super.close()
        }
    }
}
