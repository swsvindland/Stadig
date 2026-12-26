package dev.svindland.stadig.swift

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.system.Os
import android.util.Log
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.ZoneId
import java.util.TimeZone

/**
 * Keeps Foundation on the phone's time zone. An app's process has no `TZ`, and without one Foundation follows
 * neither the phone's zone nor its daylight saving, so "today" would be wrong. Kotlin sets `TZ` and then tells
 * Swift to drop the zone and calendar it cached.
 *
 * The first `setenv` runs in [start], from `Application.onCreate`, before any Swift loads, so nothing can be
 * reading the environment. Every later one runs on [SwiftThread] right before the call that tells Foundation,
 * so `setenv` never races Foundation's `getenv`.
 *
 * A process-lifetime singleton on purpose: its receiver is registered on the application context in [start]
 * and never unregistered, because the zone has to be followed for as long as the process lives and there is
 * no owner whose end would be the right time to stop.
 */
object DeviceZone {
    private const val TAG = "DeviceZone"

    private val current = MutableStateFlow<String?>(null)

    /**
     * The zone Foundation uses: what the app models give every call into Swift, and watch to read "today" again. Null until
     * Swift's first answer, which the first [check] asks for; after it, the id Swift last said (P129). So a zone newer than
     * Foundation's own tables never goes to Swift under a name it would refuse.
     */
    val zone: StateFlow<String?> = current.asStateFlow()

    /**
     * The phone's id that [zone] is Swift's answer to; null while there is none, or since a change that failed. What [check]
     * goes by: `TZ` is set before Swift is told, so after a change Swift refused it would say there was nothing left to do.
     * Read and written on [SwiftThread] only.
     */
    private var applied: String? = null

    private var started = false

    private val receiver =
        object : BroadcastReceiver() {
            override fun onReceive(
                context: Context,
                intent: Intent,
            ) {
                // The extra comes first: ActivityThread resets the JVM's default zone on this same broadcast, and
                // ZoneId.systemDefault() can still be the old zone when this receiver runs.
                val id = intent.getStringExtra(Intent.EXTRA_TIMEZONE) ?: ZoneId.systemDefault().id
                phoneMoved(id)
            }
        }

    /**
     * Sets `TZ` from the phone's zone, synchronously, and listens for changes, which it tells [core]. It asks Swift
     * nothing, which would load its library: a process started only to serve a shared file to the other app (P257) comes
     * through here too, and needs none. Safe to call again: the first core stays.
     */
    @Synchronized
    fun start(
        context: Context,
        core: SwiftCore,
    ) {
        if (started) return
        // Before the receiver, whose first change needs it.
        SwiftProcess.core = core
        Os.setenv("TZ", ZoneId.systemDefault().id, true)
        val application = context.applicationContext
        val filter = IntentFilter(Intent.ACTION_TIMEZONE_CHANGED)
        // System broadcasts arrive whatever the flag says; API 33 and later ask for it to be spelled out.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            application.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            application.registerReceiver(receiver, filter)
        }
        // Last, so a start that threw can be tried again rather than counted as done.
        started = true
    }

    /**
     * [zone]'s first answer. Where Swift can't give one (its library didn't load), the phone's own id stands in: every call
     * waits for the zone, and one that goes fails with a problem its screen can say, with Try again, where one that never went
     * would leave the page blank. The failure still reaches the log, and the next [check] asks Swift again.
     */
    private suspend fun askFirst(zoneId: String) {
        try {
            apply(zoneId)
        } finally {
            current.compareAndSet(null, zoneId)
        }
    }

    /**
     * The first one asks Swift for its zone, so nothing may wait for [zone] without a check before it. Each one after is for a
     * change the process slept through (a receiver that didn't run), or one that failed: call from `onResume`. It runs on
     * [SwiftThread], behind every change already on its way there. The job ends once [zone] is the phone's, for a caller whose
     * next call must be in it; a check that failed has been logged, and ends it too, never without a zone. The next one
     * tries again.
     */
    fun check(): Job =
        SwiftThread.scope.launch {
            // The JVM keeps its default, and around a change it can still be the zone before, which this would then put back
            // over the broadcast's. Cleared, it is read from the phone again, as Android itself does on a change.
            TimeZone.setDefault(null)
            val id = ZoneId.systemDefault().id
            when {
                current.value == null -> askFirst(id)
                applied != id -> apply(id)
            }
        }

    /**
     * What the broadcast does. Before Swift's first answer that is nothing: telling Swift would load it, and the check that
     * asks first reads the phone's zone for itself.
     */
    internal fun phoneMoved(zoneId: String): Job =
        SwiftThread.scope.launch {
            if (current.value != null) apply(zoneId)
        }

    /**
     * Makes [zoneId] the zone Foundation uses and returns the zone Foundation says it now has. Device tests in other
     * modules set a zone through this too.
     */
    suspend fun apply(zoneId: String): String =
        withContext(SwiftThread.dispatcher) {
            val core = checkNotNull(SwiftProcess.core) { "No Swift core was started to tell about the zone $zoneId" }
            // Until Swift has answered, no zone is applied: neither this one nor the one `TZ` was before.
            applied = null
            Os.setenv("TZ", zoneId, true)
            val answer = core.systemZoneChanged()
            if (answer != zoneId) Log.w(TAG, "Foundation doesn't know the zone $zoneId and uses $answer")
            applied = zoneId
            current.value = answer
            answer
        }

    /** As in a process that hasn't started: for tests, which share one. Call it on [SwiftThread]. */
    @Synchronized
    internal fun forget() {
        started = false
        applied = null
        current.value = null
    }
}
