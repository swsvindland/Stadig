package dev.svindland.stadig.lift

import android.app.Application
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftModels
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.swift.DeviceZone
import dev.svindland.stadig.swift.SwiftProcess
import dev.svindland.stadig.swift.liftStorePath
import kotlinx.coroutines.MainScope

class LiftApplication : Application() {
    // The application's own scope: the models live as long as the process, so nothing cancels it. A debug launch's
    // `-skipOnboarding` runs in it too, so a rotation in the middle can't leave it half done.
    internal val scope = MainScope()

    private val models =
        LiftModels { store ->
            LiftAppModel(
                bridge = RealLiftAppBridge(liftStorePath(this), inMemory = store == LiftStoreChoice.InMemory),
                clock = System::currentTimeMillis,
                zone = DeviceZone.zone,
                scope = scope,
                // The platform's rest alarm comes with the rest notification (a later task of the session's).
                restAlarm = RestAlarm.None,
            )
        }

    override fun onCreate() {
        super.onCreate()
        // TMPDIR and TZ have to be in the environment before any Swift loads (SwiftProcess says why).
        SwiftProcess.start(this)
    }

    /**
     * The app model for [store]. [freshLaunch] is the activity's `savedInstanceState == null`: a fresh debug launch
     * with `-inMemoryStore` gets a new in-memory model, one without it the file's (reopened if an in-memory one was
     * held), and a recreate keeps the model it has. See [LiftModels].
     */
    fun model(
        store: LiftStoreChoice,
        freshLaunch: Boolean,
    ): LiftAppModel =
        // A release build never takes an in-memory store, whatever the caller passes: the person's data is the file's.
        models.model(if (BuildConfig.DEBUG) store else LiftStoreChoice.File, freshLaunch)
}
