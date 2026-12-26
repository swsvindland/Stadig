package dev.svindland.stadig.files

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException
import java.io.InputStream

/** What became of a file that was to be saved where the person said. */
sealed interface SaveResult {
    /** It's there, and reads as it was made. */
    data object Saved : SaveResult

    /**
     * It isn't. [partLeft]: something of it still is, and isn't to be taken for it. [oldGone]: nothing is, and nor is what the person had
     * there before.
     */
    data class NotSaved(
        val partLeft: Boolean,
        val oldGone: Boolean = false,
    ) : SaveResult
}

/**
 * A document to save to, and whose it is. Android's picker makes one, empty, or gives one that's there already, when the person taps it and
 * says to replace it. [had] is what it had as the app got it. One with something in it is the person's until the app has opened it to write,
 * which empties it, and so is one that nobody can look into.
 */
class Target internal constructor(
    internal val document: Document,
    had: Contents,
) {
    internal val wasEmpty = had.isEmpty

    /** It had something of the person's in it. */
    internal val replaces = (had.bytes ?: 0L) > 0L

    /** What's in it since is the app's, and the app's to delete. */
    internal var isOpened = false
}

/**
 * Copies files to documents, and proves that they arrived: each is read again and compared byte for byte, since an app that takes them can
 * lose some and say nothing. What didn't arrive whole is deleted. Half a backup under a backup's name is worse than none.
 */
class DocumentWriter(
    private val io: CoroutineDispatcher = Dispatchers.IO,
) {
    /**
     * [document] as the person picked it. It's looked at before anything else is done: what's in it may be the only good copy there is.
     * [begins] is for one that's the app's already ([save]).
     */
    suspend fun pick(
        document: Document,
        begins: () -> Unit = {},
    ): Target =
        withContext(io) {
            Target(document, had = look(document)).also { if (it.wasEmpty) begins() }
        }

    /** [begins] is told before there's something at [to] that isn't the whole file, for what would have to be said if the app ended there. */
    suspend fun save(
        file: File,
        to: Target,
        begins: () -> Unit = {},
    ): SaveResult = saveEach(listOf(file), begins) { to }

    /**
     * All of [files], each to the document that [create] makes for it, or none: some of them would be taken for all. What it makes is looked
     * at as what's picked is: that's another app's doing, and one can give an old file for a new one.
     */
    suspend fun saveAll(
        files: List<File>,
        begins: () -> Unit = {},
        create: (File) -> Document?,
    ): SaveResult =
        saveEach(files, begins) { file ->
            begins()
            create(file)?.let { Target(it, had = look(it)) }
        }

    private suspend fun saveEach(
        files: List<File>,
        begins: () -> Unit,
        target: (File) -> Target?,
    ): SaveResult =
        withContext(io) {
            val targets = mutableListOf<Target>()
            val saved =
                files.all { file ->
                    trying(false) {
                        val to = target(file)?.also(targets::add)
                        to != null && write(file, to, begins) && isThere(file, to.document)
                    }
                }
            if (saved) {
                SaveResult.Saved
            } else {
                // Every one of them is tried, also after one that won't go.
                val partLeft = targets.count { !isLetGo(it) } > 0
                SaveResult.NotSaved(partLeft, oldGone = !partLeft && targets.any { it.isOpened && it.replaces })
            }
        }

    /** For one there's nothing to put in. False when it's empty and still there. */
    suspend fun letGo(target: Target): Boolean = withContext(io) { isLetGo(target) }

    /**
     * What isn't the app's stays, and that's as it should be. One that was empty is looked at again: another app may have put something in it
     * since.
     */
    private fun isLetGo(target: Target): Boolean {
        val isOurs = target.isOpened || (target.wasEmpty && look(target.document).isEmpty)
        return !isOurs || trying(false, target.document::delete)
    }

    private fun look(document: Document): Contents = trying(Contents.UNKNOWN, document::contents)

    /** The file is open before the document is, and there's room for it: opening that empties it, and what it had can't be put back. */
    private fun write(
        file: File,
        to: Target,
        begins: () -> Unit,
    ): Boolean =
        file.inputStream().use { from ->
            if (to.replaces && !to.document.hasRoomFor(file.length())) return false
            begins()
            val out = to.document.openToWrite() ?: return false
            to.isOpened = true
            out.use { stream -> from.copyTo(stream) }
            true
        }

    private fun isThere(
        file: File,
        at: Document,
    ): Boolean {
        val back = at.openToRead() ?: return false
        return back.use { there -> file.inputStream().use { here -> same(here, there) } }
    }

    private fun same(
        one: InputStream,
        other: InputStream,
    ): Boolean {
        val here = ByteArray(AT_A_TIME)
        val there = ByteArray(AT_A_TIME)
        while (true) {
            val read = one.fill(here)
            // Past the end of the last piece both still have the piece before it.
            if (other.fill(there) != read || !here.contentEquals(there)) return false
            if (read < AT_A_TIME) return true
        }
    }

    /** How much of [buffer] there was something for: all of it but at the end. */
    private fun InputStream.fill(buffer: ByteArray): Int {
        var filled = 0
        while (filled < buffer.size) {
            val more = read(buffer, filled, buffer.size - filled)
            if (more < 0) break
            filled += more
        }
        return filled
    }

    /** [otherwise] is for whatever goes wrong: what fails is another app's, and it fails with whatever it likes. */
    private inline fun <Answer> trying(
        otherwise: Answer,
        work: () -> Answer,
    ): Answer =
        try {
            work()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: IOException) {
            otherwise
        } catch (_: RuntimeException) {
            otherwise
        }

    private companion object {
        const val AT_A_TIME = 64 * 1024
    }
}
