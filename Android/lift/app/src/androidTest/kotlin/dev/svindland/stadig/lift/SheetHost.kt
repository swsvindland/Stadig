package dev.svindland.stadig.lift

import android.app.Activity
import android.app.LocaleManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.LocaleList
import android.view.WindowInsets
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.junit4.ComposeTestRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipe
import androidx.lifecycle.SavedStateHandle
import androidx.test.core.app.ActivityScenario
import androidx.test.espresso.Espresso
import androidx.test.platform.app.InstrumentationRegistry
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.health.HealthGateway
import dev.svindland.stadig.health.HealthSync
import dev.svindland.stadig.health.MemoryHealthChoice
import dev.svindland.stadig.lift.health.LiftHealth
import dev.svindland.stadig.lift.shared.ActivityRequest
import dev.svindland.stadig.lift.shared.ActivityScreen
import dev.svindland.stadig.lift.shared.AppStatus
import dev.svindland.stadig.lift.shared.CheckInRequest
import dev.svindland.stadig.lift.shared.CheckInScreen
import dev.svindland.stadig.lift.shared.GymEditRequest
import dev.svindland.stadig.lift.shared.GymEditScreen
import dev.svindland.stadig.lift.shared.HealthAnswer
import dev.svindland.stadig.lift.shared.LifeModeRequest
import dev.svindland.stadig.lift.shared.LifeModeScreen
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.MeasurementRequest
import dev.svindland.stadig.lift.shared.MeasurementScreen
import dev.svindland.stadig.lift.shared.MeasurementViewModel
import dev.svindland.stadig.lift.shared.NextBlockRequest
import dev.svindland.stadig.lift.shared.NextBlockScreen
import dev.svindland.stadig.lift.shared.PlanAnswer
import dev.svindland.stadig.lift.shared.PlanScreen
import dev.svindland.stadig.lift.shared.ProfileEditRequest
import dev.svindland.stadig.lift.shared.ProfileEditScreen
import dev.svindland.stadig.lift.shared.ProgramSwapRequest
import dev.svindland.stadig.lift.shared.ProgramSwapScreen
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.RestoreAnswer
import dev.svindland.stadig.lift.shared.SettingRequest
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodaySheet
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.WeightStepRequest
import dev.svindland.stadig.lift.shared.WeightStepScreen
import dev.svindland.stadig.lift.today.OnSteps
import dev.svindland.stadig.lift.today.TodayPage
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.AssumptionViolatedException
import java.time.Instant
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicLong

