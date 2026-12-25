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
)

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
    private var openings = 0

    /**
     * The page is opened. It's given which opening this is, to [close]. A process that was made again has nothing here, and goes on from
     * what the page's saved state has ([keepsake]).
     */
    fun open(keepsake: String?): Int {
        openings += 1
        if (editor?.reopen() == true) return openings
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
        return openings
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

    /** The page has gone, and is saved. One that's opened again as the one before it still fades is that one's no longer. */
    fun close(opening: Int) {
        if (opening != openings) return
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
