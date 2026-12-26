package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.files.AppFiles
import dev.svindland.stadig.files.Document
import dev.svindland.stadig.files.DocumentWriter
import dev.svindland.stadig.files.FileWork
import dev.svindland.stadig.files.SaveResult
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException
import java.io.InputStream

/** What Settings shows of the person's files. */
data class DataState(
    /** A file is being made, saved or restored: nothing else is begun meanwhile. */
    val working: Boolean,
    /** Made of the records as they are, and to be saved or shared. */
    val backup: BackupMade?,
    /** As [backup]. */
    val tables: List<CSVFileView>,
    /** What there is to say, until it's been read. */
    val message: DataMessage?,
) {
    companion object {
        val NOTHING = DataState(working = false, backup = null, tables = emptyList(), message = null)
    }
}

/** What became of a piece of it, for [DataText.said]. */
sealed interface DataMessage {
    data class Restored(
        val result: BridgeResult<RestoreAnswer>,
    ) : DataMessage

    /** What was picked is bigger than any backup, and was never read to its end. */
    data object NoBackup : DataMessage

    /** It couldn't be made. */
    data class NotMade(
        val what: Made,
    ) : DataMessage

    /** It was written where the person said and read back there. */
    data class Saved(
        val what: Made,
    ) : DataMessage

    data class NotSaved(
        val what: Made,
        val partLeft: Boolean,
    ) : DataMessage
}

enum class Made { BACKUP, TABLES }

/**
 * The person's files: a backup and the CSV files made, saved and restored, one at a time. The app model has it, so it goes on once Settings
 * has gone, and what became of it is said there when it's opened again. An app that's ended leaves nothing half done: Swift renames what's
 * whole and rolls back what isn't, and the cache is tidied at the next start.
 */
