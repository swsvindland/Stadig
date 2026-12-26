package dev.svindland.stadig.swift

import android.content.Context
import android.system.Os

/** The Swift core this process runs: one an app, given to [SwiftProcess.start] before any Swift loads. */
interface SwiftCore {
    /** Has Foundation read the zone again; its own id for it. Call it on [SwiftThread]. */
    fun systemZoneChanged(): String

    /** The problem a screen shows for this core's own error; null when [failure] isn't one. Call it on [SwiftThread]. */
    fun problem(failure: Exception): BridgeProblem?
}

/**
 * The environment Swift reads in an app's process, which has neither variable until this sets them. `TMPDIR` is the
 * app's cache folder, where Foundation's temporary directory then points (Android has no `/tmp`, and an app can write
 * nowhere outside its own folders); `TZ` is the phone's zone ([DeviceZone]). Both go in before any Swift loads:
 * Foundation caches the zone it first reads, and a `setenv` while Swift runs could race its `getenv` (Bionic's can move
 * `environ`), which is why every later change runs on [SwiftThread].
 *
 * Call [start] first thing in `Application.onCreate`, before anything that calls into Swift. Nothing in the app may
 * reach Swift before that: a ContentProvider runs before `onCreate`, so one must not call into Swift, or must make this
 * call itself first. The one there is, `:sharing`'s, never calls it. [start] loads no Swift either, so a process that was
 * started only to serve a file or to ring a rest's end does without it.
 */
object SwiftProcess {
    private var started = false

    /**
     * The core this process runs: [DeviceZone.start]'s, so null before it. For tests too, which swap in a fake: no
     * library loads on the JVM.
     */
    @Volatile
    internal var core: SwiftCore? = null

    /**
     * Sets `TMPDIR`, then starts [DeviceZone], which sets `TZ`, synchronously, on the calling thread: nothing else is
     * reading the environment yet. Safe to call again; only the first call sets anything, so a later one never races
     * Foundation's `getenv` on [SwiftThread]. [core] is the app's own, which every [bridgeCall] asks from then on.
     */
    @Synchronized
    fun start(
        context: Context,
        core: SwiftCore,
    ) {
        if (started) return
        started = true
        Os.setenv("TMPDIR", context.cacheDir.path, true)
        DeviceZone.start(context, core)
    }
}
