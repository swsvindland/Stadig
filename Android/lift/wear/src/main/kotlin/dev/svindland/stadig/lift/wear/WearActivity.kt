package dev.svindland.stadig.lift.wear

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.wear.compose.material3.AppScaffold
import androidx.wear.compose.material3.TimeText
import androidx.wear.compose.material3.TimeTextDefaults
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.TextLayoutDirection
import dev.svindland.stadig.design.clockHas24Hours
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.lift.shared.newSampleSessionViewModel
import dev.svindland.stadig.swift.DeviceZone

/** Stadig Lift on a watch: the phone's sample session over the same Swift engine, a set at a time. */
class WearActivity : ComponentActivity() {
    /** Before anything is shown: the text is in English, in the watch's region, as the phone app's is. */
    override fun attachBaseContext(newBase: Context) = super.attachBaseContext(newBase.inTextLocale())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            WearTheme(accent = Ink.lift) {
                TextLayoutDirection {
                    // The clock over the page would ask the window for its hours, and the window is in English.
                    val hours =
                        with(TimeTextDefaults) { if (clockHas24Hours()) TimeFormat24Hours else TimeFormat12Hours }
                    AppScaffold(timeText = { TimeText(timeSource = TimeTextDefaults.rememberTimeSource(hours)) }) {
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
