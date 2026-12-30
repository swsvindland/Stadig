package dev.svindland.stadig.macro

import android.app.Application
import android.content.ComponentCallbacks2
import android.util.Log
import dev.svindland.stadig.alerts.AppForeground
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.numberLocale
import dev.svindland.stadig.design.strings
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.catalog.DebugCatalogs
import dev.svindland.stadig.macro.catalog.phoneRegion
import dev.svindland.stadig.macro.outside.DueReminder
import dev.svindland.stadig.macro.outside.MacroChannels
import dev.svindland.stadig.macro.outside.OutsideFile
import dev.svindland.stadig.macro.outside.OutsideWindow
import dev.svindland.stadig.macro.outside.ReminderNotices
import dev.svindland.stadig.macro.outside.Reminders
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroModels
import dev.svindland.stadig.macro.shared.MacroStoreChoice
import dev.svindland.stadig.macro.shared.NoCatalogs
import dev.svindland.stadig.macro.shared.PutAwayPreferences
import dev.svindland.stadig.macro.shared.PutAwayStore
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.macro.shared.ReminderText
import dev.svindland.stadig.macro.swift.MacroSwift
import dev.svindland.stadig.macro.swift.macroStorePath
import dev.svindland.stadig.swift.DeviceZone
import dev.svindland.stadig.swift.SwiftProcess
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import java.io.File
import java.time.ZoneId

class MacroApplication : Application() {
    // The application's own scope: the models live as long as the process, so nothing cancels it. A debug launch's
    // `-seedSampleData` and `-skipOnboarding` run in it too, so a rotation in the middle can't leave either half done.
    internal val scope = MainScope()

    /** The folder of every catalog. A restore doesn't bring it and erasing everything leaves it, as nothing in it is the person's. */
    private val catalogFolder by lazy { File(noBackupFilesDir, "catalogs") }

    /** The packaged foods and the supplements' labels, as a debug build has them. */
    private val debugCatalogs by lazy { if (BuildConfig.DEBUG) DebugCatalogs(catalogFolder) else null }

    /** The clock that the model and the reminders read, now or later: a device test sets its own, and puts this back. */
    @Volatile internal var clock: () -> Long = System::currentTimeMillis

    /** The reminders outside the app's window. An alarm that started the process gives them too, from what's written down. */
    internal val reminders by lazy {
        Reminders(
            file = OutsideFile(File(noBackupFilesDir, "outside/reminders.json")),
            alarm = DueReminder(this),
            shade = ReminderNotices(this),
            clock = { this.clock() },
            zone = ZoneId::systemDefault,
            text = { ReminderText.doses(it, inTextLocale().resources.strings(), numberLocale()) },
            files = Dispatchers.IO,
            log = { Log.w("Reminders", it) },
        )
    }

    /** USDA's foods, copied out of the assets for this install as a model first opens: Swift opens them as a file. */
    private val catalog by lazy {
        val installed = packageManager.getPackageInfo(packageName, 0).lastUpdateTime
        CatalogFile(catalogFolder, key = installed.toString()) { assets.open("usda.db") }
    }

    private val models =
        MacroModels { store, tellsOutside ->
            MacroAppModel(
                bridge =
                    RealMacroAppBridge(
                        macroStorePath(this),
                        catalogPath = { catalog.path() },
                        region = { phoneRegion() },
                        inMemory = store == MacroStoreChoice.InMemory,
                    ),
                clock = { this.clock() },
                zone = DeviceZone.zone,
                checkZone = { DeviceZone.check().join() },
                scope = scope,
                putAwayStore =
                    if (store == MacroStoreChoice.InMemory) {
                        PutAwayStore.NONE
                    } else {
                        PutAwayPreferences(getSharedPreferences("main", MODE_PRIVATE))
                    },
                // Neither file comes with this version.
                packs = debugCatalogs ?: NoCatalogs,
                region = { phoneRegion() },
                outside = if (tellsOutside) OutsideWindow(reminders) else null,
                inFront = { AppForeground.inFront },
            )
        }

    override fun onCreate() {
        super.onCreate()
        // TMPDIR and TZ have to be in the environment before any Swift loads (SwiftProcess says why). Nothing here loads it:
        // this process may have been started only to serve the other app a file (SharedFilesProvider).
        SwiftProcess.start(this, MacroSwift)
        MacroChannels.create(this)
    }

    /** From the moment the app is out of sight, search holds nothing it can find again. */
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) models.releaseMemory()
    }

    /** `-catalogs <state>`: what a debug build says of the big catalogs, null for what's so. */
    internal fun pretendCatalogs(state: String?) {
        debugCatalogs?.pretend(state)
    }

    /**
     * The app model for [store]. [freshLaunch] is the activity's `savedInstanceState == null`: a fresh debug launch
     * with `-inMemoryStore` gets a new in-memory model, one without it the file's (reopened if an in-memory one was
     * held), and a recreate keeps the model it has. [tellsOutside]: what shows outside the window goes by it, for as long as the model
     * is kept. See [MacroModels].
     */
    fun model(
        store: MacroStoreChoice,
        freshLaunch: Boolean,
        tellsOutside: Boolean = false,
    ): MacroAppModel =
        // A release build never takes an in-memory store, whatever the caller passes: the person's data is the file's.
        models.model(if (BuildConfig.DEBUG) store else MacroStoreChoice.File, freshLaunch, tellsOutside)
}
