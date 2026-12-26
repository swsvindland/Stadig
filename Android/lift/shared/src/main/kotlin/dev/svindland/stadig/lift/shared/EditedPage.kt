package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.OwnProblems
import dev.svindland.stadig.swift.ProblemPlace
import dev.svindland.stadig.swift.SheetCalls
import dev.svindland.stadig.swift.SheetEditor
import dev.svindland.stadig.swift.SheetState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException

/** What an [EditedPage] shows, and the taps on it that its screen doesn't have yet. */
data class EditedState<out Screen, out Tap>(
    val sheet: SheetState<Screen>,
    val taps: List<Tap>,
) {
    /** For the page around it. With something on it, the root says what failed. */
    val page: PageState<Screen> get() = PageState(sheet.screen, sheet.problem?.problem.takeIf { sheet.screen == null })
}

/** A page as its saved state has it, for a process that's made again. */
@Serializable
private data class KeptPage<Screen>(
    val screen: Screen,
    /** Swift hadn't answered the last of what's on it. */
    val waiting: Boolean,
)

/**
 * One of Settings' pages that edits something and has no Save: it's saved as it's left, and as the app is. The app model has it, and not
 * the page's ViewModel, since it can still be on its way to Swift when the page has gone. Opened again before that's through, or after
 * it failed, the page goes on from what was on it.
 */
internal class EditedPage<Request, Draft, Screen, Tap : Any>(
    private val scope: CoroutineScope,
    private val place: ProblemPlace,
    private val calls: SheetCalls<Request, Draft, Screen>,
    private val opening: Request,
    private val save: (Draft) -> Request,
    screens: KSerializer<Screen>,
    private val tapped: (Tap) -> Any = { it },
) {
    private val kept = KeptPage.serializer(screens)
    private val shown = MutableStateFlow<EditedState<Screen, Tap>>(NOTHING)
    val state: StateFlow<EditedState<Screen, Tap>> = shown.asStateFlow()

    /** For the changes; null before the page has first been opened. */
    var editor: SheetEditor<Request, Draft, Screen, Tap>? = null
        private set

    /** The pages that show it: one that's opened again while the one before still fades, or one in each of two windows. */
    private var opened = 0

    /** The page is opened. A process that was made again has nothing here, and goes on from what the page's saved state has ([keepsake]). */
    fun open(keepsake: String?) {
        opened += 1
        if (editor?.reopen() == true) return
        // One that never got its first answer can still be tried again from where it's said, and would show what's stored over this one.
        editor?.close()
        val before = keepsake?.let(::read)
        shown.value = NOTHING
        val editor =
            SheetEditor(
                scope,
                OwnProblems(place),
                calls,
                opening,
                answered = before?.screen,
                show = { sheet, taps -> shown.value = EditedState(sheet, taps) },
                tapped = tapped,
                finished = {},
            )
        this.editor = editor
        editor.open()
        when (before?.waiting) {
            // Not only asked for: Swift may never have read what's typed there, and the page has to be saved for it.
            true -> editor.change({ it }, request = calls.show)

            false -> editor.ask()

            null -> Unit
        }
    }

    /** What the page's saved state should have of what's shown now. */
    fun keepsake(): String? {
        val sheet = shown.value.sheet
        return sheet.screen?.let { BridgeJson.encodeToString(kept, KeptPage(it, sheet.waiting)) }
    }

    /** Saves what's changed, and goes on. */
    fun keep() {
        editor?.keep(save)
    }

    /** A page of it has gone. With the last of them it's saved, and over. */
    fun close() {
        opened -= 1
        if (opened > 0) return
        keep()
        editor?.close()
    }

    /** Null for one that an older version of the app kept. */
    private fun read(keepsake: String): KeptPage<Screen>? =
        try {
            BridgeJson.decodeFromString(kept, keepsake)
        } catch (_: SerializationException) {
            null
        }

    private companion object {
        val NOTHING: EditedState<Nothing, Nothing> =
            EditedState(SheetState(screen = null, problem = null, saving = false), taps = emptyList())
    }
}
