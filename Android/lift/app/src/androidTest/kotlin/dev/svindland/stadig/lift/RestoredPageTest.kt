package dev.svindland.stadig.lift

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelStore
import dev.svindland.stadig.design.Ink
import dev.svindland.stadig.design.StadigTheme
import dev.svindland.stadig.lift.body.BodyContent
import dev.svindland.stadig.lift.body.OnBody
import dev.svindland.stadig.lift.body.PhotosPage
import dev.svindland.stadig.lift.exercise.ExercisePage
import dev.svindland.stadig.lift.history.HistoryContent
import dev.svindland.stadig.lift.history.OnHistory
import dev.svindland.stadig.lift.history.SessionDetailContent
import dev.svindland.stadig.lift.history.historyPatterns
import dev.svindland.stadig.lift.plan.OnPlan
import dev.svindland.stadig.lift.plan.PlanContent
import dev.svindland.stadig.lift.progress.OnProgress
import dev.svindland.stadig.lift.progress.ProgressContent
import dev.svindland.stadig.lift.settings.AboutYouPage
import dev.svindland.stadig.lift.settings.FocusPage
import dev.svindland.stadig.lift.settings.GymPage
import dev.svindland.stadig.lift.settings.OnSettings
import dev.svindland.stadig.lift.settings.OutsidePage
import dev.svindland.stadig.lift.settings.SettingsPage
import dev.svindland.stadig.lift.settings.SourcesPage
import dev.svindland.stadig.lift.shared.ExerciseScreen
import dev.svindland.stadig.lift.shared.ExerciseViewModel
import dev.svindland.stadig.lift.shared.GymEditRequest
import dev.svindland.stadig.lift.shared.GymEditScreen
import dev.svindland.stadig.lift.shared.GymEditViewModel
import dev.svindland.stadig.lift.shared.LiftAppBridge
import dev.svindland.stadig.lift.shared.LiftAppModel
import dev.svindland.stadig.lift.shared.MeasurementViewModel
import dev.svindland.stadig.lift.shared.PageState
import dev.svindland.stadig.lift.shared.PhotosScreen
import dev.svindland.stadig.lift.shared.PhotosViewModel
import dev.svindland.stadig.lift.shared.ProfileEditRequest
import dev.svindland.stadig.lift.shared.ProfileEditScreen
import dev.svindland.stadig.lift.shared.ProfileEditViewModel
import dev.svindland.stadig.lift.shared.ProfilePage
import dev.svindland.stadig.lift.shared.ProgressRange
import dev.svindland.stadig.lift.shared.RealLiftAppBridge
import dev.svindland.stadig.lift.shared.RestAlarm
import dev.svindland.stadig.lift.shared.SettingsScreen
import dev.svindland.stadig.lift.shared.SettingsViewModel
import dev.svindland.stadig.lift.shared.SourcesViewModel
import dev.svindland.stadig.lift.shared.TodayScreen
import dev.svindland.stadig.lift.shared.TodaySheetsViewModel
import dev.svindland.stadig.lift.shared.TodayViewModel
import dev.svindland.stadig.lift.shared.liftSources
import dev.svindland.stadig.lift.today.AssessmentPage
import dev.svindland.stadig.lift.today.OnSteps
import dev.svindland.stadig.lift.today.TodayPage
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

