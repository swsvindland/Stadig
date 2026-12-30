package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.swift.BridgeJson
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

/**
 * Kotlin's half of Stadig Macro's contract, against the golden files Swift's MacroContractTests write
 * (Android/bridge/Contract/macro-*.json, this module's test resources), as Stadig Lift's ContractTest is for its own: each file
 * decodes strictly into the same values as Swift's fixtures, and those values encode back to the file. A nullable field Kotlin
 * adds would decode the files and encode to nothing, so [kotlinHasNoFieldTheFilesLack] checks the names too.
 */
class MacroContractTest {
    /** [json] with every number as a double: Swift writes a whole amount as `12` where Kotlin may write `12.0`. */
    private fun byValue(json: JsonElement): JsonElement =
        when (json) {
            is JsonObject -> JsonObject(json.mapValues { byValue(it.value) })
            is JsonArray -> JsonArray(json.map(::byValue))
            is JsonPrimitive -> if (json.isString) json else json.doubleOrNull?.let(::JsonPrimitive) ?: json
        }

    private inline fun <reified T> assertMatches(
        file: String,
        value: T,
    ) {
        assertEquals(value, BridgeJson.decodeFromString<T>(resource(file)))
        assertEquals(
            byValue(BridgeJson.parseToJsonElement(resource(file))),
            byValue(BridgeJson.encodeToJsonElement(value)),
        )
    }

    @Test
    fun theStatusMatches() = assertMatches("macro-app-status.json", LogFixtures.STATUS)

    @Test
    fun theLogsRequestsMatch() {
        assertMatches("macro-log-request.json", LogFixtures.YESTERDAYS_REQUEST)
        assertMatches("macro-again-request.json", LogFixtures.AGAIN)
        assertMatches("macro-foods-request.json", LogFixtures.TWO_FOODS)
    }

    @Test
    fun theComposersRequestsMatch() {
        assertMatches("macro-composer-request.json", ComposerFixtures.TYPED_ON)
        assertMatches("macro-composer-log.json", ComposerFixtures.LOG)
    }

    @Test
    fun whatsTypedMatches() {
        assertMatches("macro-composer.json", ComposerFixtures.TYPED)
        assertMatches("macro-composer-logged.json", ComposerFixtures.LOGGED)
    }

    @Test
    fun anEmptyFieldMatches() = assertMatches("macro-composer-empty.json", ComposerFixtures.EMPTY)

    @Test
    fun anAmountMatches() {
        assertMatches("macro-amount-request.json", AmountFixtures.HALF)
        assertMatches("macro-amount-screen.json", AmountFixtures.CUPS)
        assertMatches("macro-amount-screen-times.json", AmountFixtures.TIMES)
        assertMatches("macro-amount-save.json", AmountFixtures.ADD)
        // A food that has gone.
        assertEquals(MacroAmountScreen(null, letGo = false), BridgeJson.decodeFromString("""{"letGo":false}"""))
    }

    @Test
    fun aFoodsNumbersAndItsStarMatch() {
        assertMatches("macro-food-editor-request.json", OwnFoodsFixtures.REQUEST)
        assertMatches("macro-food-editor.json", OwnFoodsFixtures.TYPED)
        assertMatches("macro-food-editor-own.json", OwnFoodsFixtures.OWN)
        assertMatches("macro-food-editor-gone.json", MacroFoodEditorScreen(null))
        assertMatches("macro-food-save.json", OwnFoodsFixtures.SAVE)
        assertMatches("macro-food-saved.json", OwnFoodsFixtures.SAVED)
        assertMatches("macro-food-saved-late.json", OwnFoodsFixtures.LATE)
        assertMatches("macro-favorite-change.json", OwnFoodsFixtures.STAR)
        assertMatches("macro-favorite.json", OwnFoodsFixtures.STARRED)
    }

    @Test
    fun aQuickAddMatches() {
        assertMatches("macro-quick-add.json", AmountFixtures.LUNCH)
        assertMatches("macro-quick-add-screen.json", AmountFixtures.LUNCH_READ)
        assertMatches("macro-quick-add-save.json", AmountFixtures.ADD_LUNCH)
    }

    @Test
    fun movesAndMealsMatch() {
        assertMatches("macro-place-request.json", MealFixtures.PLACE)
        assertMatches("macro-meal-request.json", MealFixtures.REQUEST)
        assertMatches("macro-meal-saved.json", MealFixtures.SAVED)
        assertMatches("macro-meal-so-far.json", MealFixtures.SO_FAR)
        assertMatches("macro-meal-save.json", MealFixtures.AS_SAVED)
        assertMatches("macro-meal-change.json", MealFixtures.CHANGE)
        // A meal that has gone.
        assertEquals(MacroMealScreen(null), BridgeJson.decodeFromString("{}"))
    }

    @Test
    fun theLoggersRequestsMatch() {
        assertMatches("macro-logger-request.json", LoggerFixtures.PICKED)
        assertMatches("macro-logger-add.json", LoggerFixtures.ADD)
        assertMatches("macro-picked-time.json", LoggerFixtures.TIME)
        assertMatches("macro-logger-time.json", LoggerFixtures.AN_HOUR_AGO)
    }

    @Test
    fun theLoggerMatches() {
        assertMatches("macro-logger.json", LoggerFixtures.TYPED)
        assertMatches("macro-logger-suggested.json", LoggerFixtures.SUGGESTED)
    }

    @Test
    fun todaysLogMatches() = assertMatches("macro-log-day.json", LogFixtures.TODAY)

    @Test
    fun aPastDaysLogMatches() = assertMatches("macro-log-day-past.json", LogFixtures.YESTERDAY)

    @Test
    fun theReceiptsMatch() {
        assertMatches("macro-receipt.json", LogFixtures.EVERY_FIELD)
        assertMatches("macro-receipt-deleted.json", LogFixtures.DELETED)
        assertMatches("macro-receipt-water.json", LogFixtures.WATER)
        assertMatches("macro-receipt-fast.json", LogFixtures.ENDED_A_FAST)
    }

