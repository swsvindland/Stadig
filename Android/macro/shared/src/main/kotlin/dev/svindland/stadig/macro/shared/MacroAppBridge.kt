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
 *
 * What a screen's own work asks is an interface of its own that this one takes in ([MacroLogBridge], [MacroFoodBridge],
 * [MacroAmountBridge], [MacroLoggerBridge], [MacroMealBridge], [MacroPlanBridge], [MacroWeightBridge],
 * [MacroTargetsBridge], [MacroLifeBridge], [MacroProgressBridge], [MacroOwnFoodsBridge], [MacroSettingsBridge], [MacroDataBridge],
 * [MacroTrackersBridge], [MacroFastBridge], [MacroStackBridge], [MacroOutsideBridge]), with its real one over the same handle.
 */
interface MacroAppBridge :
    MacroLogBridge,
    MacroFoodBridge,
    MacroAmountBridge,
    MacroLoggerBridge,
    MacroMealBridge,
    MacroPlanBridge,
    MacroWeightBridge,
    MacroTargetsBridge,
    MacroLifeBridge,
    MacroProgressBridge,
    MacroOwnFoodsBridge,
    MacroSettingsBridge,
    MacroDataBridge,
    MacroTrackersBridge,
    MacroFastBridge,
    MacroStackBridge,
    MacroOutsideBridge,
    MacroCatalogBridge,
    MacroScanBridge {
    /**
     * Whether the person has set up, the writes and analyses made so far, and today in [zoneId]. Reading may save the week's check-in or
     * a plan's change, which moves the revision.
     */
    suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus>

    /**
     * Today: what's left of its calories and macros, where the plan is, and the week. Reading may save what [status] may.
     */
    suspend fun today(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTodayScreen>

    /** Setup's screen for [request]. Saves nothing. */
    suspend fun onboarding(
        request: MacroOnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOnboardingScreen>

    /**
     * Saves the answers and starts the assessment, under the person's own targets if they set any, once however often it is asked;
     * returns the status after.
     */
    suspend fun completeOnboarding(
        finish: MacroOnboardingFinish,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus>

    /**
     * Fills an empty store with the sample person as [seed] asks, and returns the status after; a store with anything of
     * somebody's in it is left as it is. For debug builds: a release build never calls it.
     */
    suspend fun debugSeed(
        seed: MacroDebugSeed,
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
 *
 * [catalogPath] gives the USDA catalog's file, or null when there is none to give: then no food is found, and all else works. It
 * is asked as the object is built, on SwiftThread, so it may take the time to copy the file there first. [region] is the phone's then, as
 * in a [MacroCatalogsOpen].
 */
class RealMacroAppBridge private constructor(
    private val app: SwiftHandle<MacroApp>,
) : MacroAppBridge,
    MacroLogBridge by RealMacroLogBridge(app),
    MacroFoodBridge by RealMacroFoodBridge(app),
    MacroAmountBridge by RealMacroAmountBridge(app),
    MacroLoggerBridge by RealMacroLoggerBridge(app),
    MacroMealBridge by RealMacroMealBridge(app),
    MacroPlanBridge by RealMacroPlanBridge(app),
    MacroWeightBridge by RealMacroWeightBridge(app),
    MacroTargetsBridge by RealMacroTargetsBridge(app),
    MacroLifeBridge by RealMacroLifeBridge(app),
    MacroProgressBridge by RealMacroProgressBridge(app),
    MacroOwnFoodsBridge by RealMacroOwnFoodsBridge(app),
    MacroSettingsBridge by RealMacroSettingsBridge(app),
    MacroDataBridge by RealMacroDataBridge(app),
    MacroTrackersBridge by RealMacroTrackersBridge(app),
    MacroFastBridge by RealMacroFastBridge(app),
    MacroStackBridge by RealMacroStackBridge(app),
    MacroOutsideBridge by RealMacroOutsideBridge(app),
    MacroCatalogBridge by RealMacroCatalogBridge(app),
    MacroScanBridge by RealMacroScanBridge(app) {
    constructor(
        path: String,
        catalogPath: () -> String?,
        region: () -> String,
        inMemory: Boolean,
    ) : this(
        SwiftHandle<MacroApp>(
            open = { arena: SwiftArena -> MacroApp.init(path, catalogPath().orEmpty(), region(), inMemory, arena) },
        ),
    )

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> =
        swiftCall(TAG) { bridgeJson<MacroAppStatus>(app.use { it.statusJSON(nowMillis, zoneId) }) }

    override suspend fun today(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTodayScreen> =
        swiftCall(TAG) { bridgeJson<MacroTodayScreen>(app.use { it.todayJSON(nowMillis, zoneId) }) }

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
        finish: MacroOnboardingFinish,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(finish)
            bridgeJson<MacroAppStatus>(app.use { it.completeOnboarding(sent, nowMillis, zoneId) })
        }

    override suspend fun debugSeed(
        seed: MacroDebugSeed,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(seed)
            bridgeJson<MacroAppStatus>(app.use { it.debugSeed(sent, nowMillis, zoneId) })
        }

    override fun close() = app.close()

    private companion object {
        const val TAG = "RealMacroAppBridge"
    }
}
