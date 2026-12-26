package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings
import dev.svindland.stadig.swift.BridgeResult

/** What's said of a backup, in iOS's words where it has any (SettingsView.swift, SystemStoreError.swift). */
object DataText {
    /**
     * What became of a file picked to restore. One that went in and couldn't be read again isn't said to have failed as one that never
     * went in is: the person would take the file for a bad one, or what they have for unchanged.
     */
    fun restored(
        result: BridgeResult<RestoreAnswer>,
        strings: Strings,
    ): String =
        when (result) {
            is BridgeResult.Failed -> strings.get(R.string.data_not_restored)
            is BridgeResult.Ok -> restored(result.value, strings)
        }

    /** What's said before a restore that gives something up ([LiftAppModel.restoreLetsGo]). Null when it doesn't. */
    fun beforeRestoring(
        letsGo: Boolean,
        strings: Strings,
    ): String? = strings.get(R.string.data_restore_lets_go).takeIf { letsGo }

    private fun restored(
        answer: RestoreAnswer,
        strings: Strings,
    ): String =
        when {
            answer.refused != null -> answer.refused
            answer.status == null -> strings.get(R.string.data_restored_unread)
            else -> strings.plural(R.plurals.data_restored, answer.records, answer.records)
        }

    /** What became of a piece of it ([DataWork]). */
    fun said(
        message: DataMessage,
        strings: Strings,
    ): String =
        when (message) {
            is DataMessage.Restored -> {
                restored(message.result, strings)
            }

            DataMessage.NoBackup -> {
                strings.get(R.string.data_not_a_backup)
            }

            is DataMessage.NotMade -> {
                strings.get(
                    message.what.of(R.string.data_backup_not_made, R.string.data_tables_not_made),
                )
            }

            is DataMessage.Saved -> {
                strings.get(message.what.of(R.string.data_backup_saved, R.string.data_tables_saved))
            }

            is DataMessage.NotSaved -> {
                strings.get(message.words())
            }

            is DataMessage.CutOff -> {
                strings.get(message.what.of(R.string.data_backup_cut_off, R.string.data_tables_cut_off))
            }

            DataMessage.NoFilesApp -> {
                strings.get(R.string.data_no_files_app)
            }
        }

    private fun DataMessage.NotSaved.words() =
        when {
            partLeft -> what.of(R.string.data_backup_part_left, R.string.data_tables_part_left)

            // Nobody was asked whether the CSV files may replace any: each was asked for as a new one.
            oldGone -> what.of(R.string.data_backup_old_gone, R.string.data_tables_not_saved)

            else -> what.of(R.string.data_backup_not_saved, R.string.data_tables_not_saved)
        }

    private fun Made.of(
        backup: Int,
        tables: Int,
    ) = when (this) {
        Made.BACKUP -> backup
        Made.TABLES -> tables
    }
}
