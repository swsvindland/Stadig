package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/** The big catalogs, and what a barcode is by them: a part of [MacroAppBridge], which says what every call has in common. */
interface MacroCatalogBridge {
    /**
     * Opens the packaged foods and the supplements' labels where they are now, and lets go of one that isn't given any more. One that can't
     * be opened is left out, and the app works without it. The same again changes nothing. The app opens
     * them by [MacroAppModel.openCatalogs], which has the pages that search ask again.
     */
    suspend fun openCatalogs(request: MacroCatalogsOpen): BridgeResult<MacroCatalogsOpened>

    /** What a typed barcode is. Nothing is saved. */
    suspend fun barcode(
        request: MacroBarcodeAsk,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroBarcodeAnswer>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroCatalogBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroCatalogBridge {
    override suspend fun openCatalogs(request: MacroCatalogsOpen): BridgeResult<MacroCatalogsOpened> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroCatalogsOpened>(app.use { it.openCatalogsJSON(sent) })
        }

    override suspend fun barcode(
        request: MacroBarcodeAsk,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroBarcodeAnswer> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MacroBarcodeAnswer>(app.use { it.barcodeJSON(sent, nowMillis, zoneId) })
        }

    private companion object {
        const val TAG = "RealMacroCatalogBridge"
    }
}
