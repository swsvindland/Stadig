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
}
