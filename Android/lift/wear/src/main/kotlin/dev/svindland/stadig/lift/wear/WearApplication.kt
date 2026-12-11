package dev.svindland.stadig.lift.wear

import android.app.Application
import dev.svindland.stadig.swift.DeviceZone

class WearApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // TZ has to be in the environment before any Swift loads: Foundation reads it once and caches it.
        DeviceZone.start(this)
    }
}
