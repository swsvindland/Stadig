package dev.svindland.stadig.lift.shared

/**
 * The next session on the phone's home screen. The model hands it Swift's text after the answers that change what there is to say
 * ([LiftAppModel]), and it's drawn from that with the app closed.
 */
fun interface HomeWidget {
    /** [text] is a [WidgetScreen] as Swift wrote it. */
    suspend fun show(text: String)
}
