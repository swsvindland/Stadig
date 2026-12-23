package dev.svindland.stadig.macro.catalog

import android.util.Log
import java.io.File
import java.io.IOException
import java.io.InputStream

/**
 * The catalog as a file SQLite can open: copied from the app's assets once for each install or update. An asset is packed in the
 * APK, and SQLite opens files only.
 *
 * [key] says which install the copy is of, so an update, whose catalog may be another, makes a new one in [folder] and the old
 * goes. [open] gives the asset.
 */
class CatalogFile(
    private val folder: File,
    private val key: String,
    private val open: () -> InputStream,
) {
    /** The file's path, copying it first if it isn't there; null when it couldn't be. Off the main thread. */
    fun path(): String? =
        synchronized(OneAtATime) {
            val file = File(folder, "$PREFIX$key$SUFFIX")
            try {
                if (!file.exists()) copyTo(file)
                file.path
            } catch (failure: IOException) {
                Log.e(TAG, "The USDA catalog couldn't be copied: no foods this launch", failure)
                null
            } finally {
                // No launch opens another install's copy again. After a full disk too: its room may be what the next try needs.
                deleteOthers(file)
            }
        }

    /** Copies beside [file] and moves the whole copy there, so a file by that name is never half of one. */
    private fun copyTo(file: File) {
        folder.mkdirs()
        val copy = File(folder, COPYING)
        try {
            copy.outputStream().use { to ->
                open().use { it.copyTo(to) }
                // On the disk before it has its name: a phone that dies now has a whole file by it, or none.
                to.fd.sync()
            }
            if (!copy.renameTo(file)) throw IOException("$copy couldn't be moved to $file")
        } finally {
            // Moved, there's nothing left to delete; cut off, half a copy would only take room.
            copy.delete()
        }
    }

    private fun deleteOthers(kept: File) {
        folder
            .listFiles { file -> file != kept && file.name.startsWith(PREFIX) && file.name.endsWith(SUFFIX) }
            ?.forEach { it.delete() }
    }

    /** Two of these for one folder would write one copy between them: the process makes one at a time. */
    private object OneAtATime

    private companion object {
        const val TAG = "CatalogFile"
        const val PREFIX = "usda-"
        const val SUFFIX = ".db"
        const val COPYING = "usda.db.tmp"
    }
}
