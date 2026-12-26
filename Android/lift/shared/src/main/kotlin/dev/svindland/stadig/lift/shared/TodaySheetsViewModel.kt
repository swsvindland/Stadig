package dev.svindland.stadig.lift.shared

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.OwnProblems
import dev.svindland.stadig.swift.SheetCalls
import dev.svindland.stadig.swift.SheetEditor
import dev.svindland.stadig.swift.SheetState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.update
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

/** The exercises an injury touches, while their list is open over its sheet. */
data class InjuryList(
    /** What's typed in its search; "" for nothing yet. */
    val query: String,
    /** The rows for [query]. Those of what was typed before it stay until Swift has answered; null until it has answered once. */
    val exercises: List<InjuryExerciseView>?,
) {
    /**
     * Which rows there are, in order. One that was set aside by hand, and loads nothing that hurts, goes once it's allowed, and those
     * under it move up: the second tap of a double one would land on an exercise the person didn't mean. A tap that fails moves them all
     * too, since the sheet's problem ([SheetState.problem]) is said above them, and so does one that puts it right. The list holds taps
     * back as this or that problem changes: both together are what it gives `ignoringSecondTap`.
     */
    val places: List<String>? = exercises?.map { it.exerciseID }
}

/**
 * What a life mode's save is of, whichever page its sheet was opened from: the period, or the kind of a new one. A new vacation that's
 * made again is made in place of the first, which mustn't be saved beside it; a new injury is something else that happened.
 */
private data class LifeModeSave(
    val periodID: String?,
    /** Null with a [periodID], which stays the same one whatever becomes of it. */
    val newKind: String?,
)

