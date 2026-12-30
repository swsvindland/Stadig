package dev.svindland.stadig.health

import dev.svindland.stadig.swift.BridgeResult
import kotlinx.serialization.Serializable

/**
 * An app's Swift, as its rounds with Health Connect need it ([HealthSync]): three calls with JSON in and out, as the app's bridge has them, each
 * with the clock and the zone of now. An answer is handed on as it came. What's in it for the app, the status after it, the app takes out itself.
 */
interface HealthCore {
    /** Returns once the person's data has been read. With a store that won't open it doesn't, and nothing is asked of Health Connect. */
    suspend fun opened()

    /**
     * Returns once the app's start is over, which the first round waits for: nobody waits for that one, and it would have Health Connect and the
     * one Swift thread at work while the first screen is made. With a store that won't open it doesn't return.
     */
    suspend fun started()

    /** How things stand after a look, or after what the person chose, and what to read (`healthJSON`). */
    suspend fun look(request: String): BridgeResult<String>

    /** Hands over what was read (`takeHealthJSON`). */
    suspend fun take(reading: String)

    /** What there is to save there and to delete, once [request] has said what became of the last ones (`healthWritesJSON`). */
    suspend fun writes(request: String): BridgeResult<String>
}

/** How things stand, for Settings, setup and the pages that say where a number is from. */
@Serializable
data class HealthLinkView(
    /** "unavailable", "missing", "disconnected", "notAsked", "refused", "connected" or "savingOff". */
    val state: String,
    /** The switch: whether sessions are saved from this phone, where that's allowed. */
    val saves: Boolean,
    /** The kinds that would be read and aren't allowed, in their order. */
    val notAllowed: List<String>,
)
