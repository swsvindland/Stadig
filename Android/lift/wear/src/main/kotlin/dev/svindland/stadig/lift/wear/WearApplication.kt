package dev.svindland.stadig.lift.wear

import android.app.Application
import dev.svindland.stadig.swift.LiftSwift
import dev.svindland.stadig.swift.SwiftProcess

class WearApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // TMPDIR and TZ have to be in the environment before any Swift loads (SwiftProcess says why).
        SwiftProcess.start(this, LiftSwift)
    }
}
