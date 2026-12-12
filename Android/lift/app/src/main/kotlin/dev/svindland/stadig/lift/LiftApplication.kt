package dev.svindland.stadig.lift

import android.app.Application
import dev.svindland.stadig.swift.SwiftProcess

class LiftApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // TMPDIR and TZ have to be in the environment before any Swift loads (SwiftProcess says why).
        SwiftProcess.start(this)
    }
}
