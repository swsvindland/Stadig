package dev.svindland.stadig.swift

import android.util.Log
import dev.svindland.stadig.lift.core.LiftCoreError
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json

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

    /** The store couldn't be opened, read or written (LiftCoreError.storage, with SQLite's words in the log). */
    Storage,

    /** The store's file was written by a newer version of the app, and is left as it was (LiftCoreError.newerData). */
    NewerData,

    /** Anything else: a Swift error with no type, JSON that doesn't match the contract, a library that didn't load. */
    Unexpected,
}

/**
 * How every bridge reads the screen state Swift sends (BridgeJSON.swift): strictly, so a key one side has and the
 * other doesn't fails to decode rather than being dropped. Swift leaves a nil out, and Kotlin writes a null the same
 * way, so a missing key is a null.
 */
val BridgeJson: Json =
    Json {
        ignoreUnknownKeys = false
        explicitNulls = false
    }

/**
 * The problem a screen shows for LiftCore's error. Exhaustive over the generated discriminator, so a case added in
 * Swift fails this compile until it's given one. Reading the discriminator is a call into Swift: run this on
 * [SwiftThread], as [bridgeCall] does.
 */
fun LiftCoreError.problem(): BridgeProblem =
    when (discriminator) {
        LiftCoreError.Discriminator.UNKNOWNRATING -> BridgeProblem.InvalidInput

        LiftCoreError.Discriminator.UNKNOWNTIMEZONE -> BridgeProblem.InvalidInput

        LiftCoreError.Discriminator.STORAGE -> BridgeProblem.Storage

        LiftCoreError.Discriminator.NEWERDATA -> BridgeProblem.NewerData

        LiftCoreError.Discriminator.INVALIDREQUEST -> BridgeProblem.InvalidInput

        // Java's type allows it; the generated getter indexes the enum, so it never happens.
        null -> BridgeProblem.Unexpected
    }

/**
 * Runs [call], a call into Swift and what reads its answer, and returns its value, or the problem it threw: LiftCore's
 * error through [problem], anything else as [BridgeProblem.Unexpected]. That includes a library that didn't load,
 * which the JVM throws as a [LinkageError] (UnsatisfiedLinkError, then NoClassDefFoundError on the next try), not an
 * Exception: caught, so the screen can offer to try again rather than the app ending at launch. Other Errors (out of
 * memory) are left to end the app. Each failure is logged under [tag], so it isn't lost when the screen shows only
 * words. Call it on [SwiftThread], where every Swift call runs: reading the error and logging it call into Swift too.
 */
fun <T> bridgeCall(
    tag: String,
    call: () -> T,
): BridgeResult<T> =
    try {
        BridgeResult.Ok(call())
    } catch (error: LiftCoreError) {
        val problem = error.problem()
        Log.w(tag, "Swift said no: ${error.discriminator}, shown as $problem", error)
        BridgeResult.Failed(problem)
    } catch (failure: Exception) {
        Log.w(tag, "A call into Swift failed", failure)
        BridgeResult.Failed(BridgeProblem.Unexpected)
    } catch (failure: LinkageError) {
        Log.w(tag, "Swift's library didn't load", failure)
        BridgeResult.Failed(BridgeProblem.Unexpected)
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
