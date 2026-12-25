package dev.svindland.stadig.swift

import android.util.Log
import kotlinx.coroutines.withContext
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.MissingFieldException
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonDecodingException

/**
 * What a call into Swift gave: its value, or a problem a screen can say in words. Nothing a bridge does throws into a
 * screen: Swift's typed errors and anything else that goes wrong arrive as [Failed].
 */
sealed interface BridgeResult<out T> {
    data class Ok<out T>(
        val value: T,
    ) : BridgeResult<T>

    data class Failed(
        val problem: BridgeProblem,
    ) : BridgeResult<Nothing>
}

/** The few kinds of failure a screen tells apart. */
enum class BridgeProblem {
    /** Kotlin sent a word Swift has no meaning for: a bug on this side, not the person's doing. */
    InvalidInput,

    /** The store couldn't be opened, read or written (the core's `storage` error, with SQLite's words in the log). */
    Storage,

    /** The store's file was written by a newer version of the app, and is left as it was (its `newerData`). */
    NewerData,

    /** Anything else: a Swift error with no type, JSON that doesn't match the contract, a library that didn't load. */
    Unexpected,
}

/**
 * How every bridge reads the screen state Swift sends (BridgeJSON.swift): strictly, so a key one side has and the
 * other doesn't fails to decode rather than being dropped. Swift leaves a nil out, and Kotlin writes a null the same
 * way, so a missing key is a null. What it refuses is somebody's health, so its errors leave the JSON out.
 */
@OptIn(ExperimentalSerializationApi::class)
val BridgeJson: Json =
    Json {
        ignoreUnknownKeys = false
        explicitNulls = false
        exceptionsWithDebugInfo = false
    }

/**
 * Runs [call], a call into Swift and what reads its answer, and returns its value, or the problem it threw: the core's
 * own error through [SwiftCore.problem], anything else (or anything at all before [SwiftProcess.start] has named the
 * core) as [BridgeProblem.Unexpected]. That includes a library that didn't load, which the JVM throws as a
 * [LinkageError] (UnsatisfiedLinkError, then NoClassDefFoundError on the next try), not an Exception: caught, so the
 * screen can offer to try again rather than the app ending at launch. Other Errors (out of memory) are left to end the
 * app. Each failure is logged under [tag], so it isn't lost when the screen shows only
 * words. Call it on [SwiftThread], where every Swift call runs: reading the error and logging it call into Swift too.
 */
fun <T> bridgeCall(
    tag: String,
    call: () -> T,
): BridgeResult<T> =
    try {
        BridgeResult.Ok(call())
    } catch (failure: Exception) {
        val problem = SwiftProcess.core?.problem(failure)
        // Swift's error says its own case and words, so the log has them with the exception.
        val words = if (problem != null) "Swift said no, shown as $problem" else "A call into Swift failed"
        Log.w(tag, words, loggable(failure))
        BridgeResult.Failed(problem ?: BridgeProblem.Unexpected)
    } catch (failure: LinkageError) {
        Log.w(tag, "Swift's library didn't load", failure)
        BridgeResult.Failed(BridgeProblem.Unexpected)
    }

/**
 * What the log gets for [failure]. The JSON library's words quote the value it stopped at, whatever [BridgeJson] asks of it, so what's
 * left is where that was. A key that's missing has no value to quote.
 */
@OptIn(ExperimentalSerializationApi::class)
internal fun loggable(failure: Exception): Exception {
    if (failure !is SerializationException || failure is MissingFieldException) return failure
    val at = (failure as? JsonDecodingException)?.path
    val words = "JSON that isn't what its type says" + if (at != null) ", at $at" else ""
    return SerializationException(words).apply { stackTrace = failure.stackTrace }
}

/**
 * [call] on [SwiftThread], through [bridgeCall]: the hop every bridge makes, so a caller on any dispatcher (a
 * ViewModel's main-thread scope) never touches Swift itself. Cancelling the caller doesn't stop a call that has begun.
 */
suspend fun <T> swiftCall(
    tag: String,
    call: () -> T,
): BridgeResult<T> = withContext(SwiftThread.dispatcher) { bridgeCall(tag, call) }

/** Swift's JSON read strictly with [BridgeJson]: a key the type lacks, or one it needs and lacks, throws. */
inline fun <reified T> bridgeJson(json: String): T = BridgeJson.decodeFromString(json)
