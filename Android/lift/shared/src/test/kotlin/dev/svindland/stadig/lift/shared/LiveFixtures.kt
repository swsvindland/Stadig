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
        logged: String? = null,
    ) = DockView(kind = kind, logger = logger, rest = rest, mobility = null, undo = null, logged = logged)

    /** What's in front: a set, or with a [stage] a cardio piece. */
    fun logger(
        setID: String,
        itemID: String,
        stage: CardioStage? = null,
    ) = LoggerView(
        itemID = itemID,
        setID = setID,
        controls = if (stage == null) Controls.Strength else Controls.Conditioning,
        header =
            HeaderView(
                label = HeaderLabel.Work,
                number = 1,
                count = 3,
                reps = null,
                stopAtFormBreakdown = false,
                style = null,
                lastTime = null,
            ),
        platesPerSide = null,
        plateUnit = WeightUnit.Kg,
        load = null,
        loadTitle = null,
        reps = 8,
        kind = SetKind.Rated,
        compactLoadTitle = false,
        compactRepsTitle = false,
        styled = false,
        parts = null,
        missed = emptyList(),
        asksMissed = false,
        seconds = null,
        timerStartedMillis = null,
        unilateral = false,
        conditioning = stage?.let { conditioning(it) },
        heat = null,
        test = null,
        testBest = null,
        refused = emptyList(),
        refusedNews = 0,
    )

    /** The session's mobility test in front. */
    fun testLogger(
        setID: String,
        itemID: String,
        test: MobilityTestView,
        best: String? = null,
    ) = logger(setID, itemID).copy(controls = Controls.Test, test = test, testBest = best)

    fun ratedTest(rating: Int? = null) =
        MobilityTestView(
            test = "hip9090",
            label = "90/90 hip switches",
            instructions = "Sit on the floor.",
            timed = false,
            ratings = listOf("Can't", "With effort", "Mostly clean", "Clean"),
            rating = rating,
            holdStartedMillis = null,
            holdEndsAtMillis = null,
            heldSeconds = null,
            painful = false,
            needsResult = false,
            hasResult = rating != null,
        )

    private fun conditioning(stage: CardioStage) =
        ConditioningView(
            summary = "Level 8 until 120 floors · about 15 min",
            minutes = 15,
            stage = stage,
            fields = emptyList(),
            needsNumbers = false,
            noteForTheEnd = null,
            missingNumbers = null,
            offersKeepGoing = false,
        )

    fun rest(endsAtMillis: Long) =
        RestView(
            startedMillis = endsAtMillis - 90_000,
            endsAtMillis = endsAtMillis,
            filler = null,
            fillerID = null,
            logged = null,
            message = null,
            next = null,
            upNext = "Set 2 of 3",
        )

    fun live(
        dock: DockView,
        id: String = "session-1",
        startedMillis: Long = START,
        look: LookView? = null,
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
        look = look,
        others = emptyList(),
        notes = emptyList(),
        dock = dock,
        options = null,
        joints = emptyList(),
        glance = glance(),
    )

    /** A second set of three in front. */
    fun glance(exercise: String? = "Barbell Bench Press") =
        SessionGlanceView(
            exercise = exercise,
            position = exercise?.let { SetPositionView(warmup = false, fast = false, number = 2, count = 3) },
            style = null,
            target =
                exercise?.let {
                    SetLineView(LineKind.Reps, seconds = null, reps = 8, load = null, parts = emptyList(), plus = false)
                },
            words = null,
            short = null,
            mobilityTest = false,
            openUntilMillis = START + 6 * 3_600_000L,
        )

    fun screen(
        live: LiveView?,
        status: AppStatus = status(),
        ended: String? = null,
        saved: Boolean? = null,
    ) = LiveSessionScreen(status = status, live = live, ended = ended, edit = null, saved = saved)

    /** [saved] is for the answer to a set: whether it's in. */
    fun loggerScreen(
        revision: Long = 1,
        startedMillis: Long = START,
        saved: Boolean? = null,
    ) = screen(live(dock(DockKind.Logger), startedMillis = startedMillis), status(revision), saved = saved)

    /** The set [setID] open to be corrected. */
    fun correctionScreen(
        setID: String,
        revision: Long = 1,
    ) = loggerScreen(revision).copy(
        edit =
            EditView(
                itemID = "item",
                setID = setID,
                name = "Bench",
                load = null,
                loadTitle = null,
                reps = 8,
                rating = "orange",
                kind = SetKind.Rated,
                parts = null,
                cardio = null,
                refused = emptyList(),
                refusedNews = 0,
            ),
    )

    /** The exercise [itemID] looked at in place of the one in front, over the dock. */
    fun lookScreen(
        itemID: String,
        revision: Long = 1,
    ) = screen(
        live(
            dock(DockKind.Logger),
            look =
                LookView(
                    itemID = itemID,
                    doNow = DoNowView(offered = true, words = "Bench waits until it's done.", retake = false),
                    back = BackView(name = "Bench", state = BackState.Now),
                ),
        ),
        status(revision),
    )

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
            exercises = 5,
            everySet = true,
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