    @Test
    fun todaysRestMatches() {
        assertMatches("macro-today-more-request.json", WeightFixtures.PUT_AWAY)
        assertMatches("macro-today-more.json", WeightFixtures.MORE)
        assertMatches("macro-today-more-over-limit.json", WeightFixtures.OVER_LIMIT)
        assertMatches("macro-fits-request.json", WeightFixtures.FITS)
        assertMatches("macro-day-state-request.json", WeightFixtures.PARTIAL)
        // Away, on a day with nothing in it.
        val nobody = MacroShapeRow(axes = emptyList(), known = emptyList())
        val nothing = MacroTodayMore(revision = 1, upNext = emptyList(), weight = null, dayState = null, shape = nobody)
        assertEquals(
            nothing,
            BridgeJson.decodeFromString("""{"revision":1,"shape":{"axes":[],"known":[]},"upNext":[]}"""),
        )
    }

    @Test
    fun theWeighInMatches() {
        assertMatches("macro-weigh-in-request.json", WeightFixtures.STEP)
        assertMatches("macro-weigh-in-screen.json", WeightFixtures.SHEET)
        assertMatches("macro-weigh-in-save.json", WeightFixtures.SAVE)
    }

    @Test
    fun theTargetsMatch() {
        assertMatches("macro-targets-request.json", TargetsFixtures.TYPING)
        assertMatches("macro-targets.json", TargetsFixtures.TYPED)
        assertMatches("macro-targets-refused.json", TargetsFixtures.REFUSED)
        assertMatches("macro-targets-setup.json", TargetsFixtures.SETUP)
        assertMatches("macro-targets-save.json", TargetsFixtures.SAVE)
        assertMatches(
            "macro-onboarding-finish.json",
            MacroOnboardingFinish(OnboardingFixtures.ANSWERS, TargetsFixtures.COACH),
        )
    }

    @Test
    fun theFinishLineMatches() {
        assertMatches("macro-finish-line.json", LifeFixtures.LINE)
        assertMatches("macro-finish-line-refused.json", LifeFixtures.REFUSED)
        assertMatches("macro-finish-line-request.json", LifeFixtures.TYPED)
        assertMatches("macro-finish-line-save.json", LifeFixtures.SET)
    }

    @Test
    fun theLifeModesMatch() {
        assertMatches("macro-life-new.json", MacroLifeAnswer(LifeFixtures.VACATION))
        assertMatches("macro-life-ill.json", MacroLifeAnswer(LifeFixtures.ILL))
        assertMatches("macro-life-request.json", LifeFixtures.MOVED)
        assertMatches("macro-life-save.json", LifeFixtures.ENDED)
    }

