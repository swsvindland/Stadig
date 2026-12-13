package dev.svindland.stadig.lift.shared

import dev.svindland.stadig.swift.BridgeJson
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.elementNames
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.serializer
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

/**
 * Kotlin's half of the bridge's contract, against the golden files Swift's ContractTests write
 * (Android/bridge/Contract, this module's test resources): each file (the session's screens, every load, the history)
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

    @Test
    fun historyScreenDecodes() {
        assertEquals(HISTORY, BridgeJson.decodeFromString<HistoryScreen>(resource("history-screen.json")))
    }

    @Test
    fun historyEncodingGivesTheContractBack() {
        assertEncodesTo("history-screen.json", HISTORY)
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
        val status = keys("app-status.json")
        assertFields<AppStatus>(status)

        val request = keys("onboarding-request.json")
        assertFields<OnboardingRequest>(request)
        assertFields<TypedText>(request.child("typed"))
        val answers = request.child("answers")
        assertFields<OnboardingAnswers>(answers)
        assertFields<RecurringAnswer>(answers.element("recurring", 0))

        val screen = keys("onboarding-screen.json")
        assertFields<OnboardingScreen>(screen)
        assertFields<OnboardingAnswers>(screen.child("answers"))
        assertFields<RecurringAnswer>(screen.child("newActivity"))
        assertFields<Bounds>(screen.child("activityMinutes"))
        assertFields<Bounds>(screen.child("intensity"))
        assertFields<Bounds>(screen.child("birthYears"))
        assertFields<ShownMeasures>(screen.child("shown"))
        // The goals carry a detail, so one of them has every key an option has.
        assertFields<ChoiceOption>(screen.element("goals", 0))

        val session = keys("session-screen.json")
        assertFields<SessionScreen>(session)
        val prompt = session.child("prompt")
        assertFields<SetView>(prompt)
        assertFields<SetPositionView>(prompt.child("position"))
        // The external load is the one with an amount.
        assertFields<LoadView>(prompt.child("load"))

        val today = keys("today-screen.json")
        assertFields<TodayScreen>(today)
        assertFields<WeekDayView>(today.element("week", 0))
        assertFields<TodaySession>(today.child("session"))
        assertFields<TodayNote>(today.child("note"))
        assertFields<TodayLive>(today.child("live"))
        // The empty screen leaves its optional fields out: the rest is every other field.
        assertEquals(today.keys - setOf("session", "note", "live", "minutes"), keys("today-screen-empty.json").keys)

        val history = keys("history-screen.json")
        assertFields<HistoryScreen>(history)
        assertFields<HistoryRow>(history.element("sessions", 0))
    }

    @Test
    fun noDtoHasADefaultValue() {
        // Nullable without a default isn't optional in the descriptor, so any optional element is a default added.
        assertNoDefaults<AppStatus>()
        assertNoDefaults<OnboardingRequest>()
        assertNoDefaults<TypedText>()
        assertNoDefaults<OnboardingAnswers>()
        assertNoDefaults<RecurringAnswer>()
        assertNoDefaults<ChoiceOption>()
        assertNoDefaults<Bounds>()
        assertNoDefaults<ShownMeasures>()
        assertNoDefaults<OnboardingScreen>()
        assertNoDefaults<SessionScreen>()
        assertNoDefaults<SetView>()
        assertNoDefaults<SetPositionView>()
        assertNoDefaults<LoadView>()
        assertNoDefaults<HistoryScreen>()
        assertNoDefaults<HistoryRow>()
        assertNoDefaults<TodayScreen>()
        assertNoDefaults<WeekDayView>()
        assertNoDefaults<TodaySession>()
        assertNoDefaults<TodayNote>()
        // And a missing key that isn't nullable is refused rather than filled in; a nullable one reads as null.
        val withoutDone = resource("session-screen.json").replace(Regex("\"done\" : \\d+,"), "")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<SessionScreen>(withoutDone) }
        assertEquals(null, BridgeJson.decodeFromString<SessionScreen>(resource("session-screen-complete.json")).prompt)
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

    private fun keys(file: String): JsonObject = BridgeJson.parseToJsonElement(resource(file)).jsonObject

    private fun JsonObject.child(key: String): JsonObject = getValue(key).jsonObject

    private fun JsonObject.element(
        key: String,
        index: Int,
    ): JsonObject = getValue(key).jsonArray[index].jsonObject

    private inline fun <reified T> assertFields(json: JsonObject) {
        assertEquals(json.keys, serializer<T>().descriptor.elementNames.toSet(), "${T::class.simpleName}'s fields")
    }

    @Test
    fun anUnknownKeyFailsToDecode() {
        val extra = resource("session-screen.json").replaceFirst("{", "{\n  \"extra\" : 1,")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<SessionScreen>(extra) }
        val extraInARow = resource("history-screen.json").replaceFirst("\"day\"", "\"extra\" : 1,\n      \"day\"")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<HistoryScreen>(extraInARow) }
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
                        position = SetPositionView(warmup = false, number = 2, count = 3),
                        targetReps = 8,
                        load = LoadView(LoadKind.External, amount = 82.5, unit = WeightUnit.Kg),
                    ),
                done = 5,
                total = 27,
                isComplete = false,
            )

        /** Swift's `SessionScreen.contractComplete`. */
        val COMPLETE = SessionScreen(title = "Upper A", prompt = null, done = 27, total = 27, isComplete = true)

        /** Swift's `HistoryScreen.contractTwoSessions`. */
        val HISTORY =
            HistoryScreen(
                sessions =
                    listOf(
                        HistoryRow(
                            id = "6B1F3C52-2D4E-4F0A-9C77-2E1A5B8D0F13",
                            title = "Upper A",
                            day = "2026-06-10",
                            sets = 15,
                        ),
                        HistoryRow(
                            id = "0E9A7D41-8B3C-4C25-A1F6-7D2B9E4C5A80",
                            title = "Lower A",
                            day = "2026-06-08",
                            sets = 18,
                        ),
                    ),
            )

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
            )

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
                session = null,
                note = null,
                hasBlock = false,
                live = null,
                shortOnTime = emptyList(),
                minutes = null,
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
