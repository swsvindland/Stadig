package dev.svindland.stadig.macro

import android.app.Application
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroModels
import dev.svindland.stadig.macro.shared.MacroStoreChoice
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.macro.swift.MacroSwift
import dev.svindland.stadig.macro.swift.macroStorePath
import dev.svindland.stadig.swift.DeviceZone
import dev.svindland.stadig.swift.SwiftProcess
import kotlinx.coroutines.MainScope

class MacroApplication : Application() {
    // The application's own scope: the models live as long as the process, so nothing cancels it. A debug launch's
    // `-skipOnboarding` runs in it too, so a rotation in the middle can't leave it half done.
    internal val scope = MainScope()

    private val models =
        MacroModels { store ->
            MacroAppModel(
                bridge = RealMacroAppBridge(macroStorePath(this), inMemory = store == MacroStoreChoice.InMemory),
                clock = System::currentTimeMillis,
                zone = DeviceZone.zone,
                checkZone = { DeviceZone.check().join() },
                scope = scope,
            )
        }

    override fun onCreate() {
        super.onCreate()
        // TMPDIR and TZ have to be in the environment before any Swift loads (SwiftProcess says why).
        SwiftProcess.start(this, MacroSwift)
    }

    /**
     * The app model for [store]. [freshLaunch] is the activity's `savedInstanceState == null`: a fresh debug launch
     * with `-inMemoryStore` gets a new in-memory model, one without it the file's (reopened if an in-memory one was
     * held), and a recreate keeps the model it has. See [MacroModels].
     */
    fun model(
        store: MacroStoreChoice,
        freshLaunch: Boolean,
    ): MacroAppModel =
        // A release build never takes an in-memory store, whatever the caller passes: the person's data is the file's.
        models.model(if (BuildConfig.DEBUG) store else MacroStoreChoice.File, freshLaunch)
}
