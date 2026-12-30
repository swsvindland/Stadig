package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred

/** The moment and zone a call carried. */
data class CallMoment(
    val nowMillis: Long,
    val zoneId: String,
)

/**
 * A [MacroAppBridge] that answers from queues the test fills, keeps its calls, and can hold a call until the test releases it.
 * A status call past the queue's end answers with [statusOf], else as the last one did.
 */
class FakeMacroAppBridge : MacroAppBridge {
    val statusAnswers = ArrayDeque<BridgeResult<MacroAppStatus>>()
    val onboardingAnswers = ArrayDeque<BridgeResult<MacroOnboardingScreen>>()
    val completeAnswers = ArrayDeque<BridgeResult<MacroAppStatus>>()
    val seedAnswers = ArrayDeque<BridgeResult<MacroAppStatus>>()
    val todayAnswers = ArrayDeque<BridgeResult<MacroTodayScreen>>()
    val settleAnswers = ArrayDeque<BridgeResult<MacroAppStatus>>()
    val dayAnswers = ArrayDeque<BridgeResult<MacroLogDay>>()
    val planAnswers = ArrayDeque<BridgeResult<MacroPlanScreen>>()
    val replanAnswers = ArrayDeque<BridgeResult<MacroReplanScreen>>()
    val chooserAnswers = ArrayDeque<BridgeResult<MacroChooserScreen>>()

    val startAnswers = ArrayDeque<BridgeResult<MacroPlanResult>>()
    val checkInsAnswers = ArrayDeque<BridgeResult<MacroCheckInsScreen>>()
    val progressAnswers = ArrayDeque<BridgeResult<MacroProgressScreen>>()
    val shapeAnswers = ArrayDeque<BridgeResult<MacroShapeScreen>>()
    val sourcesAnswers = ArrayDeque<BridgeResult<SourcesView>>()
    val nutrientsAnswers = ArrayDeque<BridgeResult<MacroNutrientsScreen>>()
    val weekFoodAnswers = ArrayDeque<BridgeResult<MacroWeekFood>>()

    /** What a [weekFood] call answers when nothing is queued for it. */
    var weekFoodOf: ((MacroWeekFoodRequest) -> MacroWeekFood)? = null

    val putAwayAnswers = ArrayDeque<BridgeResult<MacroPutAwayList>>()

    /** The answers of those, in the order they're called. */
    val changeAnswers = ArrayDeque<BridgeResult<MacroPlanResult>>()

    val composerAnswers = ArrayDeque<BridgeResult<MacroComposerScreen>>()

    /** What a [composer] call answers when nothing is queued for it. */
    var composerOf: ((MacroComposerRequest) -> MacroComposerScreen)? = null

    val composerLogAnswers = ArrayDeque<BridgeResult<MacroComposerLogged>>()

    val amountAnswers = ArrayDeque<BridgeResult<MacroAmountScreen>>()
    val quickAddAnswers = ArrayDeque<BridgeResult<MacroQuickAddScreen>>()

    val loggerAnswers = ArrayDeque<BridgeResult<MacroLoggerScreen>>()

    /** What a [logger] call answers when nothing is queued for it. */
    var loggerOf: ((MacroLoggerRequest) -> MacroLoggerScreen)? = null

    val loggerTimeAnswers = ArrayDeque<BridgeResult<MacroLoggerTime>>()

    val mealAnswers = ArrayDeque<BridgeResult<MacroMealScreen>>()

    val moreAnswers = ArrayDeque<BridgeResult<MacroTodayMore>>()

    /** What each [todayMore] was sent as put away. */
    val moreAway = mutableListOf<List<MacroPutAway>>()

    /** What a [todayMore] call answers when nothing is queued for it. */
    var moreOf: ((CallMoment) -> MacroTodayMore)? = null

    val weighInAnswers = ArrayDeque<BridgeResult<MacroWeighInScreen>>()

    /** What a [weighIn] call answers when nothing is queued for it. */
    var weighInOf: ((MacroWeighInRequest) -> MacroWeighInScreen)? = null

    /**
     * The answers of [logAgain], [deleteFoods], [undo], [saveAmount], [saveQuickAdd], [loggerAdd], [placeFoods], [changeMeal], [logFits],
     * [logFix], [markDay], [saveWeighIn], [markDoses], [takeExtra], [deleteDoses], [addWater] and [logDrink], in the order they're called.
     */
    val receipts = ArrayDeque<BridgeResult<MacroReceipt>>()

    /** The status for the moment a call carries, for a test whose day moves. */
    var statusOf: ((CallMoment) -> MacroAppStatus)? = null

    val statusCalls = mutableListOf<CallMoment>()
    val onboardingCalls = mutableListOf<MacroOnboardingRequest>()
    val completeCalls = mutableListOf<MacroOnboardingAnswers>()

    /** The person's own targets that came with each of [completeCalls]. */
    val completedOwn = mutableListOf<MacroTargetNumbers?>()
    val seedCalls = mutableListOf<Pair<MacroDebugSeed, CallMoment>>()
    val todayCalls = mutableListOf<CallMoment>()
    val settleCalls = mutableListOf<CallMoment>()
    val dayCalls = mutableListOf<Pair<MacroLogRequest, CallMoment>>()
    val planCalls = mutableListOf<CallMoment>()
    val replanCalls = mutableListOf<Pair<MacroReplanRequest, CallMoment>>()
    val chooserCalls = mutableListOf<Pair<MacroChooserRequest, CallMoment>>()