    /**
     * Every kind Swift has, by the names [MacroReceipts], [MacroAgain], [MacroRelativeDays], [MacroNamedDays], [MacroPlacedDays],
     * [MacroPlaceIntents], [MacroMealStates], [MacroMealChanges], [MacroAmountKeys] and the logger's [MacroLoggerTimes],
     * [MacroLoggerGroups] and [MacroLoggerRows], and [MacroUpNextKinds], [MacroUpNextActions], [MacroWeightTiles] and [MacroWeighIns]
     * have for them, and no name Swift hasn't.
     */
    @Test
    fun theKindsMatch() {
        assertEquals(RECEIPT_KINDS.toSet(), names(MacroReceipts::class.java))
        val again = BridgeJson.decodeFromString<List<String>>(resource("macro-again-kinds.json"))
        assertEquals(again.toSet(), names(MacroAgain::class.java))
        val days = BridgeJson.decodeFromString<List<String>>(resource("macro-relative-days.json"))
        assertEquals(days.toSet(), names(MacroRelativeDays::class.java))
        val named = BridgeJson.decodeFromString<List<String>>(resource("macro-named-days.json"))
        assertEquals(named.toSet(), names(MacroNamedDays::class.java))
        val placed = BridgeJson.decodeFromString<List<String>>(resource("macro-placed-days.json"))
        assertEquals(placed.toSet(), names(MacroPlacedDays::class.java))
        val intents = BridgeJson.decodeFromString<List<String>>(resource("macro-place-intents.json"))
        assertEquals(intents.toSet(), names(MacroPlaceIntents::class.java))
        val states = BridgeJson.decodeFromString<List<String>>(resource("macro-meal-states.json"))
        assertEquals(states.toSet(), names(MacroMealStates::class.java))
        val changes = BridgeJson.decodeFromString<List<String>>(resource("macro-meal-changes.json"))
        assertEquals(changes.toSet(), names(MacroMealChanges::class.java))
        val keys = BridgeJson.decodeFromString<List<String>>(resource("macro-amount-keys.json"))
        assertEquals(keys.toSet(), names(MacroAmountKeys::class.java))
        val times = BridgeJson.decodeFromString<List<String>>(resource("macro-logger-times.json"))
        assertEquals(times.toSet(), names(MacroLoggerTimes::class.java))
        val groups = BridgeJson.decodeFromString<List<String>>(resource("macro-logger-groups.json"))
        assertEquals(groups.toSet(), names(MacroLoggerGroups::class.java))
        val rows = BridgeJson.decodeFromString<List<String>>(resource("macro-logger-rows.json"))
        assertEquals(rows.toSet(), names(MacroLoggerRows::class.java))
        val next = BridgeJson.decodeFromString<List<String>>(resource("macro-up-next-kinds.json"))
        assertEquals(next.toSet(), names(MacroUpNextKinds::class.java))
        val actions = BridgeJson.decodeFromString<List<String>>(resource("macro-up-next-actions.json"))
        assertEquals(actions.toSet(), names(MacroUpNextActions::class.java))
        val checkInDays = BridgeJson.decodeFromString<List<String>>(resource("macro-check-in-days.json"))
        assertEquals(checkInDays.toSet(), names(MacroCheckInDays::class.java))
        val tiles = BridgeJson.decodeFromString<List<String>>(resource("macro-weight-tiles.json"))
        assertEquals(tiles.toSet(), names(MacroWeightTiles::class.java))
        val weighIns = BridgeJson.decodeFromString<List<String>>(resource("macro-weigh-in-kinds.json"))
        assertEquals(weighIns.toSet(), names(MacroWeighIns::class.java))
        val advice = BridgeJson.decodeFromString<List<String>>(resource("macro-caffeine-advice.json"))
        assertEquals(advice.toSet(), names(MacroCaffeineAdvices::class.java))
        val quick = BridgeJson.decodeFromString<List<String>>(resource("macro-quick-drinks.json"))
        assertEquals(quick.toSet(), names(MacroQuickDrinks::class.java))
        val doseTimes = BridgeJson.decodeFromString<List<String>>(resource("macro-dose-times.json"))
        assertEquals(doseTimes.toSet(), names(MacroDoseTimes::class.java))
        val doseStates = BridgeJson.decodeFromString<List<String>>(resource("macro-dose-states.json"))
        assertEquals(doseStates.toSet(), names(MacroDoseStates::class.java))
        val clocks = BridgeJson.decodeFromString<List<String>>(resource("macro-meal-clocks.json"))
        assertEquals(clocks.toSet(), names(MacroMealClocks::class.java))
        val fastPhases = BridgeJson.decodeFromString<List<String>>(resource("macro-fast-phases.json"))
        assertEquals(fastPhases.toSet(), names(MacroFastPhases::class.java))
        val fastEdits = BridgeJson.decodeFromString<List<String>>(resource("macro-fast-edits.json"))
        assertEquals(fastEdits.toSet(), names(MacroFastEdits::class.java))
        val fastChanges = BridgeJson.decodeFromString<List<String>>(resource("macro-fast-changes.json"))
        assertEquals(fastChanges.toSet(), names(MacroFastChanges::class.java))
        val gaps = BridgeJson.decodeFromString<List<String>>(resource("macro-gap-bands.json"))
        assertEquals(gaps.toSet(), names(MacroGapBands::class.java))
        val lineNotes = BridgeJson.decodeFromString<List<String>>(resource("macro-line-notes.json"))
        assertEquals(lineNotes.toSet(), names(MacroLineNotes::class.java))
        val doseDays = BridgeJson.decodeFromString<List<String>>(resource("macro-dose-days.json"))
        assertEquals(doseDays.toSet(), names(MacroDoseDaysKinds::class.java))
        val stackEdits = BridgeJson.decodeFromString<List<String>>(resource("macro-supplement-edits.json"))
        assertEquals(stackEdits.toSet(), names(MacroSupplementEdits::class.java))
        val tracked = BridgeJson.decodeFromString<List<String>>(resource("macro-tracking-kinds.json"))
        assertEquals(tracked.toSet(), names(MacroTrackingKinds::class.java))
        val left = BridgeJson.decodeFromString<List<String>>(resource("macro-left-kinds.json"))
        assertEquals(left.toSet(), names(MacroLeftKinds::class.java))
        val fastReadings = BridgeJson.decodeFromString<List<String>>(resource("macro-fast-reading-kinds.json"))
        assertEquals(fastReadings.toSet(), names(MacroFastReadingKinds::class.java))
        val reminders = BridgeJson.decodeFromString<List<String>>(resource("macro-reminder-kinds.json"))
        assertEquals(reminders.toSet(), names(MacroReminderKinds::class.java))
        val meanings = BridgeJson.decodeFromString<List<String>>(resource("macro-barcode-meanings.json"))
        assertEquals(meanings.toSet(), names(MacroBarcodeMeanings::class.java))
        val packages = BridgeJson.decodeFromString<List<String>>(resource("macro-package-kinds.json"))
        assertEquals(packages.toSet(), names(MacroPackageKinds::class.java))
        val catalogs = BridgeJson.decodeFromString<List<String>>(resource("macro-catalog-names.json"))
        assertEquals(catalogs.toSet(), names(MacroCatalogNames::class.java))
        val hints = BridgeJson.decodeFromString<List<String>>(resource("macro-scan-hints.json"))
        assertEquals(hints.toSet(), names(MacroScanHints::class.java))
        val symbologies = BridgeJson.decodeFromString<List<String>>(resource("macro-symbologies.json"))
        assertEquals(symbologies.toSet(), names(MacroSymbologies::class.java))
        val labelValues = BridgeJson.decodeFromString<List<String>>(resource("macro-label-values.json"))
        assertEquals(labelValues.toSet(), names(MacroLabelValues::class.java))
        val labelNotes = BridgeJson.decodeFromString<List<String>>(resource("macro-label-notes.json"))
        assertEquals(labelNotes.toSet(), names(MacroLabelNoteKinds::class.java))
        val savedFoods = BridgeJson.decodeFromString<List<String>>(resource("macro-food-saved-kinds.json"))
        assertEquals(savedFoods.toSet(), names(MacroFoodSavedKinds::class.java))
        val foodFields = BridgeJson.decodeFromString<List<String>>(resource("macro-food-fields.json"))
        assertEquals(foodFields.toSet(), names(MacroFoodFields::class.java))
        val settings = BridgeJson.decodeFromString<List<String>>(resource("macro-setting-names.json"))
        assertEquals(settings.toSet(), names(MacroSettingNames::class.java))
        val edits = BridgeJson.decodeFromString<List<String>>(resource("macro-targets-edits.json"))
        assertEquals(edits.toSet(), names(MacroTargetsEdits::class.java))
        val fields = BridgeJson.decodeFromString<List<String>>(resource("macro-targets-fields.json"))
        assertEquals(fields.toSet(), names(MacroTargetFields::class.java))
        val sources = BridgeJson.decodeFromString<List<String>>(resource("macro-targets-sources.json"))
        assertEquals(sources.toSet(), names(MacroTargetSources::class.java))
        val lengths = BridgeJson.decodeFromString<List<String>>(resource("macro-length-units.json"))
        assertEquals(lengths.toSet(), names(MacroLengths::class.java))
        val choices = BridgeJson.decodeFromString<List<String>>(resource("macro-life-choices.json"))
        assertEquals(choices.toSet(), names(MacroLifeChoices::class.java))
        val lives = BridgeJson.decodeFromString<List<String>>(resource("macro-life-kinds.json"))
        assertEquals(lives.toSet(), names(MacroLifeKinds::class.java))
        val saves = BridgeJson.decodeFromString<List<String>>(resource("macro-life-saves.json"))
        assertEquals(saves.toSet(), names(MacroLifeSaves::class.java))
        val dates = BridgeJson.decodeFromString<List<String>>(resource("macro-life-dates.json"))
        assertEquals(dates.toSet(), names(MacroLifeDates::class.java))
    }

    /** The values of an object's string constants. */
    private fun names(constants: Class<*>): Set<String> =
        constants.fields
            .filter { it.type == String::class.java }
            .map { it.get(null) as String }
            .toSet()

