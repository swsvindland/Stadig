package dev.svindland.stadig.macro.swift

import android.content.Context
import dev.svindland.stadig.macro.core.MacroCore
import dev.svindland.stadig.macro.core.MacroCoreError
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.SwiftCore
import dev.svindland.stadig.swift.SwiftProcess
import dev.svindland.stadig.swift.SwiftThread
import dev.svindland.stadig.swift.bridgeCall
import java.io.File

/** Stadig Macro's Swift core, MacroCore: what its apps give [SwiftProcess.start]. */
object MacroSwift : SwiftCore {
    override fun systemZoneChanged(): String = MacroCore.systemZoneChanged()

    override fun problem(failure: Exception): BridgeProblem? = (failure as? MacroCoreError)?.problem()
}

/**
 * The problem a screen shows for MacroCore's error. Exhaustive over the generated discriminator, so a case added in
 * Swift fails this compile until it's given one. Reading the discriminator is a call into Swift: run this on
 * [SwiftThread], as [bridgeCall] does.
 */
fun MacroCoreError.problem(): BridgeProblem =
    when (discriminator) {
        MacroCoreError.Discriminator.UNKNOWNTIMEZONE -> BridgeProblem.InvalidInput

        MacroCoreError.Discriminator.STORAGE -> BridgeProblem.Storage

        MacroCoreError.Discriminator.NEWERDATA -> BridgeProblem.NewerData

        MacroCoreError.Discriminator.INVALIDREQUEST -> BridgeProblem.InvalidInput

        // Java's type allows it; the generated getter indexes the enum, so it never happens.
        null -> BridgeProblem.Unexpected
    }

/**
 * Where Stadig Macro keeps its records: `macro.sqlite` in the app's `noBackupFilesDir`, which Android's Auto Backup
 * never carries.
 */
fun macroStorePath(context: Context): String = File(context.noBackupFilesDir, "macro.sqlite").path
