package dev.svindland.stadig.lift

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.shared.newSampleSessionViewModel
import dev.svindland.stadig.swift.DeviceZone

/** Stadig Lift on a phone: for now one screen, a sample session over the Swift engine, a set at a time. */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            StadigTheme(accent = Ink.lift) {
                // Held by the activity's ViewModel store, so a rotation, a resize or recreate() keeps the same
                // session and the same set; a new one is built only when the process is.
                val model = viewModel { newSampleSessionViewModel() }
                SampleSessionScreen(model)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        // A zone change the process slept through: the broadcast only reaches a running process.
        DeviceZone.check()
    }
}