    @Test
    fun planMatches() {
        assertMatches("macro-plan-assessment.json", PlanFixtures.ASSESSMENT)
        assertMatches("macro-plan-ready.json", PlanFixtures.READY)
        assertMatches("macro-plan-running.json", PlanFixtures.RUNNING)
        assertMatches("macro-plan-own.json", PlanFixtures.OWN)
        assertMatches("macro-plan-finished.json", PlanFixtures.FINISHED)
    }

    @Test
    fun replanAndTheListOfPhasesMatch() {
        assertMatches("macro-replan-request.json", PlanFixtures.REPLAN_HELD)
        assertMatches("macro-replan.json", PlanFixtures.REPLAN)
        assertMatches("macro-chooser-request.json", PlanFixtures.CHOOSER_REQUEST)
        assertMatches("macro-chooser.json", PlanFixtures.CHOOSER)
        assertMatches("macro-chooser-trip.json", PlanFixtures.CHOOSER_TRIP)
    }

    @Test
    fun startMatches() {
        assertMatches("macro-plan-start.json", PlanFixtures.START_MINI_CUT)
        assertMatches("macro-plan-result.json", PlanFixtures.STARTED)
        assertEquals("""{"action":"a","offer":"b"}""", BridgeJson.encodeToString(MacroPlanStart("a", "b", null)))
    }

    @Test
    fun changesAndAnswersMatch() {
        assertMatches("macro-plan-change.json", PlanFixtures.KEEP_PLAN)
        assertMatches("macro-week-answer.json", PlanFixtures.HUNGRY)
        val back = BridgeJson.encodeToString(MacroWeekAnswer("a", "b", "hunger", null))
        assertEquals("""{"action":"a","checkIn":"b","question":"hunger"}""", back)
    }

    @Test
    fun theCheckInsMatch() = assertMatches("macro-check-ins.json", PlanFixtures.CHECK_INS)

    @Test
    fun progressMatches() {
        assertMatches("macro-progress-request.json", MacroProgressRequest(MacroRange.HALF.days))
        assertMatches("macro-progress.json", ProgressFixtures.CUT)
        assertMatches("macro-progress-assessment.json", ProgressFixtures.ASSESSMENT)
        assertMatches("macro-progress-first-day.json", ProgressFixtures.FIRST_DAY)
        assertMatches("macro-progress-own.json", ProgressFixtures.OWN)
    }

    @Test
    fun yourShapeMatches() {
        assertMatches("macro-shape.json", ProgressFixtures.SHAPE)
        assertMatches("macro-shape-first-day.json", ProgressFixtures.SHAPE_FIRST_DAY)
        assertMatches("macro-shape-whole.json", ProgressFixtures.SHAPE_WHOLE)
    }

    @Test
    fun theSourcesMatch() = assertMatches("macro-sources.json", ProgressFixtures.SOURCES)

    @Test
    fun theSettingsMatch() {
        assertMatches("macro-settings-screen.json", SettingsFixtures.CHANGED)
        assertMatches("macro-setting-change.json", SettingsFixtures.CHANGE)
    }

    @Test
    fun theFoodDataMatches() {
        assertMatches("macro-food-data.json", SettingsFixtures.FOOD_DATA)
        assertMatches("macro-food-data-none.json", MacroFoodData(emptyList(), packagedFoods = false, labels = null))
    }

    @Test
    fun theBackupsMatch() {
        assertMatches("macro-backup-made.json", DataFixtures.MADE)
        assertMatches("macro-restore-answer.json", DataFixtures.RESTORED)
        assertMatches("macro-restore-refused.json", DataFixtures.REFUSED)
        assertMatches("macro-restore-unread.json", DataFixtures.UNREAD)
        assertMatches("macro-csv-made.json", DataFixtures.CSV)
    }

    @Test
    fun nutrientsMatch() = assertMatches("macro-nutrients.json", NutrientFixtures.ALL)

    @Test
    fun theWeeksFoodMatches() {
        val away = NutrientFixtures.AWAY
        assertMatches("macro-week-food-request.json", MacroWeekFoodRequest(away, search = true))
        assertMatches("macro-week-food.json", NutrientFixtures.LOW)
        assertMatches("macro-week-food-finding.json", NutrientFixtures.FINDING)
        assertMatches("macro-week-food-swap.json", NutrientFixtures.SWAP)
        assertMatches(
            "macro-fix-request.json",
            MacroFixRequest("0C1F6A92-7B1E-4E0B-8E57-3D3B1C6E9A21", NutrientFixtures.SEEDS.id),
        )
        assertMatches("macro-put-away-request.json", MacroPutAwayRequest("magnesium", away))
        assertMatches("macro-put-away.json", MacroPutAwayList(away + MacroPutAway("magnesium", 1_797_512_400_000)))
    }

    @Test
    fun trackersMatch() {
        assertMatches("macro-trackers.json", TrackerFixtures.EVERY_FIELD)
        assertMatches("macro-trackers-past.json", TrackerFixtures.YESTERDAY)
    }

    @Test
    fun aFastsPageMatches() {
        assertMatches("macro-fast-new.json", FastFixtures.NEW)
        assertMatches("macro-fast-long.json", FastFixtures.LONG)
        assertMatches("macro-fast-running.json", FastFixtures.RUNNING)
    }

    @Test
    fun theTapsOnAFastMatch() = assertMatches("macro-fast-requests.json", FastFixtures.REQUESTS)

    @Test
    fun theStackMatches() {
        assertMatches("macro-supplements.json", StackFixtures.THREE)
        assertMatches("macro-supplement-editor.json", StackFixtures.EDITOR)
        assertMatches("macro-supplement-editor-gone.json", MacroSupplementEditorScreen(editor = null))
        assertMatches("macro-supplement-requests.json", StackFixtures.REQUESTS)
        assertMatches("macro-supplement-labels.json", StackFixtures.LABELS)
    }

    @Test
    fun whatsTrackedMatches() {
        assertMatches("macro-caffeine.json", StackFixtures.CUT_BACK_TO_START)
        assertMatches("macro-caffeine-running.json", StackFixtures.CUT_BACK_RUNS)
        assertMatches("macro-tracking.json", StackFixtures.TRACKED)
        assertMatches("macro-tracking-off.json", StackFixtures.UNTRACKED)
        assertMatches("macro-tracking-requests.json", StackFixtures.CHANGES)
    }

