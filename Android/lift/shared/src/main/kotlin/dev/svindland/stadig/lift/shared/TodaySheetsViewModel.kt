package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeJson
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** A sheet over Today, and what it was opened on. */
@Serializable
sealed interface TodaySheet {
    /** The period a banner stands for ([LifeModeBannerView.id]), or else a new one of the kind [choice]: "vacation", "crunch", "injury" or "illness". */
    @Serializable
    data class LifeMode(
        val periodID: String?,
        val choice: String?,
    ) : TodaySheet

    /** For a regular class ([DeclaredView.recurringID]), for a week that's being asked about ([WeekQuestionsView.week]), or for now. */
    @Serializable
    data class LogActivity(
        val declaredID: String?,
        val week: String?,
    ) : TodaySheet

    @Serializable
    data object CheckIn : TodaySheet
}

/** What was typed for a benchmark, and which. */
@Serializable
private data class TypedValue(
    val text: String,
    val benchmark: String,
)

/**
 * The sheets Today opens: a life mode, an activity and the check-in, one at a time. Each keeps the rules in [SheetEditor]: a change is
 * shown at once and sent in its turn, and once Swift says that it's saved the sheet is [SheetState.done]: the page takes it down, and
 * [close]s it then.
 *
 * What a sheet shows, and which it is, live in [handle], so a sheet half filled in survives the process being recreated.
 */
