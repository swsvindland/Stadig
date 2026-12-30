package dev.svindland.stadig.macro

import android.app.Application
import android.content.ComponentCallbacks2
import dev.svindland.stadig.macro.catalog.CatalogFile
import dev.svindland.stadig.macro.catalog.phoneRegion
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroCatalogsOpen
import dev.svindland.stadig.macro.shared.MacroModels
import dev.svindland.stadig.macro.shared.MacroStoreChoice
import dev.svindland.stadig.macro.shared.PutAwayPreferences
import dev.svindland.stadig.macro.shared.PutAwayStore
import dev.svindland.stadig.macro.shared.RealMacroAppBridge
import dev.svindland.stadig.macro.swift.MacroSwift
import dev.svindland.stadig.macro.swift.macroStorePath
import dev.svindland.stadig.swift.DeviceZone
import dev.svindland.stadig.swift.SwiftProcess
import kotlinx.coroutines.MainScope
import java.io.File

class MacroApplication : Application() {
    // The application's own scope: the models live as long as the process, so nothing cancels it. A debug launch's
    // `-seedSampleData` and `-skipOnboarding` run in it too, so a rotation in the middle can't leave either half done.
    internal val scope = MainScope()

    /** USDA's foods, copied out of the assets for this install as a model first opens: Swift opens them as a file. */
    private val catalog by lazy {
        val installed = packageManager.getPackageInfo(packageName, 0).lastUpdateTime
        CatalogFile(File(noBackupFilesDir, "catalogs"), key = installed.toString()) { assets.open("usda.db") }
    }

    private val models =
        MacroModels { store ->
            MacroAppModel(
                bridge =
                    RealMacroAppBridge(
                        macroStorePath(this),
                        catalogPath = { catalog.path() },
                        region = { phoneRegion() },
                        inMemory = store == MacroStoreChoice.InMemory,
                    ),
                clock = System::currentTimeMillis,
                zone = DeviceZone.zone,
                checkZone = { DeviceZone.check().join() },
                scope = scope,
                putAwayStore =
                    if (store == MacroStoreChoice.InMemory) {
                        PutAwayStore.NONE
                    } else {
                        PutAwayPreferences(getSharedPreferences("main", MODE_PRIVATE))
                    },
                // Neither file comes with this version, and USDA's foods are looked for by the region too.
                bigCatalogs = { MacroCatalogsOpen(foods = null, supplements = null, region = phoneRegion()) },
            )
        }

    override fun onCreate() {
        super.onCreate()
        // TMPDIR and TZ have to be in the environment before any Swift loads (SwiftProcess says why). Nothing here loads it:
        // this process may have been started only to serve the other app a file (SharedFilesProvider).
        SwiftProcess.start(this, MacroSwift)
    }

    /** From the moment the app is out of sight, search holds nothing it can find again. */
    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) models.releaseMemory()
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
