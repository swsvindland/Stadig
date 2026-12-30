package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// A backup made, one restored, and the CSV files, as Swift has them: the mirror of MacroCore's DataContract.swift, field for field, decoded
// strictly with BridgeJson. The macro-backup-made.json, macro-restore-*.json and macro-csv-made.json files in Android/bridge/Contract hold
// the two to one shape (MacroContractTests in Swift, MacroContractTest here); to change it, change Swift's types first, then these to match.

/** A backup written to a file: whole and on the disk, or there would be a failure instead. */
@Serializable
data class MacroBackupMade(
    val path: String,
    /** What it's called wherever it's kept: "Stadig Macro 2026-12-14.macrobackup". */
    val name: String,
    val bytes: Long,
    /** The records in it, as a restore counts them. */
    val records: Int,
)

/** What became of a file someone picked to restore. */
@Serializable
data class MacroRestoreAnswer(
    /** Why it can't be restored, for the person to read. Nothing was changed then. */
    val refused: String?,
    /** How many records it put in or made newer. None when what's here was as new already. */
    val records: Int,
    /** Null when the records are in and couldn't be read again: the same file restored once more does no harm. */
    val status: MacroAppStatus?,
)

@Serializable
data class MacroCSVMade(
    /** One for each table. */
    val files: List<MacroCSVFile>,
)

@Serializable
data class MacroCSVFile(
    val name: String,
    val path: String,
)