    @Test
    fun whatsOutsideTheWindowMatches() {
        assertMatches("macro-outside.json", OutsideFixtures.MORNING)
        assertMatches("macro-outside-empty.json", OutsideFixtures.EMPTY)
        assertMatches("macro-fast-reading-last.json", OutsideFixtures.LAST_READING)
        assertMatches("macro-reminder-settings.json", OutsideFixtures.SETTINGS)
        assertMatches("macro-reminder-requests.json", OutsideFixtures.CHANGES)
    }

    @Test
    fun theCatalogsAndWhatABarcodeIsMatch() {
        assertMatches("macro-catalogs.json", ScanFixtures.CATALOGS)
        assertMatches("macro-barcode.json", ScanFixtures.BARCODES)
    }

    @Test
    fun aScanAndALabelMatch() {
        assertMatches("macro-scan.json", ScanFixtures.SCANS)
        assertMatches("macro-label.json", ScanFixtures.LABELS)
    }

    @Test
    fun theTapsOnTrackersMatch() {
        assertMatches("macro-trackers-request.json", MacroTrackersRequest("2026-12-13"))
        assertMatches("macro-dose-mark.json", TrackerFixtures.TAKE_ALL)
        assertMatches(
            "macro-extra-request.json",
            MacroExtraRequest(TrackerFixtures.ACTION, "2026-12-14", TrackerFixtures.id(1)),
        )
        val delete = MacroDosesRequest(TrackerFixtures.ACTION, listOf(TrackerFixtures.id(3)))
        assertMatches("macro-doses-request.json", delete)
        assertMatches("macro-water-request.json", MacroWaterRequest(TrackerFixtures.ACTION, "2026-12-14", 236.6))
        assertMatches(
            "macro-drink-request.json",
            MacroDrinkRequest(TrackerFixtures.ACTION, "2026-12-14", "coffee", "cold brew"),
        )
    }

    /** Every name Swift can send in Progress's and Your shape's, by the constants words are picked by. */
    @Test
    fun progressNamesMatch() =
        assertMatches(
            "macro-progress-names.json",
            mapOf(
                "apps" to listOf(MacroStatApps.MACRO, MacroStatApps.LIFT),
                "began" to listOf(MacroBegan.TODAY, MacroBegan.YESTERDAY, MacroBegan.WEEKDAY, MacroBegan.DATE),
                "periods" to listOf(MacroPeriods.THIS_MONTH, MacroPeriods.SINCE),
                "places" to
                    listOf(MacroProgressPlaces.PHASE, MacroProgressPlaces.ASSESSMENT, MacroProgressPlaces.TREND),
                "ranges" to MacroRange.entries.map { it.days.toString() },
                "sentences" to
                    listOf(
                        MacroPaceSentences.OWN_HOLDING_SO_FAR,
                        MacroPaceSentences.OWN_HOLDING,
                        MacroPaceSentences.OWN_DRIFTING,
                        MacroPaceSentences.OWN_SO_FAR,
                        MacroPaceSentences.OWN_ON_PACE,
                        MacroPaceSentences.OWN_FASTER,
                        MacroPaceSentences.OWN_SLOWER,
                        MacroPaceSentences.OWN_OFF_COURSE,
                        MacroPaceSentences.SWINGS,
                        MacroPaceSentences.HOLDING,
                        MacroPaceSentences.DRIFTING,
                        MacroPaceSentences.ON_PACE,
                        MacroPaceSentences.FASTER,
                        MacroPaceSentences.SLOWER,
                        MacroPaceSentences.OFF_COURSE,
                    ),
                "stats" to ProgressFixtures.SHAPE.axes.map { it.stat },
                "timing" to
                    listOf(
                        MacroTimingAdvices.GRAZING,
                        MacroTimingAdvices.PROTEIN_MEALS,
                        MacroTimingAdvices.SHORT_OVERNIGHT,
                        MacroTimingAdvices.LATE_LAST_MEAL,
                    ),
                "standings" to
                    listOf(
                        MacroStandings.LOW,
                        MacroStandings.OVER_LIMIT,
                        MacroStandings.OVER,
                        MacroStandings.FINE,
                        MacroStandings.UNKNOWN,
                    ),
                "nutrients" to
                    listOf(
                        MacroNutrientStatuses.LOW,
                        MacroNutrientStatuses.HIGH,
                        MacroNutrientStatuses.OK,
                        MacroNutrientStatuses.UNKNOWN,
                    ),
                "qualities" to
                    listOf(
                        MacroQualityStatuses.GOOD,
                        MacroQualityStatuses.FAIR,
                        MacroQualityStatuses.OFF,
                        MacroQualityStatuses.UNKNOWN,
                    ),
                "groups" to
                    listOf(
                        MacroFoodGroups.WHOLE,
                        MacroFoodGroups.CULINARY,
                        MacroFoodGroups.PROCESSED,
                        MacroFoodGroups.ULTRA_PROCESSED,
                    ),
                "fixes" to
                    listOf(MacroWeekFixes.LOW, MacroWeekFixes.HIGH, MacroWeekFixes.ULTRA, MacroWeekFixes.FERMENTED),
            ),
        )

    /** Every name Swift can send in Plan's answers, by the constants words and colours are picked by. */
    @Test
    fun plansNamesMatch() =
        assertMatches(
            "macro-plan-names.json",
            mapOf(
                "bases" to listOf(MacroBases.FORMULA, MacroBases.BLENDED, MacroBases.DATA),
                "changes" to
                    listOf(
                        MacroPlanChanges.KEEP_PLAN,
                        MacroPlanChanges.GOT_IT,
                        MacroPlanChanges.KEEP_CUTTING,
                        MacroPlanChanges.NOT_NOW,
                        MacroPlanChanges.CHANGE_GOAL,
                    ),
                "energies" to listOf(MacroEnergies.DEFICIT, MacroEnergies.MAINTENANCE, MacroEnergies.SURPLUS),
                "nextCheckIns" to listOf(MacroNextCheckIns.TODAY, MacroNextCheckIns.WEEK, MacroNextCheckIns.LATER),
                "offers" to
                    listOf(
                        MacroOffers.RECOMMENDED,
                        MacroOffers.EARLY,
                        MacroOffers.FINISHED,
                        MacroOffers.CHECK,
                        MacroOffers.REPLAN,
                    ),
                "ownSources" to listOf(MacroOwnSources.PLAN, MacroOwnSources.MAINTENANCE),
                "places" to listOf(MacroPlanPlaces.PHASE, MacroPlanPlaces.ASSESSMENT, MacroPlanPlaces.PLAN),
                "results" to
                    listOf(
                        MacroPlanResults.SAVED,
                        MacroPlanResults.NOTHING,
                        MacroPlanResults.CHANGED,
                        MacroPlanResults.NOT_SAVED,
                    ),
                "sureness" to listOf(MacroSureness.GOOD, MacroSureness.FAIR, MacroSureness.WIDE),
                "trends" to listOf(MacroTrends.NONE, MacroTrends.CHANGE, MacroTrends.AIMS),
                "verdicts" to
                    listOf(
                        MacroVerdicts.ON_PACE,
                        MacroVerdicts.FASTER,
                        MacroVerdicts.SLOWER,
                        MacroVerdicts.OFF_COURSE,
                    ),
            ),
        )