    val startCalls = mutableListOf<Pair<MacroPlanStart, CallMoment>>()
    val checkInsCalls = mutableListOf<CallMoment>()
    val progressCalls = mutableListOf<Pair<MacroProgressRequest, CallMoment>>()
    val shapeCalls = mutableListOf<CallMoment>()

    /** By the page's name. */
    val sourcesCalls = mutableListOf<Pair<String, CallMoment>>()
    val nutrientsCalls = mutableListOf<CallMoment>()
    val weekFoodCalls = mutableListOf<Pair<MacroWeekFoodRequest, CallMoment>>()
    val putAwayCalls = mutableListOf<Pair<MacroPutAwayRequest, CallMoment>>()

    /** The answers of [foodEditor], [saveFood] and [favorite], in the order they're called. */
    val foodEditorAnswers = ArrayDeque<BridgeResult<MacroFoodEditorScreen>>()
    val foodSavedAnswers = ArrayDeque<BridgeResult<MacroFoodSaved>>()
    val favoriteAnswers = ArrayDeque<BridgeResult<MacroFavorite>>()

    /** What those three were called with, in order, and when. */
    val ownFoodsCalls = mutableListOf<Pair<Any, CallMoment>>()

    /** The answers of [settings] and [changeSetting], in the order they're called, and [foodData]'s. */
    val settingsAnswers = ArrayDeque<BridgeResult<MacroSettingsScreen>>()
    val foodDataAnswers = ArrayDeque<BridgeResult<MacroFoodData>>()

    /** The change those two were called with, null for a reading, in order, and when. */
    val settingsCalls = mutableListOf<Pair<MacroSettingChange?, CallMoment>>()

    /** The answers of [trackers], and what it was called with. */
    val trackersAnswers = ArrayDeque<BridgeResult<MacroTrackers>>()
    val trackersCalls = mutableListOf<Pair<MacroTrackersRequest, CallMoment>>()

    /** The answers of [fast], and what it was called with. */
    val fastAnswers = ArrayDeque<BridgeResult<MacroFastScreen>>()
    val fastCalls = mutableListOf<Pair<MacroFastRequest, CallMoment>>()

    /** The answers of [supplements], [supplementEditor], [caffeine] and [tracking], and what those of them that are asked something were. */
    val supplementsAnswers = ArrayDeque<BridgeResult<MacroSupplementsScreen>>()
    val supplementEditorAnswers = ArrayDeque<BridgeResult<MacroSupplementEditorScreen>>()
    val caffeineAnswers = ArrayDeque<BridgeResult<MacroCaffeineScreen>>()
    val trackingAnswers = ArrayDeque<BridgeResult<MacroTracking>>()
    val supplementsCalls = mutableListOf<CallMoment>()
    val supplementEditorCalls = mutableListOf<Pair<MacroSupplementEditorRequest, CallMoment>>()

    /** The answers of [supplementMatches], in the order they're called, and what was searched for. */
    val supplementMatchesAnswers = ArrayDeque<BridgeResult<MacroSupplementMatches>>()
    val supplementMatchesCalls = mutableListOf<Pair<MacroSupplementSearch, CallMoment>>()
    val caffeineCalls = mutableListOf<Pair<MacroCaffeineRequest, CallMoment>>()
    val trackingCalls = mutableListOf<CallMoment>()

    /** The answers of [outside], and those of [reminders] and [changeReminder] in the order they're called. */
    val outsideAnswers = ArrayDeque<BridgeResult<MacroOutside>>()
    val reminderAnswers = ArrayDeque<BridgeResult<MacroReminderSettings>>()
    val outsideCalls = mutableListOf<CallMoment>()

    /** The change those two were called with, null for a reading, in order, and when. */
    val reminderCalls = mutableListOf<Pair<MacroReminderChange?, CallMoment>>()

    /** The answers of [openCatalogs] and [barcode], in the order they're called, and what each was called with. */
    val catalogAnswers = ArrayDeque<BridgeResult<MacroCatalogsOpened>>()
    val barcodeAnswers = ArrayDeque<BridgeResult<MacroBarcodeAnswer>>()
    val catalogCalls = mutableListOf<MacroCatalogsOpen>()
    val barcodeCalls = mutableListOf<Pair<MacroBarcodeAsk, CallMoment>>()

    /** The answers of the scanner's and the label's calls, in the order they're called, and what each was called with. */
    val scanAnswers = ArrayDeque<BridgeResult<MacroScanScreen>>()
    val labelAnswers = ArrayDeque<BridgeResult<MacroLabelOpened>>()
    val reviewAnswers = ArrayDeque<BridgeResult<MacroLabelReview>>()
    val labelSaves = ArrayDeque<BridgeResult<MacroLabelSaved>>()
    val scanCalls = mutableListOf<Pair<Any, CallMoment?>>()

    /** The answers of [makeBackup], [restoreBackup], [makeCsv] and [debugErase], in the order they're called. */
    val backupAnswers = ArrayDeque<BridgeResult<MacroBackupMade>>()
    val restoreAnswers = ArrayDeque<BridgeResult<MacroRestoreAnswer>>()
    val csvAnswers = ArrayDeque<BridgeResult<MacroCSVMade>>()
    val eraseAnswers = ArrayDeque<BridgeResult<MacroAppStatus>>()

    /** What those four were called with, in order, and when: "backup" with its folder, "restore" with its file, "csv" and "erase". */
    val dataCalls = mutableListOf<Pair<String, CallMoment>>()

    /** What a [targets] call answers, and what they were called with. */
    var targetsOf: ((MacroTargetsRequest) -> MacroTargetsScreen)? = null
    val targetsCalls = mutableListOf<Pair<MacroTargetsRequest, CallMoment>>()

