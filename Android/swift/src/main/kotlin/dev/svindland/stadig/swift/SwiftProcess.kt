package dev.svindland.stadig.swift

import android.content.Context
import android.system.Os
import java.io.File

/**
 * The environment Swift reads in an app's process, which has neither variable until this sets them. `TMPDIR` is the
 * app's cache folder, where Foundation's temporary directory then points (Android has no `/tmp`, and an app can write
 * nowhere outside its own folders); `TZ` is the phone's zone ([DeviceZone]). Both go in before any Swift loads:
 * Foundation caches the zone it first reads, and a `setenv` while Swift runs could race its `getenv` (Bionic's can move
 * `environ`), which is why every later change runs on [SwiftThread].
 *
 * Call [start] first thing in `Application.onCreate`, before anything that calls into Swift. Nothing in the app may
 * reach Swift before that: a ContentProvider runs before `onCreate`, so one added later must not call into Swift, or
 * must make this call itself first.
 */
object SwiftProcess {
    private var started = false

    /**
     * Sets `TMPDIR`, then starts [DeviceZone], which sets `TZ`, synchronously, on the calling thread: nothing else is
     * reading the environment yet. Safe to call again; only the first call sets anything, so a later one never races
     * Foundation's `getenv` on [SwiftThread].
     */
    @Synchronized
    fun start(context: Context) {
        if (started) return
        started = true
        Os.setenv("TMPDIR", context.cacheDir.path, true)
        DeviceZone.start(context)
    }
}

/**
 * Where Stadig Lift keeps its records: `lift.sqlite` in the app's `noBackupFilesDir`, which Android's Auto Backup never
 * carries. Swift's `LiftStore` creates it on first use.
 */
fun liftStorePath(context: Context): String = File(context.noBackupFilesDir, "lift.sqlite").path
