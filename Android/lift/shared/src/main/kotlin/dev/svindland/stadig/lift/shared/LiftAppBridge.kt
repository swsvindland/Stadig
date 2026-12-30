package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.lift.core.LiftApp
import dev.svindland.stadig.swift.BridgeJson
import dev.svindland.stadig.swift.BridgeResult
import dev.svindland.stadig.swift.SwiftHandle
import dev.svindland.stadig.swift.bridgeJson
import dev.svindland.stadig.swift.swiftCall
import org.swift.swiftkit.core.SwiftArena

/**
 * Stadig Lift's app model as a screen's ViewModel sees it: each call returns Swift's answer or the problem it had (a
 * file a newer app wrote is [dev.svindland.stadig.swift.BridgeProblem.NewerData]), and never throws. Every call carries
 * the moment and the zone id it is for, because Swift reads no clock and no zone of its own. Swift's handle isn't safe
 * to share between threads, so each call hops to SwiftThread inside the bridge; [close] is plain and runs on SwiftThread.
 */
interface LiftAppBridge {
    /** Whether the person has set up, the writes made so far, and today in [zoneId]. */
    suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /** Onboarding's screen for [request]: the answers normalized, and everything the step shows. */
    suspend fun onboarding(
        request: OnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<OnboardingScreen>

    /** Saves [answers] and makes the assessment block, once however often it is asked; returns the status after. */
    suspend fun completeOnboarding(
        answers: OnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /**
     * Today for the moment and zone: the date, the week, today's session and its note, or the session in progress. An empty
     * screen before onboarding. [minutes] is Short on time's pick; null (which crosses as 0) is the block's own length.
     */
    suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen>

    /**
     * Saves a tap on Today: the status after it. A tap that no longer applies (the sauna answered, Went on a class that's logged,
     * no deload offered) saves nothing and gives the status as it is.
     */
    suspend fun todayAnswer(
        request: TodayRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /**
     * The life mode sheet after [request]: a period opened, changed, saved, ended or deleted. [LifeModeScreen.done] is the status
     * once it's saved, ended or deleted, and null when nothing was.
     */
    suspend fun lifeMode(
        request: LifeModeRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LifeModeScreen>

    /** The activity sheet after [request], with [ActivityScreen.done] once it's saved. */
    suspend fun activity(
        request: ActivityRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ActivityScreen>

    /**
     * The check-in after [request], with [CheckInScreen.done] once it's saved. Kotlin keeps the draft; Swift's handle keeps only
     * what was refused of the number typed in it.
     */
    suspend fun checkIn(
        request: CheckInRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<CheckInScreen>

    /**
     * Plan for the moment and zone: the block, this week, what's offered and the life modes. Asking changes nothing the
     * person made. The first call after opening, whichever it is, can save: it closes a session left open for hours and moves blocks
     * to end on a Sunday, and each moves the revision. So can any call that works the scores out, which keeps the day's: that moves
     * nothing, as no screen is behind for it.
     */
    suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanScreen>

    /** A day of the block [mesocycleId] in full, with no [PlanDayScreen.day] once either has gone. Asking is as for [plan]. */
    suspend fun planDay(
        mesocycleId: String,
        dayId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanDayScreen>

    /** What a lift in the block can be swapped for until the block ends, in the person's usual gym. Asking is as for [plan]. */
    suspend fun programSwap(
        request: ProgramSwapRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgramSwapScreen>

    /**
     * The next block's sheet after [request]: the phase question, or a plan. Showing one saves nothing, the question's answer is
     * saved at once, and a start saves the plan on screen, once however often it's asked: [NextBlockScreen.done]. One whose plan
     * Swift no longer has, or that rebuilds a block which has changed since, saves nothing and answers a new plan to look at.
     */
    suspend fun nextBlock(
        request: NextBlockRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<NextBlockScreen>

    /** A tap on Plan or an exercise's page that writes; returns the status after. One that changes nothing saves nothing. */
    suspend fun planAnswer(
        answer: PlanAnswer,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /**
     * The page of the exercise [exerciseId]: what it is, the person's record with it and where it stands. Any id has one, also an
     * exercise the library doesn't know. Its buttons go through [planAnswer]. Asking is as for [plan].
     */
    suspend fun exercise(
        exerciseId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ExerciseScreen>

    /**
     * Program's desk: the block running now, or the next one, its weeks across and each day's lifts down. Asking is as for [plan],
     * here and in the four after it.
     */
    suspend fun program(
        request: DeskRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<DeskScreen>

    /**
     * A slot of either block in full, with no [SlotScreen.slot] once it has gone. Its day at another length is worked out to look
     * at, and never saved.
     */
    suspend fun programSlot(
        request: SlotRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SlotScreen>

    /** The block with nothing selected: why it's as it is, and its calendar. */
    suspend fun blockOverview(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BlockOverviewScreen>

    /** The next block in a column beside this one. Swift plans one to look at the first time it's asked since the records changed. */
    suspend fun offeredBlock(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<NextBlockColumnScreen>

    /** The library's list for what's typed and picked. The exercise beside it is [exercise]'s. */
    suspend fun library(
        request: LibraryRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LibraryScreen>

    /** The session in progress for the bar over the tabs, with no [LiveBarScreen.live] without one. Asking is as for [plan]. */
    suspend fun liveBar(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveBarScreen>

    /**
     * What the next session's widget shows, as the text the widget's file holds: Swift's own, which decodes as a [WidgetScreen] or is
     * [dev.svindland.stadig.swift.BridgeProblem.Unexpected] here, where the file that's there can still be kept. Asking is as for [plan].
     * A launch that keeps nothing (`-inMemoryStore`) doesn't ask: its sample lifter would be on somebody's home screen.
     */
    suspend fun widget(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<String>

    /**
     * Progress: Strength and its lifts, the other scores, the ratings and what History has. [range] is what the changes are over,
     * "month" or "year". Asking is as for [plan].
     */
    suspend fun progress(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgressScreen>

    /** Your shape, the six scores in the figure's order, with their changes over [range], as [progress] has them. */
    suspend fun shape(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ShapeScreen>

    /** The page of the score [stat], "endurance", "agility" or "discipline": the others have none. Asking is as for [plan]. */
    suspend fun score(
        stat: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ScoreScreen>

    /** Body: the scores and sizes the tape gives, and every check-in. Asking is as for [plan]. */
    suspend fun body(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BodyScreen>

    /**
     * The tape's sheet after [request], with [MeasurementScreen.done] once it's saved. Kotlin keeps the draft; Swift's handle keeps only
     * what was refused of the numbers typed in it. Deleting one is [recordAnswer]'s.
     */
    suspend fun measurement(
        request: MeasurementRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MeasurementScreen>

    /** Settings. Asking is as for [plan]. */
    suspend fun settings(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SettingsScreen>

    /** One setting as it should be; returns the status after. One that's so already saves nothing. */
    suspend fun setting(
        request: SettingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /**
     * One of the profile's pages after [request], with [ProfileEditScreen.done] once it's saved. Kotlin keeps both halves of the page's
     * copy and what's typed; Swift keeps nothing of it.
     */
    suspend fun profileEdit(
        request: ProfileEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProfileEditScreen>

    /** The gym's page after [request], with [GymEditScreen.done] once it's saved, as [profileEdit]. */
    suspend fun gymEdit(
        request: GymEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<GymEditScreen>

    /** The step one exercise's machine goes up by, after [request], with [WeightStepScreen.done] once it's saved or given up. */
    suspend fun weightStep(
        request: WeightStepRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<WeightStepScreen>

    /** Writes a backup of everything into [folder], made if it isn't there. It's there whole, or it failed and nothing is. */
    suspend fun makeBackup(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BackupMade>

    /** Merges the backup at [path] into what's here. One that can't be is [RestoreAnswer.refused], and changed nothing. */
    suspend fun restoreBackup(
        path: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RestoreAnswer>

    /** Writes the records as CSV files into the day's own folder in [folder], in place of the one made earlier that day. */
    suspend fun makeCsv(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<CSVMade>

    /** Debug builds only: erases everything. Nobody is set up after it. */
    suspend fun debugErase(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /**
     * The newest [limit] sessions and activities by month, 1 to 5000: a list that grows asks for the whole of it each time, to where it
     * has come. Asking is as for [plan].
     */
    suspend fun history(
        limit: Int,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HistoryScreen>

    /** The finished session [sessionId] in full, and not [SessionDetailScreen.found] once it's gone. Asking is as for [plan]. */
    suspend fun sessionDetail(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SessionDetailScreen>

    /**
     * Deletes a record, or puts one back: Swift keeps the last eight deleted, in memory. Either can be asked again when its answer was
     * lost: it's done once. See [RecordAnswer.done].
     */
    suspend fun recordAnswer(
        request: RecordRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RecordAnswer>

    /** History as a table, found and sorted by Swift over the whole of it. Asking is as for [plan]. */
    suspend fun historyTable(
        request: HistoryTableRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HistoryTableScreen>

    /** The outside activity [activityId] in full, and not [ActivityDetailScreen.found] once it's gone. Asking is as for [plan]. */
    suspend fun activityDetail(
        activityId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ActivityDetailScreen>

    /** The scoreboard of the session in progress. Asked after each answer of [session] and at each new minute, never each second. */
    suspend fun board(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BoardScreen>

    /**
     * Deletes several sessions and activities, or puts them back: all of them or none. However many they are, they're one of the last
     * eight. Asked again as [recordAnswer] is, with the same id and records.
     */
    suspend fun records(
        request: RecordBatchRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RecordAnswer>

    /** Every progress photo, without its picture. Asking is as for [plan]; the first one after the app starts reads them all, one at a time. */
    suspend fun photos(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PhotosScreen>

    /** What to make a picture of [width] by [height] into before [addPhoto]. */
    suspend fun photoSize(
        width: Int,
        height: Int,
    ): BridgeResult<PhotoSize>

    /** Keeps [jpeg] as today's photo of a pose. Asked again with the same id when its answer was lost, it's kept once. */
    suspend fun addPhoto(
        request: PhotoRequest,
        jpeg: ByteArray,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /** The picture of [photoId] as it was kept, about half a megabyte. Empty when it's gone. */
    suspend fun photo(photoId: String): BridgeResult<ByteArray>

    /** The live session's screen after [request] (the screen as it stands, for `show`): Swift holds the session and its draft. */
    suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen>

    /** Finishes the session with how it felt, once however often it is asked: the status after, and the summary's id. */
    suspend fun finishSession(
        request: FinishRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<FinishResult>

    /** What the finished session [sessionId] taught. Reading it clears [AppStatus.summary]. */
    suspend fun summary(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SummaryScreen>

    /** What an exercise in the session can be swapped for. Saves nothing. */
    suspend fun swapOptions(
        request: SwapRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SwapScreen>

    /**
     * How things stand with Health Connect after a look, and what to read when a reading is due. A look says what the phone says; what the
     * person chose goes with it, and the answer has the line to keep of it. This and the next two have JSON in and out: :health writes and
     * reads it (HealthCore).
     */
    suspend fun health(
        request: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HealthAnswer>

    /** Hands over what was read, and returns the status after it. A reading that isn't the last one asked for changes nothing. */
    suspend fun takeHealth(
        reading: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /**
     * What there is to save to Health Connect and to delete there, in order, once the request has said what became of the last ones. A
     * session that finishes, a check-in and a delete put something on the list, so it's asked after each, and again for as long as all of the
     * last ones are done or refused. When one had to wait, that's said once, and the next try is for the next time the person comes back:
     * each is let go of after five that didn't work, which asked at once are over in a second.
     */
    suspend fun healthWrites(
        request: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<String>

    /**
     * One file as Stadig Macro serves it, put where Swift keeps them if its rules take it. Whether anything on disk changed; a file that's
     * refused for good is false, not a failure. Nothing shows it before [readShared].
     */
    suspend fun takeShared(
        path: String,
        file: ByteArray,
        nowMillis: Long,
    ): BridgeResult<Boolean>

    /** Reads what [takeShared] has taken: the status after, whose revision has moved if any of it is something the screens show. */
    suspend fun readShared(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /** Debug builds only: moves the app to the state the launch arguments ask for, and returns the status. */
    suspend fun debugSession(
        arguments: DebugSession,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus>

    /** Frees what Swift holds. Call it on SwiftThread; the bridge isn't used afterwards, and a second call does nothing. */
    fun close()
}

/**
 * The bridge over LiftCore's `LiftApp`: the store at [path] with the files shared with Stadig Macro in the folder at
 * [sharedPath] (or both kept for as long as this is, whatever the paths say, when [inMemory]), the records, the analysis
 * and onboarding's rules, all Swift's. JSON goes across in both directions and is decoded strictly ([BridgeJson]). The
 * object is built on first use, so on SwiftThread, and a failed open (a newer file) is tried again on the next call.
 *
 * [wroteShared] is called on SwiftThread after a call that wrote any of this app's own shared files, which any may: they're written as a screen
 * is worked out.
 */
class RealLiftAppBridge(
    path: String,
    sharedPath: String,
    inMemory: Boolean,
    wroteShared: () -> Unit = {},
) : LiftAppBridge {
    private val app =
        TellingHandle(
            SwiftHandle(open = { arena: SwiftArena -> LiftApp.init(path, sharedPath, inMemory, arena) }),
            wroteShared,
        )

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> = swiftCall(TAG) { bridgeJson<AppStatus>(app.use { it.statusJSON(nowMillis, zoneId) }) }

    override suspend fun onboarding(
        request: OnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<OnboardingScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<OnboardingScreen>(app.use { it.onboardingJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun completeOnboarding(
        answers: OnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(answers)
            bridgeJson<AppStatus>(app.use { it.completeOnboarding(sent, nowMillis, zoneId) })
        }

    override suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> =
        // 0 is the block's own length.
        swiftCall(TAG) { bridgeJson<TodayScreen>(app.use { it.todayJSON(minutes ?: 0, nowMillis, zoneId) }) }

    override suspend fun todayAnswer(
        request: TodayRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<AppStatus>(app.use { it.todayAnswerJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun lifeMode(
        request: LifeModeRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LifeModeScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<LifeModeScreen>(app.use { it.lifeModeJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun activity(
        request: ActivityRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ActivityScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<ActivityScreen>(app.use { it.activityJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun checkIn(
        request: CheckInRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<CheckInScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<CheckInScreen>(app.use { it.checkInJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanScreen> = swiftCall(TAG) { bridgeJson<PlanScreen>(app.use { it.planJSON(nowMillis, zoneId) }) }

    override suspend fun planDay(
        mesocycleId: String,
        dayId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanDayScreen> =
        swiftCall(TAG) {
            bridgeJson<PlanDayScreen>(app.use { it.planDayJSON(mesocycleId, dayId, nowMillis, zoneId) })
        }

    override suspend fun programSwap(
        request: ProgramSwapRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgramSwapScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<ProgramSwapScreen>(app.use { it.programSwapJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun nextBlock(
        request: NextBlockRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<NextBlockScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<NextBlockScreen>(app.use { it.nextBlockJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun planAnswer(
        answer: PlanAnswer,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(answer)
            bridgeJson<AppStatus>(app.use { it.planAnswerJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun exercise(
        exerciseId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ExerciseScreen> =
        swiftCall(TAG) { bridgeJson<ExerciseScreen>(app.use { it.exerciseJSON(exerciseId, nowMillis, zoneId) }) }

    override suspend fun program(
        request: DeskRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<DeskScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<DeskScreen>(app.use { it.programJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun programSlot(
        request: SlotRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SlotScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<SlotScreen>(app.use { it.programSlotJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun blockOverview(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BlockOverviewScreen> =
        swiftCall(TAG) { bridgeJson<BlockOverviewScreen>(app.use { it.overviewJSON(nowMillis, zoneId) }) }

    override suspend fun offeredBlock(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<NextBlockColumnScreen> =
        swiftCall(TAG) { bridgeJson<NextBlockColumnScreen>(app.use { it.offeredBlockJSON(nowMillis, zoneId) }) }

    override suspend fun library(
        request: LibraryRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LibraryScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<LibraryScreen>(app.use { it.libraryJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun liveBar(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveBarScreen> =
        swiftCall(TAG) { bridgeJson<LiveBarScreen>(app.use { it.liveBarJSON(nowMillis, zoneId) }) }

    override suspend fun widget(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<String> =
        swiftCall(TAG) { app.use { it.widgetJSON(nowMillis, zoneId) }.also { bridgeJson<WidgetScreen>(it) } }

    override suspend fun progress(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgressScreen> =
        swiftCall(TAG) { bridgeJson<ProgressScreen>(app.use { it.progressJSON(range, nowMillis, zoneId) }) }

    override suspend fun shape(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ShapeScreen> =
        swiftCall(TAG) { bridgeJson<ShapeScreen>(app.use { it.shapeJSON(range, nowMillis, zoneId) }) }

    override suspend fun score(
        stat: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ScoreScreen> =
        swiftCall(TAG) { bridgeJson<ScoreScreen>(app.use { it.scoreJSON(stat, nowMillis, zoneId) }) }

    override suspend fun body(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BodyScreen> = swiftCall(TAG) { bridgeJson<BodyScreen>(app.use { it.bodyJSON(nowMillis, zoneId) }) }

    override suspend fun measurement(
        request: MeasurementRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MeasurementScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<MeasurementScreen>(app.use { it.measurementJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun settings(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SettingsScreen> =
        swiftCall(TAG) { bridgeJson<SettingsScreen>(app.use { it.settingsJSON(nowMillis, zoneId) }) }

    override suspend fun setting(
        request: SettingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<AppStatus>(app.use { it.settingJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun profileEdit(
        request: ProfileEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProfileEditScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<ProfileEditScreen>(app.use { it.profileEditJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun gymEdit(
        request: GymEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<GymEditScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<GymEditScreen>(app.use { it.gymEditJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun weightStep(
        request: WeightStepRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<WeightStepScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<WeightStepScreen>(app.use { it.weightStepJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun makeBackup(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BackupMade> =
        swiftCall(TAG) { bridgeJson<BackupMade>(app.use { it.makeBackupJSON(folder, nowMillis, zoneId) }) }

    override suspend fun restoreBackup(
        path: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RestoreAnswer> =
        swiftCall(TAG) { bridgeJson<RestoreAnswer>(app.use { it.restoreBackupJSON(path, nowMillis, zoneId) }) }

    override suspend fun makeCsv(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<CSVMade> =
        swiftCall(TAG) { bridgeJson<CSVMade>(app.use { it.makeCSVJSON(folder, nowMillis, zoneId) }) }

    override suspend fun debugErase(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> = swiftCall(TAG) { bridgeJson<AppStatus>(app.use { it.debugErase(nowMillis, zoneId) }) }

    override suspend fun history(
        limit: Int,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HistoryScreen> =
        swiftCall(TAG) { bridgeJson<HistoryScreen>(app.use { it.historyJSON(limit, nowMillis, zoneId) }) }

    override suspend fun sessionDetail(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SessionDetailScreen> =
        swiftCall(TAG) {
            bridgeJson<SessionDetailScreen>(app.use { it.sessionDetailJSON(sessionId, nowMillis, zoneId) })
        }

    override suspend fun recordAnswer(
        request: RecordRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RecordAnswer> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<RecordAnswer>(app.use { it.recordAnswerJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun historyTable(
        request: HistoryTableRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HistoryTableScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<HistoryTableScreen>(app.use { it.historyTableJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun activityDetail(
        activityId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ActivityDetailScreen> =
        swiftCall(TAG) {
            bridgeJson<ActivityDetailScreen>(app.use { it.activityDetailJSON(activityId, nowMillis, zoneId) })
        }

    override suspend fun board(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BoardScreen> =
        swiftCall(TAG) {
            bridgeJson<BoardScreen>(app.use { it.boardJSON(nowMillis, zoneId) })
        }

    override suspend fun records(
        request: RecordBatchRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RecordAnswer> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<RecordAnswer>(app.use { it.recordsJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun photos(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PhotosScreen> =
        swiftCall(TAG) { bridgeJson<PhotosScreen>(app.use { it.photosJSON(nowMillis, zoneId) }) }

    override suspend fun photoSize(
        width: Int,
        height: Int,
    ): BridgeResult<PhotoSize> = swiftCall(TAG) { bridgeJson<PhotoSize>(app.use { it.photoSizeJSON(width, height) }) }

    override suspend fun addPhoto(
        request: PhotoRequest,
        jpeg: ByteArray,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<AppStatus>(app.use { it.addPhotoJSON(sent, jpeg, nowMillis, zoneId) })
        }

    override suspend fun photo(photoId: String): BridgeResult<ByteArray> =
        swiftCall(TAG) { app.use { it.photoJPEG(photoId) } }

    override suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<LiveSessionScreen>(app.use { it.sessionJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun finishSession(
        request: FinishRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<FinishResult> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<FinishResult>(app.use { it.finishSession(sent, nowMillis, zoneId) })
        }

    override suspend fun summary(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SummaryScreen> =
        swiftCall(TAG) { bridgeJson<SummaryScreen>(app.use { it.summaryJSON(sessionId, nowMillis, zoneId) }) }

    override suspend fun swapOptions(
        request: SwapRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SwapScreen> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(request)
            bridgeJson<SwapScreen>(app.use { it.swapJSON(sent, nowMillis, zoneId) })
        }

    override suspend fun health(
        request: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HealthAnswer> =
        swiftCall(TAG) { HealthAnswer(app.use { it.healthJSON(request, nowMillis, zoneId) }) }

    override suspend fun takeHealth(
        reading: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) { bridgeJson<AppStatus>(app.use { it.takeHealthJSON(reading, nowMillis, zoneId) }) }

    override suspend fun healthWrites(
        request: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<String> = swiftCall(TAG) { app.use { it.healthWritesJSON(request, nowMillis, zoneId) } }

    override suspend fun takeShared(
        path: String,
        file: ByteArray,
        nowMillis: Long,
    ): BridgeResult<Boolean> = swiftCall(TAG) { app.use { it.takeShared(path, file, nowMillis) } }

    override suspend fun readShared(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) { bridgeJson<AppStatus>(app.use { it.readSharedJSON(nowMillis, zoneId) }) }

    override suspend fun debugSession(
        arguments: DebugSession,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> =
        swiftCall(TAG) {
            val sent = BridgeJson.encodeToString(arguments)
            bridgeJson<AppStatus>(app.use { it.debugSession(sent, nowMillis, zoneId) })
        }

    override fun close() = app.close()

    private companion object {
        const val TAG = "RealLiftAppBridge"
    }
}

/** The bridge's one way to Swift, so that no call's writes go untold of. One that failed may have written before it did. */
private class TellingHandle(
    private val handle: SwiftHandle<LiftApp>,
    wroteShared: () -> Unit,
) {
    private val writes = OwnWrites(wroteShared)

    fun <Answer> use(call: (LiftApp) -> Answer): Answer =
        handle.use {
            try {
                call(it)
            } finally {
                writes.are(it.sharedWrites())
            }
        }

    fun close() = handle.close()
}
