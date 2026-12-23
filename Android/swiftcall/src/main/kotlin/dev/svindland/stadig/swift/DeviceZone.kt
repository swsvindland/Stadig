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

    private val current = MutableStateFlow(ZoneId.systemDefault().id)

    /**
     * The zone Foundation uses: what ViewModels watch to recompute "today". It starts as Kotlin's own id
     * (`ZoneId.systemDefault()`), and from the first [apply] it is the id Swift last said.
     */
    val zone: StateFlow<String> = current.asStateFlow()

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
                SwiftThread.scope.launch { apply(id) }
            }
        }

    /**
     * Sets `TZ` from the phone's zone, synchronously, and listens for changes, which it tells [core]. Safe to call
     * again: the first core stays.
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
     * For a change the process slept through (a receiver that didn't run): call from `onResume`. The comparison reads
     * the environment, so it runs on [SwiftThread] with every other `setenv`: Bionic's can move `environ`, and a
     * `getenv` on the main thread meanwhile would read freed memory. The job ends once [zone] is the phone's, for a caller
     * whose next call must be in it; a check that failed has been logged, and ends it too.
     */
    fun check(): Job =
        SwiftThread.scope.launch {
            // The JVM keeps its default, and around a change it can still be the zone before, which this would then put back
            // over the broadcast's. Cleared, it is read from the phone again, as Android itself does on a change.
            TimeZone.setDefault(null)
            val id = ZoneId.systemDefault().id
            if (Os.getenv("TZ") != id) apply(id)
        }

    /**
     * Makes [zoneId] the zone Foundation uses and returns the zone Foundation says it now has. Device tests in other
     * modules set a zone through this too.
     */
    suspend fun apply(zoneId: String): String =
        withContext(SwiftThread.dispatcher) {
            val core = checkNotNull(SwiftProcess.core) { "No Swift core was started to tell about the zone $zoneId" }
            Os.setenv("TZ", zoneId, true)
            val answer = core.systemZoneChanged()
            if (answer != zoneId) Log.w(TAG, "Foundation doesn't know the zone $zoneId and uses $answer")
            current.value = answer
            answer
        }
}
