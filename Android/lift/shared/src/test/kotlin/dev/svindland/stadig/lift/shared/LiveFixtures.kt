package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeResult

/** Screens for the ViewModel tests, built with every field named: the contract has no defaults, so neither do these. */
object LiveFixtures {
    const val START = 1_792_400_000_000L

    fun status(
        revision: Long = 1,
        today: String = "2026-12-12",
        summary: String? = null,
    ) = AppStatus(onboarded = true, revision = revision, summary = summary, today = today)

    fun dock(
        kind: DockKind,
        rest: RestView? = null,
        logger: LoggerView? = null,
    ) = DockView(kind = kind, logger = logger, rest = rest, mobility = null, undo = null)

    fun rest(endsAtMillis: Long) =
        RestView(
            startedMillis = endsAtMillis - 90_000,
            endsAtMillis = endsAtMillis,
            filler = null,
            logged = null,
            message = null,
            next = null,
            upNext = "Set 2 of 3",
        )

    fun live(
        dock: DockView,
        id: String = "session-1",
        startedMillis: Long = START,
    ) = LiveView(
        id = id,
        title = "Upper A",
        startedMillis = startedMillis,
        progress = 0.25,
        exercise = 1,
        exercises = 4,
        strip = null,
        focus = null,
        next = null,
        others = emptyList(),
        notes = emptyList(),
        dock = dock,
        options = null,
        joints = emptyList(),
    )

    fun screen(
        live: LiveView?,
        status: AppStatus = status(),
        ended: String? = null,
    ) = LiveSessionScreen(status = status, live = live, ended = ended, typedInvalid = false, edit = null)

    fun loggerScreen(
        revision: Long = 1,
        startedMillis: Long = START,
    ) = screen(live(dock(DockKind.Logger), startedMillis = startedMillis), status(revision))

    fun restScreen(
        endsAtMillis: Long,
        revision: Long = 1,
    ) = screen(live(dock(DockKind.Rest, rest = rest(endsAtMillis))), status(revision))

    fun mobilityScreen(
        startedMillis: Long = START,
        revision: Long = 1,
    ) = screen(live(dock(DockKind.Mobility), startedMillis = startedMillis), status(revision))

    fun noSession(
        ended: String? = null,
        revision: Long = 2,
    ) = screen(live = null, status = status(revision), ended = ended)

    fun ok(screen: LiveSessionScreen) = BridgeResult.Ok(screen)

    fun summary(id: String = "session-1") =
        SummaryScreen(
            id = id,
            title = "Upper A",
            day = "2026-12-10",
            minutes = 50,
            underPlan = 3,
            sets = 14,
            plannedSets = 18,
            lifted = LiftedView(amount = 6.9, unit = LiftedUnit.Tonnes, digits = 1),
            liftedChange = 4,
            disciplineRate = null,
            moved = emptyList(),
            strength = null,
            lessons = emptyList(),
            unit = WeightUnit.Kg,
            nextDay = "2026-12-12",
            nextName = "Lower B",
        )
}
