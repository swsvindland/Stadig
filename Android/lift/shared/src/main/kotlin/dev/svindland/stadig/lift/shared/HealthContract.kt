package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.bridgeJson
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.decodeFromJsonElement

// What the screens have of Health Connect. What goes to and fro about it, the looks, the readings and the writes, is JSON to this module and is
// read in :health (its core/HealthContract.kt), which a watch hasn't got. All of it is somebody's health, so what holds a value says only its own
// name.

/** One day's steps, for the week's bars. */
@Serializable
data class HealthSteps(
    /** "2026-10-19". */
    val day: String,
    val count: Long,
) {
    override fun toString() = "HealthSteps"
}

/** The steps on Today and their own page. */
@Serializable
data class StepsView(
    /** So far today. */
    val today: Int,
    /** This week's aim, a day, and the one it's on the way to. */
    val aim: Int,
    val target: Int,
    /** The last seven whole days, oldest first; none for a day nothing is known of. */
    val week: List<HealthSteps>,
    /** Their average, to the hundred; null with too few days to judge by, and then so is [onTrack]. */
    val recent: Int?,
    /** How far that's under the aim, to the hundred; null unless it's behind. */
    val short: Int?,
    val onTrack: Boolean?,
    /** Why the aim is what it is, in the engine's words. */
    val reason: String,
) {
    override fun toString() = "StepsView"
}

/** What a look at Health Connect was answered with: all of it for :health, as it came, and the status after it, which is the model's. */
class HealthAnswer(
    val json: String,
) {
    val status: AppStatus = BridgeJson.decodeFromJsonElement(bridgeJson<JsonObject>(json).getValue("status"))

    override fun toString() = "HealthAnswer"
}
