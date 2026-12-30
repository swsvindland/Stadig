package dev.svindland.stadig.lift.shared

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.LocalDate
import java.time.format.DateTimeParseException

// What the next session's widget shows as Swift says it: the mirror of LiftCore's WidgetContract.swift, field for field, decoded strictly
// with BridgeJson. widget-screen.json, widget-screen-rest-day.json, widget-screen-empty.json and widget-cards.json in
// Android/bridge/Contract hold the two to one shape (SessionContract.kt says how to change it, and the rules both follow).
//
// The widget reads it from a file, with the app closed and no Swift loaded, on days that come long after it was written. So what changes with
// the day is said ahead, and all there is to do is to take the last reading whose day has come, or the first when none has. What doesn't
// make a card fails to decode, so that it never replaces the file that's there.

@Serializable
data class WidgetScreen(
    /** Null before setup. */
    val card: WidgetCard?,
)

@Serializable
data class WidgetCard(
    /** The session's name, as Today has it; null when the block has nothing next, and then there's no badge, lift or count either. */
    val title: String?,
    /** The names of its first lifts, five at most. */
    val exercises: List<String>,
    /** The week's sessions, of which each reading has how many are done. */
    val planned: Int,
    /**
     * By day, from the day before it was asked for: the phone can be taken to where it's still that day. One holds until the next one's day
     * has come, the last for good, and the first for any day before it.
     */
    val readings: List<WidgetReading>,
) {
    init {
        require(readings.isNotEmpty()) { "A card says something of some day" }
        require(readings.zipWithNext().all { (one, next) -> one.from < next.from }) { "The readings go by day" }
        require(title != null || (exercises.isEmpty() && planned == 0 && readings.none { it.badge != null })) {
            "With nothing next there's no badge, lift or count"
        }
    }
}

@Serializable
data class WidgetBadge(
    val kind: WidgetBadgeKind,
    /** The assessment's week, from 1. */
    val week: Int?,
    /** The life mode's name, the engine's words. */
    val label: String?,
) {
    init {
        require((week != null) == (kind == WidgetBadgeKind.Assessment)) { "An assessment has its week, and no other" }
        require((label != null) == (kind == WidgetBadgeKind.Life)) { "A life mode's badge has its name, and no other" }
    }
}

@Serializable
enum class WidgetBadgeKind {
    @SerialName("deload")
    Deload,

    @SerialName("assessment")
    Assessment,

    @SerialName("life")
    Life,
}

/** What goes by the day. */
@Serializable
data class WidgetReading(
    /** The first day it holds, as "2026-12-12". */
    val from: String,
    val day: WidgetDay,
    /** [WidgetDay.Next]: its weekday, from 1 for Monday. */
    val weekday: Int?,
    /** What stands over the session in place of "Next session". */
    val badge: WidgetBadge?,
    /** The session's length; null once its day has gone. */
    val minutes: Int?,
    /** The sessions done in that day's week, up to it. */
    val done: Int,
) {
    init {
        require((weekday != null) == (day == WidgetDay.Next)) { "The next day has its weekday, and no other" }
        require(weekday == null || weekday in 1..7) { "There's no weekday $weekday" }
        require(isDay(from)) { "A reading holds from a day on" }
        require(day != WidgetDay.Past || minutes == null) { "A day that has gone takes no time" }
    }
}

/** Written as Swift writes a day, in ten characters, so that two of them compare as their texts do. */
private fun isDay(text: String): Boolean =
    try {
        text.length == 10 && LocalDate.parse(text) != null
    } catch (_: DateTimeParseException) {
        false
    }

/** Which way the session's day has gone. */
@Serializable
enum class WidgetDay {
    @SerialName("today")
    Today,

    /** A day to come, [WidgetReading.weekday]. */
    @SerialName("next")
    Next,

    /** There's no day to go by. */
    @SerialName("upNext")
    UpNext,

    @SerialName("past")
    Past,
}
