package dev.svindland.stadig.macro.shared

import kotlinx.serialization.Serializable

// What Stadig Macro shows outside its window, as Swift sends it: the reminders to come, the fast that runs, and what the widgets say. The
// mirror of MacroCore's `OutsideContract.swift`; MacroContractTest holds the two to one set of files. All of it is said ahead, up to where
// nothing changes any more by itself, so that an alarm, a restart and a widget can look it up without Swift.

@Serializable
data class MacroOutside(
    val revision: Long,
    val reminders: MacroReminders,
    /** The fast that runs, whether or not its reminders are on. Null when none does, and while meal timing is off. */
    val fast: MacroFastNotice?,
    val widgets: MacroWidgetReadings,
)

/** The reminders. One whose time has come isn't among those to come any more, given or not. */
@Serializable
data class MacroReminders(
    /** Those still to come, today's and the next two days', soonest first. Empty while they're off. */
    val doses: List<MacroDoseReminder>,
    /** The running fast's still to come, soonest first. Empty while they're off. */
    val fast: List<MacroFastReminder>,
    /**
     * Yesterday's and today's that have something open still, come or not, with what's open now. One that's in the shade and isn't here is
     * taken down. One that's late is given as it is here, never naming a dose that's been marked, and not at all when it isn't here.
     */
    val open: List<MacroDoseReminder>,
    /** Whether they're on, which neither [doses] nor [open] says: one that's late isn't given once they've been turned off. */
    val saysDoses: Boolean,
    /** The same of the fast's. */
    val saysFast: Boolean,
)

@Serializable
data class MacroDoseReminder(
    /** "dose-2026-12-29-morning". The same when its time of day has been moved to another hour. */
    val id: String,
    val day: String,
    /** When it comes, on the clock of that day, wherever the phone is then. */
    val minutes: Int,
    /** Until when it's worth giving late, in minutes past the same midnight: about when the next time of day comes. Past 1440 it's the next day's. */
    val untilMinutes: Int,
    /** "Morning supplements". */
    val title: String,
    /** What's open then, which its "Taken" marks. */
    val doses: List<MacroReminderDose>,
    /** One of [MacroDoseTimes]: with it and its [day], "Taken" is that time's "Take all" ([MacroDoseMark]). */
    val time: String,
)

/** A dose of a reminder. Its name and its amount are apart, as the phone's decimal mark goes into the amount alone. */
@Serializable
data class MacroReminderDose(
    /** The two that name it ([MacroDoseId]). */
    val supplement: String,
    val dose: String,
    val name: String,
    val serving: MacroServing,
)

@Serializable
data class MacroFastReminder(
    /** It has its time in it. */
    val id: String,
    /**
     * The fast, and which of its hours it is: "phase-12", "goal-16". It's by these two together that it's known to have been said, as the
     * [id] is another once the fast's start has moved. One that's here is still to come, so it's said again if it was said at an earlier
     * start.
     */
    val fast: String,
    val hour: String,
    val atMillis: Long,
    /** Until when it's worth giving late: the next one's time, or when the fast is over. */
    val untilMillis: Long,
    val title: String,
    val text: String,
)

/** The fast that runs, up to when it's over if nobody says anything more: at a meal logged for later, or twelve hours past its goal. */
@Serializable
data class MacroFastNotice(
    val id: String,
    val overMillis: Long,
    /** From the one now on. There's always one. */
    val faces: List<MacroFastFace>,
)

/** What's shown of a fast from a moment on. */
@Serializable
data class MacroFastFace(
    val fromMillis: Long,
    /** From when it counts, and its goal. Both are later in a face from dessert's time on, when some is logged for later. */
    val startMillis: Long,
    val goalMillis: Long,
    /** "Fat burning". */
    val phase: String,
    /** The next one and when it begins. Neither in the last. */
    val next: String?,
    val nextMillis: Long?,
)

@Serializable
data class MacroWidgetReadings(
    val today: MacroLeftDay,
    val tomorrow: MacroLeftDay,
    /** On any day after that, until the app has been opened. */
    val after: MacroLeftReading,
    /** How long since the last meal, or into a fast, from now on. Empty with nothing to count from. */
    val fast: List<MacroFastReading>,
    /** While it's off, the fast's widget says so. */
    val tracksMealTiming: Boolean,
)

@Serializable
data class MacroLeftDay(
    val day: String,
    /** The day's own first, then one from each time that food logged for later changes it. */
    val readings: List<MacroLeftReading>,
)

/** What's left of a day. */
@Serializable
data class MacroLeftReading(
    /** Null for the day's first. */
    val fromMillis: Long?,
    /** One of [MacroLeftKinds], of the number [kcal] is. */
    val kind: String,
    val kcal: Int,
    val target: Int?,
    /** The day's calories, with what's logged for later. */
    val eaten: Int,
    /** How much of the target that is, for the ruler. Null without one. */
    val fraction: Double?,
    /** What [eaten] says: [MacroLeftKinds.EATEN], or [MacroLeftKinds.LOGGED] with some still to come. */
    val counted: String,
    /** Protein always, carbs and fat where they have a target. */
    val macros: List<MacroLeftMacro>,
    /** "Day 5 of 21". */
    val badge: String?,
    /** Whether there's been a weigh-in that day. */
    val weighed: Boolean,
)

@Serializable
data class MacroLeftMacro(
    /** "protein", "carbs" or "fat". */
    val key: String,
    /** One of [MacroLeftKinds], never [MacroLeftKinds.OVER]. */
    val kind: String,
    val grams: Int,
    val fraction: Double?,
)

object MacroLeftKinds {
    const val LEFT = "left"
    const val OVER = "over"
    const val EATEN = "eaten"
    const val LOGGED = "logged"
}

/** What the fast's widget counts from a moment on. */
@Serializable
data class MacroFastReading(
    val fromMillis: Long,
    /** Until when, if there's nothing to count from after it. Null when the next takes over, or it goes on. */
    val untilMillis: Long?,
    /** One of [MacroFastReadingKinds]. */
    val kind: String,
    val countsFromMillis: Long,
    /** What the ruler ends at. */
    val towardMillis: Long,
    /** The fast's goal. Null between meals. */
    val goalHours: Int?,
    /** "Fat burning". Null between meals. */
    val phase: String?,
    /** iOS's name of its picture. */
    val symbol: String,
)

object MacroFastReadingKinds {
    /** Into a fast that was started. */
    const val FASTING = "fasting"

    /** Since the last meal. */
    const val SINCE = "since"
}
