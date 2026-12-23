package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall
import org.swift.swiftkit.core.SwiftArena

/**
 * Stadig Macro's app model as Kotlin sees it: each call returns Swift's answer or the problem it had (a file a newer app
 * wrote is [dev.svindland.stadig.swift.BridgeProblem.NewerData]), and never throws. Every call carries the moment and the
 * zone id it is for, because Swift reads no clock and no zone of its own. Swift's handle isn't safe to share between threads,
 * so each call hops to SwiftThread inside the bridge; [close] is plain and runs on SwiftThread.
 */
interface MacroAppBridge {
    /**
     * Whether the person has set up, the writes made so far, and today in [zoneId]. Reading may save the week's check-in or
     * a plan's change, which moves the revision.
     */
    suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus>

    /** Setup's screen for [request]. Saves nothing. */
    suspend fun onboarding(
        request: MacroOnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOnboardingScreen>

    /** Saves [answers] and starts the assessment, once however often it is asked; returns the status after. */
    suspend fun completeOnboarding(
        answers: MacroOnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus>

    /** Frees what Swift holds. Call it on SwiftThread; the bridge isn't used afterwards, and a second call does nothing. */
    fun close()
}

/**
 * The bridge over MacroCore's `MacroApp`: the store at [path] (or in memory), the records, the analysis and setup's rules, all
 * Swift's. JSON goes across in both directions and is decoded strictly ([BridgeJson]). The object is built on first use, so on
 * SwiftThread, and a failed open (a newer file) is tried again on the next call.
 */
class RealMacroAppBridge(
    path: String,
    inMemory: Boolean,
) : MacroAppBridge {
    private val app = SwiftHandle<MacroApp>(open = { arena: SwiftArena -> MacroApp.init(path, inMemory, arena) })

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> =
        swiftCall(TAG) { bridgeJson<MacroAppStatus>(app.use { it.statusJSON(nowMillis, zoneId) }) }

    override suspend fun onboarding(
        request: MacroOnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOnboardingScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroOnboardingScreen>(app.use { it.onboardingJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun completeOnboarding(
        answers: MacroOnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(answers)
            bridgeJson<MacroAppStatus>(app.use { it.completeOnboarding(sent, nowMillis, zoneId) })
        }

    override fun close() = app.close()

    private companion object {
        const val TAG = "RealMacroAppBridge"
    }
}
