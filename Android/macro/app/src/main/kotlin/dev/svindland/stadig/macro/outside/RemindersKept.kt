package dev.svindland.stadig.macro.outside

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.DateTimeException
import java.time.LocalDate
import java.time.ZoneId
import kotlin.time.Duration.Companion.days

/** One reminder as it's written down, in the words it's shown in. */
internal sealed interface KeptReminder {
    val title: String
    val text: String

    /** What it's called in the shade, where a second of the same name takes the first one's place. */
    val tag: String

    /** The reminder at the time it's for: what has been said once isn't said again by it, whatever the clock does. */
    val key: String

    /** When it comes, on a phone in [zone]. */
    fun at(zone: ZoneId): Long

    /** Until when it's worth giving late. */
    fun until(zone: ZoneId): Long

    fun isDue(
        now: Long,
        zone: ZoneId,
    ) = now >= at(zone) && now < until(zone)
}

/** A time of day's doses: at [minutes] past midnight on the clock of [day], wherever the phone is then. */
@Serializable
internal data class KeptDoses(
    /** Swift's own ("dose-2026-12-29-morning"), the same when its time of day has moved to another hour. */
    val id: String,
    val day: String,
    val minutes: Int,
    val untilMinutes: Int,
    override val title: String,
    override val text: String,
) : KeptReminder {
    override val tag get() = id
    override val key get() = "$id@$minutes"

    override fun at(zone: ZoneId) = moment(minutes, zone)

    override fun until(zone: ZoneId) = moment(untilMinutes, zone)

    /** By the clock, so that eight is eight on the night the clocks change too. A time they pass over is as much later. */
    private fun moment(
        minutes: Int,
        zone: ZoneId,
    ) = LocalDate
        .parse(day)
        .atStartOfDay()
        .plusMinutes(minutes.toLong())
        .atZone(zone)
        .toInstant()
        .toEpochMilli()
}

/** One of a fast's hours, which is a moment and the same one everywhere. */
@Serializable
internal data class KeptHour(
    val fast: String,
    /** "phase-12", "goal-16". */
    val hour: String,
    val atMillis: Long,
    val untilMillis: Long,
    override val title: String,
    override val text: String,
) : KeptReminder {
    override val tag get() = "${ofFast(fast)}$hour"
    override val key get() = "$tag@$atMillis"
    val isGoal get() = hour.startsWith("goal-")

    override fun at(zone: ZoneId) = atMillis

    override fun until(zone: ZoneId) = untilMillis

    companion object {
        /** How the tags of [fast]'s hours begin, and of nothing else. */
        fun ofFast(fast: String) = "$FASTS$fast-"

        const val FASTS = "fast-"
    }
}

/** That the reminder with [key] was said, [atMillis]. */
@Serializable
internal data class Said(
    val key: String,
    val atMillis: Long,
)

/**
 * What's written down of the reminders (`outside/reminders.json`), for an alarm, a restart or a new clock to say them by with the app closed:
 * what Swift answered last, and what has been said since. In one file, so that neither is there without the other.
 *
 * It's a type of its own and not the contract's, because a new version of the app reads what the old one wrote before Swift has answered
 * anything. A field that's added later gets a default and one that goes is passed over, so the old file still says what it has. [version]
 * goes up only when an old one would be read wrong.
 */
@Serializable
internal data class RemindersKept(
    val version: Int = VERSION,
    val doses: List<KeptDoses> = emptyList(),
    val fast: List<KeptHour> = emptyList(),
    val said: List<Said> = emptyList(),
) {
    val all: List<KeptReminder> get() = doses + fast

    fun hasSaid(reminder: KeptReminder) = said.any { it.key == reminder.key }

    /** Those whose time has come and that nobody has been given yet, for as long as they're worth it. */
    fun due(
        now: Long,
        zone: ZoneId,
    ) = all.filter { it.isDue(now, zone) && !hasSaid(it) }

    /** When the next one comes; null when there's none. */
    fun next(
        now: Long,
        zone: ZoneId,
    ): Long? =
        all
            .filterNot(::hasSaid)
            .map { it.at(zone) }
            .filter { it > now }
            .minOrNull()

    /** With [reminders] said at [now], and without what was said long before: none of those can come again. */
    fun saying(
        reminders: List<KeptReminder>,
        now: Long,
    ) = copy(said = said.filter { it.atMillis > now - KEPT } + reminders.map { Said(it.key, now) })

    fun text(): String = json.encodeToString(serializer(), this)

    companion object {
        const val VERSION = 1

        /** A day longer than a reminder is ahead of its time, for a clock that's set back. */
        private val KEPT = 4.days.inWholeMilliseconds

        private val json =
            Json {
                encodeDefaults = true
                ignoreUnknownKeys = true
            }

        /** What [text] has; null for one that's damaged or another version's, by which nobody is told anything. */
        fun of(text: String): RemindersKept? =
            try {
                val kept = json.decodeFromString(serializer(), text)
                // A day that's none is found here, and not as the alarm rings.
                kept.doses.forEach { val _ = LocalDate.parse(it.day) }
                kept.takeIf { it.version == VERSION }
            } catch (_: IllegalArgumentException) {
                null
            } catch (_: DateTimeException) {
                null
            }
    }
}
