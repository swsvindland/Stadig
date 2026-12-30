package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.files.AppFiles
import dev.svindland.stadig.files.Document
import dev.svindland.stadig.files.DocumentWriter
import dev.svindland.stadig.files.FileWork
import dev.svindland.stadig.files.SaveResult
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.withContext
import java.io.File
import java.io.IOException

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

    /** As [SaveResult.NotSaved]. */
    data class NotSaved(
        val what: Made,
        val partLeft: Boolean,
        val oldGone: Boolean = false,
    ) : DataMessage

    /**
     * The app was ended as it saved it, and nobody knows what's there: what was to be replaced, a part of the new one, or all of it. So it's
     * never said to be bad.
     */
    data class CutOff(
        val what: Made,
    ) : DataMessage

    /** Android has nothing to pick a file or a place with. */
    data object NoFilesApp : DataMessage
}

enum class Made { BACKUP, TABLES }

/**
 * The person's files: a backup and the CSV files made, saved and restored, one at a time. The app model has it, so it goes on once Settings
 * has gone, and what became of it is said there when it's opened again. An app that's ended leaves nothing of its own half done: Swift
 * renames what's whole and rolls back what isn't, and the cache is tidied at the next start. What it was writing where the person said may
 * be cut short, and only that can be said of it, the next time ([lookBack]).
 */
