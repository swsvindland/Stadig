package dev.svindland.stadig.lift

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.core.SampleSession
import dev.svindland.stadig.lift.shared.RealSessionBridge
import dev.svindland.stadig.lift.shared.SampleSessionViewModel
import java.time.ZoneId

/** Stadig Lift on a phone: for now one screen, a sample session over the Swift engine, a set at a time. */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            StadigTheme(accent = Ink.lift) {
                // Held by the activity's ViewModel store, so a rotation, a resize or recreate() keeps the same
                // session and the same set; a new one is built only when the process is.
                val model =
                    viewModel {
                        val clock = { System.currentTimeMillis() }
                        val startMillis = clock()
                        val timeZoneID = ZoneId.systemDefault().id
                        SampleSessionViewModel(
                            bridge = RealSessionBridge { arena -> SampleSession.init(startMillis, timeZoneID, arena) },
                            clock = clock,
                        )
                    }
                SampleSessionScreen(model)
            }
        }
    }
}
