package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.lift.core.LiftApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall
import org.swift.swiftkit.core.SwiftArena

/**
 * Stadig Lift's app model as a screen's ViewModel sees it: each call returns Swift's answer or the problem it had (a
 * file a newer app wrote is [dev.svindland.stadig.swift.BridgeProblem.NewerData]), and never throws. Every call carries
 * the moment and the zone id it is for, because Swift reads no clock and no zone of its own. Swift's handle isn't safe
 * to share between threads, so each call hops to SwiftThread inside the bridge; [close] is plain and runs on SwiftThread.
 */
interface LiftAppBridge {
    /** Whether the person has set up, the writes made so far, and today in [zoneId]. */
    suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /** Onboarding's screen for [request]: the answers normalized, and everything the step shows. */
    suspend fun onboarding(
        request: OnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<OnboardingScreen>

    /** Saves [answers] and makes the assessment block, once however often it is asked; returns the status after. */
    suspend fun completeOnboarding(
        answers: OnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /** Today for the moment and zone: the date, the week, today's session and its note. An empty screen before onboarding. */
    suspend fun today(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen>

    /** Frees what Swift holds. Call it on SwiftThread; the bridge isn't used afterwards, and a second call does nothing. */
    fun close()
}

/**
 * The bridge over LiftCore's `LiftApp`: the store at [path] (or in memory), the records, the analysis and onboarding's
 * rules, all Swift's. JSON goes across in both directions and is decoded strictly ([BridgeJson]). The object is built
 * on first use, so on SwiftThread, and a failed open (a newer file) is tried again on the next call.
 */
class RealLiftAppBridge(
    path: String,
    inMemory: Boolean,
) : LiftAppBridge {
    private val app = SwiftHandle<LiftApp>(open = { arena: SwiftArena -> LiftApp.init(path, inMemory, arena) })

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> = swiftCall(TAG) { bridgeJson<AppStatus>(app.use { it.statusJSON(nowMillis, zoneId) }) }

    override suspend fun onboarding(
        request: OnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<OnboardingScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<OnboardingScreen>(app.use { it.onboardingJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun completeOnboarding(
        answers: OnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(answers)
            bridgeJson<AppStatus>(app.use { it.completeOnboarding(sent, nowMillis, zoneId) })
        }

    override suspend fun today(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> =
        // 0 is the block's own length: picking a shorter session is a later task's.
        swiftCall(TAG) { bridgeJson<TodayScreen>(app.use { it.todayJSON(0, nowMillis, zoneId) }) }

    override fun close() = app.close()

    private companion object {
        const val TAG = "RealLiftAppBridge"
    }
}