class DataWork internal constructor(
    scope: CoroutineScope,
    private val model: LiftAppModel,
) {
    private val work = FileWork(scope)
    private val made = MutableStateFlow(Files())
    private val message = MutableStateFlow<DataMessage?>(null)
    private val underWay = MutableStateFlow(false)
    private val inSwift = MutableStateFlow(false)

    /**
     * While a restore runs, what failed before it isn't to be tried again: the restore lets go of it, and one that was sent again meanwhile
     * would never be saved, with nobody told. The root's Try again waits until it's over.
     */
    val restoring: StateFlow<Boolean> = underWay.asStateFlow()

    /**
     * Swift's own part of a restore, when what there is gives way to what's in the file. A session that's asked for then would be started over
     * those. Before that the file is only coming in, from a cloud say, and the app is as it was.
     */
    val replacing: StateFlow<Boolean> = inSwift.asStateFlow()

    /** What was made is offered for as long as the records are the ones it was made of: nobody is to save yesterday's for today's. */
    private val current: Files
        get() = made.value.takeIf { it.of == model.mark } ?: Files()

    val state: Flow<DataState> =
        combine(work.working, made, message, model.state) { working, _, said, _ ->
            DataState(working, current.backup, current.tables, said)
        }

    /** Nothing, as with each of these, while another is still going: it's the second tap of two. */
    fun makeBackup(files: AppFiles) {
        work.start {
            val _ = backup(files)
        }
    }

    fun makeTables(files: AppFiles) {
        work.start {
            val _ = tables(files)
        }
    }

    /**
     * Writes the backup to where the person picked, which may be a backup of theirs that they said to replace. The cache may have let go of
     * the new one meanwhile, or the app been ended: it's made again then.
     */
    fun saveBackup(
        files: AppFiles,
        writer: DocumentWriter,
        to: Document,
    ) {
        val begins = { files.noteSaving(Made.BACKUP.name) }
        // One that's dropped leaves the empty file that the picker made for it. It may be the same that's being written, so that's over first.
        work.start(dropped = { val _ = writer.letGo(writer.pick(to)) }) {
            val target = writer.pick(to, begins)
            val backup = current.backup?.takeIf { File(it.path).isFile } ?: backup(files)
            if (backup != null) {
                said(files, Made.BACKUP, writer.save(File(backup.path), target, begins))
            } else if (writer.letGo(target)) {
                withContext(files.io) { files.forgetSaving(Made.BACKUP.name) }
            } else {
                said(files, Made.BACKUP, SaveResult.NotSaved(partLeft = true))
            }
        }
    }

    /** The same of the CSV files, each to the document [create] makes for it. */
    fun saveTables(
        files: AppFiles,
        writer: DocumentWriter,
        create: (name: String) -> Document?,
    ) {
        work.start {
            val tables = current.tables.takeIf { it.areThere() } ?: tables(files) ?: return@start
            val begins = { files.noteSaving(Made.TABLES.name) }
            said(files, Made.TABLES, writer.saveAll(tables.map { File(it.path) }, begins) { create(it.name) })
        }
    }

    /** As the page comes up: something was being saved when the app was ended. */
    fun lookBack(files: AppFiles) =
        work.afterwards {
            val was = withContext(files.io) { files.wasSaving() }
            val what = Made.entries.firstOrNull { it.name == was }
            // With something else to say first, the note is there the next time too.
            if (what != null && message.value == null) message.value = DataMessage.CutOff(what)
        }

    /** The tap on a row had no app to go to. */
    fun hasNoFilesApp() {
        message.value = DataMessage.NoFilesApp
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

    /** Restores [from], the file the person picked. The copy that Swift reads goes as soon as it has answered. */
    fun restore(
        files: AppFiles,
        from: Document,
        limit: Long = NO_BACKUP_IS_OVER,
    ) {
        work.start {
            underWay.value = true
            try {
                val picked = takenIn(files, from, limit)
                if (picked != null) restore(picked, files)
            } finally {
                underWay.value = false
            }
        }
    }

    private suspend fun restore(
        picked: Picked,
        files: AppFiles,
    ) {
        val wasSetUp = model.isSetUp
        try {
            inSwift.value = true
            val answer =
                try {
                    model.restoreBackup(picked.copy.path)
                } finally {
                    inSwift.value = false
                }
            val refused = answer is BridgeResult.Ok && answer.value.refused != null
            if (answer is BridgeResult.Ok && !refused) {
                made.value = Files()
                withContext(files.io) { files.clear() }
            }
            // Half of a backup is none to Swift, and the person would take a good file for a bad one.
            val result = if (refused && picked.isShort) UNREADABLE else answer
            // On the welcome a setup in it opens the app, which says it better.
            val opened = wasSetUp == false && model.isSetUp == true
            if (!opened) message.value = DataMessage.Restored(result)
        } finally {
            withContext(NonCancellable + files.io) { files.letGo(picked.copy) }
        }
    }

    /** What was taken in, and whether there was more of it by its app's word: one that lost its connection can end it as if that were all. */
    private class Picked(
        val copy: File,
        val isShort: Boolean,
    )

    /** Null once it's said why not. What reads it is another app's, and fails with whatever it likes. */
    private suspend fun takenIn(
        files: AppFiles,
        from: Document,
        limit: Long,
    ): Picked? =
        try {
            withContext(files.io) {
                val size = from.saidSize()
                val copy = (from.openToRead() ?: throw IOException("Nothing there")).use { files.takeIn(it, limit) }
                copy?.let { Picked(it, isShort = size != null && it.length() < size) }
            }.also { if (it == null) message.value = DataMessage.NoBackup }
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
    fun erase(files: AppFiles) {
        work.start {
            if (model.debugErase() is BridgeResult.Ok) {
                made.value = Files()
                withContext(files.io) { files.clear() }
            }
        }
    }

    /** The message has been read. */
    fun read(files: AppFiles) {
        val read = message.value
        message.value = null
        val noted =
            when (read) {
                is DataMessage.CutOff -> read.what
                is DataMessage.NotSaved -> read.what.takeIf { read.partLeft }
                else -> null
            }
        if (noted != null) work.afterwards { withContext(files.io) { files.forgetSaving(noted.name) } }
    }

    private suspend fun backup(files: AppFiles): BackupMade? {
        made.update { it.copy(backup = null) }
        // Before it's asked for: a set logged while it's being made may not be in it.
        val of = model.mark
        return when (val result = model.makeBackup(files.backupFolder().path)) {
            is BridgeResult.Ok -> {
                made.update { Files(result.value, it.tables.takeIf { _ -> it.of == of }.orEmpty(), of) }
                withContext(files.io) { files.keepOnlyBackup(File(result.value.path)) }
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
                val folder =
                    result.value.files
                        .firstOrNull()
                        ?.let { File(it.path).parentFile }
                if (folder != null) withContext(files.io) { files.keepOnlyExport(folder) }
                result.value.files
            }

            is BridgeResult.Failed -> {
                message.value = DataMessage.NotMade(Made.TABLES)
                null
            }
        }
    }

    private suspend fun said(
        files: AppFiles,
        what: Made,
        result: SaveResult,
    ) {
        message.value =
            when (result) {
                is SaveResult.Saved -> DataMessage.Saved(what)
                is SaveResult.NotSaved -> DataMessage.NotSaved(what, result.partLeft, result.oldGone)
            }
        // A part that's left is noted until the person has read of it: the app may be ended before that.
        val partLeft = result is SaveResult.NotSaved && result.partLeft
        if (!partLeft) withContext(files.io) { files.forgetSaving(what.name) }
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
