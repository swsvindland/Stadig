package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * A package read as it's filmed or from a photo, and the food that's made of its label: a part of [MacroAppBridge], which says what every call
 * has in common. Words and where they stand go over it, and never a picture.
 */
interface MacroScanBridge {
    /**
     * Takes what one of the camera's pictures reads, and says what the scan has come to. Nothing is saved. Send them in the order they were
     * taken, one at a time, and none twice: a picture that's sent again counts as two that agree.
     */
    suspend fun scanFrame(
        frame: MacroScanFrame,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroScanScreen>

    /**
     * Ends the scan and opens what it has read. Nothing is saved, and asked again it's the same. There's nothing in the answer when there's
     * nothing to review, or Swift doesn't hold that scan any more.
     */
    suspend fun reviewScan(
        request: MacroScanEnd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelOpened>

    /** Reads a photo of a label: which way to turn it, or what it says, to be checked. Nothing is saved. */
    suspend fun readLabel(
        picture: MacroLabelPicture,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelOpened>

    /** What's to be said of a review with what's typed by now. Nothing is saved. */
    suspend fun labelReview(request: MacroLabelCheck): BridgeResult<MacroLabelReview>

    /** Keeps the food as the person's own, once however often it is asked. */
    suspend fun saveLabelFood(
        save: MacroLabelSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelSaved>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroScanBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroScanBridge {
    override suspend fun scanFrame(
        frame: MacroScanFrame,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroScanScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(frame)
            bridgeJson<MacroScanScreen>(app.use { it.scanFrameJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun reviewScan(
        request: MacroScanEnd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelOpened> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroLabelOpened>(app.use { it.reviewScanJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun readLabel(
        picture: MacroLabelPicture,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelOpened> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(picture)
            bridgeJson<MacroLabelOpened>(app.use { it.readLabelJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun labelReview(request: MacroLabelCheck): BridgeResult<MacroLabelReview> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroLabelReview>(app.use { it.labelReviewJSON(sent) })
        }

    override suspend fun saveLabelFood(
        save: MacroLabelSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelSaved> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(save)
            bridgeJson<MacroLabelSaved>(app.use { it.saveLabelFoodJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroScanBridge"
    }
}
