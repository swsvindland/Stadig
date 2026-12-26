package dev.svindland.stadig.lift.shared

import kotlinx.serialization.Serializable

// A backup made, one restored, and the CSV files, as Swift has them: the mirror of LiftCore's DataContract.swift, field for
// field, decoded strictly with BridgeJson. The backup-made.json, restore-*.json and csv-made.json files in
// Android/bridge/Contract hold the two to one shape (ContractTests in Swift, ContractTest here); to change it, change
// Swift's types first, then these to match.

/** A backup written to a file: whole and on the disk, or there would be a failure instead. */
@Serializable
data class BackupMade(
    val path: String,
    /** What it's called wherever it's kept: "Stadig Lift 2026-12-16.liftbackup". */
    val name: String,
    val bytes: Long,
    /** The records in it, as a restore counts them, and how many of those are progress photos. */
    val records: Int,
    val photos: Int,
)

/** What became of a file someone picked to restore. */
@Serializable
data class RestoreAnswer(
    /** Why it can't be restored, for the person to read. Nothing was changed then. */
    val refused: String?,
    /** How many records it put in or made newer. None when what's here was as new already. */
    val records: Int,
    /**
     * Null when the records are in and couldn't be read again, or a file shared with Stadig Macro couldn't be written after them: the same
     * file restored once more does no harm, and finishes it.
     */
    val status: AppStatus?,
)

@Serializable
data class CSVMade(
    /** One for each table. None before setup. */
    val files: List<CSVFileView>,
)

@Serializable
data class CSVFileView(
    val name: String,
    val path: String,
)