/** The real Swift bridge, which keeps what the sheets ask it and fails what it's told to. */
internal class SheetsBridge(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val asked = CopyOnWriteArrayList<Any>()

    /** What fails, once: the first request it's true of. */
    @Volatile var failing: ((Any) -> Boolean)? = null

    /** What it fails with. */
    @Volatile var failsWith = BridgeProblem.Storage

    /** What Plan and Today are read after, while there is one. */
    @Volatile var readsAfter: CompletableDeferred<Unit>? = null

    /** What the sheets' answers come after, while there is one. */
    @Volatile var answersAfter: CompletableDeferred<Unit>? = null

    /** Whether Swift can't say how things stand with Health Connect, for as long as it's so. */
    @Volatile var cantLook = false

    /** Whether there's nothing in the gym to swap a lift for. */
    @Volatile var swapsForNothing = false

    private suspend fun <Screen> answer(
        request: Any,
        ask: suspend () -> BridgeResult<Screen>,
    ): BridgeResult<Screen> {
        asked += request
        answersAfter?.await()
        if (failing?.invoke(request) != true) return ask()
        failing = null
        return BridgeResult.Failed(failsWith)
    }

    override suspend fun health(
        request: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<HealthAnswer> =
        if (cantLook) BridgeResult.Failed(failsWith) else real.health(request, nowMillis, zoneId)

    override suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> {
        readsAfter?.await()
        return real.today(minutes, nowMillis, zoneId)
    }

    override suspend fun plan(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PlanScreen> {
        readsAfter?.await()
        return real.plan(nowMillis, zoneId)
    }

    override suspend fun nextBlock(
        request: NextBlockRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<NextBlockScreen> = answer(request) { real.nextBlock(request, nowMillis, zoneId) }

    override suspend fun programSwap(
        request: ProgramSwapRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProgramSwapScreen> =
        answer(request) {
            val answer = real.programSwap(request, nowMillis, zoneId)
            if (answer is BridgeResult.Ok && swapsForNothing) {
                BridgeResult.Ok(answer.value.copy(options = emptyList()))
            } else {
                answer
            }
        }

    override suspend fun planAnswer(
        answer: PlanAnswer,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> = answer(answer) { real.planAnswer(answer, nowMillis, zoneId) }

    override suspend fun lifeMode(
        request: LifeModeRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<LifeModeScreen> = answer(request) { real.lifeMode(request, nowMillis, zoneId) }

    override suspend fun activity(
        request: ActivityRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ActivityScreen> = answer(request) { real.activity(request, nowMillis, zoneId) }

    override suspend fun setting(
        request: SettingRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<AppStatus> = answer(request) { real.setting(request, nowMillis, zoneId) }

    override suspend fun profileEdit(
        request: ProfileEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProfileEditScreen> = answer(request) { real.profileEdit(request, nowMillis, zoneId) }

    override suspend fun gymEdit(
        request: GymEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<GymEditScreen> = answer(request) { real.gymEdit(request, nowMillis, zoneId) }

    override suspend fun restoreBackup(
        path: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<RestoreAnswer> = answer(path) { real.restoreBackup(path, nowMillis, zoneId) }

    override suspend fun checkIn(
        request: CheckInRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<CheckInScreen> = answer(request) { real.checkIn(request, nowMillis, zoneId) }

    override suspend fun measurement(
        request: MeasurementRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<MeasurementScreen> = answer(request) { real.measurement(request, nowMillis, zoneId) }

    override suspend fun weightStep(
        request: WeightStepRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<WeightStepScreen> = answer(request) { real.weightStep(request, nowMillis, zoneId) }
}

/**
 * Today over the sample lifter and the real Swift, for the tests of the sheets it opens. [page] is Today alone at noon on Wednesday
 * 16 December 2026 in Oslo, over a bridge that can be told to fail; [launch] is the app itself, whose activity can be made again.
 */
internal class SheetHost(
    private val rule: ComposeTestRule,
) {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var scenario: ActivityScenario<out Activity>? = null
    private var model: LiftAppModel? = null
    private var rounds: LiftHealth? = null
    private var largeText = false
    private var inLanguage = false

    /** What [page] shows, for the activity that's made in place of its own. */
    private var content: (@Composable () -> Unit)? = null

    /** Where the phone is, for [page]. */
    val zone = MutableStateFlow("Europe/Oslo")

    /** Each call is a second after the last, so a newer write is newer. */
    private val clock = AtomicLong(NOON)

    val bridge by lazy { SheetsBridge(RealLiftAppBridge("", "", inMemory = true)) }
    lateinit var sheets: TodaySheetsViewModel
        private set

    /** Whether Today asked for the session's page. */
    val openedSession = mutableStateOf(false)

    fun close() {
        scenario?.close()
        rounds?.let { runBlocking(Dispatchers.Main) { it.close() } }
        model?.close()
        scope.cancel()
        // The language first: the text size is waited for, and a wait that runs out would leave it.
        if (inLanguage) speak(LocaleList.getEmptyLocaleList())
        if (largeText) setTextSize(1f)
    }

    /**
     * Today's page alone, with the sauna question asked whenever nothing is over it, and [open] over it. A hold's clock runs on the
     * phone's own, so a test of one is [onThePhonesClock].
     */
    fun page(
        vararg flags: String,
        open: TodaySheet? = null,
        onThePhonesClock: Boolean = false,
    ): LiftAppModel {
        val built = model(onThePhonesClock)
        val arguments = LaunchArguments.parse(listOf("-seedSampleData", *flags), debug = true)
        runBlocking { built.debugSession(checkNotNull(arguments.debugSession)) }
        val today = TodayViewModel(built, SavedStateHandle())
        sheets = TodaySheetsViewModel(built, SavedStateHandle())
        val tape = MeasurementViewModel(built, SavedStateHandle())
        if (open != null) rule.runOnUiThread { sheets.open(open) }
        val page: @Composable () -> Unit = {
            StadigTheme(accent = Ink.lift) {
                TodayPage(
                    today,
                    sheets,
                    tape,
                    onOpenSession = { openedSession.value = true },
                    onOpenAssessment = {},
                    onOpenProgress = {},
                    onOpenBody = {},
                    onReplan = {},
                    onSettings = {},
                    steps = OnSteps({}, {}, {}, isShut = false),
                    arguments = LaunchArguments.NONE.copy(uiTesting = true),
                    asksRecovery = true,
                    onRecoveryAsked = {},
                )
            }
        }
        content = page
        scenario = ActivityScenario.launch(ComponentActivity::class.java).onActivity(::show)
        waitFor("today.scores", timeout = 30_000)
        return built
    }

    /**
     * The tabs over the same bridge and at the same noon as [page], as a debug launch with [args] opens them, and [first] of what's there
     * waited for. Without `-seedSampleData` it's someone who has just set up, or is at the step that `-onboardingStep` names. [health] is the
     * phone's Health Connect, for rounds with it.
     */
    fun tabs(
        vararg args: String,
        first: String,
        health: HealthGateway? = null,
    ): LiftAppModel {
        val built = model(onThePhonesClock = false)
        rounds =
            health?.let { gateway ->
                runBlocking(Dispatchers.Main) {
                    LiftHealth(built, scope) {
                        HealthSync(gateway, it, MemoryHealthChoice(), LiftHealth.KINDS, scope, { true })
                    }
                }
            }
        val arguments = LaunchArguments.parse(listOf("-uiTesting", *args), debug = true)
        val seed = arguments.debugSession
        runBlocking {
            when {
                seed != null -> built.debugSession(seed)
                arguments.onboardingStep == null -> built.skipOnboarding()
            }
        }
        val page: @Composable () -> Unit = {
            StadigTheme(accent = Ink.lift) { RootScreen(built, arguments, health = rounds) }
        }
        content = page
        scenario = ActivityScenario.launch(ComponentActivity::class.java).onActivity(::show)
        waitFor(first, timeout = 30_000)
        return built
    }

    private fun model(onThePhonesClock: Boolean): LiftAppModel =
        LiftAppModel(
            bridge,
            { if (onThePhonesClock) System.currentTimeMillis() else clock.addAndGet(1_000) },
            zone,
            {},
            scope,
            RestAlarm.None,
            { true },
        ).also { model = it }

    /**
     * The app, as a debug launch with [args] opens it, on a phone in [language], and [first] of what's there waited for. `-locale` won't
     * do: what it tells the page doesn't reach a sheet, whose window reads the phone's own. [action] and [flags] are the intent's, for a
     * launch by a link, and [extras] what else comes with it. The app it opened before is closed.
     */
    fun launch(
        vararg args: String,
        twiceTheText: Boolean = false,
        language: String? = null,
        seeded: Boolean = true,
        first: String = "today.scores",
        action: String? = null,
        flags: Int = 0,
        extras: Bundle = Bundle.EMPTY,
    ) {
        scenario?.close()
        if (language != null) {
            speak(LocaleList.forLanguageTags(language))
            // Only now: where a phone has no such thing the test is skipped here, and putting it back would be a second reason to.
            inLanguage = true
        }
        if (twiceTheText) twiceTheText()
        val lifter = if (seeded) arrayOf("-seedSampleData") else emptyArray()
        val all = arrayOf("-inMemoryStore", "-uiTesting", *lifter, *args)
        val intent =
            Intent(
                instrumentation.targetContext,
                MainActivity::class.java,
            ).putExtras(extras).putExtra("args", all).setAction(action).addFlags(flags)
        scenario = ActivityScenario.launch<MainActivity>(intent)
        waitFor(first, timeout = 30_000)
    }

    /** Until [close]. It's the phone's: a sheet is a window of its own, which takes its text size from the system and not from the page behind it. */
    fun twiceTheText() {
        largeText = true
        setTextSize(2f)
    }

    /** The app looks again how things stand with Health Connect, with nobody away from it: for [tabs] that were given one. */
    fun looks() = rule.runOnUiThread { checkNotNull(rounds).sync.look() }

    /** How things stand with the Health Connect that [tabs] was given, by Swift's word for it; null until it has said. */
    fun healthStands(): String? =
        checkNotNull(rounds)
            .sync.link.value
            ?.state

    /** Does [act] with the activity that's open. */
    fun onActivity(act: (ComponentActivity) -> Unit) {
        checkNotNull(scenario).onActivity { act(it as ComponentActivity) }
    }

    /** [page]'s clock goes on to [millis], and the app reads what day it is, as it does by the minute. */
    fun goOnTo(millis: Long) {
        clock.set(millis)
        rule.runOnUiThread { checkNotNull(model).refresh() }
    }

    /** Puts [content] in [activity]. What a page keeps is found again by the place it was made in, so it's this one for each activity. */
    private fun show(activity: Activity) {
        // As the app's own does, or what waits for the first screen would come two seconds late.
        (activity as ComponentActivity).fullyDrawnReporter.addOnReportDrawnListener { model?.firstScreenIsDrawn() }
        activity.setContent { content?.invoke() }
    }

    /** The activity is made again, as a rotation has it, and [first] is waited for. */
    fun recreate(first: String = "today.scores") {
        val made = checkNotNull(scenario).recreate()
        if (content != null) made.onActivity(::show)
        waitFor(first, timeout = 30_000)
    }

    /** The activity is made again under another that covers it, as the phone's turned. */
    fun recreateUnderneath() {
        val covered = checkNotNull(scenario)
        var before: Activity? = null
        covered.onActivity {
            before = it
            it.recreate()
        }
        waitUntil("It's made again") {
            var isNew = false
            covered.onActivity {
                isNew = it !== before
                if (isNew) show(it)
            }
            isNew
        }
    }

    fun exists(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /**
     * Until [tag] shows, or goes. While no window of the app's is in front neither is so yet: the shortcut's own activity is over it for a
     * moment, and asked then, the rule throws.
     */
    fun waitFor(
        tag: String,
        shown: Boolean = true,
        timeout: Long = 15_000,
    ) = rule.waitUntil("$tag ${if (shown) "shows" else "goes"}", timeout) {
        val nodes = rule.onAllNodes(isRoot() or hasTestTag(tag)).fetchSemanticsNodes(atLeastOneRootRequired = false)
        nodes.isNotEmpty() && nodes.any { it.config.getOrNull(SemanticsProperties.TestTag) == tag } == shown
    }

    fun waitUntil(
        what: String,
        condition: () -> Boolean,
    ) = rule.waitUntil(what, 15_000, condition)

    fun count(tag: String) = rule.onAllNodesWithTag(tag).fetchSemanticsNodes().size

    fun tap(
        tag: String,
        index: Int = 0,
    ) {
        waitFor(tag)
        rule.letADoubleTapPass()
        val node = rule.onAllNodesWithTag(tag)[index]
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        node.performClick()
    }

    /** Taps [day] in the calendar that's open, by what a screen reader says of it: "December 30, 2026". */
    fun tapDay(day: String) {
        waitUntil("$day is in the calendar") {
            rule.onAllNodes(hasText(day, substring = true)).fetchSemanticsNodes().isNotEmpty()
        }
        rule.letADoubleTapPass()
        rule.onNode(hasText(day, substring = true)).performClick()
    }

    fun isPicked(tag: String) = rule.rowWords(tag).selected == true

    /** Whether the switch with [tag] is on. */
    fun isOn(tag: String) =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.ToggleableState) == ToggleableState.On

    fun isEnabled(tag: String) = rule.rowWords(tag).enabled

    fun waitForPicked(
        tag: String,
        picked: Boolean = true,
    ) = waitUntil("$tag is picked: $picked") { exists(tag) && isPicked(tag) == picked }

    fun waitForEnabled(
        tag: String,
        enabled: Boolean = true,
    ) = waitUntil("$tag is enabled: $enabled") { exists(tag) && isEnabled(tag) == enabled }

    /** What's typed in the field with [tag]. */
    fun typed(tag: String): String =
        rule
            .onNodeWithTag(tag)
            .fetchSemanticsNode()
            .config
            .getOrNull(SemanticsProperties.EditableText)
            ?.text
            .orEmpty()

    /** Taps [save], whose answer takes its time and is a failure: [asks] is true of its request. [meanwhile] is before it has come. */
    fun failToSave(
        save: String,
        asks: (Any) -> Boolean,
        meanwhile: () -> Unit,
    ) {
        val answer = CompletableDeferred<Unit>()
        bridge.failing = asks
        bridge.answersAfter = answer
        tap(save)
        waitForEnabled(save, enabled = false)
        meanwhile()
        bridge.answersAfter = null
        answer.complete(Unit)
        waitForEnabled(save)
    }

    /** The sheet called [name] swiped away, backed out of and cancelled: nothing is open after any of them, and the sauna question comes. */
    fun assertEveryWayOutCloses(
        sheet: TodaySheet,
        name: String,
    ) {
        page("-askRecovery", open = sheet)
        val waysOut =
            mapOf<String, () -> Unit>(
                "A swipe" to {
                    rule.onNodeWithTag("$name.sheet").performTouchInput {
                        swipe(topCenter.copy(y = 10f), bottomCenter, durationMillis = 150)
                    }
                },
                "Back" to { Espresso.pressBack() },
                "Cancel" to { rule.onNodeWithTag("$name.cancel").performClick() },
            )
        for ((way, goes) in waysOut) {
            if (sheets.sheet.value == null) rule.runOnUiThread { sheets.open(sheet) }
            waitFor("$name.cancel")
            rule.waitForIdle()
            assertFalse("The sauna question is asked over $name", exists("today.recoveryPrompt"))
            goes()
            waitUntil("$way closes $name") { sheets.sheet.value == null }
            waitFor("$name.sheet", shown = false)
            waitFor("today.recoveryPrompt")
        }
    }

    /**
     * A double tap on [tag] whose second tap comes when Swift has just answered the first. While the sheet is there it's the sheet that
     * takes it, and once it isn't, the Start behind it. The first is done once, and the second does nothing.
     */
    fun assertASecondTapDoesNothing(
        tag: String,
        asks: (Any) -> Boolean,
    ) {
        waitFor(tag)
        rule.letADoubleTapPass()
        val node = rule.onNodeWithTag(tag)
        if (isScrolled(node.fetchSemanticsNode())) node.performScrollTo()
        rule.mainClock.autoAdvance = false
        node.performClick()
        waitUntil("$tag is answered") { sheets.isDone() }
        rule.mainClock.advanceTimeBy(BETWEEN_TWO_TAPS)
        rule.onNodeWithTag(if (exists(tag)) tag else "today.startSession").performClick()
        rule.mainClock.autoAdvance = true
        waitUntil("The sheet goes") { sheets.sheet.value == null }
        rule.waitForIdle()
        assertEquals("$tag was asked for once", 1, bridge.asked.count(asks))
        assertFalse("The second tap started a session", openedSession.value || exists("today.resumeSession"))
    }

    private fun TodaySheetsViewModel.isDone() =
        sheet.value == null || listOfNotNull(lifeMode.value, activity.value, checkIn.value).any { it.done }

    /** Types [text] in [field], in place of what's there, and waits for the keyboard to have come and [save] to stand over it. */
    fun type(
        field: String,
        text: String,
        save: String,
    ) {
        tap(field)
        rule.onNodeWithTag(field).performTextReplacement(text)
        rule.waitForTheKeyboard(checkNotNull(scenario), save)
    }

    /** Types [text] in [field]: what's typed and Save are both on the screen over the keyboard. */
    fun assertReachedOverTheKeyboard(
        field: String,
        text: String,
        save: String,
    ) {
        type(field, text, save)
        var top = 0
        checkNotNull(scenario).onActivity {
            val window = it.window.decorView
            top = window.height - window.rootWindowInsets.getInsets(WindowInsets.Type.ime()).bottom
        }
        for (tag in listOf(field, save)) {
            val node = rule.onNodeWithTag(tag).fetchSemanticsNode()
            val whole = unclipped(node)
            val shown = node.boundsInRoot
            // The first keyboard after the text size is changed has a strip over it that says so, and can leave less than a field takes.
            // What's typed is at its foot, and stays.
            val room = roomFor(node)?.toFloat() ?: whole.height
            assertTrue(
                "$tag is cut ($shown of $whole, with room for $room), the keyboard's top being $top",
                shown.bottom >= whole.bottom - 1 && shown.height >= minOf(whole.height, room) - 1,
            )
            assertTrue(
                "$tag at ${node.boundsInWindow} is under the keyboard at $top",
                node.boundsInWindow.bottom <= top + 1,
            )
        }
    }

    /** How tall what [node] scrolls in is; null for one that doesn't. */
    private fun roomFor(node: SemanticsNode): Int? =
        generateSequence(node.parent) { it.parent }
            .firstOrNull { SemanticsProperties.VerticalScrollAxisRange in it.config }
            ?.size
            ?.height

    private fun speak(languages: LocaleList) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            throw AssumptionViolatedException("An app has a language of its own from Android 13")
        }
        val manager = checkNotNull(instrumentation.targetContext.getSystemService(LocaleManager::class.java))
        instrumentation.runOnMainSync { manager.applicationLocales = languages }
    }

    private companion object {
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()

        /** A quick double tap's, well inside what the system allows (300 ms). */
        const val BETWEEN_TWO_TAPS = 100L
    }
}
