package dev.svindland.stadig.swift

import android.content.Context
import dev.svindland.stadig.lift.core.LiftCore
import dev.svindland.stadig.lift.core.LiftCoreError
import java.io.File

/** Stadig Lift's Swift core, LiftCore: what its phone and Wear apps give [SwiftProcess.start]. */
object LiftSwift : SwiftCore {
    override fun systemZoneChanged(): String = LiftCore.systemZoneChanged()

    override fun problem(failure: Exception): BridgeProblem? = (failure as? LiftCoreError)?.problem()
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
 * Where Stadig Lift keeps its records: `lift.sqlite` in the app's `noBackupFilesDir`, which Android's Auto Backup never
 * carries. Swift's `LiftApp` creates it on first use.
 */
fun liftStorePath(context: Context): String = File(context.noBackupFilesDir, "lift.sqlite").path