class DataWork internal constructor(
    scope: CoroutineScope,
    private val model: LiftAppModel,
) {
    private val work = FileWork(scope)
    private val made = MutableStateFlow(Files())
    private val message = MutableStateFlow<DataMessage?>(null)
    private val underWay = MutableStateFlow(false)

    /**
     * While a restore runs, what failed before it isn't to be tried again: the restore lets go of it, and one that was sent again meanwhile
     * would never be saved, with nobody told. The root's Try again waits until it's over.
     */
    val restoring: StateFlow<Boolean> = underWay.asStateFlow()

    /** What was made is offered for as long as the records are the ones it was made of: nobody is to save yesterday's for today's. */
    private val current: Files
        get() = made.value.takeIf { it.of == model.mark } ?: Files()

    val state: Flow<DataState> =
        combine(work.working, made, message, model.state) { working, _, said, _ ->
            DataState(working, current.backup, current.tables, said)
        }

    /** Nothing, as with each of these, while another is still going: it's the second tap of two. */
    fun makeBackup(files: AppFiles) =
        work.start {
            val _ = backup(files)
        }

    fun makeTables(files: AppFiles) =
        work.start {
            val _ = tables(files)
        }

    /** Writes the backup to where the person picked. The cache may have let go of it meanwhile, or the app been ended: it's made again then. */
    fun saveBackup(
        files: AppFiles,
        writer: DocumentWriter,
        to: Document,
    ) = work.start {
        val backup = current.backup?.takeIf { File(it.path).isFile } ?: backup(files)
        if (backup != null) {
            said(Made.BACKUP, writer.save(File(backup.path), to))
        } else if (!writer.delete(to)) {
            // The picker made it, empty, before there was anything to put in it.
            message.value = DataMessage.NotSaved(Made.BACKUP, partLeft = true)
        }
    }

    /** The same of the CSV files, each to the document [create] makes for it. */
    fun saveTables(
        files: AppFiles,
        writer: DocumentWriter,
        create: (name: String) -> Document?,
    ) = work.start {
        val tables = current.tables.takeIf { it.areThere() } ?: tables(files)
        if (tables != null) said(Made.TABLES, writer.saveAll(tables.map { File(it.path) }) { create(it.name) })
    }

    /**
     * Gives the backup to [share], unless the cache has let go of it: another app would be handed the address of nothing, and say so or not.
     * It's made again then, for the next tap.
     */
    fun shareBackup(
        files: AppFiles,
        share: (List<File>) -> Unit,
    ) {
        val there = current.backup?.let { File(it.path) }?.takeIf { it.isFile }
        if (there == null) makeBackup(files) else share(listOf(there))
    }

    /** As [shareBackup], with the CSV files. */
    fun shareTables(
        files: AppFiles,
        share: (List<File>) -> Unit,
    ) {
        val there = current.tables
        if (there.areThere()) share(there.map { File(it.path) }) else makeTables(files)
    }

    private fun List<CSVFileView>.areThere() = isNotEmpty() && all { File(it.path).isFile }

    /** Whether a restore would give up something that wasn't saved, to be said before it ([DataText.beforeRestoring]): as it is now. */
    val restoreLetsGo: Boolean
        get() = model.restoreLetsGo

    /** Restores what [open] has, the file the person picked. The copy that Swift reads goes as soon as it has answered. */
    fun restore(
        files: AppFiles,
        io: CoroutineDispatcher = Dispatchers.IO,
        open: () -> InputStream?,
    ) = work.start {
        underWay.value = true
        try {
            val copy = takenIn(files, io, open)
            if (copy != null) restore(copy, files, io)
        } finally {
            underWay.value = false
        }
    }

    private suspend fun restore(
        copy: File,
        files: AppFiles,
        io: CoroutineDispatcher,
    ) {
        val wasSetUp = model.isSetUp
        try {
            val result = model.restoreBackup(copy.path)
            if (result is BridgeResult.Ok && result.value.refused == null) {
                made.value = Files()
                withContext(io) { files.clear() }
            }
            // On the welcome a setup in it opens the app, which says it better.
            val opened = wasSetUp == false && model.isSetUp == true
            if (!opened) message.value = DataMessage.Restored(result)
        } finally {
            files.letGo(copy)
        }
    }

    /** Null once it's said why not. What reads it is another app's, and fails with whatever it likes. */
    private suspend fun takenIn(
        files: AppFiles,
        io: CoroutineDispatcher,
        open: () -> InputStream?,
    ): File? =
        try {
            val copy =
                withContext(io) {
                    (open() ?: throw IOException("Nothing there")).use { files.takeIn(it, NO_BACKUP_IS_OVER) }
                }
            if (copy == null) message.value = DataMessage.NoBackup
            copy
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: IOException) {
            message.value = DataMessage.Restored(UNREADABLE)
            null
        } catch (_: RuntimeException) {
            message.value = DataMessage.Restored(UNREADABLE)
            null
        }

    /** Debug builds only, as [LiftAppModel.debugErase]. */
    fun erase(files: AppFiles) =
        work.start {
            if (model.debugErase() is BridgeResult.Ok) {
                made.value = Files()
                files.clear()
            }
        }

    /** The message has been read. */
    fun read() {
        message.value = null
    }

    private suspend fun backup(files: AppFiles): BackupMade? {
        made.update { it.copy(backup = null) }
        // Before it's asked for: a set logged while it's being made may not be in it.
        val of = model.mark
        return when (val result = model.makeBackup(files.backupFolder().path)) {
            is BridgeResult.Ok -> {
                made.update { Files(result.value, it.tables.takeIf { _ -> it.of == of }.orEmpty(), of) }
                result.value
            }

            is BridgeResult.Failed -> {
                message.value = DataMessage.NotMade(Made.BACKUP)
                null
            }
        }
    }

    /** A folder that couldn't be written is gone, so the ones made before it are let go of too. */
    private suspend fun tables(files: AppFiles): List<CSVFileView>? {
        made.update { it.copy(tables = emptyList()) }
        val of = model.mark
        return when (val result = model.makeCsv(files.exportFolder().path)) {
            is BridgeResult.Ok -> {
                made.update { Files(it.backup.takeIf { _ -> it.of == of }, result.value.files, of) }
                result.value.files
            }

            is BridgeResult.Failed -> {
                message.value = DataMessage.NotMade(Made.TABLES)
                null
            }
        }
    }

    private fun said(
        what: Made,
        result: SaveResult,
    ) {
        message.value =
            when (result) {
                is SaveResult.Saved -> DataMessage.Saved(what)
                is SaveResult.NotSaved -> DataMessage.NotSaved(what, result.partLeft)
            }
    }

    private val LiftAppModel.isSetUp: Boolean?
        get() = (state.value as? AppState.Ready)?.status?.onboarded

    /** What's in the cache to be saved or shared, and the records it's [of]. */
    private data class Files(
        val backup: BackupMade? = null,
        val tables: List<CSVFileView> = emptyList(),
        val of: StatusMark? = null,
    )

    private companion object {
        /** Years of progress photos come to a good deal less. What's bigger isn't copied into the cache to find out. */
        const val NO_BACKUP_IS_OVER = 512L * 1024 * 1024
        val UNREADABLE = BridgeResult.Failed(BridgeProblem.Storage)
    }
}
