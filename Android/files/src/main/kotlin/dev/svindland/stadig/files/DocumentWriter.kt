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

    /** It isn't. [partLeft]: something of it still is, and isn't to be taken for it. */
    data class NotSaved(
        val partLeft: Boolean,
    ) : SaveResult
}

/**
 * Copies files to documents, and proves that they arrived: each is read again and compared byte for byte, since an app that takes them can
 * lose some and say nothing. What didn't arrive whole is deleted. Half a backup under a backup's name is worse than none.
 */
class DocumentWriter(
    private val io: CoroutineDispatcher = Dispatchers.IO,
) {
    suspend fun save(
        file: File,
        to: Document,
    ): SaveResult = saveAll(listOf(file)) { to }

    /** All of [files], each to the document that [create] makes for it, or none: some of them would be taken for all. */
    suspend fun saveAll(
        files: List<File>,
        create: (File) -> Document?,
    ): SaveResult =
        withContext(io) {
            val made = mutableListOf<Document>()
            val saved =
                files.all { file ->
                    trying {
                        val document = create(file)?.also(made::add)
                        document != null && write(file, document) && isThere(file, document)
                    }
                }
            if (saved) {
                SaveResult.Saved
            } else {
                // Every one of them is tried, also after one that won't go.
                SaveResult.NotSaved(partLeft = made.count { !trying(it::delete) } > 0)
            }
        }

    /** For one that was made and that there's nothing to put in. False when it's still there. */
    suspend fun delete(document: Document): Boolean = withContext(io) { trying(document::delete) }

    private fun write(
        file: File,
        to: Document,
    ): Boolean {
        val out = to.openToWrite() ?: return false
        out.use { stream -> file.inputStream().use { it.copyTo(stream) } }
        return true
    }

    private fun isThere(
        file: File,
        at: Document,
    ): Boolean {
        val back = at.openToRead() ?: return false
        return back.buffered().use { there -> file.inputStream().buffered().use { here -> same(here, there) } }
    }

    private fun same(
        one: InputStream,
        other: InputStream,
    ): Boolean {
        while (true) {
            val byte = one.read()
            if (byte != other.read()) return false
            if (byte < 0) return true
        }
    }

    /** False for whatever goes wrong: what fails is another app's, and it fails with whatever it likes. */
    private fun trying(work: () -> Boolean): Boolean =
        try {
            work()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: IOException) {
            false
        } catch (_: RuntimeException) {
            false
        }
}
