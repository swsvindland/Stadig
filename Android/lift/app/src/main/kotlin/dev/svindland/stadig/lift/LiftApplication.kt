package dev.svindland.stadig.lift

import android.app.Application
import android.content.res.Configuration
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.files.AppFiles
import dev.svindland.stadig.health.healthSync
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.rest.AlarmManagerRestAlarm
import dev.svindland.stadig.lift.rest.PreferencesRestRecord
import dev.svindland.stadig.lift.rest.RestAlarmClock
import dev.svindland.stadig.lift.rest.RestAlarmReceiver
import dev.svindland.stadig.lift.rest.RestChannel
import dev.svindland.stadig.lift.session.SessionChannel
import dev.svindland.stadig.lift.session.SessionNotification
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.LiftModels
import dev.svindland.stadig.lift.shared.LiftStoreChoice
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.RunningSession
import dev.svindland.stadig.lift.widget.NextSessionWidgets
import dev.svindland.stadig.sharing.sharedFolder
import dev.svindland.stadig.sharing.tellOfSharedFiles
import dev.svindland.stadig.swift.DeviceZone
import dev.svindland.stadig.swift.LiftSwift
import dev.svindland.stadig.swift.SwiftProcess
import dev.svindland.stadig.swift.liftStorePath
import dev.svindland.stadig.widgets.widgetWork
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.launch
import androidx.work.Configuration as WorkConfiguration

class LiftApplication :
    Application(),
    WorkConfiguration.Provider {
    // The application's own scope: the models live as long as the process, so nothing cancels it. A debug launch's
    // `-skipOnboarding` runs in it too, so a rotation in the middle can't leave it half done.
    internal val scope = MainScope()

    /** The clock every model reads, now or later: a device test sets its own, and puts this back. */
    @Volatile internal var clock: () -> Long = System::currentTimeMillis

    /** The running session outside the app's window. An alarm that started the process draws it too, from what's written down. */
    internal val sessionNotification by lazy { SessionNotification(this, clock = { this.clock() }) }

    internal val restAlarm: RestAlarm by lazy {
        AlarmManagerRestAlarm(
            RestAlarmClock(this),
            PreferencesRestRecord.of(this),
            takeBack = { RestAlarmReceiver.takeBack(this) },
        )
    }

    /** The next session on the home screen. Midnight, a new clock or a restart can have started the process for it, and it loads no Swift. */
    internal val nextSession by lazy { NextSessionWidgets(this, clock = { this.clock() }) }

    /** Only the widget has a use for WorkManager, which asks for this when it's first drawn. */
    override val workManagerConfiguration: WorkConfiguration get() = widgetWork()

    /** The rounds with Health Connect, for the model there is; null before the first. */
    internal var health: LiftHealth? = null
        private set

    private val models =
        LiftModels { store, uiTesting, liveNotice, homeWidget, health ->
            // Its shared files are a folder of its own, which the provider doesn't serve: it reads nobody, and has nothing to tell of.
            val keepsNothing = store == LiftStoreChoice.InMemory
            LiftAppModel(
                // The folder its provider serves from.
                bridge =
                    RealLiftAppBridge(
                        liftStorePath(this),
                        sharedFolder(this).path,
                        inMemory = keepsNothing,
                        wroteShared = { if (!keepsNothing) tellOfSharedFiles(this) },
                    ),
                clock = { this.clock() },
                zone = DeviceZone.zone,
                checkZone = { DeviceZone.check().join() },
                scope = scope,
                // Never asked under -uiTesting: a test's rest mustn't ring on the phone it runs on.
                restAlarm = if (uiTesting) RestAlarm.None else restAlarm,
                inFront = { AppForeground.inFront },
                cameToFront = AppForeground.cameToFront,
                linkToMacro = if (keepsNothing) null else { take -> MacroOnThisPhone(this, take, scope) },
                // A session that nothing is kept of isn't the person's, and would stay in the shade after a test.
                running =
                    if ((store == LiftStoreChoice.File && !uiTesting) || liveNotice) {
                        sessionNotification
                    } else {
                        RunningSession.None
                    },
                homeWidget = if (homeWidget && nextSession.areThere) nextSession else null,
            ).also {
                // A launch that keeps nothing asks the phone's nothing, or a test would read what's somebody's.
                val asksNothing = keepsNothing || uiTesting
                this.health?.close()
                this.health =
                    LiftHealth(it, scope) { core ->
                        healthSync(this, core, LiftHealth.KINDS, scope, { AppForeground.inFront }, asksNothing, health)
                    }
            }
        }

    override fun onCreate() {
        super.onCreate()
        // TMPDIR and TZ have to be in the environment before any Swift loads (SwiftProcess says why). Nothing here loads it:
        // this process may have been started only to serve the other app a file (SharedFilesProvider).
        SwiftProcess.start(this, LiftSwift)
        RestChannel.create(this)
        SessionChannel.create(this)
        // What was made to be shared holds all the person has in the app: it isn't kept past a day.
        scope.launch(Dispatchers.IO) { AppFiles(this@LiftApplication).tidy(System.currentTimeMillis()) }
    }

    /** The person may have made the phone's text larger. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        scope.launch(Dispatchers.Default) { nextSession.fitAgain() }
    }

    /**
     * The app model for [store]. [freshLaunch] is the activity's `savedInstanceState == null`: a fresh debug launch
     * with `-inMemoryStore` gets a new in-memory model, one without it the file's (reopened if an in-memory one was
     * held), and a recreate keeps the model it has. See [LiftModels].
     */
    fun model(
        store: LiftStoreChoice,
        freshLaunch: Boolean,
        uiTesting: Boolean = false,
        liveNotice: Boolean = false,
        homeWidget: Boolean = false,
        health: String? = null,
    ): LiftAppModel =
        // A release build never takes an in-memory store, whatever the caller passes: the person's data is the file's.
        models.model(
            if (BuildConfig.DEBUG) store else LiftStoreChoice.File,
            freshLaunch,
            uiTesting && BuildConfig.DEBUG,
            liveNotice && BuildConfig.DEBUG,
            homeWidget,
            health.takeIf { BuildConfig.DEBUG },
        )
}
