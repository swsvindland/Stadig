package dev.svindland.stadig.files

import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

/**
 * Where the files an app makes for the person lie, in its [cache], and when they go. They hold everything the person has in the app, so
 * none stays longer than it's needed.
 */
class AppFiles(
    private val cache: File,
) {
    /** What can be shared ([ShareFiles]), by whichever name it's to have there. A shared one can't go at once: it may be read a little later. */
    private val shared = File(cache, "share")
    private val takenIn = File(cache, "restore")

    /** For the backup, which Swift names. Made if it isn't there. */
    fun backupFolder(): File = File(shared, "backup").made()

    /** For the folder of CSV files, which Swift names. */
    fun exportFolder(): File = shared.made()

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