/** The real Swift. A page that reads for itself has no answer until it [answers]. */
private class Withheld(
    private val real: LiftAppBridge,
) : LiftAppBridge by real {
    val answers = MutableStateFlow(true)

    override suspend fun today(
        minutes: Int?,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<TodayScreen> {
        answers.first { it }
        return real.today(minutes, nowMillis, zoneId)
    }

    override suspend fun exercise(
        exerciseId: String,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ExerciseScreen> {
        answers.first { it }
        return real.exercise(exerciseId, nowMillis, zoneId)
    }

    override suspend fun settings(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<SettingsScreen> {
        answers.first { it }
        return real.settings(nowMillis, zoneId)
    }

    override suspend fun photos(
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<PhotosScreen> {
        answers.first { it }
        return real.photos(nowMillis, zoneId)
    }

    override suspend fun profileEdit(
        request: ProfileEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<ProfileEditScreen> {
        answers.first { it }
        return real.profileEdit(request, nowMillis, zoneId)
    }

    override suspend fun gymEdit(
        request: GymEditRequest,
        nowMillis: Long,
        zoneId: String,
    ): BridgeResult<GymEditScreen> {
        answers.first { it }
        return real.gymEdit(request, nowMillis, zoneId)
    }
}

/**
 * A page made again after the system has stopped the app: Swift has yet to be asked for what's on it, and once that's here the page is where
 * it was scrolled to. What's on it is the sample lifter's, from the real Swift.
 */
class RestoredPageTest {
    @get:Rule
    val rule = createComposeRule()

    private val restoring = StateRestorationTester(rule)
    private val swift = Withheld(RealLiftAppBridge("", "", inMemory = true))
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val model =
        LiftAppModel(
            swift,
            { NOON },
            MutableStateFlow("Europe/Oslo"),
            {},
            scope,
            RestAlarm.None,
            { true },
        )

    @Before
    fun seed() {
        val arguments = LaunchArguments.parse(listOf("-seedSampleData"), debug = true)
        runBlocking { model.debugSession(checkNotNull(arguments.debugSession)) }
    }

    @After
    fun letGo() {
        model.close()
        scope.cancel()
    }

    private fun <Screen> read(ask: suspend LiftAppModel.() -> BridgeResult<Screen>): Screen =
        (runBlocking { model.ask() } as BridgeResult.Ok).value

    /** [content] over [screen], in [page], where it's Swift's answer to what the page has asked. */
    private fun <Screen> assertKeepsItsPlace(
        screen: Screen,
        page: String,
        content: @Composable (PageState<Screen>) -> Unit,
    ) = assertKeepsItsPlace(page) {
        val state = remember { mutableStateOf(PageState<Screen>(screen.takeIf { swift.answers.value }, null)) }
        LaunchedEffect(Unit) {
            swift.answers.first { it }
            state.value = PageState(screen, null)
        }
        content(state.value)
    }

    /** [content], swiped up in [page], is where it was once it's made again and has its answer. Until then it's drawn without one. */
    private fun assertKeepsItsPlace(
        page: String,
        fontScale: Float = 1f,
        content: @Composable () -> Unit,
    ) {
        restoring.setContent {
            CompositionLocalProvider(LocalDensity provides Density(LocalDensity.current.density, fontScale)) {
                StadigTheme(accent = Ink.lift) { content() }
            }
        }

        // The one thing on the page that scrolls. A list's place is by the row that's first and how far that has gone, a column's in pixels.
        fun range() =
            rule
                .onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange))
                .fetchSemanticsNodes()
                .singleOrNull()
                ?.config
                ?.get(SemanticsProperties.VerticalScrollAxisRange)

        // Drawn with its answer it's longer than the screen, and before that there's nothing to scroll.
        fun waitForIt() = rule.waitUntil("$page has its answer", 30_000) { (range()?.maxValue?.invoke() ?: 0f) > 0f }
        waitForIt()
        assertEquals(0f, range()?.value?.invoke())
        rule.onNodeWithTag(page).performTouchInput { swipeUp() }
        rule.waitForIdle()
        val left = checkNotNull(range()).value()
        assertTrue("It scrolls, to $left", left > 0f)
        swift.answers.value = false
        restoring.emulateSavedInstanceStateRestore()
        rule.waitForIdle()
        assertEquals("Not yet", 0f, range()?.maxValue?.invoke() ?: 0f)
        swift.answers.value = true
        waitForIt()
        assertEquals(left, range()?.value?.invoke())
    }

    @Test
    fun historyKeepsItsPlace() =
        assertKeepsItsPlace(read { history(60) }, "history.screen") {
            HistoryContent(it, emptySet(), historyPatterns(ZoneId.of("Europe/Oslo")), OnHistory())
        }

    @Test
    fun progressKeepsItsPlace() =
        assertKeepsItsPlace(read { progress(ProgressRange.MONTH.token) }, "progress.screen") {
            ProgressContent(it, ProgressRange.MONTH, OnProgress())
        }

    @Test
    fun planKeepsItsPlace() = assertKeepsItsPlace(read { plan() }, "plan.screen") { PlanContent(it, OnPlan()) }

    @Test
    fun bodyKeepsItsPlace() =
        assertKeepsItsPlace(read { body() }, "body.screen") {
            BodyContent(it, emptySet(), OnBody())
        }

    @Test
    fun aSessionKeepsItsPlace() {
        val rows = read { history(60) }.months.flatMap { it.rows }
        val session = rows.first { it.kind == "session" }.id
        assertKeepsItsPlace(read { sessionDetail(session) }, "sessionDetail.screen") {
            SessionDetailContent(it, DetailFrom.HISTORY, {}, {})
        }
    }

    @Test
    fun todayKeepsItsPlace() =
        assertKeepsItsPlace("today.screen") {
            TodayPage(
                remember { TodayViewModel(model, SavedStateHandle()) },
                remember { TodaySheetsViewModel(model, SavedStateHandle()) },
                remember { MeasurementViewModel(model, SavedStateHandle()) },
                onOpenSession = {},
                onOpenAssessment = {},
                onOpenProgress = {},
                onOpenBody = {},
                onReplan = {},
                onSettings = {},
                steps = OnSteps({}, {}, {}, isShut = false),
                arguments = LaunchArguments.NONE.copy(uiTesting = true),
                asksRecovery = false,
                onRecoveryAsked = {},
            )
        }

    /** At twice the text: it's short. */
    @Test
    fun theAssessmentKeepsItsPlace() =
        assertKeepsItsPlace("today.assessmentPage", fontScale = 2f) {
            AssessmentPage(remember { TodayViewModel(model, SavedStateHandle()) }, onBack = {})
        }

    @Test
    fun anExerciseKeepsItsPlace() =
        assertKeepsItsPlace("library.detail") {
            val exercise = remember { ExerciseViewModel(model, BENCH) }
            ExercisePage(exercise, closes = false, onBack = {}, onExercise = {})
        }

    /** At twice the text: it's short. */
    @Test
    fun thePhotosKeepTheirPlace() =
        assertKeepsItsPlace("body.photosPage", fontScale = 2f) {
            PhotosPage(remember { PhotosViewModel(model, SavedStateHandle()) }, onBack = {})
        }

    @Test
    fun settingsKeepsItsPlace() =
        assertKeepsItsPlace("settings.screen") {
            SettingsPage(remember { SettingsViewModel(model) }, OnSettings({}, {}, {}, {}, {}, {}))
        }

    /** At twice the text: it's short. */
    @Test
    fun focusKeepsItsPlace() =
        assertKeepsItsPlace("settings.focusPage", fontScale = 2f) {
            FocusPage(remember { SettingsViewModel(model) }, fromPlan = false, onBack = {})
        }

    /** A page that's edited, as it's made after its process ended before it had an answer to keep: the one before is over by then. */
    @Composable
    private fun <Page : ViewModel> anew(page: () -> Page): Page =
        remember {
            edited.clear()
            page().also { edited.put("page", it) }
        }

    private val edited = ViewModelStore()

    @Test
    fun aboutYouKeepsItsPlace() =
        assertKeepsItsPlace("settings.profilePage") {
            AboutYouPage(anew { ProfileEditViewModel(model, ProfilePage.ABOUT_YOU, SavedStateHandle()) }, onBack = {})
        }

    /** At twice the text, on half a screen beside another app: it's the shortest. */
    @Test
    fun outsideTheGymKeepsItsPlace() =
        assertKeepsItsPlace("settings.outsidePage", fontScale = 2f) {
            val page = anew { ProfileEditViewModel(model, ProfilePage.OUTSIDE, SavedStateHandle()) }
            Box(Modifier.height(320.dp)) { OutsidePage(page, adding = false, canHaveHealth = false, onBack = {}) }
        }

    @Test
    fun theGymKeepsItsPlace() =
        assertKeepsItsPlace("settings.gymPage") {
            GymPage(anew { GymEditViewModel(model, SavedStateHandle()) }, onBack = {})
        }

    @Test
    fun theSourcesKeepTheirPlace() =
        assertKeepsItsPlace("sources.page") {
            val sources =
                remember {
                    SourcesViewModel {
                        swift.answers.first { it }
                        liftSources("settings")
                    }
                }
            SourcesPage(sources, onBack = {})
        }

    private companion object {
        const val BENCH = "barbell-bench-press"

        /** Noon in Oslo. */
        val NOON = Instant.parse("2026-12-16T11:00:00Z").toEpochMilli()
    }
}
