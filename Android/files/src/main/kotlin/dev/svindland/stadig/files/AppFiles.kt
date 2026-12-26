package dev.svindland.stadig.files

import android.content.Context
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

/**
 * Where the files an app makes for the person lie, in its [cache], and when they go. They hold everything the person has in the app, so
 * none stays longer than it's needed. [kept] is a folder of the app's that Android doesn't empty. What's here reads and writes, so it's
 * called on [io].
 */
class AppFiles(
    private val cache: File,
    private val kept: File,
    val io: CoroutineDispatcher = Dispatchers.IO,
) {
    constructor(context: Context) : this(context.cacheDir, context.noBackupFilesDir)

    /** What can be shared ([ShareFiles]), by whichever name it's to have there. A shared one can't go at once: it may be read a little later. */
    private val shared = File(cache, "share")
    private val takenIn = File(cache, "restore")

    /** For the backup, which Swift names. Made if it isn't there. */
    fun backupFolder(): File = File(shared, BACKUP).made()

    /** For the folder of CSV files, which Swift names. */
    fun exportFolder(): File = shared.made()

    /** The backups before [made] go: nobody is to send an older one, and each has all of the photos. */
    fun keepOnlyBackup(made: File) {
        File(shared, BACKUP).children().filter { it.name != made.name }.forEach { it.gone() }
    }

    /** As [keepOnlyBackup], for the folder of CSV files that was [made]. */
    fun keepOnlyExport(made: File) {
        shared.children().filter { it.name != BACKUP && it.name != made.name }.forEach { it.gone() }
    }

    /**
     * Noted for as long as something lies where the person said that isn't the whole of [what]. An app that's ended there can't delete it,
     * and it has the name of a good one: the next to run says so ([wasSaving]). The note is an empty file, since a full phone may have no
     * room for a word in it. It doesn't say where.
     */
    fun noteSaving(what: String) {
        try {
            val _ = note(what).createNewFile()
        } catch (_: IOException) {
            // What's being saved is no worse for it.
        }
    }

    /** Nothing's there but the whole of it, or the person has been told. */
    fun forgetSaving(what: String) {
        note(what).gone()
    }

    /** What was being saved when the app was ended. */
    fun wasSaving(): String? =
        kept
            .children()
            .firstOrNull { it.name.startsWith(NOTE) }
            ?.name
            ?.removePrefix(NOTE)

    private fun note(what: String) = File(kept, NOTE + what)

    /**
     * Copies what's being restored to where Swift can read it. Null for one that's over [limit] bytes, which no backup is, and then nothing
     * of it stays. The caller lets go of the copy ([letGo]) as soon as Swift has answered.
     */
    @Throws(IOException::class)
    fun takeIn(
        from: InputStream,
        limit: Long,
    ): File? {
        val copy = File(takenIn.made(), "picked")
        var whole = false
        try {
            whole = copy.outputStream().use { to -> from.copyUpTo(limit, to) }
        } finally {
            if (!whole) letGo(copy)
        }
        return copy.takeIf { whole }
    }

    /** One that won't go does with the next [clear] or [tidy]. */
    fun letGo(file: File) {
        file.gone()
    }

    /** After a restore or an erase what was made is of other records, and nobody is to save or send it any more. */
    fun clear() {
        shared.gone()
        takenIn.gone()
        partial().forEach { it.gone() }
    }

    /**
     * As the app starts: what was being taken in or was half made when it was ended, whatever its age, and what was made to be shared over
     * a day before [nowMillis].
     */
    fun tidy(nowMillis: Long) {
        takenIn.gone()
        partial().forEach { it.gone() }
        shared.children().filter { it.isDirectory }.forEach { folder ->
            // The backup's folder is always the same one, so it's by what's in it.
            folder.children().filter { it.isOver(nowMillis) }.forEach { it.gone() }
            if (folder.children().isEmpty()) folder.gone()
        }
    }

    /** Swift writes a file under this name and renames it once it's whole. */
    private fun partial() = cache.walkTopDown().filter { it.isFile && it.name.endsWith(".partial") }.toList()

    private fun File.isOver(nowMillis: Long) = nowMillis - lastModified() > A_DAY_MILLIS

    private fun File.children(): List<File> = listFiles().orEmpty().toList()

    private fun File.made(): File {
        val _ = mkdirs()
        return this
    }

    private fun File.gone() {
        val _ = deleteRecursively()
    }

    private companion object {
        const val BACKUP = "backup"
        const val NOTE = "saving."
        const val A_DAY_MILLIS = 24 * 60 * 60 * 1000L
    }
}

/** False, with no more read than that, when there's more than [limit]. */
private fun InputStream.copyUpTo(
    limit: Long,
    to: OutputStream,
): Boolean {
    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
    var copied = 0L
    while (true) {
        val read = read(buffer)
        if (read < 0) return true
        copied += read
        if (copied > limit) return false
        to.write(buffer, 0, read)
    }
}
