package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.design.Strings

/**
 * What to say of Health Connect on this phone, in iOS's words (HealthWords in Settings/HealthSection.swift). Health Connect says what may be
 * read where Apple Health doesn't, so Android can name what isn't allowed. A state is Swift's word for it (HealthStanding).
 */
object HealthText {
    /** Beside "Health Connect". */
    fun status(
        state: String,
        strings: Strings,
    ): String =
        strings.get(
            when (state) {
                "missing" -> R.string.health_missing
                "disconnected" -> R.string.health_disconnected
                "notAsked" -> R.string.health_not_asked
                "refused" -> R.string.health_refused
                "connected" -> R.string.health_connected
                "savingOff" -> R.string.health_saving_off
                else -> R.string.health_unavailable
            },
        )

    /** Under the rows: what happens as things are, each a line of its own. [saves] is the switch, and [notAllowed] what isn't read or saved for it. */
    fun notes(
        state: String,
        saves: Boolean,
        notAllowed: List<String>,
        strings: Strings,
    ): List<String> {
        val note =
            when (state) {
                "missing" -> R.string.health_missing_note
                "disconnected" -> R.string.health_disconnected_note
                "notAsked" -> R.string.health_not_asked_note
                "refused" -> R.string.health_refused_note
                "connected" -> if (saves) R.string.health_saves_note else R.string.health_doesnt_save_note
                "savingOff" -> R.string.health_saving_off_note
                else -> return emptyList()
            }
        return listOfNotNull(
            strings.get(note),
            notAllowed(notAllowed, strings),
            // It leaves the rest out without a word, so somebody with years of nights there sees four weeks of them.
            strings.get(R.string.health_thirty_days).takeIf { state in CONNECTED && READ.any { it !in notAllowed } },
        )
    }

    /** The same in setup, which has said what connecting does, and where a switch says whether sessions are saved. */
    fun setupNotes(
        state: String,
        notAllowed: List<String>,
        strings: Strings,
    ): List<String> =
        when (state) {
            "unavailable" -> listOf(strings.get(R.string.health_unavailable))
            "notAsked" -> emptyList()
            "connected" -> notes(state, saves = true, notAllowed, strings).drop(1)
            else -> notes(state, saves = true, notAllowed, strings)
        }

    /** What the button that connects says, or null where there's nothing more for it to do. */
    fun connect(
        state: String,
        strings: Strings,
    ): String? =
        when (state) {
            "missing" -> R.string.health_get
            "refused" -> R.string.health_open
            "disconnected", "notAsked" -> R.string.health_connect
            else -> null
        }?.let(strings::get)

    /** "Not allowed: sleep, steps.", or null for nothing. */
    fun notAllowed(
        kinds: List<String>,
        strings: Strings,
    ): String? =
        kinds
            .mapNotNull(KINDS::get)
            .joinToString(", ") { strings.get(it) }
            .ifEmpty { null }
            ?.let { strings.get(R.string.health_not_allowed, it) }

    private val CONNECTED = listOf("connected", "savingOff")

    private const val SAVE_BODY_FAT = "saveBodyFat"

    /** What's read or saved, by Swift's names. Whether sessions are saved is the state's to say. */
    private val KINDS =
        mapOf(
            "weight" to R.string.health_kind_weight,
            "bodyFat" to R.string.health_kind_body_fat,
            "sleep" to R.string.health_kind_sleep,
            "hrv" to R.string.health_kind_hrv,
            "restingHeartRate" to R.string.health_kind_resting,
            "vo2Max" to R.string.health_kind_vo2_max,
            "steps" to R.string.health_kind_steps,
            "workouts" to R.string.health_kind_workouts,
            "heartRate" to R.string.health_kind_heart_rate,
            "distance" to R.string.health_kind_distance,
            SAVE_BODY_FAT to R.string.health_kind_save_body_fat,
        )

    private val READ = KINDS.keys - SAVE_BODY_FAT
}
