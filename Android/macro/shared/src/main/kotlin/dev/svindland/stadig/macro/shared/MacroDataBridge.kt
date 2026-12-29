package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.macro.core.MacroApp
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall

/**
 * What a person takes with them, and brings back: a part of [MacroAppBridge], which says what every call has in common. The files are made
 * in a folder of the caller's, which is made if it isn't there, and are the caller's to keep or share. Each goes through all there is, on
 * the one Swift thread, so a screen asked for meanwhile waits for it.
 */
interface MacroDataBridge {
    /** Writes a backup of everything into [folder], whole or not at all. */
    suspend fun makeBackup(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroBackupMade>

    /**
     * Merges the backup at [path] into what there is, the newest of each record winning. A file that can't be restored is an answer that
     * says why, and with that or a failure the store is as it was.
     */
    suspend fun restoreBackup(
        path: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroRestoreAnswer>

    /** Writes the CSV files into a folder of the day's own in [folder], in the place of any that were made earlier that day. */
    suspend fun makeCsv(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroCSVMade>

    /** Erases everything, and returns the status after it: nobody is set up. For debug builds: a release build never calls it. */
    suspend fun debugErase(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus>
}

/** The same over the [app] that [RealMacroAppBridge] opens. */
internal class RealMacroDataBridge(
    private val app: SwiftHandle<MacroApp>,
) : MacroDataBridge {
    override suspend fun makeBackup(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroBackupMade> =
        swiftCall(TAG) { bridgeJson<MacroBackupMade>(app.use { it.makeBackupJSON(folder, nowMillis, zoneId) }) }

    override suspend fun restoreBackup(
        path: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroRestoreAnswer> =
        swiftCall(TAG) { bridgeJson<MacroRestoreAnswer>(app.use { it.restoreBackupJSON(path, nowMillis, zoneId) }) }

    override suspend fun makeCsv(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroCSVMade> =
        swiftCall(TAG) { bridgeJson<MacroCSVMade>(app.use { it.makeCSVJSON(folder, nowMillis, zoneId) }) }

    override suspend fun debugErase(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> =
        swiftCall(TAG) { bridgeJson<MacroAppStatus>(app.use { it.debugErase(nowMillis, zoneId) }) }

    private companion object {
        const val TAG = "RealMacroDataBridge"
    }
}
