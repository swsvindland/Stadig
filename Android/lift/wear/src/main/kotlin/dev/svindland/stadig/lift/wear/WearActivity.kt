package dev.svindland.stadig.lift.wear

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.wear.compose.material3.AppScaffold
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.TextLayoutDirection
import dev.svindland.stadig.lift.shared.newSampleSessionViewModel
import dev.svindland.stadig.swift.DeviceZone

/** Stadig Lift on a watch: the phone's sample session over the same Swift engine, a set at a time. */
class WearActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            WearTheme(accent = Ink.lift) {
                TextLayoutDirection {
                    AppScaffold {
                        // Held by the activity's ViewModel store, so a recreate keeps the same session and the same set.
                        val model = viewModel { newSampleSessionViewModel() }
                        WearSetScreen(model)
                    }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        // A zone change the process slept through: the broadcast only reaches a running process.
        DeviceZone.check()
    }
}