    @Test
    fun theRequestMatches() =
        assertMatches(
            "macro-onboarding-request.json",
            MacroOnboardingRequest("weight", 1, OnboardingFixtures.ANSWERS, "nb-NO"),
        )

    @Test
    fun theScreenMatches() = assertMatches("macro-onboarding-screen.json", OnboardingFixtures.screen("about"))

    @Test
    fun theStartingPointMatches() =
        assertMatches(
            "macro-onboarding-start.json",
            OnboardingFixtures.screen("start", finishes = true, start = OnboardingFixtures.START),
        )

    @Test
    fun theDebugSeedMatches() =
        assertMatches(
            "macro-debug-seed.json",
            MacroDebugSeed(
                sample = true,
                plan = true,
                today = false,
                ownTargets = false,
                imperial = true,
                processed = false,
                emptyYesterday = false,
                noMeals = true,
                upcoming = true,
                ownFoods = true,
                checkIn = false,
                managedCut = false,
                cutDecision = false,
                finishLine = false,
                goalsChanged = false,
                planCheck = false,
                trip = false,
                phase = "leanBulk",
                supplements = true,
                overLimit = false,
                mealTiming = true,
                fast = false,
                reminders = true,
                remindersAt = 2,
                longHistoryYears = 5,
            ),
        )

    @Test
    fun todayMatches() = assertMatches("macro-today-screen.json", TodayFixtures.PLANNED)

    @Test
    fun todaysFirstDayMatches() = assertMatches("macro-today-first-day.json", TodayFixtures.FIRST_DAY)

    /** Every place and line Swift can send, by the names [MacroTodayText] knows them by. */
    @Test
    fun everyPlaceAndLineMatches() {
        fun place(
            kind: String,
            label: String? = null,
            number: Int? = null,
            of: Int? = null,
        ) = MacroTodayPlace(kind, label, number, of)
        assertMatches(
            "macro-today-places.json",
            listOf(
                place(MacroTodayPlaces.NONE),
                place(MacroTodayPlaces.OWN_TARGETS),
                place(MacroTodayPlaces.ASSESSMENT, number = 3, of = 21),
                place(MacroTodayPlaces.ASSESSING),
                place(MacroTodayPlaces.PHASE, label = "Cut", number = 1, of = 4),
                place(MacroTodayPlaces.MINI_CUT_MAINTENANCE),
                place(MacroTodayPlaces.DIET_BREAK),
                place(MacroTodayPlaces.DELOAD_WEEK),
                place(MacroTodayPlaces.CRUNCH),
                place(MacroTodayPlaces.ILL),
                place(MacroTodayPlaces.VACATION),
            ),
        )
        assertMatches(
            "macro-week-lines.json",
            listOf(
                MacroWeekLine(MacroWeekLines.NONE, null),
                MacroWeekLine(MacroWeekLines.ONE, 2200),
                MacroWeekLine(MacroWeekLines.EACH_DAY, null),
            ),
        )
    }

    @Test
    fun kotlinHasNoFieldTheFilesLack() {
        val seen = mutableMapOf<String, MutableSet<String>>()
        val fields = mutableMapOf<String, Set<String>>()
        for ((file, type) in GOLDENS) {
            collect(serializer(type).descriptor, BridgeJson.parseToJsonElement(resource(file)), seen, fields)
        }
        for ((type, keys) in seen) assertEquals(fields.getValue(type), keys, "$type's fields")
        // And every type the roots reach is in some golden, so none goes unchecked.
        assertEquals(emptySet(), classes().map { it.name() }.toSet() - seen.keys, "Types in no golden")
    }

