package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.StructureKind
import kotlinx.serialization.descriptors.elementNames
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.serializer
import kotlin.reflect.KType
import kotlin.reflect.typeOf
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * Kotlin's half of the bridge's contract, against the golden files Swift's ContractTests write
 * (Android/bridge/Contract, this module's test resources): each file (the session's screens, every load, the live session's)
 * decodes strictly into the same values as Swift's fixtures, and those values encode back to the file, numbers
 * compared by value. With Swift's byte comparison, that fails a field renamed, added
 * or dropped on either side, and a load kind or unit that one side names differently or doesn't have
 * (load-views.json holds every kind and both units). A field Kotlin adds that may be missing (nullable) would decode
 * the files and encode to nothing, so [kotlinHasNoFieldTheFilesLack] checks each type's field names against the keys of
 * an object in the files that has them all.
 */
class ContractTest {
    private fun resource(name: String): String =
        requireNotNull(javaClass.classLoader?.getResource(name)) {
            "$name isn't among the test resources (Android/bridge/Contract)"
        }.readText()

    /**
     * [json] with every number as a double. Swift writes a whole amount as `12` and Kotlin as `12.0`: the same number,
     * which decodes the same on both sides, so a file and Kotlin's encoding of it are compared by value.
     */
    private fun byValue(json: JsonElement): JsonElement =
        when (json) {
            is JsonObject -> JsonObject(json.mapValues { byValue(it.value) })
            is JsonArray -> JsonArray(json.map(::byValue))
            is JsonPrimitive -> if (json.isString) json else json.doubleOrNull?.let(::JsonPrimitive) ?: json
        }

    private inline fun <reified T> assertEncodesTo(
        file: String,
        value: T,
    ) {
        assertEquals(
            byValue(BridgeJson.parseToJsonElement(resource(file))),
            byValue(BridgeJson.encodeToJsonElement(value)),
        )
    }

    @Test
    fun midSessionScreenDecodes() {
        assertEquals(MID_SESSION, BridgeJson.decodeFromString<SessionScreen>(resource("session-screen.json")))
    }

    @Test
    fun encodingGivesTheContractBack() {
        assertEncodesTo("session-screen.json", MID_SESSION)
    }

    @Test
    fun completeScreenDecodes() {
        assertEquals(COMPLETE, BridgeJson.decodeFromString<SessionScreen>(resource("session-screen-complete.json")))
    }

    @Test
    fun encodingGivesTheCompleteContractBack() {
        // No prompt key at all, as Swift leaves a nil out.
        assertEncodesTo("session-screen-complete.json", COMPLETE)
    }

    @Test
    fun everyLoadKindDecodes() {
        assertEquals(EVERY_KIND, BridgeJson.decodeFromString<List<LoadView>>(resource("load-views.json")))
        // Every kind and unit Kotlin has is in the file, so one Swift lacks fails here.
        assertEquals(LoadKind.entries.toSet(), EVERY_KIND.map { it.kind }.toSet())
        assertEquals(WeightUnit.entries.toSet(), EVERY_KIND.map { it.unit }.toSet())
    }

    @Test
    fun encodingGivesEveryLoadKindBack() {
        // The file's whole amounts are `12`, `10` and `20`, which Kotlin writes as `12.0`: equal by value.
        assertEncodesTo("load-views.json", EVERY_KIND)
    }

    /** A golden with no hand-built fixture: decoded strictly into its type and encoded back, compared by value. */
    private inline fun <reified T> assertRoundTrips(file: String) {
        assertEncodesTo(file, BridgeJson.decodeFromString<T>(resource(file)))
    }

    private fun live(file: String) = BridgeJson.decodeFromString<LiveSessionScreen>(resource(file))

    @Test
    fun everyLiveSessionGoldenDecodesAndEncodesBack() {
        for (file in LIVE_SESSION_GOLDENS) assertRoundTrips<LiveSessionScreen>(file)
    }

    @Test
    fun theSessionRequestDecodesAndEncodesBack() = assertRoundTrips<SessionRequest>("session-request.json")

    @Test
    fun theFinishRequestAndResultDecodeAndEncodeBack() {
        assertRoundTrips<FinishRequest>("finish-request.json")
        assertRoundTrips<FinishResult>("finish-result.json")
    }

    @Test
    fun theSummaryDecodesAndEncodesBack() = assertRoundTrips<SummaryScreen>("summary-screen.json")

    @Test
    fun theSwapRequestAndScreenDecodeAndEncodeBack() {
        assertRoundTrips<SwapRequest>("swap-request.json")
        assertRoundTrips<SwapScreen>("swap-screen.json")
    }

    @Test
    fun theSourcesDecodeAndEncodeBack() = assertRoundTrips<SourcesView>("sources.json")

    /** Each value of them is somebody's health, which a line in a log or a crash's message could have by mistake. */
    @Test
    fun theStepsDecodeAndEncodeBackAndSayNoValue() {
        assertRoundTrips<TodayScreen>("today-screen-steps.json")
        assertRoundTrips<TodayScreen>("today-screen-steps-waiting.json")
        val steps = checkNotNull(BridgeJson.decodeFromString<TodayScreen>(resource("today-screen-steps.json")).steps)
        val said = "$steps ${steps.week}"
        assertTrue(said.none(Char::isDigit), said)
    }

    /** The rest of what a look is answered with is :health's to read, and its test's (HealthContractTest). */
    @Test
    fun aLooksAnswerHasTheStatus() {
        val status = BridgeJson.decodeFromString<AppStatus>(resource("app-status.json"))
        for (file in listOf("health-answer.json", "health-answer-refused.json")) {
            assertEquals(status, HealthAnswer(resource(file)).status)
        }
    }

    @Test
    fun theTodayRequestDecodesAndEncodesBack() = assertRoundTrips<TodayRequest>("today-request.json")

    @Test
    fun theSheetsDecodeAndEncodeBack() {
        assertRoundTrips<LifeModeRequest>("life-mode-request.json")
        assertRoundTrips<LifeModeScreen>("life-mode-screen.json")
        assertRoundTrips<ActivityRequest>("activity-request.json")
        assertRoundTrips<ActivityScreen>("activity-screen.json")
        assertRoundTrips<CheckInRequest>("check-in-request.json")
        assertRoundTrips<CheckInScreen>("check-in-screen.json")
    }

    @Test
    fun thePlanScreensDecodeAndEncodeBack() {
        assertRoundTrips<PlanScreen>("plan-screen.json")
        assertRoundTrips<PlanScreen>("plan-screen-empty.json")
        assertRoundTrips<PlanDayScreen>("plan-day-screen.json")
        assertRoundTrips<ProgramSwapRequest>("program-swap-request.json")
        assertRoundTrips<ProgramSwapScreen>("program-swap-screen.json")
    }

    @Test
    fun programsScreensDecodeAndEncodeBack() {
        assertRoundTrips<DeskRequest>("desk-request.json")
        assertRoundTrips<DeskScreen>("desk-screen.json")
        assertRoundTrips<DeskScreen>("desk-screen-next.json")
        assertRoundTrips<DeskScreen>("desk-screen-none.json")
        assertRoundTrips<SlotRequest>("slot-request.json")
        assertRoundTrips<SlotScreen>("slot-screen.json")
        assertRoundTrips<SlotScreen>("slot-screen-cardio.json")
        assertRoundTrips<SlotScreen>("slot-screen-gone.json")
        assertRoundTrips<BlockOverviewScreen>("block-overview.json")
        assertRoundTrips<NextBlockColumnScreen>("next-block-column.json")
    }

    @Test
    fun theLibraryDecodesAndEncodesBack() {
        assertRoundTrips<LibraryRequest>("library-request.json")
        assertRoundTrips<LibraryScreen>("library-screen.json")
    }

    @Test
    fun theExerciseScreensDecodeAndEncodeBack() {
        assertRoundTrips<ExerciseScreen>("exercise-screen.json")
        assertRoundTrips<ExerciseScreen>("exercise-screen-drill.json")
        assertRoundTrips<ExerciseScreen>("exercise-screen-injured.json")
    }

    @Test
    fun progresssScreensDecodeAndEncodeBack() {
        assertRoundTrips<ProgressScreen>("progress-screen.json")
        assertRoundTrips<ProgressScreen>("progress-screen-new.json")
        assertRoundTrips<ShapeScreen>("shape-screen.json")
        assertRoundTrips<ScoreScreen>("score-screen-endurance.json")
        assertRoundTrips<ScoreScreen>("score-screen-agility.json")
        assertRoundTrips<ScoreScreen>("score-screen-discipline.json")
    }

    @Test
    fun theScoreboardDecodesAndEncodesBack() {
        assertRoundTrips<BoardScreen>("board-set.json")
        assertRoundTrips<BoardScreen>("board-rest.json")
        assertRoundTrips<BoardScreen>("board-hold.json")
        assertRoundTrips<BoardScreen>("board-logger.json")
        assertRoundTrips<BoardWords>("board-words.json")
    }

    /** Swift sends each of its enums' words, and this app has a name for each and for nothing else. */
    @Test
    fun everyWordOfTheScoreboardHasItsName() {
        val words = golden<BoardWords>("board-words.json")
        assertEquals(BoardPane.entries, words.panes)
        assertEquals(BoardSegment.entries, words.segments)
        assertEquals(BoardPrompt.entries, words.prompts)
        assertEquals(TickState.entries, words.ticks)
        assertEquals(TapeLineKind.entries, words.lines)
        assertEquals(listOf("assessment", "deload", "week"), words.stages)
    }

    /** Swift's `BoardWords`: what its enums are sent as, and two sets that none of the boards has. */
    @Serializable
    private data class BoardWords(
        val panes: List<BoardPane>,
        val segments: List<BoardSegment>,
        val prompts: List<BoardPrompt>,
        val ticks: List<TickState>,
        val lines: List<TapeLineKind>,
        val stages: List<String>,
        val set: BoardSetView,
        val styled: BoardSetView,
    )

    @Test
    fun historysScreensDecodeAndEncodeBack() {
        assertRoundTrips<HistoryScreen>("history-screen.json")
        assertRoundTrips<HistoryScreen>("history-screen-empty.json")
        assertRoundTrips<HistoryTableRequest>("history-table-request.json")
        assertRoundTrips<HistoryTableScreen>("history-table.json")
        assertRoundTrips<ActivityDetailScreen>("activity-detail.json")
        assertRoundTrips<SessionDetailScreen>("session-detail.json")
    }

    @Test
    fun bodyAndTheTapeDecodeAndEncodeBack() {
        assertRoundTrips<BodyScreen>("body-screen.json")
        assertRoundTrips<BodyScreen>("body-screen-empty.json")
        assertRoundTrips<MeasurementRequest>("measurement-request.json")
        assertRoundTrips<MeasurementScreen>("measurement-screen.json")
    }

    @Test
    fun settingsDecodeAndEncodeBack() {
        assertRoundTrips<SettingsScreen>("settings-screen.json")
        assertRoundTrips<SettingsScreen>("settings-screen-empty.json")
        assertRoundTrips<SettingRequest>("setting-request.json")
        assertRoundTrips<ProfileEditRequest>("profile-edit-request.json")
        assertRoundTrips<ProfileEditScreen>("profile-edit-screen.json")
    }

    @Test
    fun theGymsPageDecodesAndEncodesBack() {
        assertRoundTrips<GymEditRequest>("gym-edit-request.json")
        assertRoundTrips<GymEditScreen>("gym-edit-screen.json")
        assertRoundTrips<WeightStepRequest>("weight-step-request.json")
        assertRoundTrips<WeightStepScreen>("weight-step-screen.json")
    }

    @Test
    fun backupsDecodeAndEncodeBack() {
        assertRoundTrips<BackupMade>("backup-made.json")
        assertRoundTrips<RestoreAnswer>("restore-answer.json")
        assertRoundTrips<RestoreAnswer>("restore-refused.json")
        assertRoundTrips<RestoreAnswer>("restore-unread.json")
        assertRoundTrips<CSVMade>("csv-made.json")
    }

    @Test
    fun photosDecodeAndEncodeBack() {
        assertRoundTrips<PhotosScreen>("photos-screen.json")
        assertRoundTrips<PhotoRequest>("photo-request.json")
        assertRoundTrips<PhotoSize>("photo-size.json")
    }

    @Test
    fun aDeleteAndItsAnswerDecodeAndEncodeBack() {
        assertRoundTrips<RecordRequest>("record-request.json")
        assertRoundTrips<RecordBatchRequest>("record-batch-request.json")
        assertRoundTrips<RecordAnswer>("record-answer.json")
    }

    @Test
    fun whatPlanChangesDecodesAndEncodesBack() {
        assertRoundTrips<NextBlockRequest>("next-block-request.json")
        assertRoundTrips<NextBlockScreen>("next-block-question.json")
        assertRoundTrips<NextBlockScreen>("next-block-plan.json")
        assertRoundTrips<NextBlockScreen>("next-block-nothing.json")
        assertRoundTrips<PlanAnswer>("plan-answer.json")
        assertRoundTrips<LiveBarScreen>("live-bar.json")
    }

    @Test
    fun theWidgetGoldensDecodeAndEncodeBack() {
        for (name in listOf(
            "widget-screen",
            "widget-screen-rest-day",
            "widget-screen-empty",
        )) {
            assertRoundTrips<WidgetScreen>("$name.json")
        }
        assertRoundTrips<List<WidgetCard>>("widget-cards.json")
    }

    @Test
    fun theDebugSessionDecodesAndEncodesBack() = assertRoundTrips<DebugSession>("debug-session.json")

    @Test
    fun theLiveGoldensCarryWhatTheyAreFor() {
        // A few facts the screens hang on, so a golden that lost them (or a token Kotlin renamed) fails by name.
        assertEquals(DockKind.Rest, live("live-session-rest.json").live?.dock?.kind)
        assertEquals(DockKind.Logger, live("live-session-logger.json").live?.dock?.kind)
        assertEquals(DockKind.Mobility, live("live-session-mobility.json").live?.dock?.kind)
        assertEquals(DockKind.Done, live("live-session-done.json").live?.dock?.kind)
        assertEquals(null, live("live-session-none.json").live)
        // A set that's in, and a Missed that asks how many.
        assertEquals(listOf(true, false), listOf("rest", "logger").map { live("live-session-$it.json").saved })
        // How a superset goes is a field of its own, there only while one warms up.
        val logger = live("live-session-logger.json").live?.focus
        assertEquals("Warm up both, then alternate", logger?.supersetWarmup)
        assertEquals(null, live("live-session-styled.json").live?.focus?.supersetWarmup)
        assertEquals(
            1_792_404_750_000L,
            live("live-session-heat.json")
                .live
                ?.dock
                ?.logger
                ?.heat
                ?.endsAtMillis,
        )
    }

    @Test
    fun aGlanceIsTheSetInFrontACardioPieceATestOrNothing() {
        fun glance(name: String) = assertNotNull(live("live-session-$name.json").live).glance
        assertEquals(SetStyle.DropSet, glance("logger").style)
        assertEquals(SetPositionView(warmup = false, fast = false, number = 2, count = 3), glance("logger").position)
        // Another exercise shows, and the glance is the one in front all the same.
        assertEquals(
            "Barbell Bench Press" to "Lat Pulldown",
            glance("look").exercise to live("live-session-look.json").live?.focus?.name,
        )
        assertEquals("15 minutes at a level you can hold" to "15 min", glance("cardio").words to glance("cardio").short)
        assertEquals(true to null, glance("test").mobilityTest to glance("test").words)
        assertEquals(null to null, glance("done").exercise to glance("done").target)
    }

    @Test
    fun theWidgetGoldensSayWhatEachDayReads() {
        fun card(name: String) = BridgeJson.decodeFromString<WidgetScreen>(resource("$name.json")).card
        val assessment = assertNotNull(card("widget-screen"))
        assertEquals(listOf(1, 2, 2, 3), assessment.readings.map { it.badge?.week })
        assertEquals(
            listOf(WidgetDay.Next, WidgetDay.Today, WidgetDay.Past, WidgetDay.Past),
            assessment.readings.map { it.day },
        )
        assertEquals(listOf(57, 57, null, null), assessment.readings.map { it.minutes })
        assertEquals(listOf(3, 0, 0, 0), assessment.readings.map { it.done })
        val restDay = assertNotNull(card("widget-screen-rest-day"))
        assertEquals(listOf(null, "Vacation", null, null, null, null), restDay.readings.map { it.badge?.label })
        assertEquals(listOf(2, 2, 2, 2, null, null), restDay.readings.map { it.weekday })
        assertEquals(null, card("widget-screen-empty"))
        // Every badge and every day has its name in a file, so one that Swift calls something else fails here.
        val cards = BridgeJson.decodeFromString<List<WidgetCard>>(resource("widget-cards.json")) + assessment + restDay
        val readings = cards.flatMap { it.readings }
        assertEquals(WidgetBadgeKind.entries.toSet(), readings.mapNotNull { it.badge?.kind }.toSet())
        assertEquals(WidgetDay.entries.toSet(), readings.map { it.day }.toSet())
        assertEquals(listOf(null), cards.first { it.title == null }.readings.map { it.badge })
    }

    @Test
    fun theTestGoldensCarryARatingAHoldThatRunsAndOneThatStopped() {
        assertRoundTrips<List<MobilityTestView>>("mobility-tests.json")
        val (rated, running, held) =
            BridgeJson.decodeFromString<List<MobilityTestView>>(resource("mobility-tests.json"))
        assertEquals("Shins", rated.rating?.let { rated.ratings[it] })
        assertEquals(true to true, rated.hasResult to !rated.timed)
        assertEquals(60_000L, running.holdEndsAtMillis!! - running.holdStartedMillis!!)
        assertEquals(true to false, running.needsResult to running.hasResult)
        assertEquals(35 to null, held.heldSeconds to held.holdEndsAtMillis)
        val session = live("live-session-test.json").live
        assertEquals(Controls.Test, session?.dock?.logger?.controls)
        assertEquals("Ankles", session?.dock?.logger?.testBest)
        assertEquals(rated.instructions, session?.focus?.instructions)
        assertEquals(rated, session?.dock?.logger?.test)
    }

    @Test
    fun aCardioCorrectionHasItsNumbersAndNothingOfASets() {
        val screen = live("live-session-edit-cardio.json")
        assertEquals(listOf("8", "120", "14"), screen.edit?.cardio?.map { it.number })
        assertEquals(Rating.JustRight.raw, screen.edit?.rating)
        assertEquals(null, screen.edit?.load)
        assertEquals(listOf(RefusedNumber(EditNumber.Amount, part = null)), screen.edit?.refused)
        val set = live("live-session-edit.json").edit
        assertEquals(null, set?.cardio)
        assertEquals(listOf(RefusedNumber(EditNumber.Reps, null), RefusedNumber(EditNumber.Load, 1)), set?.refused)
    }

    @Test
    fun theDocksRefusedNumbersNameTheirFields() {
        fun logger(file: String) =
            live(file)
                .live
                ?.dock
                ?.logger
        val set = logger("live-session-logger.json")
        assertEquals(listOf(RefusedNumber(EditNumber.Load, 0), RefusedNumber(EditNumber.Reps, null)), set?.refused)
        assertEquals(3 to true, set?.refusedNews to set?.asksMissed)
        assertEquals(listOf(RefusedNumber(EditNumber.Amount, null)), logger("live-session-cardio.json")?.refused)
        assertEquals(listOf(RefusedNumber(EditNumber.Temperature, null)), logger("live-session-heat.json")?.refused)
        assertEquals(emptyList(), logger("live-session-styled.json")?.refused)
    }

    /** What a screen reader hears "Logged" by. */
    @Test
    fun theDockNamesTheSetLastLogged() {
        fun logged(file: String) =
            live(file)
                .live
                ?.dock
                ?.logged
        assertEquals("0F7A3B5C-6E2D-4C1B-9A8E-7D6C5B4A3F21", logged("live-session-logger.json"))
        assertEquals("32A4EB31-5FD7-41BE-A614-048F496AE840", logged("live-session-rest.json"))
        assertEquals("32A4EB31-5FD7-41BE-A614-048F496AE840", logged("live-session-done.json"))
        assertEquals(null, logged("live-session-styled.json"))
    }

    @Test
    fun theLookGoldenCarriesTheOfferAndTheWayBack() {
        val live = live("live-session-look.json").live
        assertEquals(live?.focus?.itemID, live?.look?.itemID)
        assertEquals(true, live?.look?.doNow?.offered)
        assertEquals(BackView(name = "Barbell Bench Press", state = BackState.UpNext), live?.look?.back)
        assertEquals(listOf(false, true), live?.others?.map { it.shown })
        // The page that follows the session has none.
        assertEquals(null, live("live-session-logger.json").live?.look)
    }

    @Test
    fun theCardioGoldensCarryTheirStages() {
        fun cardio(file: String) =
            live(file)
                .live
                ?.dock
                ?.logger
                ?.conditioning
        val running = cardio("live-session-conditioning.json")
        assertEquals(CardioStage.Running, running?.stage)
        assertEquals(CardioField.entries.toList(), running?.fields?.map { it.field })
        assertEquals("Note your speed and distance at the end: next time builds on them.", running?.noteForTheEnd)
        val confirming = cardio("live-session-cardio.json")
        assertEquals(CardioStage.Confirming, confirming?.stage)
        assertEquals(listOf("8", "–", "14"), confirming?.fields?.map { it.number })
        assertEquals("Between 10 and 500 floors.", confirming?.fields?.first { it.blank }?.accepts)
        assertEquals(true, confirming?.needsNumbers)
        assertEquals("Fill in the floors: next time builds on them.", confirming?.missingNumbers)
        assertEquals(
            "5.5 km/h · 1.8 km · 20 min",
            live("live-session-conditioning.json")
                .live
                ?.focus
                ?.conditioningDone
                ?.summary,
        )
        // The number a step or a typed text is for goes over by Swift's name.
        assertEquals(
            CardioField.Amount,
            BridgeJson.decodeFromString<SessionRequest>(resource("session-request.json")).field,
        )
    }

    @Test
    fun appStatusDecodes() {
        assertEquals(APP_STATUS, BridgeJson.decodeFromString<AppStatus>(resource("app-status.json")))
    }

    @Test
    fun encodingGivesTheAppStatusBack() {
        assertEncodesTo("app-status.json", APP_STATUS)
    }

    @Test
    fun onboardingRequestDecodes() {
        assertEquals(REQUEST, BridgeJson.decodeFromString<OnboardingRequest>(resource("onboarding-request.json")))
    }

    @Test
    fun encodingGivesTheOnboardingRequestBack() {
        assertEncodesTo("onboarding-request.json", REQUEST)
    }

    @Test
    fun onboardingScreenDecodes() {
        val screen = BridgeJson.decodeFromString<OnboardingScreen>(resource("onboarding-screen.json"))
        assertEquals("body", screen.step)
        assertEquals(REQUEST.answers, screen.answers)
        assertEquals(listOf("Stronger", "Leaner"), screen.pickedGoalLabels)
        assertEquals(ShownMeasures(height = 180.0, bodyweight = 80.5, waist = 84.0, shoulders = 120.0), screen.shown)
        assertEquals(Bounds(lower = 1926, upper = 2016, step = 1), screen.birthYears)
        assertEquals(Bounds(lower = 50, upper = 300, step = 1), screen.heights)
        // Goals and equipment carry a detail; the rest leave the key out, which reads as null.
        assertEquals("Lift more on the big lifts.", screen.goals.first().detail)
        assertEquals(null, screen.focus.first().detail)
        assertEquals(25, screen.activities.size)
    }

    @Test
    fun encodingGivesTheOnboardingScreenBack() {
        val screen = BridgeJson.decodeFromString<OnboardingScreen>(resource("onboarding-screen.json"))
        assertEncodesTo("onboarding-screen.json", screen)
    }

    @Test
    fun todayScreenDecodes() {
        assertEquals(TODAY, BridgeJson.decodeFromString<TodayScreen>(resource("today-screen.json")))
    }

    @Test
    fun todayEncodingGivesTheContractBack() {
        assertEncodesTo("today-screen.json", TODAY)
    }

    @Test
    fun emptyTodayDecodes() {
        assertEquals(EMPTY_TODAY, BridgeJson.decodeFromString<TodayScreen>(resource("today-screen-empty.json")))
    }

    @Test
    fun emptyTodayEncodingGivesTheContractBack() {
        // No session or note key at all, as Swift leaves a nil out.
        assertEncodesTo("today-screen-empty.json", EMPTY_TODAY)
    }

    @Test
    fun kotlinHasNoFieldTheFilesLack() {
        // For each type, the union of the keys it has in every file it appears in (a file leaves an optional key out when it
        // has none, so no one file holds them all) must be the fields Kotlin has. A field Kotlin adds, which would decode the
        // files and encode to nothing, is a key in no file.
        val seen = mutableMapOf<String, MutableSet<String>>()
        val fields = mutableMapOf<String, Set<String>>()
        for ((file, type) in GOLDENS) {
            collect(
                serializer(type).descriptor,
                BridgeJson.parseToJsonElement(resource(file)),
                seen,
                fields,
            )
        }
        for ((type, keys) in seen) assertEquals(fields.getValue(type), keys, "$type's fields")
        // And every type the roots reach is in some golden, so none goes unchecked.
        val reachable = mutableSetOf<String>()
        for ((_, type) in GOLDENS) reach(serializer(type).descriptor, reachable)
        assertEquals(emptySet(), reachable - seen.keys, "Types in no golden")
    }

    @Test
    fun noDtoHasADefaultValue() {
        // Nullable without a default isn't optional in the descriptor, so any optional element is a default added. Every class
        // the roots reach is walked, so a type added later is covered without a line here.
        val reached = mutableSetOf<String>()
        val optional = mutableListOf<String>()
        for ((_, type) in GOLDENS) walkDefaults(serializer(type).descriptor, reached, optional)
        assertEquals(emptyList(), optional, "Contract DTOs have no default values")
        assertNoDefaults<TodayLive>()
        assertEquals(true, reached.any { it.endsWith("LoggerView") }, "The walk reaches the logger")
        // And a missing key that isn't nullable is refused rather than filled in; a nullable one reads as null.
        val withoutDone = resource("session-screen.json").replace(Regex("\"done\" : \\d+,"), "")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<SessionScreen>(withoutDone) }
        assertEquals(null, BridgeJson.decodeFromString<SessionScreen>(resource("session-screen-complete.json")).prompt)
    }

    private fun collect(
        descriptor: SerialDescriptor,
        json: JsonElement,
        seen: MutableMap<String, MutableSet<String>>,
        fields: MutableMap<String, Set<String>>,
    ) {
        when (descriptor.kind) {
            StructureKind.CLASS -> {
                if (json is JsonObject) {
                    val name = descriptor.serialName.removeSuffix("?")
                    seen.getOrPut(name) { mutableSetOf() } += json.keys
                    fields[name] = descriptor.elementNames.toSet()
                    for (index in 0 until descriptor.elementsCount) {
                        json[
                            descriptor.getElementName(
                                index,
                            ),
                        ]?.let { collect(descriptor.getElementDescriptor(index), it, seen, fields) }
                    }
                }
            }

            StructureKind.LIST -> {
                if (json is JsonArray) json.forEach { collect(descriptor.getElementDescriptor(0), it, seen, fields) }
            }

            else -> {}
        }
    }

    private fun reach(
        descriptor: SerialDescriptor,
        into: MutableSet<String>,
    ) {
        when (descriptor.kind) {
            StructureKind.CLASS -> {
                if (!into.add(descriptor.serialName.removeSuffix("?"))) return
                for (index in 0 until descriptor.elementsCount) reach(descriptor.getElementDescriptor(index), into)
            }

            StructureKind.LIST -> {
                reach(descriptor.getElementDescriptor(0), into)
            }

            else -> {}
        }
    }

    private fun walkDefaults(
        descriptor: SerialDescriptor,
        reached: MutableSet<String>,
        optional: MutableList<String>,
    ) {
        when (descriptor.kind) {
            StructureKind.CLASS -> {
                if (!reached.add(descriptor.serialName.removeSuffix("?"))) return
                for (index in 0 until descriptor.elementsCount) {
                    if (descriptor.isElementOptional(index)) {
                        optional +=
                            "${descriptor.serialName}.${descriptor.getElementName(index)}"
                    }
                    walkDefaults(descriptor.getElementDescriptor(index), reached, optional)
                }
            }

            StructureKind.LIST -> {
                walkDefaults(descriptor.getElementDescriptor(0), reached, optional)
            }

            else -> {}
        }
    }

    private inline fun <reified T> assertNoDefaults() {
        val descriptor = serializer<T>().descriptor
        val optional = (0 until descriptor.elementsCount).filter { descriptor.isElementOptional(it) }
        assertEquals(
            emptyList(),
            optional.map { "${descriptor.serialName}.${descriptor.getElementName(it)}" },
            "Contract DTOs have no default values",
        )
    }

    @Test
    fun anUnknownKeyFailsToDecode() {
        val extra = resource("session-screen.json").replaceFirst("{", "{\n  \"extra\" : 1,")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<SessionScreen>(extra) }
        val extraInARow = resource("swap-screen.json").replaceFirst("\"name\"", "\"extra\" : 1,\n      \"name\"")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<SwapScreen>(extraInARow) }
    }

    @Test
    fun aLoadWhoseAmountDoesNotMatchItsKindFailsToDecode() {
        // Pick, Bodyweight and None carry no number, and the rest carry one: anything else is Swift breaking the
        // contract, which bridgeCall turns into BridgeProblem.Unexpected (BridgeCallTest) rather than a screen
        // guessing what was meant.
        val mismatched =
            listOf(
                """{"kind":"external","unit":"kg"}""",
                """{"kind":"perHand","unit":"kg"}""",
                """{"kind":"added","unit":"kg"}""",
                """{"kind":"assisted","unit":"kg"}""",
                """{"amount":20,"kind":"pick","unit":"kg"}""",
                """{"amount":0,"kind":"bodyweight","unit":"kg"}""",
                """{"amount":40,"kind":"none","unit":"kg"}""",
            )
        for (json in mismatched) {
            assertFailsWith<IllegalArgumentException>(json) { BridgeJson.decodeFromString<LoadView>(json) }
        }
        // The same inside a screen: the whole screen fails, not just its load.
        val noAmount = resource("session-screen.json").replace("\"amount\" : 82.5,", "")
        assertFailsWith<IllegalArgumentException> { BridgeJson.decodeFromString<SessionScreen>(noAmount) }
    }

    @Test
    fun aGlanceWithTwoKindsIsRefused() {
        val line = """"target":{"kind":"reps","reps":8,"parts":[],"plus":false}"""
        val place = """"position":{"warmup":false,"fast":false,"number":2,"count":3}"""

        fun glance(vararg fields: String) =
            BridgeJson.decodeFromString<SessionGlanceView>(fields.joinToString(",", "{", ",\"openUntilMillis\":1}"))
        val (up, set, words) = listOf(""""exercise":"Row"""", "$place,$line", """"words":"Level 8"""")
        val (test, none, short) =
            listOf(""""mobilityTest":true""", """"mobilityTest":false""", """"short":"Level 8"""")
        for (whole in listOf(
            listOf(up, set, none),
            listOf(up, words, none),
            listOf(up, words, short, none),
            listOf(up, test),
            listOf(none),
        )) {
            glance(*whole.toTypedArray())
        }
        val broken =
            listOf(
                // Two things in front at once, or none that's said.
                listOf(up, set, words, none),
                listOf(up, set, test),
                listOf(up, words, test),
                listOf(up, none),
                // Something in front of nobody.
                listOf(set, none),
                listOf(words, none),
                listOf(test),
                // A set with no place, a place with no set, and the style of no set.
                listOf(up, line, none),
                listOf(up, place, words, none),
                listOf(up, """"style":"dropSet"""", words, none),
                // A shorter way to say what isn't said.
                listOf(up, set, short, none),
                listOf(up, short, test),
                listOf(short, none),
            )
        for (fields in broken) assertFailsWith<IllegalArgumentException>("$fields") { glance(*fields.toTypedArray()) }
    }

    @Test
    fun aWidgetThatSaysTooLittleOrTooMuchIsRefused() {
        val broken =
            listOf(
                """{"kind":"assessment"}""",
                """{"kind":"life"}""",
                """{"kind":"deload","week":2}""",
                """{"kind":"deload","label":"Vacation"}""",
            )
        for (json in broken) {
            assertFailsWith<IllegalArgumentException>(
                json,
            ) { BridgeJson.decodeFromString<WidgetBadge>(json) }
        }
        val readings =
            listOf(
                """{"from":"2026-10-19","day":"next","done":0}""",
                """{"from":"2026-10-19","day":"next","weekday":8,"done":0}""",
                """{"from":"2026-10-19","day":"today","weekday":1,"done":0}""",
                // A day that has gone and still takes time, and days that are none.
                """{"from":"2026-10-19","day":"past","minutes":57,"done":0}""",
                """{"from":"","day":"today","done":0}""",
                """{"from":"2026-02-30","day":"today","done":0}""",
                """{"from":"2026-10-19T00:00","day":"today","done":0}""",
                """{"from":"+12026-10-19","day":"today","done":0}""",
            )
        for (json in readings) {
            assertFailsWith<IllegalArgumentException>(json) {
                BridgeJson.decodeFromString<WidgetReading>(json)
            }
        }
    }

    @Test
    fun aCardThatIsNoneIsRefused() {
        fun reading(
            from: String,
            badge: String = "",
        ) = """{"from":"$from","day":"upNext","done":0$badge}"""

        fun card(
            readings: List<String>,
            title: String = """"title":"Upper A",""",
            exercises: String = "",
            planned: Int = 0,
        ) = """{$title"exercises":[$exercises],"planned":$planned,"readings":$readings}"""
        val (monday, tuesday) = listOf(reading("2026-10-19"), reading("2026-10-20"))
        val deload = reading("2026-10-19", badge = ""","badge":{"kind":"deload"}""")
        for (whole in listOf(
            card(listOf(monday, tuesday)),
            card(listOf(deload), exercises = """"Row"""", planned = 4),
            card(listOf(monday), title = ""),
        )) {
            assertTrue(BridgeJson.decodeFromString<WidgetCard>(whole).readings.isNotEmpty(), whole)
        }
        val broken =
            listOf(
                card(emptyList()),
                card(listOf(tuesday, monday)),
                card(listOf(monday, monday)),
                // Something of a session, with none next.
                card(listOf(deload), title = ""),
                card(listOf(monday), title = "", exercises = """"Row""""),
                card(listOf(monday), title = "", planned = 4),
            )
        for (json in broken) {
            assertFailsWith<IllegalArgumentException>(json) { BridgeJson.decodeFromString<WidgetCard>(json) }
        }
    }

    private companion object {
        val APP_STATUS =
            AppStatus(
                onboarded = true,
                revision = 5,
                summary = "6B1F3C52-2D4E-4F0A-9C77-2E1A5B8D0F13",
                today = "2026-12-12",
            )

        /** The recurring answer in the request and screen goldens. */
        val RECURRING =
            RecurringAnswer(
                id = "7C9E6679-7425-40DE-944B-E07FC1F90AE7",
                activity = "bjj",
                weekdays = listOf(2, 4),
                minutes = 60,
                intensity = 7,
                timeOfDay = "evening",
            )

        val ANSWERS =
            OnboardingAnswers(
                goals = listOf("stronger", "leaner"),
                focus = listOf("arms", "glutes"),
                daysPerWeek = 3,
                minutesPerSession = 45,
                preferredDays = listOf(1, 3, 5),
                equipment = "fullGym",
                weightUnit = "kg",
                lengthUnit = "cm",
                rooms = listOf("sauna"),
                experience = "intermediate",
                recurring = listOf(RECURRING),
                sex = "male",
                birthYear = 1990,
                heightCm = 180.0,
                bodyweightKg = 80.5,
                waistCm = 84.0,
                shouldersCm = 120.0,
                phase = "maintaining",
            )

        val REQUEST =
            OnboardingRequest(
                step = "body",
                move = 1,
                answers = ANSWERS,
                typed = TypedText(field = "bodyweight", text = "80,5"),
                healthAvailable = false,
                localeID = "nb-NO",
            )

        /** Swift's `SessionScreen.contractMidSession`. */
        val MID_SESSION =
            SessionScreen(
                title = "Upper A",
                prompt =
                    SetView(
                        exerciseName = "Barbell bench press",
                        position = SetPositionView(warmup = false, fast = false, number = 2, count = 3),
                        targetReps = 8,
                        load = LoadView(LoadKind.External, amount = 82.5, unit = WeightUnit.Kg),
                    ),
                done = 5,
                total = 27,
                isComplete = false,
            )

        /** Swift's `SessionScreen.contractComplete`. */
        val COMPLETE = SessionScreen(title = "Upper A", prompt = null, done = 27, total = 27, isComplete = true)

        val LIVE_SESSION_GOLDENS =
            listOf(
                "live-session-logger.json",
                "live-session-rest.json",
                "live-session-look.json",
                "live-session-mobility.json",
                "live-session-done.json",
                "live-session-none.json",
                "live-session-styled.json",
                "live-session-heat.json",
                "live-session-conditioning.json",
                "live-session-cardio.json",
                "live-session-test.json",
                "live-session-edit.json",
                "live-session-edit-cardio.json",
            )

        /** Every golden and the type it is the JSON of: the roots of what Kotlin decodes and encodes. */
        val GOLDENS: List<Pair<String, KType>> =
            listOf(
                "app-status.json" to typeOf<AppStatus>(),
                "onboarding-request.json" to typeOf<OnboardingRequest>(),
                "onboarding-screen.json" to typeOf<OnboardingScreen>(),
                "session-screen.json" to typeOf<SessionScreen>(),
                "session-screen-complete.json" to typeOf<SessionScreen>(),
                "load-views.json" to typeOf<List<LoadView>>(),
                "today-screen.json" to typeOf<TodayScreen>(),
                "today-screen-empty.json" to typeOf<TodayScreen>(),
                "today-screen-steps.json" to typeOf<TodayScreen>(),
                "today-screen-steps-waiting.json" to typeOf<TodayScreen>(),
                "widget-screen.json" to typeOf<WidgetScreen>(),
                "widget-screen-rest-day.json" to typeOf<WidgetScreen>(),
                "widget-screen-empty.json" to typeOf<WidgetScreen>(),
                "widget-cards.json" to typeOf<List<WidgetCard>>(),
                "today-request.json" to typeOf<TodayRequest>(),
                "life-mode-request.json" to typeOf<LifeModeRequest>(),
                "life-mode-screen.json" to typeOf<LifeModeScreen>(),
                "activity-request.json" to typeOf<ActivityRequest>(),
                "activity-screen.json" to typeOf<ActivityScreen>(),
                "check-in-request.json" to typeOf<CheckInRequest>(),
                "check-in-screen.json" to typeOf<CheckInScreen>(),
                "plan-screen.json" to typeOf<PlanScreen>(),
                "plan-screen-empty.json" to typeOf<PlanScreen>(),
                "plan-day-screen.json" to typeOf<PlanDayScreen>(),
                "program-swap-request.json" to typeOf<ProgramSwapRequest>(),
                "program-swap-screen.json" to typeOf<ProgramSwapScreen>(),
                "desk-request.json" to typeOf<DeskRequest>(),
                "desk-screen.json" to typeOf<DeskScreen>(),
                "desk-screen-next.json" to typeOf<DeskScreen>(),
                "desk-screen-none.json" to typeOf<DeskScreen>(),
                "slot-request.json" to typeOf<SlotRequest>(),
                "slot-screen.json" to typeOf<SlotScreen>(),
                "slot-screen-cardio.json" to typeOf<SlotScreen>(),
                "slot-screen-gone.json" to typeOf<SlotScreen>(),
                "block-overview.json" to typeOf<BlockOverviewScreen>(),
                "next-block-column.json" to typeOf<NextBlockColumnScreen>(),
                "library-request.json" to typeOf<LibraryRequest>(),
                "library-screen.json" to typeOf<LibraryScreen>(),
                "exercise-screen.json" to typeOf<ExerciseScreen>(),
                "exercise-screen-drill.json" to typeOf<ExerciseScreen>(),
                "exercise-screen-injured.json" to typeOf<ExerciseScreen>(),
                "progress-screen.json" to typeOf<ProgressScreen>(),
                "progress-screen-new.json" to typeOf<ProgressScreen>(),
                "shape-screen.json" to typeOf<ShapeScreen>(),
                "score-screen-endurance.json" to typeOf<ScoreScreen>(),
                "score-screen-agility.json" to typeOf<ScoreScreen>(),
                "score-screen-discipline.json" to typeOf<ScoreScreen>(),
                "body-screen.json" to typeOf<BodyScreen>(),
                "body-screen-empty.json" to typeOf<BodyScreen>(),
                "measurement-request.json" to typeOf<MeasurementRequest>(),
                "measurement-screen.json" to typeOf<MeasurementScreen>(),
                "settings-screen.json" to typeOf<SettingsScreen>(),
                "settings-screen-empty.json" to typeOf<SettingsScreen>(),
                "setting-request.json" to typeOf<SettingRequest>(),
                "profile-edit-request.json" to typeOf<ProfileEditRequest>(),
                "profile-edit-screen.json" to typeOf<ProfileEditScreen>(),
                "gym-edit-request.json" to typeOf<GymEditRequest>(),
                "gym-edit-screen.json" to typeOf<GymEditScreen>(),
                "weight-step-request.json" to typeOf<WeightStepRequest>(),
                "weight-step-screen.json" to typeOf<WeightStepScreen>(),
                "backup-made.json" to typeOf<BackupMade>(),
                "restore-answer.json" to typeOf<RestoreAnswer>(),
                "restore-refused.json" to typeOf<RestoreAnswer>(),
                "restore-unread.json" to typeOf<RestoreAnswer>(),
                "csv-made.json" to typeOf<CSVMade>(),
                "photos-screen.json" to typeOf<PhotosScreen>(),
                "photo-request.json" to typeOf<PhotoRequest>(),
                "photo-size.json" to typeOf<PhotoSize>(),
                "history-screen.json" to typeOf<HistoryScreen>(),
                "history-screen-empty.json" to typeOf<HistoryScreen>(),
                "history-table-request.json" to typeOf<HistoryTableRequest>(),
                "history-table.json" to typeOf<HistoryTableScreen>(),
                "activity-detail.json" to typeOf<ActivityDetailScreen>(),
                "record-batch-request.json" to typeOf<RecordBatchRequest>(),
                "board-set.json" to typeOf<BoardScreen>(),
                "board-rest.json" to typeOf<BoardScreen>(),
                "board-hold.json" to typeOf<BoardScreen>(),
                "board-logger.json" to typeOf<BoardScreen>(),
                "board-words.json" to typeOf<BoardWords>(),
                "session-detail.json" to typeOf<SessionDetailScreen>(),
                "record-request.json" to typeOf<RecordRequest>(),
                "record-answer.json" to typeOf<RecordAnswer>(),
                "next-block-request.json" to typeOf<NextBlockRequest>(),
                "next-block-question.json" to typeOf<NextBlockScreen>(),
                "next-block-plan.json" to typeOf<NextBlockScreen>(),
                "next-block-nothing.json" to typeOf<NextBlockScreen>(),
                "plan-answer.json" to typeOf<PlanAnswer>(),
                "live-bar.json" to typeOf<LiveBarScreen>(),
                "session-request.json" to typeOf<SessionRequest>(),
                "finish-request.json" to typeOf<FinishRequest>(),
                "finish-result.json" to typeOf<FinishResult>(),
                "summary-screen.json" to typeOf<SummaryScreen>(),
                "swap-request.json" to typeOf<SwapRequest>(),
                "swap-screen.json" to typeOf<SwapScreen>(),
                "debug-session.json" to typeOf<DebugSession>(),
                "mobility-tests.json" to typeOf<List<MobilityTestView>>(),
                "sources.json" to typeOf<SourcesView>(),
            ) + LIVE_SESSION_GOLDENS.map { it to typeOf<LiveSessionScreen>() }

        /** Swift's `TodayScreen.contractFull`. */
        val TODAY =
            TodayScreen(
                today = "2026-10-21",
                week =
                    listOf(
                        WeekDayView("2026-10-19", trained = true, planned = false, isToday = false),
                        WeekDayView("2026-10-20", trained = false, planned = false, isToday = false),
                        WeekDayView("2026-10-21", trained = false, planned = false, isToday = true),
                        WeekDayView("2026-10-22", trained = false, planned = true, isToday = false),
                        WeekDayView("2026-10-23", trained = false, planned = false, isToday = false),
                        WeekDayView("2026-10-24", trained = false, planned = true, isToday = false),
                        WeekDayView("2026-10-25", trained = false, planned = false, isToday = false),
                    ),
                banners = TODAY_BANNERS,
                reentry = true,
                session =
                    TodaySession(
                        title = "Upper A",
                        minutes = 55,
                        sessionIndex = 2,
                        sessionCount = 4,
                        stage = "week",
                        blockWeek = 2,
                        checkIn = true,
                        liftNames = listOf("squat", "bench press", "row"),
                        moreLifts = 3,
                        shorterLifts =
                            listOf(
                                LiftNamesView(listOf("squat", "bench press"), moreLifts = 4),
                                LiftNamesView(listOf("squat"), moreLifts = 5),
                            ),
                        exerciseCount = 9,
                        sets = 19,
                        mobilityMinutes = 9,
                        heatName = "sauna",
                        heatMinutes = 10,
                    ),
                note = TodayNote(kind = "restDay", nextDay = "2026-10-22", text = "Keep it easy."),
                hasBlock = true,
                live = TodayLive(title = "Upper A", percentDone = 42),
                shortOnTime = listOf(30, 45),
                minutes = 45,
                scores =
                    listOf(
                        ScoreView(
                            "strength",
                            "Strength",
                            score = 41,
                            trend = "onPace",
                            change = ScoreChangeView(points = 2, period = "thisMonth", since = null, withYear = false),
                        ),
                        ScoreView("endurance", "Endurance", score = null, trend = "notEnoughData", change = null),
                        ScoreView("agility", "Agility", score = 58, trend = "notEnoughData", change = null),
                        ScoreView("discipline", "Discipline", score = 90, trend = "notEnoughData", change = null),
                    ),
                assessment =
                    AssessmentView(
                        week = 2,
                        totalWeeks = 4,
                        complete = false,
                        canFinishEarly = true,
                        progress = 0.5,
                        learned = listOf("Working weights found for 12 of 12 exercises."),
                        note = "Week 2: the same lifts again.",
                    ),
                actions =
                    listOf(
                        ActionView(
                            id = "check-in-2026-10-25",
                            kind = "checkIn",
                            title = "Check-in this week",
                            detail = "At the end of the deload.",
                            action = "Mobility tests and measurements.",
                            actionable = true,
                        ),
                        ActionView(
                            id = "measure",
                            kind = "measure",
                            title = "Measurements due",
                            detail = "No tape measurements yet.",
                            action = "Two minutes with a tape.",
                            actionable = true,
                        ),
                    ),
                replan = TodayReplanView(waiting = false, reason = "Planned for 4 days a week; you now train 5."),
                recovery =
                    RecoveryQuestionView(
                        rooms =
                            listOf(
                                ChoiceOption("sauna", "Sauna", detail = null),
                                ChoiceOption("steamRoom", "Steam room", detail = null),
                            ),
                        popUp = true,
                    ),
                quests =
                    listOf(
                        QuestView(
                            id = "lift-2026-10-21-walk",
                            title = "30-minute walk",
                            detail = "Steps are behind the aim.",
                            minutes = 30,
                            moved = false,
                        ),
                        QuestView(
                            id = "lift-2026-10-21-core",
                            title = "Core this evening",
                            detail = "It didn't fit.",
                            minutes = null,
                            moved = true,
                        ),
                    ),
                steps = null,
                stepsWaiting = null,
                stepsPending = false,
                declared = listOf(DeclaredView(TODAY_CLASS, "BJJ", "Evening", logged = true)),
                logged =
                    listOf(
                        LoggedView("9D2C7F10-4B1E-4E0B-8A35-6C1D9F2E7B44", "Running", minutes = 35, intensity = 7),
                    ),
                weekQuestions =
                    WeekQuestionsView(
                        week = "2026-10-12",
                        end = "2026-10-18",
                        sessions =
                            listOf(
                                WeekSessionView(
                                    "1B7A3E52-0C6D-4F8E-9A21-5D3C8B7F6E10",
                                    "2026-10-13",
                                    "Upper A",
                                    effort = "aboutRight",
                                ),
                                WeekSessionView(
                                    "2C8B4F63-1D7E-4A9F-8B32-6E4D9C8A7F21",
                                    "2026-10-15",
                                    "Lower A",
                                    effort = null,
                                ),
                            ),
                        efforts =
                            listOf(
                                ChoiceOption("easy", "Easy", detail = null),
                                ChoiceOption("aboutRight", "About right", detail = null),
                            ),
                        recoveredQuestion = "Did you recover between sessions?",
                        recovered = "mostly",
                        recoveredChoices =
                            listOf(
                                ChoiceOption("yes", "Yes", detail = null),
                                ChoiceOption("mostly", "Mostly", detail = null),
                            ),
                        classes = listOf(WeekClassView(TODAY_CLASS, "2026-10-13", "BJJ", "Evening")),
                    ),
            )

        const val TODAY_CLASS = "7C9E6679-7425-40DE-944B-E07FC1F90AE7"

        /** Swift's `TodayScreen.contractBanners`: one of each kind of life mode. */
        val TODAY_BANNERS: List<LifeModeBannerView>
            get() {
                val vacation =
                    LifeModeBannerView(
                        id = "3D9C5A74-2E8F-4BA0-9C43-7F5EAD9B8A32",
                        kind = "vacation",
                        until = "2026-10-25",
                        parts = emptyList(),
                        severity = null,
                        crunchMinutes = null,
                        equipment = null,
                        exempt = null,
                        illness = null,
                        illnessLabel = null,
                    )
                return listOf(
                    vacation,
                    vacation.copy(
                        id = "4EAD6B85-3F9A-4CB1-8D54-8A6FBEAC9B43",
                        kind = "crunch",
                        crunchMinutes = 20,
                        equipment = "Hotel gym",
                        exempt = false,
                    ),
                    vacation.copy(
                        id = "5FBE7C96-4AAB-4DC2-9E65-9B7ACFBDAC54",
                        kind = "injury",
                        until = null,
                        parts = listOf("Left knee", "Lower back"),
                        severity = "Moderate",
                    ),
                    vacation.copy(
                        id = "6ACF8DA7-5BBC-4ED3-8F76-AC8BDACEBD65",
                        kind = "illness",
                        until = null,
                        illness = "aboveNeck",
                        illnessLabel = "Head cold",
                    ),
                )
            }

        /** Swift's `TodayScreen.contractEmpty`. */
        val EMPTY_TODAY =
            TodayScreen(
                today = "2026-12-12",
                week =
                    (7..13).map {
                        WeekDayView(
                            "2026-12-%02d".format(it),
                            trained = false,
                            planned = false,
                            isToday =
                                it == 12,
                        )
                    },
                banners = emptyList(),
                reentry = false,
                session = null,
                note = null,
                hasBlock = false,
                live = null,
                shortOnTime = emptyList(),
                minutes = null,
                scores = emptyList(),
                assessment = null,
                actions = emptyList(),
                replan = null,
                recovery = null,
                quests = emptyList(),
                steps = null,
                stepsWaiting = null,
                stepsPending = false,
                declared = emptyList(),
                logged = emptyList(),
                weekQuestions = null,
            )

        /** Swift's `[LoadView].contractEveryKind`. */
        val EVERY_KIND =
            listOf(
                LoadView(LoadKind.Pick, amount = null, unit = WeightUnit.Kg),
                LoadView(LoadKind.Bodyweight, amount = null, unit = WeightUnit.Kg),
                LoadView(LoadKind.None, amount = null, unit = WeightUnit.Kg),
                LoadView(LoadKind.External, amount = 82.5, unit = WeightUnit.Kg),
                LoadView(LoadKind.PerHand, amount = 12.0, unit = WeightUnit.Kg),
                LoadView(LoadKind.Added, amount = 10.0, unit = WeightUnit.Kg),
                LoadView(LoadKind.Assisted, amount = 20.0, unit = WeightUnit.Kg),
                LoadView(LoadKind.External, amount = 220.5, unit = WeightUnit.Lb),
            )
    }
}
