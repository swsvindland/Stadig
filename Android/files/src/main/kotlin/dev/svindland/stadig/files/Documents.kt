package dev.svindland.stadig.files

import android.content.ContentResolver
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.io.SyncFailedException

/** A document of another app's that the person picked. Any of it can fail in any way, since it's that app's code that runs. */
interface Document {
    /** From its start, with nothing after what's written. Closing it has all of it where it stays, as far as that can be asked for. */
    fun openToWrite(): OutputStream?

    fun openToRead(): InputStream?

    /** False when it's still there. */
    fun delete(): Boolean
}

/** The document at [uri], as `CreateDocument` and `OpenDocument` answer one. */
class PickedDocument(
    private val resolver: ContentResolver,
    private val uri: Uri,
) : Document {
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
    override fun delete(): Boolean {
        val wasAllowed =
            try {
                val _ = DocumentsContract.deleteDocument(resolver, uri)
                true
            } catch (_: SecurityException) {
                false
            } catch (_: FileNotFoundException) {
                true
            } catch (_: RuntimeException) {
                true
            }
        return isGone(wasAllowed)
    }

    /**
     * What can't be asked for may still be there. But the permission to a document goes with it, so one that this app [wasAllowed] to delete
     * and is refused now is gone, whatever failed after that: that's how Android's own Downloads leaves it on a full phone.
     */
    private fun isGone(wasAllowed: Boolean): Boolean =
        try {
            resolver.openFileDescriptor(uri, "r")?.close()
            false
        } catch (_: FileNotFoundException) {
            true
        } catch (_: SecurityException) {
            wasAllowed
        } catch (_: IOException) {
            false
        } catch (_: RuntimeException) {
            false
        }
}

/** A folder the person picked (`OpenDocumentTree`), for as long as the app runs: no lasting permission is taken for it. */
class PickedFolder(
    private val resolver: ContentResolver,
    private val tree: Uri,
) {
    /** Another by that name stays as it is, and the new one is given a number by the folder's app. */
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
            file.fileDescriptor.sync()
        } catch (_: SyncFailedException) {
            // A pipe. What arrived is read again afterwards all the same.
        } finally {
            super.close()
        }
    }
}