    @Test
    fun noDtoHasADefaultValue() {
        // Nullable without a default isn't optional in the descriptor, so any optional element is a default added.
        val optional =
            classes().flatMap { type ->
                (0 until type.elementsCount)
                    .filter(type::isElementOptional)
                    .map { "${type.name()}.${type.getElementName(it)}" }
            }
        assertEquals(emptyList(), optional, "Contract DTOs have no default values")
        // So a key that's missing and isn't nullable is refused rather than filled in.
        val withoutToday = resource("macro-app-status.json").replace(Regex(",\\s*\"today\" : \"[^\"]*\""), "")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<MacroAppStatus>(withoutToday) }
    }

    @Test
    fun anUnknownKeyFailsToDecode() {
        val extra = resource("macro-app-status.json").replaceFirst("{", "{\n  \"extra\" : 1,")
        assertFailsWith<SerializationException> { BridgeJson.decodeFromString<MacroAppStatus>(extra) }
    }

    private fun SerialDescriptor.name() = serialName.removeSuffix("?")

    /** Every class the goldens' types reach, themselves among them. */
    private fun classes(): List<SerialDescriptor> {
        val found = linkedMapOf<String, SerialDescriptor>()

        fun walk(descriptor: SerialDescriptor) {
            if (descriptor.kind == StructureKind.CLASS && found.put(descriptor.name(), descriptor) != null) return
            for (index in 0 until descriptor.elementsCount) walk(descriptor.getElementDescriptor(index))
        }
        for ((_, type) in GOLDENS) walk(serializer(type).descriptor)
        return found.values.toList()
    }

    /** The keys each class has in [json], over every object of it, and the fields Kotlin has for it. */
    private fun collect(
        descriptor: SerialDescriptor,
        json: JsonElement,
        seen: MutableMap<String, MutableSet<String>>,
        fields: MutableMap<String, Set<String>>,
    ) {
        when (descriptor.kind) {
            StructureKind.CLASS -> {
                if (json !is JsonObject) return
                seen.getOrPut(descriptor.name()) { mutableSetOf() } += json.keys
                fields[descriptor.name()] = descriptor.elementNames.toSet()
                for (index in 0 until descriptor.elementsCount) {
                    val value = json[descriptor.getElementName(index)] ?: continue
                    collect(descriptor.getElementDescriptor(index), value, seen, fields)
                }
            }

            StructureKind.LIST -> {
                if (json is JsonArray) json.forEach { collect(descriptor.getElementDescriptor(0), it, seen, fields) }
            }

            else -> {}
        }
    }

    internal companion object {
        private fun resource(name: String): String =
            requireNotNull(MacroContractTest::class.java.classLoader?.getResource(name)) {
                "$name isn't among the test resources (Android/bridge/Contract)"
            }.readText()

        /** Every kind of receipt Swift can send. */
        val RECEIPT_KINDS: List<String> = BridgeJson.decodeFromString(resource("macro-receipt-kinds.json"))

        /** Those of them that no call sends yet. */
        val UNSENT_KINDS: Set<String> = BridgeJson.decodeFromString(resource("macro-receipt-kinds-unsent.json"))

        private val GOLDENS: List<Pair<String, KType>> =
            listOf(
                "macro-app-status.json" to typeOf<MacroAppStatus>(),
                "macro-onboarding-request.json" to typeOf<MacroOnboardingRequest>(),
                "macro-onboarding-screen.json" to typeOf<MacroOnboardingScreen>(),
                "macro-onboarding-start.json" to typeOf<MacroOnboardingScreen>(),
                "macro-debug-seed.json" to typeOf<MacroDebugSeed>(),
                "macro-log-request.json" to typeOf<MacroLogRequest>(),
                "macro-again-request.json" to typeOf<MacroAgainRequest>(),
                "macro-foods-request.json" to typeOf<MacroFoodsRequest>(),
                "macro-log-day.json" to typeOf<MacroLogDay>(),
                "macro-log-day-past.json" to typeOf<MacroLogDay>(),
                "macro-receipt.json" to typeOf<MacroReceipt>(),
                "macro-receipt-deleted.json" to typeOf<MacroReceipt>(),
                "macro-receipt-water.json" to typeOf<MacroReceipt>(),
                "macro-receipt-fast.json" to typeOf<MacroReceipt>(),
                "macro-plan-assessment.json" to typeOf<MacroPlanScreen>(),
                "macro-plan-ready.json" to typeOf<MacroPlanScreen>(),
                "macro-plan-running.json" to typeOf<MacroPlanScreen>(),
                "macro-plan-own.json" to typeOf<MacroPlanScreen>(),
                "macro-plan-finished.json" to typeOf<MacroPlanScreen>(),
                "macro-plan-start.json" to typeOf<MacroPlanStart>(),
                "macro-plan-result.json" to typeOf<MacroPlanResult>(),
                "macro-plan-change.json" to typeOf<MacroPlanChange>(),
                "macro-week-answer.json" to typeOf<MacroWeekAnswer>(),
                "macro-check-ins.json" to typeOf<MacroCheckInsScreen>(),
                "macro-replan-request.json" to typeOf<MacroReplanRequest>(),
                "macro-replan.json" to typeOf<MacroReplanScreen>(),
                "macro-chooser-request.json" to typeOf<MacroChooserRequest>(),
                "macro-chooser.json" to typeOf<MacroChooserScreen>(),
                "macro-chooser-trip.json" to typeOf<MacroChooserScreen>(),
                "macro-today-screen.json" to typeOf<MacroTodayScreen>(),
                "macro-today-first-day.json" to typeOf<MacroTodayScreen>(),
                "macro-today-places.json" to typeOf<List<MacroTodayPlace>>(),
                "macro-week-lines.json" to typeOf<List<MacroWeekLine>>(),
                "macro-composer-request.json" to typeOf<MacroComposerRequest>(),
                "macro-composer.json" to typeOf<MacroComposerScreen>(),
                "macro-composer-empty.json" to typeOf<MacroComposerScreen>(),
                "macro-composer-log.json" to typeOf<MacroComposerLog>(),
                "macro-composer-logged.json" to typeOf<MacroComposerLogged>(),
                "macro-amount-request.json" to typeOf<MacroAmountRequest>(),
                "macro-amount-screen.json" to typeOf<MacroAmountScreen>(),
                "macro-amount-screen-times.json" to typeOf<MacroAmountScreen>(),
                "macro-amount-save.json" to typeOf<MacroAmountSave>(),
                "macro-food-editor-request.json" to typeOf<MacroFoodEditorRequest>(),
                "macro-food-editor.json" to typeOf<MacroFoodEditorScreen>(),
                "macro-food-editor-own.json" to typeOf<MacroFoodEditorScreen>(),
                "macro-food-editor-gone.json" to typeOf<MacroFoodEditorScreen>(),
                "macro-food-save.json" to typeOf<MacroFoodSave>(),
                "macro-food-saved.json" to typeOf<MacroFoodSaved>(),
                "macro-food-saved-late.json" to typeOf<MacroFoodSaved>(),
                "macro-favorite-change.json" to typeOf<MacroFavoriteChange>(),
                "macro-favorite.json" to typeOf<MacroFavorite>(),
                "macro-quick-add.json" to typeOf<MacroQuickAdd>(),
                "macro-quick-add-screen.json" to typeOf<MacroQuickAddScreen>(),
                "macro-quick-add-save.json" to typeOf<MacroQuickAddSave>(),
                "macro-logger-request.json" to typeOf<MacroLoggerRequest>(),
                "macro-logger.json" to typeOf<MacroLoggerScreen>(),
                "macro-logger-suggested.json" to typeOf<MacroLoggerScreen>(),
                "macro-logger-add.json" to typeOf<MacroLoggerAdd>(),
                "macro-picked-time.json" to typeOf<MacroPickedTime>(),
                "macro-logger-time.json" to typeOf<MacroLoggerTime>(),
                "macro-place-request.json" to typeOf<MacroPlaceRequest>(),
                "macro-meal-request.json" to typeOf<MacroMealRequest>(),
                "macro-meal-saved.json" to typeOf<MacroMealScreen>(),
                "macro-meal-so-far.json" to typeOf<MacroMealScreen>(),
                "macro-meal-save.json" to typeOf<MacroMealSave>(),
                "macro-meal-change.json" to typeOf<MacroMealChange>(),
                "macro-today-more-request.json" to typeOf<MacroTodayMoreRequest>(),
                "macro-today-more.json" to typeOf<MacroTodayMore>(),
                "macro-today-more-over-limit.json" to typeOf<MacroTodayMore>(),
                "macro-fits-request.json" to typeOf<MacroFitsRequest>(),
                "macro-day-state-request.json" to typeOf<MacroDayStateRequest>(),
                "macro-weigh-in-request.json" to typeOf<MacroWeighInRequest>(),
                "macro-weigh-in-screen.json" to typeOf<MacroWeighInScreen>(),
                "macro-weigh-in-save.json" to typeOf<MacroWeighInSave>(),
                "macro-targets-request.json" to typeOf<MacroTargetsRequest>(),
                "macro-targets.json" to typeOf<MacroTargetsScreen>(),
                "macro-targets-refused.json" to typeOf<MacroTargetsScreen>(),
                "macro-targets-setup.json" to typeOf<MacroTargetsScreen>(),
                "macro-targets-save.json" to typeOf<MacroTargetsSave>(),
                "macro-finish-line.json" to typeOf<MacroFinishLineScreen>(),
                "macro-finish-line-refused.json" to typeOf<MacroFinishLineScreen>(),
                "macro-finish-line-request.json" to typeOf<MacroFinishLineRequest>(),
                "macro-finish-line-save.json" to typeOf<MacroFinishLineSave>(),
                "macro-life-new.json" to typeOf<MacroLifeAnswer>(),
                "macro-life-ill.json" to typeOf<MacroLifeAnswer>(),
                "macro-life-request.json" to typeOf<MacroLifeRequest>(),
                "macro-life-save.json" to typeOf<MacroLifeSave>(),
                "macro-onboarding-finish.json" to typeOf<MacroOnboardingFinish>(),
                "macro-progress-request.json" to typeOf<MacroProgressRequest>(),
                "macro-progress.json" to typeOf<MacroProgressScreen>(),
                "macro-progress-assessment.json" to typeOf<MacroProgressScreen>(),
                "macro-progress-first-day.json" to typeOf<MacroProgressScreen>(),
                "macro-progress-own.json" to typeOf<MacroProgressScreen>(),
                "macro-shape.json" to typeOf<MacroShapeScreen>(),
                "macro-shape-first-day.json" to typeOf<MacroShapeScreen>(),
                "macro-shape-whole.json" to typeOf<MacroShapeScreen>(),
                "macro-nutrients.json" to typeOf<MacroNutrientsScreen>(),
                "macro-week-food-request.json" to typeOf<MacroWeekFoodRequest>(),
                "macro-week-food.json" to typeOf<MacroWeekFood>(),
                "macro-week-food-finding.json" to typeOf<MacroWeekFood>(),
                "macro-week-food-swap.json" to typeOf<MacroWeekFood>(),
                "macro-fix-request.json" to typeOf<MacroFixRequest>(),
                "macro-put-away-request.json" to typeOf<MacroPutAwayRequest>(),
                "macro-put-away.json" to typeOf<MacroPutAwayList>(),
                "macro-trackers-request.json" to typeOf<MacroTrackersRequest>(),
                "macro-trackers.json" to typeOf<MacroTrackers>(),
                "macro-trackers-past.json" to typeOf<MacroTrackers>(),
                "macro-dose-mark.json" to typeOf<MacroDoseMark>(),
                "macro-extra-request.json" to typeOf<MacroExtraRequest>(),
                "macro-doses-request.json" to typeOf<MacroDosesRequest>(),
                "macro-water-request.json" to typeOf<MacroWaterRequest>(),
                "macro-drink-request.json" to typeOf<MacroDrinkRequest>(),
                "macro-fast-new.json" to typeOf<MacroFastScreen>(),
                "macro-fast-long.json" to typeOf<MacroFastScreen>(),
                "macro-fast-running.json" to typeOf<MacroFastScreen>(),
                "macro-fast-requests.json" to typeOf<MacroFastRequests>(),
                "macro-supplements.json" to typeOf<MacroSupplementsScreen>(),
                "macro-supplement-editor.json" to typeOf<MacroSupplementEditorScreen>(),
                "macro-supplement-editor-gone.json" to typeOf<MacroSupplementEditorScreen>(),
                "macro-supplement-requests.json" to typeOf<MacroSupplementRequests>(),
                "macro-supplement-labels.json" to typeOf<MacroSupplementLabelContract>(),
                "macro-caffeine.json" to typeOf<MacroCaffeineScreen>(),
                "macro-caffeine-running.json" to typeOf<MacroCaffeineScreen>(),
                "macro-tracking.json" to typeOf<MacroTracking>(),
                "macro-tracking-off.json" to typeOf<MacroTracking>(),
                "macro-tracking-requests.json" to typeOf<MacroTrackingRequests>(),
                "macro-outside.json" to typeOf<MacroOutside>(),
                "macro-outside-empty.json" to typeOf<MacroOutside>(),
                "macro-fast-reading-last.json" to typeOf<MacroFastReading>(),
                "macro-reminder-settings.json" to typeOf<MacroReminderSettings>(),
                "macro-reminder-requests.json" to typeOf<MacroReminderRequests>(),
                "macro-catalogs.json" to typeOf<MacroCatalogsContract>(),
                "macro-barcode.json" to typeOf<MacroBarcodeContract>(),
                "macro-scan.json" to typeOf<MacroScanContract>(),
                "macro-label.json" to typeOf<MacroLabelContract>(),
                "macro-sources.json" to typeOf<SourcesView>(),
                "macro-settings-screen.json" to typeOf<MacroSettingsScreen>(),
                "macro-setting-change.json" to typeOf<MacroSettingChange>(),
                "macro-food-data.json" to typeOf<MacroFoodData>(),
                "macro-food-data-none.json" to typeOf<MacroFoodData>(),
            )
    }
}
