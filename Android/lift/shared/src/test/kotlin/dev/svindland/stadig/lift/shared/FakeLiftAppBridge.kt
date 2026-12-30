package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.yield
import java.util.concurrent.ConcurrentLinkedQueue

/** One call the model made: what it carried. */
data class StatusCall(
    val nowMillis: Long,
    val zoneId: String,
)

/**
 * A [LiftAppBridge] that answers from queues the test fills (the last answer repeats once a queue runs dry), counts
 * its calls, and can hold the status call until the test releases it. A status call past its queue's end answers with
 * [statusOf] when the test has one.
 */
class FakeLiftAppBridge(
    /** What the bridge and a [FakeRestAlarm] over the same list did, in the order they did it. */
    val log: MutableList<String> = mutableListOf(),
) : LiftAppBridge {
    val statusAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()
    val onboardingAnswers = ConcurrentLinkedQueue<BridgeResult<OnboardingScreen>>()
    val completeAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()

    val todayAnswers = ConcurrentLinkedQueue<BridgeResult<TodayScreen>>()

    /** What [todayAnswer], a tap on Today, answers with. */
    val tapAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()

    val lifeModeAnswers = ConcurrentLinkedQueue<BridgeResult<LifeModeScreen>>()
    val activityAnswers = ConcurrentLinkedQueue<BridgeResult<ActivityScreen>>()
    val checkInAnswers = ConcurrentLinkedQueue<BridgeResult<CheckInScreen>>()

    val planAnswers = ConcurrentLinkedQueue<BridgeResult<PlanScreen>>()
    val planDayAnswers = ConcurrentLinkedQueue<BridgeResult<PlanDayScreen>>()
    val programSwapAnswers = ConcurrentLinkedQueue<BridgeResult<ProgramSwapScreen>>()
    val nextBlockAnswers = ConcurrentLinkedQueue<BridgeResult<NextBlockScreen>>()

    /** What [planAnswer], a tap on Plan, answers with. */
    val planTapAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()
    val exerciseAnswers = ConcurrentLinkedQueue<BridgeResult<ExerciseScreen>>()
    val liveBarAnswers = ConcurrentLinkedQueue<BridgeResult<LiveBarScreen>>()
    val widgetAnswers = ConcurrentLinkedQueue<BridgeResult<String>>()

    /** Program's and the library's. */
    val programAnswers = ConcurrentLinkedQueue<BridgeResult<DeskScreen>>()
    val programSlotAnswers = ConcurrentLinkedQueue<BridgeResult<SlotScreen>>()
    val blockOverviewAnswers = ConcurrentLinkedQueue<BridgeResult<BlockOverviewScreen>>()
    val offeredBlockAnswers = ConcurrentLinkedQueue<BridgeResult<NextBlockColumnScreen>>()
    val libraryAnswers = ConcurrentLinkedQueue<BridgeResult<LibraryScreen>>()
    val programCalls = mutableListOf<DeskRequest>()
    val programSlotCalls = mutableListOf<SlotRequest>()
    val libraryCalls = mutableListOf<LibraryRequest>()

    val progressAnswers = ConcurrentLinkedQueue<BridgeResult<ProgressScreen>>()
    val shapeAnswers = ConcurrentLinkedQueue<BridgeResult<ShapeScreen>>()
    val scoreAnswers = ConcurrentLinkedQueue<BridgeResult<ScoreScreen>>()

    val bodyAnswers = ConcurrentLinkedQueue<BridgeResult<BodyScreen>>()
    val measurementAnswers = ConcurrentLinkedQueue<BridgeResult<MeasurementScreen>>()
    val photosAnswers = ConcurrentLinkedQueue<BridgeResult<PhotosScreen>>()
    val photoSizeAnswers = ConcurrentLinkedQueue<BridgeResult<PhotoSize>>()
    val addPhotoAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()
    val photoAnswers = ConcurrentLinkedQueue<BridgeResult<ByteArray>>()
    val historyAnswers = ConcurrentLinkedQueue<BridgeResult<HistoryScreen>>()
    val settingsAnswers = ConcurrentLinkedQueue<BridgeResult<SettingsScreen>>()
    val settingAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()
    val profileEditAnswers = ConcurrentLinkedQueue<BridgeResult<ProfileEditScreen>>()
    val gymEditAnswers = ConcurrentLinkedQueue<BridgeResult<GymEditScreen>>()
    val backupAnswers = ConcurrentLinkedQueue<BridgeResult<BackupMade>>()
    val restoreAnswers = ConcurrentLinkedQueue<BridgeResult<RestoreAnswer>>()
    val csvAnswers = ConcurrentLinkedQueue<BridgeResult<CSVMade>>()
    val eraseAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()
    val weightStepAnswers = ConcurrentLinkedQueue<BridgeResult<WeightStepScreen>>()
    val detailAnswers = ConcurrentLinkedQueue<BridgeResult<SessionDetailScreen>>()
    val recordAnswers = ConcurrentLinkedQueue<BridgeResult<RecordAnswer>>()

    val sessionAnswers = ConcurrentLinkedQueue<BridgeResult<LiveSessionScreen>>()

    /** What answers once [sessionAnswers] has run out, in place of the last of them again. */
    var sessionNow: (() -> BridgeResult<LiveSessionScreen>)? = null
    val finishAnswers = ConcurrentLinkedQueue<BridgeResult<FinishResult>>()
    val summaryAnswers = ConcurrentLinkedQueue<BridgeResult<SummaryScreen>>()
    val swapAnswers = ConcurrentLinkedQueue<BridgeResult<SwapScreen>>()
    val healthAnswers = ConcurrentLinkedQueue<BridgeResult<HealthAnswer>>()
    val takeHealthAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()
    val healthWritesAnswers = ConcurrentLinkedQueue<BridgeResult<String>>()
    val debugAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()

    val tapCalls = mutableListOf<TodayRequest>()
    val healthCalls = mutableListOf<String>()
    val takeHealthCalls = mutableListOf<String>()
    val healthWritesCalls = mutableListOf<String>()
    val lifeModeCalls = mutableListOf<LifeModeRequest>()
    val activityCalls = mutableListOf<ActivityRequest>()
    val checkInCalls = mutableListOf<CheckInRequest>()

    /** The block and the day of each planDay call. */
    val planDayCalls = mutableListOf<Pair<String, String>>()
    val programSwapCalls = mutableListOf<ProgramSwapRequest>()
    val nextBlockCalls = mutableListOf<NextBlockRequest>()
    val planTapCalls = mutableListOf<PlanAnswer>()
    val exerciseCalls = mutableListOf<String>()

    /** The range of each progress call and each shape call. */
    val progressCalls = mutableListOf<String>()
    val shapeCalls = mutableListOf<String>()
    val scoreCalls = mutableListOf<String>()
    val measurementCalls = mutableListOf<MeasurementRequest>()
    val settingCalls = mutableListOf<SettingRequest>()
    val profileEditCalls = mutableListOf<ProfileEditRequest>()
    val gymEditCalls = mutableListOf<GymEditRequest>()

    /** The folders and files asked for. */
    val backupCalls = mutableListOf<String>()
    val restoreCalls = mutableListOf<String>()
    val csvCalls = mutableListOf<String>()
    val weightStepCalls = mutableListOf<WeightStepRequest>()

    /** Each photo sent, with its picture, and each picture asked for. */
    val addPhotoCalls = mutableListOf<Pair<PhotoRequest, ByteArray>>()
    val photoCalls = mutableListOf<String>()

    /** How many rows each history call asked for. */
    val historyCalls = mutableListOf<Int>()
    val detailCalls = mutableListOf<String>()
    val recordCalls = mutableListOf<RecordRequest>()
    val batchCalls = mutableListOf<RecordBatchRequest>()
    val batchAnswers = ConcurrentLinkedQueue<BridgeResult<RecordAnswer>>()
    var batchNow: ((RecordBatchRequest) -> BridgeResult<RecordAnswer>)? = null
    val historyTableCalls = mutableListOf<HistoryTableRequest>()
    var historyTableNow: ((HistoryTableRequest) -> BridgeResult<HistoryTableScreen>)? = null
    val activityDetailAnswers = ConcurrentLinkedQueue<BridgeResult<ActivityDetailScreen>>()
    val boardAnswers = ConcurrentLinkedQueue<BridgeResult<BoardScreen>>()
    val sessionCalls = mutableListOf<SessionRequest>()
    val finishCalls = mutableListOf<FinishRequest>()
    val summaryCalls = mutableListOf<String>()
    val swapCalls = mutableListOf<SwapRequest>()
    val debugCalls = mutableListOf<DebugSession>()

    /** The status for the moment a call carries, once its queue is dry: for a test whose day moves with the clock. */
    var statusOf: ((StatusCall) -> AppStatus)? = null

    /** The day's page once its queue is dry: for a test whose page follows what was tapped. */
    var todayNow: (() -> BridgeResult<TodayScreen>)? = null

    /** What a tap does once its queue is dry. */
    var tapNow: ((TodayRequest) -> BridgeResult<AppStatus>)? = null

    /** What a sheet answers once its queue is dry. */
    var lifeModeNow: ((LifeModeRequest) -> BridgeResult<LifeModeScreen>)? = null
    var activityNow: ((ActivityRequest) -> BridgeResult<ActivityScreen>)? = null
    var checkInNow: ((CheckInRequest) -> BridgeResult<CheckInScreen>)? = null

    /** What Plan's pages and its sheets answer once their queues are dry. */
    var planNow: (() -> BridgeResult<PlanScreen>)? = null
    var planDayNow: (() -> BridgeResult<PlanDayScreen>)? = null
    var programSwapNow: ((ProgramSwapRequest) -> BridgeResult<ProgramSwapScreen>)? = null
    var nextBlockNow: ((NextBlockRequest) -> BridgeResult<NextBlockScreen>)? = null
    var planTapNow: ((PlanAnswer) -> BridgeResult<AppStatus>)? = null
    var exerciseNow: (() -> BridgeResult<ExerciseScreen>)? = null
    var liveBarNow: (() -> BridgeResult<LiveBarScreen>)? = null

    /** What Progress and its pages answer, for the range or the score asked for, once their queues are dry. */
    var progressNow: ((String) -> BridgeResult<ProgressScreen>)? = null
    var shapeNow: ((String) -> BridgeResult<ShapeScreen>)? = null
    var scoreNow: ((String) -> BridgeResult<ScoreScreen>)? = null

    /** What Body and the tape's sheet answer once their queues are dry. */
    var bodyNow: (() -> BridgeResult<BodyScreen>)? = null
    var measurementNow: ((MeasurementRequest) -> BridgeResult<MeasurementScreen>)? = null

    /** And what the progress photos and a photo that's added do. */
    var photosNow: (() -> BridgeResult<PhotosScreen>)? = null
    var addPhotoNow: ((PhotoRequest) -> BridgeResult<AppStatus>)? = null

    /** Holds the next photo that's added back until it completes. */
    @Volatile var addPhotoHold: CompletableDeferred<Unit>? = null

    /** What Settings and its pages answer once their queues are dry. */
    var settingsNow: (() -> BridgeResult<SettingsScreen>)? = null
    var settingNow: ((SettingRequest) -> BridgeResult<AppStatus>)? = null
    var profileEditNow: ((ProfileEditRequest) -> BridgeResult<ProfileEditScreen>)? = null
    var gymEditNow: ((GymEditRequest) -> BridgeResult<GymEditScreen>)? = null
    var weightStepNow: ((WeightStepRequest) -> BridgeResult<WeightStepScreen>)? = null

    /** What History, a session's detail and a delete answer once their queues are dry. */
    var historyNow: ((Int) -> BridgeResult<HistoryScreen>)? = null
    var detailNow: ((String) -> BridgeResult<SessionDetailScreen>)? = null
    var recordNow: ((RecordRequest) -> BridgeResult<RecordAnswer>)? = null

    /** The paths the disk refuses, and what a reading of the shared files answers. */
    var takesNot = emptySet<String>()
    val sharedAnswers = ConcurrentLinkedQueue<BridgeResult<AppStatus>>()

    /** Each shared file handed over, as text, and the moment of each reading of them. */
    val taken = mutableListOf<Pair<String, String>>()
    val sharedCalls = mutableListOf<StatusCall>()

    /** The moment every call but the status's carried, in order. */
    val moments = mutableListOf<StatusCall>()

    /** The minutes each today call carried, beside [todayCalls]. */
    val todayMinutes = mutableListOf<Int?>()

    val statusCalls = mutableListOf<StatusCall>()
    val onboardingCalls = mutableListOf<OnboardingRequest>()
    val completeCalls = mutableListOf<OnboardingAnswers>()
    val todayCalls = mutableListOf<StatusCall>()
    var closed = 0

    /** While set, a status call waits for it before it answers. */
    @Volatile var hold: CompletableDeferred<Unit>? = null

    /** The next onboarding call waits for it before it returns its answer (the answer is chosen when the call arrives); then it clears. */
    @Volatile var onboardingHold: CompletableDeferred<Unit>? = null

    /** The next completeOnboarding call waits for it before it returns its answer; then it clears. */
    @Volatile var completeHold: CompletableDeferred<Unit>? = null

    /** The next today call waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    @Volatile var todayHold: CompletableDeferred<Unit>? = null

    /** The next tap waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    @Volatile var tapHold: CompletableDeferred<Unit>? = null

    /** The next call for any of the sheets waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    @Volatile var sheetHold: CompletableDeferred<Unit>? = null

    /** The next call for Plan, one of its pages or a swap's options waits for it before it returns its answer (chosen when the call arrives). */
    @Volatile var planHold: CompletableDeferred<Unit>? = null

    /** The next call for Progress or one of its pages waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    @Volatile var progressHold: CompletableDeferred<Unit>? = null

    /** The next call for History or a session's detail waits for it, as for [progressHold]. */
    @Volatile var historyHold: CompletableDeferred<Unit>? = null

    /** The next delete or Undo waits for it, as for [progressHold]. */
    @Volatile var recordHold: CompletableDeferred<Unit>? = null

    /** The next tap on Plan waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    @Volatile var planTapHold: CompletableDeferred<Unit>? = null

    /** The next call for the next block's sheet waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    @Volatile var nextBlockHold: CompletableDeferred<Unit>? = null

    /** The next session call waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    @Volatile var sessionHold: CompletableDeferred<Unit>? = null

    /** The next finish call waits for it before it returns its answer; then it clears. */
    @Volatile var finishHold: CompletableDeferred<Unit>? = null

    /** Every session call gives up its turn before it answers, as a real bridge's hop to another thread does. */
    @Volatile var yieldInSession = false

    private var lastStatus: BridgeResult<AppStatus>? = null
    private var lastSession: BridgeResult<LiveSessionScreen>? = null

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        val moment = StatusCall(nowMillis, zoneId)
        statusCalls += moment
        hold?.await()
        val answer =
            statusAnswers.poll()
                ?: statusOf?.let { BridgeResult.Ok(it(moment)) }
                ?: checkNotNull(lastStatus) { "No status answer queued" }
        lastStatus = answer
        return answer
    }

    override suspend fun onboarding(
        request: OnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<OnboardingScreen> {
        onboardingCalls += request
        moments += StatusCall(nowMillis, zoneId)
        val gate = onboardingHold
        onboardingHold = null
        val answer = checkNotNull(onboardingAnswers.poll()) { "No onboarding answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun takeShared(
        path: String,
        file: ByteArray,
        nowMillis: Long,
    ): BridgeResult<Boolean> {
        taken += path to file.decodeToString()
        return if (path in takesNot) BridgeResult.Failed(BridgeProblem.Storage) else BridgeResult.Ok(true)
    }

    override suspend fun readShared(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        sharedCalls += StatusCall(nowMillis, zoneId)
        return checkNotNull(sharedAnswers.poll()) { "No answer to a reading queued" }
    }

    override suspend fun completeOnboarding(
        answers: OnboardingAnswers,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        completeCalls += answers
        moments += StatusCall(nowMillis, zoneId)
        val gate = completeHold
        completeHold = null
        val answer = checkNotNull(completeAnswers.poll()) { "No complete answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> {
        log += "today"
        todayMinutes += minutes
        todayCalls += StatusCall(nowMillis, zoneId)
        moments += StatusCall(nowMillis, zoneId)
        val gate = todayHold
        todayHold = null
        val answer = todayAnswers.poll() ?: checkNotNull(todayNow?.invoke()) { "No today answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun todayAnswer(
        request: TodayRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        log += "tap:${request.action}"
        tapCalls += request
        moments += StatusCall(nowMillis, zoneId)
        val gate = tapHold
        tapHold = null
        val answer = tapAnswers.poll() ?: checkNotNull(tapNow?.invoke(request)) { "No answer to a tap queued" }
        gate?.await()
        return answer
    }

    override suspend fun lifeMode(
        request: LifeModeRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LifeModeScreen> {
        log += "lifeMode:${request.action}"
        lifeModeCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(
            lifeModeAnswers.poll() ?: checkNotNull(lifeModeNow?.invoke(request)) { "No life mode answer queued" },
        )
    }

    override suspend fun activity(
        request: ActivityRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ActivityScreen> {
        log += "activity"
        activityCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(
            activityAnswers.poll() ?: checkNotNull(activityNow?.invoke(request)) { "No activity answer queued" },
        )
    }

    override suspend fun checkIn(
        request: CheckInRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<CheckInScreen> {
        log += "checkIn"
        checkInCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(
            checkInAnswers.poll() ?: checkNotNull(checkInNow?.invoke(request)) { "No check-in answer queued" },
        )
    }

    /** [answer], once [sheetHold] lets it go. */
    private suspend fun <Screen> heldBack(answer: BridgeResult<Screen>): BridgeResult<Screen> {
        val gate = sheetHold
        sheetHold = null
        gate?.await()
        return answer
    }

    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanScreen> {
        log += "plan"
        moments += StatusCall(nowMillis, zoneId)
        return planHeldBack(planAnswers.poll() ?: checkNotNull(planNow?.invoke()) { "No plan answer queued" })
    }

    override suspend fun planDay(
        mesocycleId: String,
        dayId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanDayScreen> {
        log += "planDay"
        planDayCalls += mesocycleId to dayId
        moments += StatusCall(nowMillis, zoneId)
        return planHeldBack(
            planDayAnswers.poll() ?: checkNotNull(planDayNow?.invoke()) { "No plan day answer queued" },
        )
    }

    override suspend fun programSwap(
        request: ProgramSwapRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgramSwapScreen> {
        log += "programSwap"
        programSwapCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return planHeldBack(
            programSwapAnswers.poll()
                ?: checkNotNull(programSwapNow?.invoke(request)) { "No program swap answer queued" },
        )
    }

    override suspend fun nextBlock(
        request: NextBlockRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<NextBlockScreen> {
        log += "nextBlock:${request.action}"
        nextBlockCalls += request
        moments += StatusCall(nowMillis, zoneId)
        val gate = nextBlockHold
        nextBlockHold = null
        val result =
            nextBlockAnswers.poll() ?: checkNotNull(nextBlockNow?.invoke(request)) { "No next block answer queued" }
        gate?.await()
        return result
    }

    override suspend fun planAnswer(
        answer: PlanAnswer,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        log += "planAnswer:${answer.action}"
        planTapCalls += answer
        moments += StatusCall(nowMillis, zoneId)
        val gate = planTapHold
        planTapHold = null
        val result =
            planTapAnswers.poll() ?: checkNotNull(planTapNow?.invoke(answer)) { "No answer to a tap on Plan queued" }
        gate?.await()
        return result
    }

    override suspend fun exercise(
        exerciseId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ExerciseScreen> {
        log += "exercise"
        exerciseCalls += exerciseId
        moments += StatusCall(nowMillis, zoneId)
        return planHeldBack(
            exerciseAnswers.poll() ?: checkNotNull(exerciseNow?.invoke()) { "No exercise answer queued" },
        )
    }

    override suspend fun program(
        request: DeskRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<DeskScreen> {
        log += "program"
        programCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(programAnswers.poll()) { "No program answer queued" }
    }

    override suspend fun programSlot(
        request: SlotRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SlotScreen> {
        log += "programSlot"
        programSlotCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(programSlotAnswers.poll()) { "No slot answer queued" }
    }

    override suspend fun blockOverview(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BlockOverviewScreen> {
        log += "blockOverview"
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(blockOverviewAnswers.poll()) { "No overview answer queued" }
    }

    override suspend fun offeredBlock(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<NextBlockColumnScreen> {
        log += "offeredBlock"
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(offeredBlockAnswers.poll()) { "No offered block answer queued" }
    }

    override suspend fun library(
        request: LibraryRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LibraryScreen> {
        log += "library"
        libraryCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(libraryAnswers.poll()) { "No library answer queued" }
    }

    override suspend fun liveBar(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveBarScreen> {
        log += "liveBar"
        moments += StatusCall(nowMillis, zoneId)
        return planHeldBack(liveBarAnswers.poll() ?: checkNotNull(liveBarNow?.invoke()) { "No live bar answer queued" })
    }

    override suspend fun widget(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<String> {
        log += "widget"
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(widgetAnswers.poll()) { "No widget answer queued" }
    }

    override suspend fun progress(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgressScreen> {
        log += "progress"
        progressCalls += range
        moments += StatusCall(nowMillis, zoneId)
        return progressHeldBack(
            progressAnswers.poll() ?: checkNotNull(progressNow?.invoke(range)) { "No progress answer queued" },
        )
    }

    override suspend fun shape(
        range: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ShapeScreen> {
        log += "shape"
        shapeCalls += range
        moments += StatusCall(nowMillis, zoneId)
        return progressHeldBack(
            shapeAnswers.poll() ?: checkNotNull(shapeNow?.invoke(range)) { "No shape answer queued" },
        )
    }

    override suspend fun score(
        stat: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ScoreScreen> {
        log += "score"
        scoreCalls += stat
        moments += StatusCall(nowMillis, zoneId)
        return progressHeldBack(
            scoreAnswers.poll() ?: checkNotNull(scoreNow?.invoke(stat)) { "No score answer queued" },
        )
    }

    override suspend fun body(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BodyScreen> {
        log += "body"
        moments += StatusCall(nowMillis, zoneId)
        return bodyAnswers.poll() ?: checkNotNull(bodyNow?.invoke()) { "No body answer queued" }
    }

    override suspend fun measurement(
        request: MeasurementRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MeasurementScreen> {
        log += "measurement"
        measurementCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(
            measurementAnswers.poll()
                ?: checkNotNull(measurementNow?.invoke(request)) { "No measurement answer queued" },
        )
    }

    override suspend fun settings(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SettingsScreen> {
        log += "settings"
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(settingsAnswers.poll() ?: checkNotNull(settingsNow?.invoke()) { "No Settings answer queued" })
    }

    override suspend fun setting(
        request: SettingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        log += "setting:${request.name}"
        settingCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(
            settingAnswers.poll() ?: checkNotNull(settingNow?.invoke(request)) { "No answer to a setting queued" },
        )
    }

    override suspend fun profileEdit(
        request: ProfileEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProfileEditScreen> {
        log += "profileEdit"
        profileEditCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(
            profileEditAnswers.poll()
                ?: checkNotNull(profileEditNow?.invoke(request)) { "No answer of the profile's page queued" },
        )
    }

    override suspend fun gymEdit(
        request: GymEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<GymEditScreen> {
        log += "gymEdit"
        gymEditCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(
            gymEditAnswers.poll() ?: checkNotNull(gymEditNow?.invoke(request)) { "No answer of the gym's page queued" },
        )
    }

    override suspend fun weightStep(
        request: WeightStepRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<WeightStepScreen> {
        log += "weightStep:${request.action}"
        weightStepCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(
            weightStepAnswers.poll() ?: checkNotNull(weightStepNow?.invoke(request)) { "No weight steps queued" },
        )
    }

    override suspend fun makeBackup(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BackupMade> {
        log += "makeBackup"
        backupCalls += folder
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(checkNotNull(backupAnswers.poll()) { "No backup queued" })
    }

    override suspend fun restoreBackup(
        path: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RestoreAnswer> {
        log += "restoreBackup"
        restoreCalls += path
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(checkNotNull(restoreAnswers.poll()) { "No restore queued" })
    }

    override suspend fun makeCsv(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<CSVMade> {
        log += "makeCsv"
        csvCalls += folder
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(checkNotNull(csvAnswers.poll()) { "No CSV files queued" })
    }

    override suspend fun debugErase(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        log += "debugErase"
        moments += StatusCall(nowMillis, zoneId)
        return heldBack(checkNotNull(eraseAnswers.poll()) { "No erase queued" })
    }

    override suspend fun photos(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PhotosScreen> {
        log += "photos"
        moments += StatusCall(nowMillis, zoneId)
        return photosAnswers.poll() ?: checkNotNull(photosNow?.invoke()) { "No photos answer queued" }
    }

    override suspend fun photoSize(
        width: Int,
        height: Int,
    ): BridgeResult<PhotoSize> {
        log += "photoSize"
        return checkNotNull(photoSizeAnswers.poll()) { "No photo size queued" }
    }

    override suspend fun addPhoto(
        request: PhotoRequest,
        jpeg: ByteArray,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        log += "addPhoto"
        addPhotoCalls += request to jpeg
        moments += StatusCall(nowMillis, zoneId)
        val gate = addPhotoHold
        addPhotoHold = null
        gate?.await()
        return addPhotoAnswers.poll()
            ?: checkNotNull(addPhotoNow?.invoke(request)) { "No answer to an added photo queued" }
    }

    override suspend fun photo(photoId: String): BridgeResult<ByteArray> {
        log += "photo"
        photoCalls += photoId
        return checkNotNull(photoAnswers.poll()) { "No picture queued" }
    }

    override suspend fun history(
        limit: Int,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HistoryScreen> {
        log += "history"
        historyCalls += limit
        moments += StatusCall(nowMillis, zoneId)
        val gate = historyHold
        historyHold = null
        val answer = historyAnswers.poll() ?: checkNotNull(historyNow?.invoke(limit)) { "No history answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun sessionDetail(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SessionDetailScreen> {
        log += "sessionDetail"
        detailCalls += sessionId
        moments += StatusCall(nowMillis, zoneId)
        val gate = historyHold
        historyHold = null
        val answer = detailAnswers.poll() ?: checkNotNull(detailNow?.invoke(sessionId)) { "No detail answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun recordAnswer(
        request: RecordRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RecordAnswer> {
        log += "recordAnswer:${request.action}"
        recordCalls += request
        moments += StatusCall(nowMillis, zoneId)
        val gate = recordHold
        recordHold = null
        val answer = recordAnswers.poll() ?: checkNotNull(recordNow?.invoke(request)) { "No answer to a delete queued" }
        gate?.await()
        return answer
    }

    override suspend fun records(
        request: RecordBatchRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RecordAnswer> {
        log += "records:${request.action}"
        batchCalls += request
        moments += StatusCall(nowMillis, zoneId)
        val gate = recordHold
        recordHold = null
        val answer = batchAnswers.poll() ?: checkNotNull(batchNow?.invoke(request)) { "No answer to a batch queued" }
        gate?.await()
        return answer
    }

    override suspend fun historyTable(
        request: HistoryTableRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HistoryTableScreen> {
        log += "historyTable"
        historyTableCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(historyTableNow?.invoke(request)) { "No table answer queued" }
    }

    override suspend fun activityDetail(
        activityId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ActivityDetailScreen> {
        log += "activityDetail"
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(activityDetailAnswers.poll()) { "No activity answer queued" }
    }

    override suspend fun board(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<BoardScreen> {
        log += "board"
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(boardAnswers.poll()) { "No board answer queued" }
    }

    /** [answer], once [progressHold] lets it go. */
    private suspend fun <Screen> progressHeldBack(answer: BridgeResult<Screen>): BridgeResult<Screen> {
        val gate = progressHold
        progressHold = null
        gate?.await()
        return answer
    }

    /** [answer], once [planHold] lets it go. */
    private suspend fun <Screen> planHeldBack(answer: BridgeResult<Screen>): BridgeResult<Screen> {
        val gate = planHold
        planHold = null
        gate?.await()
        return answer
    }

    /** The last answer repeats once the queue runs dry, so a test queues only what changes. */
    override suspend fun session(
        request: SessionRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LiveSessionScreen> {
        log += "session:${request.action}"
        sessionCalls += request
        moments += StatusCall(nowMillis, zoneId)
        val gate = sessionHold
        sessionHold = null
        val answer =
            sessionAnswers.poll() ?: checkNotNull(sessionNow?.invoke() ?: lastSession) { "No session answer queued" }
        lastSession = answer
        if (yieldInSession) yield()
        gate?.await()
        return answer
    }

    override suspend fun finishSession(
        request: FinishRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<FinishResult> {
        log += "finish"
        finishCalls += request
        moments += StatusCall(nowMillis, zoneId)
        val gate = finishHold
        finishHold = null
        val answer = checkNotNull(finishAnswers.poll()) { "No finish answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun summary(
        sessionId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SummaryScreen> {
        log += "summary"
        summaryCalls += sessionId
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(summaryAnswers.poll()) { "No summary answer queued" }
    }

    override suspend fun swapOptions(
        request: SwapRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SwapScreen> {
        log += "swap"
        swapCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(swapAnswers.poll()) { "No swap answer queued" }
    }

    override suspend fun health(
        request: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HealthAnswer> {
        log += "health"
        healthCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(healthAnswers.poll()) { "No answer to a look at Health Connect queued" }
    }

    override suspend fun takeHealth(
        reading: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        log += "takeHealth"
        takeHealthCalls += reading
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(takeHealthAnswers.poll()) { "No answer to a health reading queued" }
    }

    override suspend fun healthWrites(
        request: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<String> {
        log += "healthWrites"
        healthWritesCalls += request
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(healthWritesAnswers.poll()) { "No answer about what to write queued" }
    }

    override suspend fun debugSession(
        arguments: DebugSession,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> {
        log += "debug"
        debugCalls += arguments
        moments += StatusCall(nowMillis, zoneId)
        return checkNotNull(debugAnswers.poll()) { "No debug answer queued" }
    }

    override fun close() {
        closed += 1
    }
}
