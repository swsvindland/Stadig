package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// Which reminders there are, as Swift sends them. The mirror of MacroCore's `RemindersContract.swift`; MacroContractTest holds the two to
// one set of files.

/** The switches of the reminders, and the times of day the doses' come at. */
@Serializable
data class MacroReminderSettings(
    val revision: Long,
    /** The doses'. Off until the person turns them on. */
    val on: Boolean,
    /** Those the stack has a dose at, morning first. */
    val times: List<MacroReminderTime>,
    /** A fast's. On until the person turns them off. */
    val fastAlerts: Boolean,
    /** Without it there's no fast to be reminded of, and no switch. */
    val tracksMealTiming: Boolean,
)

@Serializable
data class MacroReminderTime(
    /** One of [MacroDoseTimes]. */
    val time: String,
    /** "Morning". */
    val label: String,
    /** iOS's name of its picture. */
    val symbol: String,
    /** Past midnight. */
    val minutes: Int,
)

/** Changes one of them. Only what goes with its kind is there. */
@Serializable
data class MacroReminderChange(
    /** As in [MacroAgainRequest]. */
    val action: String,
    /** One of [MacroReminderKinds]. */
    val kind: String,
    /** How the switch should be, for [MacroReminderKinds.REMINDERS] and [MacroReminderKinds.FAST_ALERTS]. */
    val on: Boolean?,
    /** One of [MacroDoseTimes] and its minutes past midnight, for [MacroReminderKinds.DOSE_TIME]. */
    val time: String?,
    val minutes: Int?,
)

object MacroReminderKinds {
    const val REMINDERS = "reminders"
    const val FAST_ALERTS = "fastAlerts"
    const val DOSE_TIME = "doseTime"
}
