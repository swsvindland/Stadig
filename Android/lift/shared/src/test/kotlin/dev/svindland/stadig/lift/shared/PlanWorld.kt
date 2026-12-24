package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestDispatcher
import kotlinx.coroutines.test.TestScope

/**
 * A model over a fake whose status is [revision] and [today], for the tests of Plan's pages: each reads again when the status moves,
 * and only while something shows it.
 */
internal class PlanWorld(
    private val dispatcher: TestDispatcher,
) {
    val fake = FakeLiftAppBridge()
    var revision = 1L
    var today = "2026-12-16"

    /** Made on first use, once a test has given the fake its answers: it reads the status at once. */
    val model by lazy {
        LiftAppModel(
            fake,
            { 0L },
            MutableStateFlow("Europe/Oslo"),
            {},
            CoroutineScope(dispatcher),
            FakeRestAlarm(fake.log),
            { true },
        )
    }

    init {
        fake.statusOf = { status() }
        fake.planTapNow = { saved() }
    }

    fun status() = AppStatus(onboarded = true, revision = revision, summary = null, today = today)

    /** What a tap that saves something answers with. */
    fun saved(): BridgeResult<AppStatus> {
        revision += 1
        return BridgeResult.Ok(status())
    }

    /** Something else saved, a set logged say. */
    fun moveOn() {
        revision += 1
        model.refresh()
    }

    /** Shows a page, until the job is cancelled: it's covered then, or left. */
    fun show(
        scope: TestScope,
        page: Flow<*>,
    ): Job = scope.backgroundScope.launch(dispatcher) { page.collect {} }
}

internal val STORAGE = BridgeResult.Failed(BridgeProblem.Storage)

/** A tap on Plan with nothing said yet: each takes the fields it needs. */
internal val NO_ANSWER =
    PlanAnswer(
        action = "",
        mesocycleID = null,
        dayID = null,
        slotID = null,
        exerciseID = null,
        periodID = null,
        on = null,
    )