    /** The next [targets] waits for it before it returns its answer; then it clears. */
    var targetsHold: CompletableDeferred<Unit>? = null

    /** The same of the finish line and the life modes. */
    var finishLineOf: ((MacroFinishLineRequest) -> MacroFinishLineScreen)? = null
    val finishLineCalls = mutableListOf<Pair<MacroFinishLineRequest, CallMoment>>()
    var finishLineHold: CompletableDeferred<Unit>? = null
    var lifeModeOf: ((MacroLifeRequest) -> MacroLifeAnswer)? = null
    val lifeModeCalls = mutableListOf<Pair<MacroLifeRequest, CallMoment>>()
    var lifeModeHold: CompletableDeferred<Unit>? = null

    /** What [changePlan], [answerWeek], [saveTargets], [saveFinishLine] and [saveLifeMode] were called with, in order, and when. */
    val changeCalls = mutableListOf<Pair<Any, CallMoment>>()

    val composerCalls = mutableListOf<Pair<MacroComposerRequest, CallMoment>>()
    val composerLogCalls = mutableListOf<Pair<MacroComposerLog, CallMoment>>()
    val amountCalls = mutableListOf<Pair<MacroAmountRequest, CallMoment>>()
    val quickAddCalls = mutableListOf<Pair<MacroQuickAdd, CallMoment>>()
    val loggerCalls = mutableListOf<Pair<MacroLoggerRequest, CallMoment>>()
    val loggerTimeCalls = mutableListOf<Pair<MacroPickedTime, CallMoment>>()
    val mealCalls = mutableListOf<Pair<MacroMealRequest, CallMoment>>()
    val moreCalls = mutableListOf<CallMoment>()
    val weighInCalls = mutableListOf<Pair<MacroWeighInRequest, CallMoment>>()
    var released = 0

    /** What the calls that [receipts] answer were called with (a request, or an Undo's token), in order, and when. */
    val writes = mutableListOf<Pair<Any, CallMoment>>()

    /** The moments of the onboarding and completing calls, in order. */
    val onboardingMoments = mutableListOf<CallMoment>()
    var closed = 0

    /** While set, a status call waits for it before it answers. */
    var statusHold: CompletableDeferred<Unit>? = null

    /** The next onboarding call waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var onboardingHold: CompletableDeferred<Unit>? = null

    /** The next completing call waits for it before it returns its answer; then it clears. */
    var completeHold: CompletableDeferred<Unit>? = null

    /** The next seeding call waits for it before it returns its answer; then it clears. */
    var seedHold: CompletableDeferred<Unit>? = null

    /** The next call for Today waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var todayHold: CompletableDeferred<Unit>? = null

    /** The next call to settle waits for it before it returns its answer; then it clears. */
    var settleHold: CompletableDeferred<Unit>? = null

    /** The next call for a day of the log waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var dayHold: CompletableDeferred<Unit>? = null

    /** The next call for what's typed waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var composerHold: CompletableDeferred<Unit>? = null

    /** The next log from a composer waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var composerLogHold: CompletableDeferred<Unit>? = null

    /** The next call for an amount waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var amountHold: CompletableDeferred<Unit>? = null

    /** The same for the next [quickAdd]. */
    var quickAddHold: CompletableDeferred<Unit>? = null

    /** The same for the next [logger]. */
    var loggerHold: CompletableDeferred<Unit>? = null

    /** The same for the next [todayMore]. */
    var moreHold: CompletableDeferred<Unit>? = null

    /** The same for the next [weighIn]. */
    var weighInHold: CompletableDeferred<Unit>? = null

    /** The same for the next [loggerTime]. */
    var loggerTimeHold: CompletableDeferred<Unit>? = null

    /** The same for the next [meal]. */
    var mealHold: CompletableDeferred<Unit>? = null

    /** The next call for Plan waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var planHold: CompletableDeferred<Unit>? = null

    /** The same for the next [progress] call. */
    var progressHold: CompletableDeferred<Unit>? = null

    /** The same for the next [weekFood] call that looks for a food. */
    var searchHold: CompletableDeferred<Unit>? = null

    /** The same for the next [putAway] call. */
    var putAwayHold: CompletableDeferred<Unit>? = null

    /** The same for the next start. */
    var startHold: CompletableDeferred<Unit>? = null

    /** Every call for Replan's plan or the phases waits for it, for as long as it's here. */
    var sheetHold: CompletableDeferred<Unit>? = null

    /** The same for the next of those that change the plan. */
    var changeHold: CompletableDeferred<Unit>? = null

    /** The next write waits for it before it returns its answer (chosen when the call arrives); then it clears. */
    var writeHold: CompletableDeferred<Unit>? = null

    /** Holds the next of [dataCalls] until it's completed. */
    var dataHold: CompletableDeferred<Unit>? = null

    private var lastStatus: BridgeResult<MacroAppStatus>? = null

