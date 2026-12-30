package dev.svindland.stadig.lift.health

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.design.TextLayoutDirection
import dev.svindland.stadig.design.inTextLocale
import dev.svindland.stadig.design.resolve

/**
 * What Stadig Lift uses of Health Connect and what for, which Health Connect opens from its sheet and from the app's page there, and without
 * which it gives an app nothing. Somebody can be here before setup, and nothing on it is theirs: it's words alone, and calls no Swift.
 */
class HealthReasonsActivity : ComponentActivity() {
    override fun attachBaseContext(newBase: Context) = super.attachBaseContext(newBase.inTextLocale())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            StadigTheme(accent = Ink.lift) {
                TextLayoutDirection {
                    Box(Modifier.background(Ink.ground.resolve()).semantics { testTagsAsResourceId = true }) {
                        HealthReasonsPage(LiftHealth.KINDS, onBack = ::finish)
                    }
                }
            }
        }
    }
}