class TodaySheetsViewModel(
    private val model: LiftAppModel,
    private val handle: SavedStateHandle,
) : ViewModel() {
    private val open = MutableStateFlow<TodaySheet?>(null)
    private val lifeModeState = MutableStateFlow<SheetState<LifeModeScreen>?>(null)
    private val activityState = MutableStateFlow<SheetState<ActivityScreen>?>(null)
    private val checkInState = MutableStateFlow<SheetState<CheckInScreen>?>(null)

    /** The sheet that's open; null for none. */
    val sheet: StateFlow<TodaySheet?> = open.asStateFlow()

    /** Each is null while its sheet isn't the one that's open. */
    val lifeMode: StateFlow<SheetState<LifeModeScreen>?> = lifeModeState.asStateFlow()
    val activity: StateFlow<SheetState<ActivityScreen>?> = activityState.asStateFlow()
    val checkIn: StateFlow<SheetState<CheckInScreen>?> = checkInState.asStateFlow()

    private var lifeModeEditor: SheetEditor<LifeModeRequest, LifeModeDraftView, LifeModeScreen>? = null
    private var activityEditor: SheetEditor<ActivityRequest, ActivityDraftView, ActivityScreen>? = null
    private var checkInEditor: SheetEditor<CheckInRequest, CheckInDraftView, CheckInScreen>? = null

    private val problems = OwnProblems(model)
    private val place = MutableStateFlow(model.zone.value?.let(ZoneId::of) ?: ZoneId.systemDefault())

    /** Where the person is: what a moment's day and hour are read in, as Swift reads them. */
    val zone: StateFlow<ZoneId> = place.asStateFlow()

    init {
        // On its way to Swift as the process went. The sheet, once it's back, has nothing on its way, and lets go of it.
        val typed = saved<TypedValue>(TYPED_KEY)
        saved<TodaySheet>(SHEET_KEY)?.let(::start)
        typed?.let { typeBenchmark(it.text, it.benchmark) }
        viewModelScope.launch { model.marks.collect { dayIs(it.today) } }
        viewModelScope.launch { model.zone.filterNotNull().collect { place.value = ZoneId.of(it) } }
    }

    /**
     * Opens [sheet], in place of another. The one that's open already stays as it is: two taps before it covers the page. One that's
     * done has left [handle], and is opened anew.
     */
    fun open(sheet: TodaySheet) {
        if (open.value == sheet && SHEET_KEY in handle) return
        close()
        handle[SHEET_KEY] = BridgeJson.encodeToString<TodaySheet>(sheet)
        start(sheet)
    }

    /** Closes the sheet without saving it. A save, an end or a delete that was asked for already still goes. */
    fun close() {
        lifeModeEditor?.close()
        activityEditor?.close()
        checkInEditor?.close()
        gone()
    }

    // A life mode.

    /** A change to the draft that isn't a date: the dials, what hurts, the note, "Until it's better". */
    fun editLifeMode(change: (LifeModeDraftView) -> LifeModeDraftView) = changeLifeMode(moved = null, change)

    /** A day as the contract has it, "2026-12-16". The end gives way if it has to. */
    fun moveStart(day: String) = changeLifeMode(moved = "start") { it.copy(start = day) }

    fun moveEnd(day: String) = changeLifeMode(moved = "end") { it.copy(end = day) }

    /** Whether [joint] hurts. One that's ticked is on both sides until one of them is picked. */
    fun tickJoint(joint: String) =
        editInjury { injury ->
            val others = injury.parts.filter { it.joint != joint }
            val hurts = others.size == injury.parts.size
            injury.copy(parts = if (hurts) others + InjuredPartView(joint, "both") else others)
        }

    fun pickSide(
        joint: String,
        side: String,
    ) = editInjury { injury ->
        injury.copy(parts = injury.parts.map { if (it.joint == joint) it.copy(side = side) else it })
    }

    fun saveLifeMode() = finishLifeMode("save")

    fun endLifeMode() = finishLifeMode("end")

    fun deleteLifeMode() = finishLifeMode("delete")

    private fun editInjury(change: (InjuryDraftView) -> InjuryDraftView) =
        editLifeMode { it.copy(injury = it.injury?.let(change)) }

    private fun changeLifeMode(
        moved: String?,
        change: (LifeModeDraftView) -> LifeModeDraftView,
    ) {
        lifeModeEditor?.change(change) { lifeModeRequest("show", it, moved) }
    }

    private fun finishLifeMode(action: String) {
        lifeModeEditor?.finish { lifeModeRequest(action, it, moved = null) }
    }

    // An activity.

    fun editActivity(change: (ActivityDraftView) -> ActivityDraftView) {
        activityEditor?.change(change) { activityRequest(save = false, draft = it) }
    }

    fun saveActivity() {
        activityEditor?.finish { activityRequest(save = true, draft = it) }
    }

    // The check-in.

    /** The place of the answer in the test's ratings; null takes it back. */
    fun rate(
        test: String,
        rating: Int?,
    ) = editCheckIn { draft -> draft.changing(test) { it.copy(rating = rating) } }

    fun hurt(
        test: String,
        painful: Boolean,
    ) = editCheckIn { draft -> draft.changing(test) { it.copy(painful = painful) } }

    /** Swift times a hold when it's asked to, so a start or a stop that failed isn't sent again later: the person is told, and taps it again. */
    fun startHold(test: String) = changeCheckIn(CHECK_IN.copy(changed = "holdStart", test = test), keeps = false)

    /** Stop, and the end of the longest hold there is (the page's `holdEndsAtMillis`). */
    fun stopHold(test: String) = changeCheckIn(CHECK_IN.copy(changed = "holdStop", test = test), keeps = false)

    /** Swift sees that the value was entered for another, and drops it. */
    fun pickBenchmark(id: String) = editCheckIn { it.copy(benchmark = id) }

    /** "Record it". Off, a number that's still to be read is left out with the rest: read again, it would switch it on. */
    fun recordIt(on: Boolean) {
        if (!on) handle.remove<String>(TYPED_KEY)
        editCheckIn { it.copy(recordTime = on) }
    }

    fun setMinutes(minutes: Int) = editCheckIn { it.copy(minutes = minutes) }

    fun setSeconds(seconds: Int) = editCheckIn { it.copy(seconds = seconds) }

    /**
     * What is in the metres' or floors' field, as typed; nothing clears it. [benchmark] is the one the field was for when it was
     * typed in. A field that's still being typed in sends it before [saveCheckIn].
     *
     * It's in no draft until Swift has read it, so it's kept beside the one there is for a process that's made again.
     */
    fun typeBenchmark(
        text: String,
        benchmark: String,
    ) {
        if (checkInEditor == null) return
        handle[TYPED_KEY] = BridgeJson.encodeToString(TypedValue(text, benchmark))
        changeCheckIn(CHECK_IN.copy(changed = "value", text = text, benchmark = benchmark))
    }

    fun saveCheckIn() {
        checkInEditor?.finish { CHECK_IN.copy(save = true, draft = it) }
    }

    private fun editCheckIn(change: (CheckInDraftView) -> CheckInDraftView) = changeCheckIn(CHECK_IN, change = change)

    private fun changeCheckIn(
        request: CheckInRequest,
        keeps: Boolean = true,
        change: (CheckInDraftView) -> CheckInDraftView = { it },
    ) {
        checkInEditor?.change(change, keeps) { request.copy(draft = it) }
    }

    private fun CheckInDraftView.changing(
        test: String,
        change: (MobilityEntryView) -> MobilityEntryView,
    ) = copy(tests = tests.map { if (it.test == test) change(it) else it })

    // Opening and closing.

    private fun start(sheet: TodaySheet) {
        open.value = sheet
        when (sheet) {
            is TodaySheet.LifeMode -> {
                val opening =
                    LifeModeRequest(
                        "show",
                        sheet.periodID,
                        sheet.choice,
                        draft = null,
                        moved = null,
                        toggle = null,
                        query = null,
                    )
                val calls =
                    SheetCalls(
                        model::lifeMode,
                        { it.draft },
                        { screen, draft -> screen.copy(draft = draft) },
                        { it.done },
                        show = { lifeModeRequest("show", it, moved = null) },
                        // A new one of the kind that's made again is the same one: the first mustn't be saved beside it.
                        about = { sheet },
                    )
                lifeModeEditor = editor(calls, opening, saved(SCREEN_KEY), lifeModeState)
                lifeModeEditor?.open()
            }

            is TodaySheet.LogActivity -> {
                val opening =
                    ActivityRequest(save = false, sheet.declaredID, startMillis = null, sheet.week, draft = null)
                val calls =
                    SheetCalls(
                        model::activity,
                        { it.draft },
                        { screen, draft -> screen.copy(draft = draft) },
                        { it.done },
                        show = { activityRequest(save = false, draft = it) },
                        // Another activity is another, except a regular class on the day it's held.
                        about = { draft -> draft.declaredID?.let { it to day(draft.startMillis) } ?: draft.id },
                    )
                activityEditor = editor(calls, opening, saved(SCREEN_KEY), activityState)
                activityEditor?.open()
            }

            TodaySheet.CheckIn -> {
                val calls =
                    SheetCalls(
                        model::checkIn,
                        { it.draft },
                        { screen, draft -> screen.copy(draft = draft) },
                        { it.done },
                        show = { CHECK_IN.copy(draft = it) },
                        about = { sheet },
                    )
                checkInEditor = editor(calls, CHECK_IN, saved(SCREEN_KEY), checkInState)
                checkInEditor?.open()
            }
        }
    }

    /** What Swift says of a draft goes by the day, so a sheet that's open on another than it was asked for on is asked for again. */
    private fun dayIs(today: String) {
        val before = handle.get<String>(DAY_KEY)
        if (before == today) return
        handle[DAY_KEY] = today
        if (before == null) return
        lifeModeEditor?.ask()
        activityEditor?.ask()
        checkInEditor?.ask()
    }

    /** The day a moment falls on; the draft's own day, as Swift logs it. */
    private fun day(millis: Long): LocalDate = Instant.ofEpochMilli(millis).atZone(zone.value).toLocalDate()

    private inline fun <Request, Draft, reified Screen> editor(
        calls: SheetCalls<Request, Draft, Screen>,
        opening: Request,
        restored: Screen?,
        state: MutableStateFlow<SheetState<Screen>?>,
    ) = SheetEditor(
        viewModelScope,
        problems,
        calls,
        opening,
        restored,
        show = { shown ->
            state.value = shown
            shown.screen?.let { handle[SCREEN_KEY] = BridgeJson.encodeToString(it) }
            if (!shown.waiting) handle.remove<String>(TYPED_KEY)
        },
        finished = {
            // If the process goes before the sheet is down, there's nothing to come back to.
            forget()
            state.value = state.value?.copy(done = true)
        },
    )

    /** Nothing is open any more. */
    private fun gone() {
        forget()
        open.value = null
        lifeModeState.value = null
        activityState.value = null
        checkInState.value = null
    }

    /** Nothing more is sent from the sheet, and it doesn't come back. */
    private fun forget() {
        lifeModeEditor = null
        activityEditor = null
        checkInEditor = null
        handle.remove<String>(SHEET_KEY)
        handle.remove<String>(SCREEN_KEY)
        handle.remove<String>(TYPED_KEY)
    }

    override fun onCleared() = problems.letGo()

    /** What a recreated process had; null for nothing, and for what an app from before an update wrote in another shape. */
    private inline fun <reified Saved> saved(key: String): Saved? =
        try {
            handle.get<String>(key)?.let { BridgeJson.decodeFromString<Saved>(it) }
        } catch (_: SerializationException) {
            null
        }

    private companion object {
        const val SHEET_KEY = "sheet"
        const val SCREEN_KEY = "sheetScreen"
        const val DAY_KEY = "sheetDay"
        const val TYPED_KEY = "sheetTyped"

        /** A request with nothing named: it opens the check-in, and with a draft it takes a plain change. */
        val CHECK_IN =
            CheckInRequest(
                save = false,
                changed = null,
                test = null,
                text = null,
                benchmark = null,
                draft = null,
            )

        fun lifeModeRequest(
            action: String,
            draft: LifeModeDraftView,
            moved: String?,
        ) = LifeModeRequest(
            action,
            periodID = null,
            choice = null,
            draft = draft,
            moved = moved,
            toggle = null,
            query = null,
        )

        fun activityRequest(
            save: Boolean,
            draft: ActivityDraftView,
        ) = ActivityRequest(save, declaredID = null, startMillis = null, week = null, draft = draft)
    }
}