/** An editor of one of these sheets. What's tapped in one is an injury's exercise. */
private typealias TodayEditor<Request, Draft, Screen> = SheetEditor<Request, Draft, Screen, InjuryChangeView>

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

    private val injuryListState = MutableStateFlow<InjuryList?>(null)

    /**
     * Null while the injury's list is closed. The rows are here alone, never in [lifeMode]'s screen. What couldn't be read or sent from
     * the list is the sheet's, so it shows [lifeMode]'s problem, with its Try again.
     */
    val injuryList: StateFlow<InjuryList?> = injuryListState.asStateFlow()

    /** Counts the life modes' sheets opened, and the lists: the answer to a request from an older one has none of the open one's rows. */
    private var lifeModes = 0
    private var listing = 0

    private var lifeModeEditor: TodayEditor<LifeModeRequest, LifeModeDraftView, LifeModeScreen>? = null
    private var activityEditor: TodayEditor<ActivityRequest, ActivityDraftView, ActivityScreen>? = null
    private var checkInEditor: TodayEditor<CheckInRequest, CheckInDraftView, CheckInScreen>? = null

    /** What was saved last, by [StatusMark.revision]; null until it's known. */
    private var revision: Long? = null

    private val problems = OwnProblems(model)
    private val place = MutableStateFlow(model.zone.value?.let(ZoneId::of) ?: ZoneId.systemDefault())

    /** Where the person is: what a moment's day and hour are read in, as Swift reads them. */
    val zone: StateFlow<ZoneId> = place.asStateFlow()

    init {
        // On its way to Swift as the process went. The sheet, once it's back, has nothing on its way, and lets go of it.
        val typed = saved<TypedValue>(TYPED_KEY)
        saved<TodaySheet>(SHEET_KEY)?.let(::start)
        typed?.let { typeBenchmark(it.text, it.benchmark) }
        viewModelScope.launch { model.marks.collect(::nowAt) }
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

    /**
     * Whether a save, an end or a delete of the sheet is out. Nothing is changed any more then: it would be shown, and go with the sheet
     * without being in what's saved.
     */
    private val StateFlow<SheetState<*>?>.isSaving get() = value?.saving == true

    /** Closes the sheet without saving it. A save, an end or a delete that was asked for already still goes. */
    fun close() {
        lifeModeEditor?.close()
        activityEditor?.close()
        checkInEditor?.close()
        gone()
    }

    /** The person has seen what the sheet that's open couldn't do, and there's nothing to try again. */
    fun dismissProblem() {
        val state = lifeModeState.value ?: activityState.value ?: checkInState.value
        state?.problem?.let(model::dismiss)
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
        if (lifeMode.isSaving) return
        lifeModeEditor?.change(change) { lifeModeRequest("show", it, moved = moved) }
    }

    private fun finishLifeMode(action: String) {
        lifeModeEditor?.finish { draft, _ -> lifeModeRequest(action, draft) }
    }

    // The injury's list of exercises.

    /** Opens it over the injury's sheet, with nothing searched for. Open already, it stays as it is. */
    fun openInjuryList() {
        val injury =
            lifeModeState.value
                ?.screen
                ?.draft
                ?.injury
        if (injury != null && injuryListState.value == null) list("")
    }

    /** What's in its search, as typed. */
    fun searchInjuryList(query: String) {
        val open = injuryListState.value ?: return
        if (query != open.query) list(query)
    }

    /**
     * A tap on a row, which says what should be true: [out] is what the row that was tapped didn't say ([InjuryExerciseView.out]). The
     * row says it once Swift has answered, and Save keeps it with the rest of the sheet.
     */
    fun ruleOut(
        exerciseID: String,
        out: Boolean,
    ) {
        if (injuryListState.value != null) tap(InjuryChangeView(exerciseID, out))
    }

    /** Closes the list, and leaves the sheet under it. What was tapped is in the sheet's draft, or on its way there. */
    fun closeInjuryList() {
        handle.remove<String>(QUERY_KEY)
        injuryListState.value = null
    }

    /** Asks for the rows for [query], in a list that's opened now or was open. */
    private fun list(query: String) {
        val editor = lifeModeEditor ?: return
        val open = injuryListState.value
        if (open == null) listing += 1
        handle[QUERY_KEY] = query
        injuryListState.value = InjuryList(query, open?.exercises)
        editor.ask()
    }

    private fun tap(change: InjuryChangeView) {
        if (lifeMode.isSaving) return
        lifeModeEditor?.tap(change) { lifeModeRequest("show", it, change = change) }
    }

    /**
     * Every request of the sheet numbered [opening] has the list's query for as long as that's open. One that has closed can still have
     * a save to send, and the list that's open by then isn't its own.
     *
     * The rows stop here, at the list: there are a hundred of them, and what the editor has is what's kept in [handle].
     */
    private suspend fun askLifeMode(
        request: LifeModeRequest,
        opening: Int,
    ): BridgeResult<LifeModeScreen> {
        val from = listing
        val query = injuryListState.value?.query.takeIf { opening == lifeModes }
        val answer = model.lifeMode(request.copy(query = query))
        if (answer !is BridgeResult.Ok) return answer
        // A list that's opened anew has none of the last one's rows, and what's typed since is asked for next.
        if (query != null && from == listing) {
            injuryListState.update { if (it?.query == query) it.copy(exercises = answer.value.exercises) else it }
        }
        return BridgeResult.Ok(answer.value.copy(exercises = null))
    }

    // An activity.

    fun editActivity(change: (ActivityDraftView) -> ActivityDraftView) {
        if (activity.isSaving) return
        activityEditor?.change(change) { activityRequest(save = false, draft = it) }
    }

    fun saveActivity() {
        activityEditor?.finish { draft, _ -> activityRequest(save = true, draft = draft) }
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
        if (checkIn.isSaving) return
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
        if (checkInEditor == null || checkIn.isSaving) return
        handle[TYPED_KEY] = BridgeJson.encodeToString(TypedValue(text, benchmark))
        changeCheckIn(CHECK_IN.copy(changed = "value", text = text, benchmark = benchmark))
    }

    fun saveCheckIn() {
        checkInEditor?.finish { draft, _ -> CHECK_IN.copy(save = true, draft = draft) }
    }

    private fun editCheckIn(change: (CheckInDraftView) -> CheckInDraftView) = changeCheckIn(CHECK_IN, change = change)

    private fun changeCheckIn(
        request: CheckInRequest,
        keeps: Boolean = true,
        change: (CheckInDraftView) -> CheckInDraftView = { it },
    ) {
        if (checkIn.isSaving) return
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
                val number = ++lifeModes
                val opening =
                    LifeModeRequest(
                        "show",
                        sheet.periodID,
                        sheet.choice,
                        draft = null,
                        moved = null,
                        change = null,
                        query = null,
                    )
                val calls =
                    SheetCalls(
                        { request: LifeModeRequest -> askLifeMode(request, number) },
                        { it.draft },
                        { screen, draft -> screen.copy(draft = draft) },
                        { it.done != null },
                        show = { lifeModeRequest("show", it) },
                        about = { LifeModeSave(sheet.periodID, it.kind.takeIf { sheet.periodID == null }) },
                    )
                val before = saved<LifeModeScreen>(SCREEN_KEY)
                // Read now: what the editor shows first lets go of the taps.
                val taps = saved<List<InjuryChangeView>>(TAPS_KEY).orEmpty()
                val query = handle.remove<String>(QUERY_KEY)
                lifeModeEditor = editor(calls, opening, before, lifeModeState)
                lifeModeEditor?.open()
                // They were this draft's. One that couldn't be read is opened afresh, without them.
                if (before != null) {
                    query?.let(::list)
                    taps.forEach(::tap)
                }
            }

            is TodaySheet.LogActivity -> {
                val opening =
                    ActivityRequest(save = false, sheet.declaredID, startMillis = null, sheet.week, draft = null)
                val calls =
                    SheetCalls(
                        model::activity,
                        { it.draft },
                        { screen, draft -> screen.copy(draft = draft) },
                        { it.done != null },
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
                        { it.done != null },
                        show = { CHECK_IN.copy(draft = it) },
                        about = { sheet },
                    )
                checkInEditor = editor(calls, CHECK_IN, saved(SCREEN_KEY), checkInState)
                checkInEditor?.open()
            }
        }
    }

    /**
     * What Swift says of a draft goes by the day, so a sheet that's open on another than it was asked for on is asked for again. The
     * check-in is too when something was saved: it says when the tape was last taken, whose own sheet may be down before its Save is
     * answered, or tried again.
     */
    private fun nowAt(mark: StatusMark) {
        val day = handle.get<String>(DAY_KEY)
        val before = revision
        handle[DAY_KEY] = mark.today
        revision = mark.revision
        val anotherDay = day != null && day != mark.today
        if (anotherDay) {
            lifeModeEditor?.ask()
            activityEditor?.ask()
        }
        if (anotherDay || (before != null && before != mark.revision)) checkInEditor?.ask()
    }

    /** The day a moment falls on; the draft's own day, as Swift logs it. */
    private fun day(millis: Long): LocalDate = Instant.ofEpochMilli(millis).atZone(zone.value).toLocalDate()

    private inline fun <Request, Draft, reified Screen> editor(
        calls: SheetCalls<Request, Draft, Screen>,
        opening: Request,
        restored: Screen?,
        state: MutableStateFlow<SheetState<Screen>?>,
    ): TodayEditor<Request, Draft, Screen> =
        SheetEditor(
            viewModelScope,
            problems,
            calls,
            opening,
            restored,
            show = { shown, taps ->
                state.value = shown
                shown.screen?.let { handle[SCREEN_KEY] = BridgeJson.encodeToString(it) }
                // Those that were answered are in the draft, which is in the screen above.
                if (taps.isEmpty()) {
                    handle.remove<String>(TAPS_KEY)
                } else {
                    handle[TAPS_KEY] = BridgeJson.encodeToString(taps)
                }
                if (!shown.waiting) handle.remove<String>(TYPED_KEY)
            },
            tapped = { it.exerciseID },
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
        injuryListState.value = null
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
        handle.remove<String>(QUERY_KEY)
        handle.remove<String>(TAPS_KEY)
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
        const val QUERY_KEY = "sheetQuery"
        const val TAPS_KEY = "sheetTaps"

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

        /** Without the list's query, which goes with it as it's sent (`askLifeMode`). */
        fun lifeModeRequest(
            action: String,
            draft: LifeModeDraftView,
            moved: String? = null,
            change: InjuryChangeView? = null,
        ) = LifeModeRequest(
            action,
            periodID = null,
            choice = null,
            draft = draft,
            moved = moved,
            change = change,
            query = null,
        )

        fun activityRequest(
            save: Boolean,
            draft: ActivityDraftView,
        ) = ActivityRequest(save, declaredID = null, startMillis = null, week = null, draft = draft)
    }
}