    override suspend fun status(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> {
        val moment = CallMoment(nowMillis, zoneId)
        statusCalls += moment
        statusHold?.await()
        val answer =
            statusAnswers.removeFirstOrNull()
                ?: statusOf?.let { BridgeResult.Ok(it(moment)) }
                ?: checkNotNull(lastStatus) { "No status answer queued" }
        lastStatus = answer
        return answer
    }

    override suspend fun onboarding(
        request: MacroOnboardingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOnboardingScreen> {
        onboardingCalls += request
        onboardingMoments += CallMoment(nowMillis, zoneId)
        val gate = onboardingHold
        onboardingHold = null
        val answer = checkNotNull(onboardingAnswers.removeFirstOrNull()) { "No onboarding answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun completeOnboarding(
        finish: MacroOnboardingFinish,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> {
        completeCalls += finish.answers
        completedOwn += finish.own
        onboardingMoments += CallMoment(nowMillis, zoneId)
        val gate = completeHold
        completeHold = null
        val answer = checkNotNull(completeAnswers.removeFirstOrNull()) { "No complete answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun debugSeed(
        seed: MacroDebugSeed,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> {
        seedCalls += seed to CallMoment(nowMillis, zoneId)
        val gate = seedHold
        seedHold = null
        val answer = checkNotNull(seedAnswers.removeFirstOrNull()) { "No seed answer queued" }
        gate?.await()
        return answer
    }

    override suspend fun today(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTodayScreen> {
        todayCalls += CallMoment(nowMillis, zoneId)
        val gate = todayHold
        todayHold = null
        val answer = checkNotNull(todayAnswers.removeFirstOrNull()) { "No answer for Today queued" }
        gate?.await()
        return answer
    }

    override suspend fun settle(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAppStatus> {
        settleCalls += CallMoment(nowMillis, zoneId)
        val gate = settleHold
        settleHold = null
        val answer = checkNotNull(settleAnswers.removeFirstOrNull()) { "No answer to settle queued" }
        gate?.await()
        return answer
    }

    override suspend fun logDay(
        request: MacroLogRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLogDay> {
        dayCalls += request to CallMoment(nowMillis, zoneId)
        val gate = dayHold
        dayHold = null
        val answer = checkNotNull(dayAnswers.removeFirstOrNull()) { "No day queued" }
        gate?.await()
        return answer
    }

    override suspend fun composer(
        request: MacroComposerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroComposerScreen> {
        composerCalls += request to CallMoment(nowMillis, zoneId)
        val gate = composerHold
        composerHold = null
        val answer =
            composerAnswers.removeFirstOrNull()
                ?: BridgeResult.Ok(checkNotNull(composerOf) { "No answer for the composer queued" }(request))
        gate?.await()
        return answer
    }

    override suspend fun composerLog(
        request: MacroComposerLog,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroComposerLogged> {
        composerLogCalls += request to CallMoment(nowMillis, zoneId)
        val gate = composerLogHold
        composerLogHold = null
        val answer = checkNotNull(composerLogAnswers.removeFirstOrNull()) { "No log from the composer queued" }
        gate?.await()
        return answer
    }

    override suspend fun amount(
        request: MacroAmountRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroAmountScreen> {
        amountCalls += request to CallMoment(nowMillis, zoneId)
        val gate = amountHold
        amountHold = null
        val answer = checkNotNull(amountAnswers.removeFirstOrNull()) { "No amount queued" }
        gate?.await()
        return answer
    }

    override suspend fun saveAmount(
        save: MacroAmountSave,
        nowMillis: Long,
        zoneId: String,
    ) = write(save, CallMoment(nowMillis, zoneId))

    override suspend fun quickAdd(
        typed: MacroQuickAdd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroQuickAddScreen> {
        quickAddCalls += typed to CallMoment(nowMillis, zoneId)
        val gate = quickAddHold
        quickAddHold = null
        val answer = checkNotNull(quickAddAnswers.removeFirstOrNull()) { "No quick add queued" }
        gate?.await()
        return answer
    }

    override suspend fun saveQuickAdd(
        save: MacroQuickAddSave,
        nowMillis: Long,
        zoneId: String,
    ) = write(save, CallMoment(nowMillis, zoneId))

    override suspend fun logger(
        request: MacroLoggerRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerScreen> {
        loggerCalls += request to CallMoment(nowMillis, zoneId)
        val gate = loggerHold
        loggerHold = null
        val answer =
            loggerAnswers.removeFirstOrNull()
                ?: BridgeResult.Ok(checkNotNull(loggerOf) { "No answer for the logger queued" }(request))
        gate?.await()
        return answer
    }

    override suspend fun loggerAdd(
        add: MacroLoggerAdd,
        nowMillis: Long,
        zoneId: String,
    ) = write(add, CallMoment(nowMillis, zoneId))

    override suspend fun loggerTime(
        time: MacroPickedTime,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLoggerTime> {
        loggerTimeCalls += time to CallMoment(nowMillis, zoneId)
        val gate = loggerTimeHold
        loggerTimeHold = null
        val answer = checkNotNull(loggerTimeAnswers.removeFirstOrNull()) { "No time queued" }
        gate?.await()
        return answer
    }

    override suspend fun placeFoods(
        request: MacroPlaceRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun meal(
        request: MacroMealRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroMealScreen> {
        mealCalls += request to CallMoment(nowMillis, zoneId)
        val gate = mealHold
        mealHold = null
        val answer = checkNotNull(mealAnswers.removeFirstOrNull()) { "No meal queued" }
        gate?.await()
        return answer
    }

    override suspend fun changeMeal(
        change: MacroMealChange,
        nowMillis: Long,
        zoneId: String,
    ) = write(change, CallMoment(nowMillis, zoneId))

    override suspend fun todayMore(
        request: MacroTodayMoreRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTodayMore> {
        val moment = CallMoment(nowMillis, zoneId)
        moreCalls += moment
        moreAway += request.hidden
        val gate = moreHold
        moreHold = null
        val answer =
            moreAnswers.removeFirstOrNull()
                ?: BridgeResult.Ok(checkNotNull(moreOf) { "No answer for the rest of Today queued" }(moment))
        gate?.await()
        return answer
    }

    override suspend fun logFits(
        request: MacroFitsRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun markDay(
        request: MacroDayStateRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun weighIn(
        request: MacroWeighInRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroWeighInScreen> {
        weighInCalls += request to CallMoment(nowMillis, zoneId)
        val gate = weighInHold
        weighInHold = null
        val answer =
            weighInAnswers.removeFirstOrNull()
                ?: BridgeResult.Ok(checkNotNull(weighInOf) { "No answer for the weigh-in queued" }(request))
        gate?.await()
        return answer
    }

    override suspend fun saveWeighIn(
        save: MacroWeighInSave,
        nowMillis: Long,
        zoneId: String,
    ) = write(save, CallMoment(nowMillis, zoneId))

    override suspend fun releaseMemory(): BridgeResult<Unit> {
        released += 1
        return BridgeResult.Ok(Unit)
    }

    override suspend fun logAgain(
        request: MacroAgainRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun deleteFoods(
        request: MacroFoodsRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun undo(
        token: Int,
        nowMillis: Long,
        zoneId: String,
    ) = write(token, CallMoment(nowMillis, zoneId))

    override suspend fun trackers(
        request: MacroTrackersRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTrackers> {
        trackersCalls += request to CallMoment(nowMillis, zoneId)
        return checkNotNull(trackersAnswers.removeFirstOrNull()) { "No trackers queued" }
    }

    override suspend fun markDoses(
        mark: MacroDoseMark,
        nowMillis: Long,
        zoneId: String,
    ) = write(mark, CallMoment(nowMillis, zoneId))

    override suspend fun takeExtra(
        request: MacroExtraRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun deleteDoses(
        request: MacroDosesRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun addWater(
        request: MacroWaterRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun logDrink(
        request: MacroDrinkRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun fast(
        request: MacroFastRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFastScreen> {
        fastCalls += request to CallMoment(nowMillis, zoneId)
        return checkNotNull(fastAnswers.removeFirstOrNull()) { "No fast queued" }
    }

    override suspend fun startFast(
        start: MacroFastStart,
        nowMillis: Long,
        zoneId: String,
    ) = write(start, CallMoment(nowMillis, zoneId))

    override suspend fun endFast(
        end: MacroFastEnd,
        nowMillis: Long,
        zoneId: String,
    ) = write(end, CallMoment(nowMillis, zoneId))

    override suspend fun changeFast(
        edit: MacroFastEdit,
        nowMillis: Long,
        zoneId: String,
    ) = write(edit, CallMoment(nowMillis, zoneId))

    override suspend fun deleteFast(
        request: MacroFastDelete,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun supplements(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementsScreen> {
        supplementsCalls += CallMoment(nowMillis, zoneId)
        return checkNotNull(supplementsAnswers.removeFirstOrNull()) { "No supplements queued" }
    }

    override suspend fun supplementEditor(
        request: MacroSupplementEditorRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementEditorScreen> {
        supplementEditorCalls += request to CallMoment(nowMillis, zoneId)
        return checkNotNull(supplementEditorAnswers.removeFirstOrNull()) { "No editor queued" }
    }

    override suspend fun supplementMatches(
        search: MacroSupplementSearch,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSupplementMatches> {
        supplementMatchesCalls += search to CallMoment(nowMillis, zoneId)
        return checkNotNull(supplementMatchesAnswers.removeFirstOrNull()) { "No search queued" }
    }

    override suspend fun saveSupplement(
        save: MacroSupplementSave,
        nowMillis: Long,
        zoneId: String,
    ) = write(save, CallMoment(nowMillis, zoneId))

    override suspend fun pauseSupplement(
        pause: MacroSupplementPause,
        nowMillis: Long,
        zoneId: String,
    ) = write(pause, CallMoment(nowMillis, zoneId))

    override suspend fun removeSupplement(
        remove: MacroSupplementRemove,
        nowMillis: Long,
        zoneId: String,
    ) = write(remove, CallMoment(nowMillis, zoneId))

    override suspend fun caffeine(
        request: MacroCaffeineRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroCaffeineScreen> {
        caffeineCalls += request to CallMoment(nowMillis, zoneId)
        return checkNotNull(caffeineAnswers.removeFirstOrNull()) { "No cut-back queued" }
    }

    override suspend fun tracking(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTracking> {
        trackingCalls += CallMoment(nowMillis, zoneId)
        return checkNotNull(trackingAnswers.removeFirstOrNull()) { "Nothing tracked queued" }
    }

    override suspend fun changeTracking(
        change: MacroTrackingChange,
        nowMillis: Long,
        zoneId: String,
    ) = write(change, CallMoment(nowMillis, zoneId))

    override suspend fun openCatalogs(request: MacroCatalogsOpen): BridgeResult<MacroCatalogsOpened> {
        catalogCalls += request
        return checkNotNull(catalogAnswers.removeFirstOrNull()) { "No opened catalogs queued" }
    }

    override suspend fun barcode(
        request: MacroBarcodeAsk,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroBarcodeAnswer> {
        barcodeCalls += request to CallMoment(nowMillis, zoneId)
        return checkNotNull(barcodeAnswers.removeFirstOrNull()) { "No barcode queued" }
    }

    override suspend fun scanFrame(
        frame: MacroScanFrame,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroScanScreen> {
        scanCalls += frame to CallMoment(nowMillis, zoneId)
        return checkNotNull(scanAnswers.removeFirstOrNull()) { "No scan queued" }
    }

    override suspend fun reviewScan(
        request: MacroScanEnd,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelOpened> = opened(request, CallMoment(nowMillis, zoneId))

    override suspend fun readLabel(
        picture: MacroLabelPicture,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelOpened> = opened(picture, CallMoment(nowMillis, zoneId))

    private fun opened(
        request: Any,
        moment: CallMoment,
    ): BridgeResult<MacroLabelOpened> {
        scanCalls += request to moment
        return checkNotNull(labelAnswers.removeFirstOrNull()) { "No label queued" }
    }

    override suspend fun labelReview(request: MacroLabelCheck): BridgeResult<MacroLabelReview> {
        scanCalls += request to null
        return checkNotNull(reviewAnswers.removeFirstOrNull()) { "No review queued" }
    }

    override suspend fun saveLabelFood(
        save: MacroLabelSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLabelSaved> {
        scanCalls += save to CallMoment(nowMillis, zoneId)
        return checkNotNull(labelSaves.removeFirstOrNull()) { "No label's save queued" }
    }

    override suspend fun outside(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroOutside> {
        outsideCalls += CallMoment(nowMillis, zoneId)
        return checkNotNull(outsideAnswers.removeFirstOrNull()) { "Nothing outside queued" }
    }

    override suspend fun reminders(
        nowMillis: Long,
        zoneId: String,
    ) = reminders(null, CallMoment(nowMillis, zoneId))

    override suspend fun changeReminder(
        change: MacroReminderChange,
        nowMillis: Long,
        zoneId: String,
    ) = reminders(change, CallMoment(nowMillis, zoneId))

    private fun reminders(
        change: MacroReminderChange?,
        moment: CallMoment,
    ): BridgeResult<MacroReminderSettings> {
        reminderCalls += change to moment
        return checkNotNull(reminderAnswers.removeFirstOrNull()) { "No reminders queued" }
    }

    private suspend fun write(
        what: Any,
        moment: CallMoment,
    ): BridgeResult<MacroReceipt> {
        writes += what to moment
        val gate = writeHold
        writeHold = null
        val answer = checkNotNull(receipts.removeFirstOrNull()) { "No receipt queued" }
        gate?.await()
        return answer
    }

    override suspend fun progress(
        request: MacroProgressRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroProgressScreen> {
        progressCalls += request to CallMoment(nowMillis, zoneId)
        val gate = progressHold
        progressHold = null
        val answer = checkNotNull(progressAnswers.removeFirstOrNull()) { "No answer for Progress queued" }
        gate?.await()
        return answer
    }

    override suspend fun shape(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroShapeScreen> {
        shapeCalls += CallMoment(nowMillis, zoneId)
        return checkNotNull(shapeAnswers.removeFirstOrNull()) { "No answer for Your shape queued" }
    }

    override suspend fun nutrients(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroNutrientsScreen> {
        nutrientsCalls += CallMoment(nowMillis, zoneId)
        return checkNotNull(nutrientsAnswers.removeFirstOrNull()) { "No answer for the nutrients queued" }
    }

    override suspend fun weekFood(
        request: MacroWeekFoodRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroWeekFood> {
        weekFoodCalls += request to CallMoment(nowMillis, zoneId)
        val answer =
            weekFoodAnswers.removeFirstOrNull()
                ?: BridgeResult.Ok(checkNotNull(weekFoodOf) { "No answer for the week's food queued" }(request))
        if (request.search) searchHold.also { searchHold = null }?.await()
        return answer
    }

    override suspend fun logFix(
        request: MacroFixRequest,
        nowMillis: Long,
        zoneId: String,
    ) = write(request, CallMoment(nowMillis, zoneId))

    override suspend fun putAway(
        request: MacroPutAwayRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPutAwayList> {
        putAwayCalls += request to CallMoment(nowMillis, zoneId)
        val answer = checkNotNull(putAwayAnswers.removeFirstOrNull()) { "No answer to putting away queued" }
        putAwayHold.also { putAwayHold = null }?.await()
        return answer
    }

    override suspend fun sources(
        screen: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SourcesView> {
        sourcesCalls += screen to CallMoment(nowMillis, zoneId)
        return checkNotNull(sourcesAnswers.removeFirstOrNull()) { "No answer for a page's sources queued" }
    }

    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanScreen> {
        planCalls += CallMoment(nowMillis, zoneId)
        val gate = planHold
        planHold = null
        val answer = checkNotNull(planAnswers.removeFirstOrNull()) { "No answer for Plan queued" }
        gate?.await()
        return answer
    }

    override suspend fun replan(
        request: MacroReplanRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroReplanScreen> {
        replanCalls += request to CallMoment(nowMillis, zoneId)
        val answer = checkNotNull(replanAnswers.removeFirstOrNull()) { "No answer for Replan queued" }
        sheetHold?.await()
        return answer
    }

    override suspend fun phaseChooser(
        request: MacroChooserRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroChooserScreen> {
        chooserCalls += request to CallMoment(nowMillis, zoneId)
        val answer = checkNotNull(chooserAnswers.removeFirstOrNull()) { "No answer for the phases queued" }
        sheetHold?.await()
        return answer
    }

    override suspend fun startPlan(
        request: MacroPlanStart,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroPlanResult> {
        startCalls += request to CallMoment(nowMillis, zoneId)
        val gate = startHold
        startHold = null
        val answer = checkNotNull(startAnswers.removeFirstOrNull()) { "No answer to a start queued" }
        gate?.await()
        return answer
    }

    override suspend fun changePlan(
        request: MacroPlanChange,
        nowMillis: Long,
        zoneId: String,
    ) = change(request, CallMoment(nowMillis, zoneId))

    override suspend fun answerWeek(
        request: MacroWeekAnswer,
        nowMillis: Long,
        zoneId: String,
    ) = change(request, CallMoment(nowMillis, zoneId))

    override suspend fun saveTargets(
        save: MacroTargetsSave,
        nowMillis: Long,
        zoneId: String,
    ) = change(save, CallMoment(nowMillis, zoneId))

    override suspend fun targets(
        request: MacroTargetsRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroTargetsScreen> {
        targetsCalls += request to CallMoment(nowMillis, zoneId)
        val gate = targetsHold
        targetsHold = null
        val answer = checkNotNull(targetsOf) { "No answer for the targets" }(request)
        gate?.await()
        return BridgeResult.Ok(answer)
    }

    override suspend fun foodEditor(
        request: MacroFoodEditorRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFoodEditorScreen> {
        ownFoodsCalls += request to CallMoment(nowMillis, zoneId)
        return checkNotNull(foodEditorAnswers.removeFirstOrNull()) { "No food's numbers queued" }
    }

    override suspend fun saveFood(
        save: MacroFoodSave,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFoodSaved> {
        ownFoodsCalls += save to CallMoment(nowMillis, zoneId)
        return checkNotNull(foodSavedAnswers.removeFirstOrNull()) { "No saved food queued" }
    }

    override suspend fun favorite(
        change: MacroFavoriteChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFavorite> {
        ownFoodsCalls += change to CallMoment(nowMillis, zoneId)
        return checkNotNull(favoriteAnswers.removeFirstOrNull()) { "No star queued" }
    }

    override suspend fun settings(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSettingsScreen> {
        settingsCalls += null to CallMoment(nowMillis, zoneId)
        return checkNotNull(settingsAnswers.removeFirstOrNull()) { "No settings queued" }
    }

    override suspend fun changeSetting(
        change: MacroSettingChange,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroSettingsScreen> {
        settingsCalls += change to CallMoment(nowMillis, zoneId)
        return checkNotNull(settingsAnswers.removeFirstOrNull()) { "No settings queued" }
    }

    override suspend fun foodData(): BridgeResult<MacroFoodData> =
        checkNotNull(foodDataAnswers.removeFirstOrNull()) { "No food data queued" }

    override suspend fun makeBackup(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ) = data("backup $folder", CallMoment(nowMillis, zoneId), backupAnswers)

    override suspend fun restoreBackup(
        path: String,
        nowMillis: Long,
        zoneId: String,
    ) = data("restore $path", CallMoment(nowMillis, zoneId), restoreAnswers)

    override suspend fun makeCsv(
        folder: String,
        nowMillis: Long,
        zoneId: String,
    ) = data("csv $folder", CallMoment(nowMillis, zoneId), csvAnswers)

    override suspend fun debugErase(
        nowMillis: Long,
        zoneId: String,
    ) = data("erase", CallMoment(nowMillis, zoneId), eraseAnswers)

    private suspend fun <T> data(
        what: String,
        moment: CallMoment,
        answers: ArrayDeque<BridgeResult<T>>,
    ): BridgeResult<T> {
        dataCalls += what to moment
        val gate = dataHold
        dataHold = null
        val answer = checkNotNull(answers.removeFirstOrNull()) { "No answer queued for $what" }
        gate?.await()
        return answer
    }

    override suspend fun saveFinishLine(
        save: MacroFinishLineSave,
        nowMillis: Long,
        zoneId: String,
    ) = change(save, CallMoment(nowMillis, zoneId))

    override suspend fun finishLine(
        request: MacroFinishLineRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroFinishLineScreen> {
        finishLineCalls += request to CallMoment(nowMillis, zoneId)
        val gate = finishLineHold
        finishLineHold = null
        val answer = checkNotNull(finishLineOf) { "No answer for the finish line" }(request)
        gate?.await()
        return BridgeResult.Ok(answer)
    }

    override suspend fun saveLifeMode(
        save: MacroLifeSave,
        nowMillis: Long,
        zoneId: String,
    ) = change(save, CallMoment(nowMillis, zoneId))

    override suspend fun lifeMode(
        request: MacroLifeRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroLifeAnswer> {
        lifeModeCalls += request to CallMoment(nowMillis, zoneId)
        val gate = lifeModeHold
        lifeModeHold = null
        val answer = checkNotNull(lifeModeOf) { "No answer for a life mode" }(request)
        gate?.await()
        return BridgeResult.Ok(answer)
    }

    private suspend fun change(
        what: Any,
        moment: CallMoment,
    ): BridgeResult<MacroPlanResult> {
        changeCalls += what to moment
        val gate = changeHold
        changeHold = null
        val answer = checkNotNull(changeAnswers.removeFirstOrNull()) { "No answer to a change queued" }
        gate?.await()
        return answer
    }

    override suspend fun checkIns(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MacroCheckInsScreen> {
        checkInsCalls += CallMoment(nowMillis, zoneId)
        return checkNotNull(checkInsAnswers.removeFirstOrNull()) { "No answer for the check-ins queued" }
    }

    override fun close() {
        closed += 1
    }
}

/** Today as Swift sends it, for the tests: the two goldens' own values (`macro-today-screen.json` and `macro-today-first-day.json`). */
object TodayFixtures {
    private fun day(
        day: Int,
        timing: String,
        target: Int? = 2200,
        eaten: Int = 0,
        planned: Int? = null,
        eatenShare: Double = 0.0,
        totalShare: Double = eatenShare,
    ) = MacroWeekDay(
        day = "2026-12-$day",
        timing = timing,
        eaten = eaten,
        planned = planned,
        logged = eaten > 0,
        target = target,
        eatenShare = eatenShare,
        totalShare = totalShare,
        targetShare = target?.let { 0.8148148148148148 },
    )

    /** Wednesday of a cut's first week, with dinner logged for later. */
    val PLANNED =
        MacroTodayScreen(
            day = "2026-12-16",
            place = MacroTodayPlace(MacroTodayPlaces.PHASE, label = "Cut", number = 1, of = 4),
            hero =
                MacroTodayHero(
                    calories = 336,
                    reading = MacroReadings.LEFT,
                    eaten = 1240,
                    planned = 624,
                    target = 2200,
                    fraction = 0.8472727272727273,
                    note =
                        "Your own targets. The weekly check-in keeps learning your maintenance and leaves them as " +
                            "they are.",
                    macros =
                        listOf(
                            MacroTodayGrams(MacroKinds.PROTEIN, 40, MacroReadings.LEFT, 40, 180, 0.7777777777777778),
                            MacroTodayGrams(MacroKinds.CARBS, 30, MacroReadings.LEFT, 30, 220, 0.8636363636363636),
                            MacroTodayGrams(MacroKinds.FAT, 5, MacroReadings.OVER, 0, 60, 1.0),
                        ),
                ),
            week =
                MacroTodayWeek(
                    line = MacroWeekLine(MacroWeekLines.ONE, 2200),
                    days =
                        listOf(
                            day(14, MacroTimings.PAST, eaten = 2180, eatenShare = 0.8074074074074075),
                            day(15, MacroTimings.PAST),
                            day(
                                16,
                                MacroTimings.TODAY,
                                eaten = 1240,
                                planned = 624,
                                eatenShare = 0.45925925925925926,
                                totalShare = 0.6903703703703704,
                            ),
                            day(17, MacroTimings.AHEAD, planned = 1900, totalShare = 0.7037037037037037),
                            day(18, MacroTimings.AHEAD),
                            day(19, MacroTimings.AHEAD),
                            day(20, MacroTimings.AHEAD),
                        ),
                    average =
                        MacroWeekAverage(
                            kcal = 1981,
                            logged = 1,
                            planned = 2,
                            protein = 157,
                            proteinTarget = 180,
                        ),
                ),
        )

    /** The assessment's first day, with nothing logged. */
    val FIRST_DAY =
        MacroTodayScreen(
            day = "2026-12-14",
            place = MacroTodayPlace(MacroTodayPlaces.ASSESSMENT, label = null, number = 1, of = 21),
            hero =
                MacroTodayHero(
                    calories = 0,
                    reading = MacroReadings.EATEN,
                    eaten = 0,
                    planned = null,
                    target = null,
                    fraction = null,
                    note = "Eat as you normally do and log everything. No deficit or surplus yet.",
                    macros =
                        listOf(
                            MacroTodayGrams(MacroKinds.PROTEIN, 150, MacroReadings.LEFT, 150, 150, 0.0),
                            MacroTodayGrams(MacroKinds.CARBS, 0, MacroReadings.LOGGED, null, null, 0.0),
                            MacroTodayGrams(MacroKinds.FAT, 0, MacroReadings.LOGGED, null, null, 0.0),
                        ),
                ),
            week =
                MacroTodayWeek(
                    line = MacroWeekLine(MacroWeekLines.NONE, null),
                    days =
                        listOf(day(14, MacroTimings.TODAY, target = null)) +
                            (15..20).map { day(it, MacroTimings.AHEAD, target = null) },
                    average = null,
                ),
        )
}

/** Setup's answers and screens for the tests, as Swift would send them for a man of 180 cm and 82 kg. */
object OnboardingFixtures {
    val ANSWERS =
        MacroOnboardingAnswers(
            goals = listOf("leaner", "stronger"),
            weightUnit = "kg",
            sex = "male",
            birthYear = 1990,
            heightText = "180",
            daysPerWeek = 4,
            experience = "intermediate",
            weightText = "82,0",
        )

    val FRESH =
        MacroOnboardingAnswers(
            goals = emptyList(),
            weightUnit = "kg",
            sex = "unspecified",
            birthYear = null,
            heightText = "",
            daysPerWeek = 3,
            experience = "intermediate",
            weightText = "",
        )

    val START =
        MacroStart(
            kcal = 2670,
            protein = MacroShare(grams = 150, percent = 22, share = 0.22388059701492538),
            carbs = MacroShare(grams = 340, percent = 51, share = 0.5074626865671642),
            fat = MacroShare(grams = 80, percent = 27, share = 0.26865671641791045),
            assessmentDays = 21,
        )

    fun screen(
        step: String,
        answers: MacroOnboardingAnswers = ANSWERS,
        finishes: Boolean = false,
        start: MacroStart? = null,
    ) = MacroOnboardingScreen(
        step = step,
        position = listOf("about", "weight", "start").indexOf(step) + 1,
        count = 3,
        answers = answers,
        goals =
            listOf(
                MacroChoice("leaner", "Leaner"),
                MacroChoice("biggerAndStronger", "Bigger and stronger"),
                MacroChoice("stronger", "Stronger"),
                MacroChoice("fitter", "Fitter"),
                MacroChoice("moreMobile", "More mobile"),
                MacroChoice("healthier", "Healthier overall"),
            ),
        sexes =
            listOf(
                MacroChoice("male", "Male"),
                MacroChoice("female", "Female"),
                MacroChoice("unspecified", "Prefer not to say"),
            ),
        experiences =
            listOf(
                MacroChoice("novice", "Under a year"),
                MacroChoice("intermediate", "1–3 years"),
                MacroChoice("experienced", "3+ years"),
            ),
        birthYear = 1990,
        firstYear = 1926,
        lastYear = 2016,
        weightSymbol = "kg",
        lengthSymbol = "cm",
        heightRefused = false,
        shortestHeight = 50,
        tallestHeight = 300,
        weightRefused = false,
        canContinue = true,
        finishes = finishes,
        start = start,
    )
}
