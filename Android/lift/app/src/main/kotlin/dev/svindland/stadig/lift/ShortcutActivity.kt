package dev.svindland.stadig.lift

import android.app.Activity
import android.os.Bundle
import dev.svindland.stadig.lift.shared.LiftLink

/**
 * What the icon's shortcut opens: nothing to see, and gone once it has opened the app ([linkIntent]). Android empties the task that a shortcut
 * from a file goes to. Sent to [MainActivity] outright, that would close the app that's open, with what's typed on its pages, so this one has
 * a task of its own.
 */
class ShortcutActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        LiftLink.of(intent.action)?.let { startActivity(linkIntent(this, it)) }
        finish()
    }
}
