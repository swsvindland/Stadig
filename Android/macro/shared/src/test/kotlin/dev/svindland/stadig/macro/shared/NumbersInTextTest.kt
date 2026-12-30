package dev.svindland.stadig.macro.shared

import dev.svindland.stadig.design.textLocale
import dev.svindland.stadig.swift.BridgeProblem
import java.lang.reflect.Modifier
import java.text.NumberFormat
import java.util.Locale
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * Every sentence with a number in it, on a phone set to Arabic, whose own digits are others. The text is English and so are its
 * digits, or one sentence would have both: "١٬٦٠١ kcal · 102 g protein left". The marks between them stay the phone's.
 */
class NumbersInTextTest {
    private var phone = Locale.forLanguageTag("ar-EG")
    private val own = Locale.getDefault()

    @BeforeTest
    fun anArabicPhone() = Locale.setDefault(phone)

    @AfterTest
    fun backAgain() = Locale.setDefault(own)

    private val strings by lazy { XmlStrings(textLocale("en", phone)) }

    /** What the pages give for numbers, `numberLocale()`, which only a page can ask: the phone's, in English's digits. */
    private val locale by lazy {
        Locale
            .Builder()
            .setLocale(phone)
            .setUnicodeLocaleKeyword("nu", "latn")
            .build()
    }

    private val summary =
        MacroDaySummary(1601, MacroReadings.LEFT, protein = 1102, proteinOver = false, planned = 1624, fraction = null)
    private val usual = LogFixtures.YESTERDAY.items.flatMap { it.usual }[0]
    private val meal = LogFixtures.TODAY.items.firstNotNullOf { it.meal }
    private val food = meal.foods[0]
    private val chips = LogFixtures.TODAY.items.flatMap { it.chips }
    private val hero = TodayFixtures.PLANNED.hero
    private val week = TodayFixtures.PLANNED.week
    private val deleted = LogFixtures.DELETED.copy(name = null, foods = 1102)
    private val drunk =
        MacroTrackerNews(
            volume = MacroQuantity(1500.5, "ml"),
            doses = 12,
            time = "morning",
            serving = MacroServing(1002.5, "tsp"),
            from = MacroMoment(1_797_210_300_000, onToday = false),
            goal = MacroGoal(36, days = null),
            lasted = MacroDuration(days = 2, hours = 14, minutes = 20),
        )
    private val ended = MacroFastChange(MacroFastChanges.ENDED, drunk.lasted)
    private val moments = ReceiptMoments(day = { it.day }, time = { "9:00" }, moment = { "Mon 9:00" })

    /** By the function that says them, what each says of numbers this phone would write its own way: said once the phone is Arabic. */
    private val said: Map<String, List<Any?>> by lazy {
        mapOf(
            "LogText.calories" to listOf(LogText.calories(summary, strings, locale)),
            "LogText.protein" to listOf(LogText.protein(summary, strings, locale)),
            "LogText.planned" to listOf(LogText.planned(summary, strings, locale)),
            "LogText.line" to listOf(LogText.line(summary, strings, locale)),
            "LogText.logAll" to listOf(LogText.logAll(MacroCatchUpAll(emptyList(), 12, 1840), strings, locale)),
            "LogText.usualDetail" to listOf(LogText.usualDetail(usual, "yesterday", strings, locale)),
            "LogText.chip" to chips.take(2).map { LogText.chip(it, "yesterday", strings, locale) },
            "LogText.spokenChip" to chips.take(2).map { LogText.spokenChip(it, "yesterday", strings, locale) },
            "LogText.spokenMeal" to listOf(LogText.spokenMeal(meal, "8:00 AM", strings, locale)),
            "LogText.grams" to listOf(LogText.grams(MacroKinds.CARBS, 1040, strings, locale)),
            "LogText.spokenRow" to listOf(LogText.spokenRow(food, strings, locale)),
            "LogText.spokenMealFood" to listOf(LogText.spokenMealFood(food, strings, locale)),
            "LogText.lead" to listOf(LogText.lead(food, strings, locale)),
            "LogText.foodCalories" to listOf(LogText.foodCalories(food, strings, locale)),
            "LogText.spokenCalories" to listOf(LogText.spokenCalories(food, strings, locale)),
            "ReceiptText.line" to
                listOf(
                    deleted,
                    deleted.copy(kind = MacroReceipts.LOGGED, unsaved = 1102),
                    deleted.copy(kind = MacroReceipts.LOGGED_AGAIN),
                    deleted.copy(kind = MacroReceipts.LOGGED_MEAL, name = "Lunch", of = 1103),
                    deleted.copy(kind = MacroReceipts.LOGGED_MEALS, meals = 12, caffeine = 1063),
                    deleted.copy(kind = MacroReceipts.UNDONE, unsaved = 1102),
                    deleted.copy(kind = MacroReceipts.MOVED, toDays = 12),
                    deleted.copy(kind = MacroReceipts.COPIED, toDays = 12, kcal = 1410),
                    deleted.copy(kind = MacroReceipts.MEAL_SAVED, name = "Lunch"),
                    LogFixtures.WATER.copy(tracker = drunk),
                    LogFixtures.WATER.copy(kind = MacroReceipts.DOSES_TAKEN, tracker = drunk),
                    LogFixtures.WATER.copy(kind = MacroReceipts.EXTRA_TAKEN, name = "Fish oil", tracker = drunk),
                    LogFixtures.WATER.copy(kind = MacroReceipts.FAST_STARTED, tracker = drunk),
                    LogFixtures.WATER.copy(kind = MacroReceipts.FAST_ENDED, tracker = drunk),
                    LogFixtures.ENDED_A_FAST.copy(fast = ended),
                    deleted.copy(kind = MacroReceipts.MOVED, toDays = 12, fast = ended),
                ).map { ReceiptText.line(it, strings, locale, moments) },
            "ReminderText.doses" to
                listOf(
                    ReminderText.doses(
                        listOf(MacroReminderDose("a", "b", "Fish oil", MacroServing(1002.5, "tsp"))),
                        strings,
                        locale,
                    ),
                ),
            "FastText.duration" to listOf(FastText.duration(drunk.lasted!!, strings)),
            "FastText.goal" to listOf(drunk.goal!!, MacroGoal(72, days = 3)).map { FastText.goal(it, strings) },
            "ReceiptText.undoDeleting" to listOf(ReceiptText.undoDeleting(deleted, strings)),
            "ReceiptText.failed" to listOf(ReceiptText.failed(refused(), planShows = true, strings)),
            "MacroTodayText.eyebrow" to
                listOf(MacroTodayPlaces.PHASE, MacroTodayPlaces.ASSESSMENT).map {
                    MacroTodayText.eyebrow("Today", MacroTodayPlace(it, "Cut", 1, 14), strings)
                },
            "MacroTodayText.eatenAndPlanned" to listOf(MacroTodayText.eatenAndPlanned(hero, strings, locale)),
            "MacroTodayText.target" to listOf(MacroTodayText.target(2200, strings, locale)),
            "MacroTodayText.underTheRuler" to listOf(MacroTodayText.underTheRuler(hero, 2200, strings, locale)),
            "MacroTodayText.grams" to hero.macros.map { MacroTodayText.grams(it, strings) },
            "MacroTodayText.spokenGrams" to hero.macros.map { MacroTodayText.spokenGrams(it, strings) },
            "MacroTodayText.lineNote" to listOf(MacroTodayText.lineNote(week.line, strings, locale)),
            "MacroTodayText.day" to week.days.map { MacroTodayText.day(it, strings, textLocale("en", phone), locale) },
            "MacroTodayText.averageNote" to listOf(MacroTodayText.averageNote(week.average!!, strings)),
            "MacroTodayText.proteinNote" to listOf(MacroTodayText.proteinNote(1180, strings)),
            "MacroOnboardingText.daysAWeek" to listOf(MacroOnboardingText.daysAWeek(4, strings)),
            "MacroOnboardingText.heightRefused" to listOf(MacroOnboardingText.heightRefused("cm", 50, 300, strings)),
            "MacroOnboardingText.split" to
                listOf(
                    MacroOnboardingText.split(OnboardingFixtures.START, strings, locale),
                    MacroOnboardingText.split(31, 41, 28, strings, locale),
                ),
            "MacroOnboardingText.estimate" to listOf(MacroOnboardingText.estimate(21, strings).second),
            "MacroOnboardingText.percent" to listOf(MacroOnboardingText.percent(22, locale)),
            "MacroNumbers.whole" to listOf(MacroNumbers.whole(2670, locale)),
            "MacroNumbers.amount" to listOf(2150.0, 3.2, 0.45).map { MacroNumbers.amount(it, locale) },
            "MacroNumbers.marked" to
                listOf(MacroNumbers.marked("1200.5", locale), MacroNumbers.marked("1200", locale, grouped = true)),
        ) + plansWords() + todaysWords() + composersWords() + loggersWords() + mealsWords() + targetsWords() +
            lifeWords() + progressWords() + nutrientsWords()
    }

    /** Plan's, by the same rule: its days and months are in the text's language, and so are their digits. */
    private fun plansWords(): Map<String, List<Any?>> {
        val words = textLocale("en", phone)
        val days = DayPatterns("d MMM", "EEE d MMM")
        val phase = PlanFixtures.OWN.phase!!
        val maintenance = PlanFixtures.READY.maintenance!!
        val part = MacroYearPart("Cut", now = true, weeks = 12, weight = 5.0, start = "2026-12-07", near = true)
        val chip = MacroPhaseChip("Cut", weeks = 12, percent = -0.5, energy = MacroEnergies.DEFICIT)
        val own = MacroOwnLine("2026-11-13", MacroOwnSources.PLAN, kcal = 2150, protein = 165)
        val change = MacroWeight("-0.40", "kg")
        val trend = MacroTrend(MacroTrends.AIMS, change, aim = change, verdict = null, words = null)
        return mapOf(
            "DayText.dayAndMonth" to listOf(DayText.dayAndMonth("2026-12-20", days, words)),
            "DayText.weekdayAndDay" to listOf(DayText.weekdayAndDay("2026-12-20", days, words)),
            "PlanText.eyebrow" to
                listOf(
                    MacroPlanPlace(MacroPlanPlaces.PHASE, "2026-12-21", "2027-01-17", day = null, of = null),
                    MacroPlanPlace(MacroPlanPlaces.ASSESSMENT, start = null, end = null, day = 9, of = 21),
                ).map { PlanText.eyebrow(it, strings, days, words) },
            "PlanText.week" to listOf(PlanText.week(phase, strings)),
            "PlanText.rulers" to listOf(PlanText.rulers(phase, strings)),
            "PlanText.pace" to listOf(PlanText.pace(-0.5, strings, locale)),
            "PlanText.nextWeek" to
                PlanText
                    .nextWeek(MacroNextWeek("2026-12-21", 2300, 180, 230, 60), strings, words, locale)
                    .let { listOf(it.numbers, it.spoken) },
            "PlanText.own" to listOf(PlanText.own(own, strings, days, words, locale)),
            "PlanText.trend" to PlanText.trend(trend, strings, locale).let { listOf(it.change, it.rest) },
            "PlanText.starts" to listOf(part, part.copy(now = false)).map { PlanText.starts(it, strings, days, words) },
            "PlanText.day" to listOf(PlanText.day(PlanFixtures.ASSESSMENT.assessment!!, strings)),
            "PlanText.basis" to
                listOf(
                    MacroBases.DATA,
                    MacroBases.BLENDED,
                ).map { PlanText.basis(maintenance.copy(basis = it), strings, locale) },
            "PlanText.chip" to listOf(chip, chip.copy(percent = null)).map { PlanText.chip(it, strings, locale) },
            "ChooserText.dates" to
                PlanFixtures.CHOOSER_TRIP.lengths
                    .take(2)
                    .map { ChooserText.dates(it, strings, days, words) },
        )
    }

    /** The composer's: a count of foods goes by the text, and grams and calories by the phone's marks. */
    private fun composersWords(): Map<String, List<Any?>> {
        val header = ComposerFixtures.TYPED.header.copy(after = 1511, carbs = 1168)
        val food = ComposerFixtures.YOGURT.copy(kcal = 1146)
        val part = ComposerFixtures.TYPED.earlier[1].copy(kcal = 1300)
        val tile = ComposerFixtures.APPLES.copy(kcal = 1095)
        return mapOf(
            "ComposerText.now" to listOf(ComposerText.now(header, locale)),
            "ComposerText.after" to listOf(ComposerText.after(header, strings, locale)),
            "ComposerText.macros" to listOf(ComposerText.macros(header, strings, locale)),
            "ComposerText.spokenHeader" to listOf(ComposerText.spokenHeader(header, strings, locale)),
            "ComposerText.part" to listOf(ComposerText.part(part, strings, locale)),
            "ComposerText.spokenParts" to listOf(ComposerText.spokenParts(listOf(part), strings, locale)),
            "ComposerText.title" to
                listOf(ComposerText.title(ComposerFixtures.QUICK_ADD.copy(kcal = 1250), strings, locale)),
            "ComposerText.detail" to listOf(ComposerText.detail(food, hasCatalog = true, strings, locale)),
            "ComposerText.spokenMatch" to
                listOf(ComposerText.spokenMatch(food, hasCatalog = true, strings, locale)),
            "ComposerText.key" to listOf(ComposerText.key(food, 12, strings)),
            "ComposerText.spokenKey" to
                listOf(food, ComposerFixtures.UNMATCHED).map { ComposerText.spokenKey(it, 12, strings) },
            "ComposerText.tile" to listOf(ComposerText.tile(tile, strings, locale)),
            "ComposerText.spokenTile" to listOf(ComposerText.spokenTile(tile, strings, locale)),
            "ComposerText.placeholder" to
                listOf(
                    ComposerText.placeholder(
                        "2026-11-12",
                        MacroNamedDays.DATE,
                        strings,
                        DayPatterns(dayAndMonth = "d MMM", weekdayAndDay = "EEE d MMM"),
                        textLocale("en", phone),
                    ),
                ),
        )
    }

    /** The logger's, which has its times and dates written for it. */
    private fun loggersWords(): Map<String, List<Any?>> {
        val clock = LoggerClock(time = { "9:00" }, date = { "$it" }, weekday = { "Sat" })
        val screen = LoggerFixtures.TYPED
        val food = LoggerFixtures.YOGURT.copy(kcal = 1146)
        val quickAdd = food.copy(kind = MacroLoggerRows.QUICK_ADD)
        val meal = food.copy(kind = MacroLoggerRows.MEAL, foods = 12)
        val tray = screen.tray!!.copy(name = null, kcal = 1320)
        return mapOf(
            "LoggerText.eatenWhen" to listOf(LoggerText.eatenWhen(screen.time, strings, clock)),
            "LoggerText.whatTime" to listOf(LoggerText.whatTime(screen.time, strings, clock)),
            "LoggerText.ago" to listOf(30, 60).map { LoggerText.ago(it, strings, locale) },
            "LoggerText.onTheClock" to listOf(LoggerText.onTheClock(screen.time, strings, clock)),
            "LoggerText.name" to listOf(LoggerText.name(quickAdd, strings, locale)),
            "LoggerText.detail" to listOf(food, meal).map { LoggerText.detail(it, strings, locale, clock) },
            "LoggerText.spoken" to listOf(LoggerText.spoken(food, strings, locale, clock)),
            "LoggerText.spokenAdd" to listOf(quickAdd, meal).map { LoggerText.spokenAdd(it, strings, locale) },
            "LoggerText.meal" to listOf(LoggerText.meal(tray, strings, locale, clock)),
            "LoggerText.mealsCalories" to listOf(LoggerText.mealsCalories(tray, strings, locale)),
            "LoggerText.spokenMeal" to listOf(LoggerText.spokenMeal(tray, strings, locale, clock)),
        )
    }

    /** What's said of foods picked out and of saved meals: a count is written as the phone's numbers are, and a plural by its text. */
    private fun mealsWords(): Map<String, List<Any?>> {
        val clock = LoggerClock(time = { "9:00" }, date = { "$it" }, weekday = { "Sat" })
        val picked = MacroSelection((1..12).map { "$it" }.toSet())
        val soFar = checkNotNull(MealFixtures.SO_FAR.meal).copy(name = null)
        val saved = checkNotNull(MealFixtures.SAVED.meal).copy(kcal = 1280)
        val whole = saved.copy(kept = saved.foods.size, time = LoggerFixtures.SUGGESTED.time)
        return mapOf(
            "SelectionText.spokenClear" to listOf(SelectionText.spokenClear(picked, strings, locale)),
            "SelectionText.datesEyebrow" to listOf(SelectionText.datesEyebrow(picked, strings, locale)),
            "SelectionText.datesDone" to listOf(SelectionText.datesDone(12, strings)),
            "MealText.title" to listOf(MealText.title(soFar, strings, locale, clock)),
            "MealText.log" to listOf(saved, whole).map { MealText.log(it, strings, locale, clock) },
            "MealText.nameNote" to listOf(MealText.nameNote(12, strings)),
        )
    }

    /** What waits on Today, the weight and the day's mark. A weight comes as Swift wrote it. */
    private fun todaysWords(): Map<String, List<Any?>> {
        val more = WeightFixtures.MORE
        val fits = more.upNext[1].copy(kcal = 1225, leaves = 1035, onTarget = false)
        val iodine = MacroOverLimit("iodine", "Iodine", source = null, upper = MacroQuantity(1100.5, "µg"))
        val past = WeightFixtures.OVER_LIMIT.upNext[0].copy(overLimit = iodine)
        val tile = more.weight!!
        return mapOf(
            "TodayMoreText.words" to
                listOf(
                    fits,
                    more.upNext[3],
                    past,
                ).map { TodayMoreText.words(it, strings, locale, textLocale("en", phone)) },
            "TodayMoreText.last" to listOf(TodayMoreText.last(tile, strings, locale) { "yesterday" }),
            "TodayMoreText.pace" to listOf(TodayMoreText.pace(tile, strings, locale)),
            "TodayMoreText.weight" to listOf(TodayMoreText.weight(tile.weight!!, strings, locale)),
        )
    }

    /** The finish line's: a waist by the phone's mark. */
    private fun lifeWords(): Map<String, List<Any?>> {
        val line = MacroFinishLine(waist = "33.25", unit = MacroLengths.INCHES, isDefault = false, standard = "32.75")
        return mapOf(
            "LifeText.finishLine" to listOf(LifeText.finishLine(line, strings, locale)),
            "LifeText.note" to listOf(LifeText.note(line, strings, locale)),
            "LifeText.useDefault" to listOf(LifeText.useDefault(line, strings, locale)),
        )
    }

    /** Progress's and Your shape's. */
    private fun progressWords(): Map<String, List<Any?>> {
        val words = textLocale("en", phone)
        val days = DayPatterns("d MMM", "EEE d MMM")
        val cut = ProgressFixtures.CUT
        val weight = cut.weight!!
        val calories = cut.calories!!
        val discipline = cut.discipline!!
        val shape = ProgressFixtures.SHAPE
        val up = shape.rows[0].change!!
        return mapOf(
            "ProgressText.eyebrow" to
                listOf(cut, ProgressFixtures.ASSESSMENT).map { ProgressText.eyebrow(it.place, strings) },
            "ProgressText.weekly" to listOf(ProgressText.weekly(weight.weekly!!, strings, locale)),
            "PlanText.weekly" to listOf(PlanText.weekly(weight.weekly, locale)),
            "ProgressText.sentence" to
                listOf(cut, ProgressFixtures.OWN)
                    .map { ProgressText.sentence(it.weight!!.sentence!!, strings, days, words, locale) },
            "ProgressText.misreads" to listOf(1, 12).map { ProgressText.misreads(it, strings) },
            "ProgressText.range" to MacroRange.entries.map { ProgressText.range(it, strings) },
            "ProgressText.chart" to listOf(ProgressText.chart(cut, strings, locale)),
            "ProgressText.calories" to
                listOf(cut, ProgressFixtures.ASSESSMENT)
                    .map { ProgressText.calories(it.calories!!, strings, days, words) },
            "ProgressText.bars" to listOf(ProgressText.bars(calories, strings)),
            "ProgressText.maintenance" to listOf(ProgressText.maintenance(calories, strings, locale)),
            "ProgressText.target" to listOf(ProgressText.target(calories, strings, locale)),
            "ProgressText.discipline" to listOf(ProgressText.discipline(discipline, strings, locale)),
            "ProgressText.logged" to listOf(ProgressText.logged(discipline, strings)),
            "ShapeText.line" to listOf(ShapeText.line(cut.shape, strings)),
            "ShapeText.rowSpoken" to listOf(ShapeText.rowSpoken(cut.shape, strings)),
            "ShapeText.summary" to listOf(ShapeText.summary(shape, strings)),
            "ShapeText.score" to listOf(ShapeText.score(92, strings)),
            "ShapeText.lineSpoken" to listOf(ShapeText.lineSpoken(shape.rows[0], strings, words)),
            "ShapeText.change" to listOf(ShapeText.change(up, strings)),
            "ShapeText.changeSpoken" to listOf(ShapeText.changeSpoken(up, strings, words)),
            "ShapeText.month" to listOf(ShapeText.month(up.since!!, strings, words)),
        )
    }

    /** Progress's nutrients and food quality, and the week's food. */
    private fun nutrientsWords(): Map<String, List<Any?>> {
        val row =
            NutrientFixtures.PAST_LIMIT.copy(
                amount = MacroQuantity(2150.5, "mg"),
                target = MacroQuantity(1300.0, "mg"),
                listed = 72,
            )
        val quality = NutrientFixtures.QUALITY
        val numbers = NutrientFixtures.LOW.numbers!!
        val seeds = NutrientFixtures.SEEDS.copy(portion = MacroPortion("1.5", "oz"), adds = MacroQuantity(1560.0, "mg"))
        val low = NutrientFixtures.LOW.copy(fix = NutrientFixtures.LOW.fix!!.copy(food = seeds))
        return mapOf(
            "NutrientText.share" to
                listOf(
                    NutrientText.share(
                        MacroPortionNutrient("b12", "B12", MacroQuantity(60.0, "µg"), 2500),
                        strings,
                        locale,
                    ),
                ),
            "NutrientText.quantity" to listOf(NutrientText.quantity(MacroQuantity(2150.5, "mg"), strings, locale)),
            "NutrientText.amount" to listOf(NutrientText.amount(row, strings, locale)),
            "NutrientText.target" to listOf(NutrientText.target(row, strings, locale)),
            "NutrientText.spoken" to listOf(NutrientText.spoken(row, strings, locale)),
            "NutrientText.pastLimit" to listOf(NutrientText.pastLimit(row, strings, locale)),
            "NutrientText.notes" to listOf(NutrientText.notes(row, strings, locale)),
            "NutrientText.all" to listOf(NutrientText.all(NutrientFixtures.READY, strings)),
            "NutrientText.allSpoken" to listOf(NutrientText.allSpoken(NutrientFixtures.READY, strings)),
            "NutrientText.daily" to listOf(NutrientText.daily(NutrientFixtures.READY, strings)),
            "NutrientText.summary" to listOf(NutrientText.summary(NutrientFixtures.ALL, strings)),
            "NutrientText.band" to listOf(NutrientText.band(MacroNutrientStatuses.LOW, strings).detail),
            "NutrientText.lastDays" to listOf(NutrientText.lastDays(7, strings)),
            "NutrientText.percent" to listOf(NutrientText.percent(22, strings)),
            "NutrientText.group" to listOf(NutrientText.group(quality.groups[0], strings)),
            "NutrientText.groups" to listOf(NutrientText.groups(quality, strings)),
            "NutrientText.aim" to listOf(NutrientText.aim(20, strings)),
            "NutrientText.mostFrom" to listOf(NutrientText.mostFrom(quality, strings)),
            "NutrientText.known" to listOf(NutrientText.known(quality, strings)),
            "NutrientText.fermentedDays" to listOf(NutrientText.fermentedDays(quality, strings)),
            "WeekFoodText.detail" to listOf(WeekFoodText.detail(low, strings)),
            "WeekFoodText.ultra" to
                WeekFoodText.ultra(numbers.ultra!!, strings, locale).let { listOf(it.aim, it.value, it.spoken) },
            "WeekFoodText.fermented" to
                WeekFoodText.fermented(numbers, strings, locale).let { listOf(it.value, it.unit, it.spoken) },
            "WeekFoodText.fiber" to
                WeekFoodText.fiber(numbers.fiber!!, strings, locale).let { listOf(it.aim, it.value, it.spoken) },
            "WeekFoodText.fix" to listOf(WeekFoodText.fix(low, strings, locale)?.caption),
            "WeekFoodText.log" to listOf(WeekFoodText.log(seeds, strings, locale)),
        )
    }

    /** The targets sheet's: calories by the phone's marks. */
    private fun targetsWords(): Map<String, List<Any?>> {
        val sheet = TargetsFixtures.OPENED
        return mapOf(
            "TargetsText.note" to listOf(TargetsText.note(sheet, strings, locale)),
            "TargetsText.difference" to listOf(-1150, 1150).map { TargetsText.difference(it, strings, locale) },
            "TargetsText.spoken" to sheet.fields.drop(1).map { TargetsText.spoken(it, strings, locale) },
            "TargetsText.now" to sheet.fields.map { TargetsText.now(it, strings, locale) },
        )
    }

    /** Those with no number of their own: a time, a date and an amount come to them written. */
    private val withoutNumbers =
        setOf(
            "LogText.usualTitle",
            "LogText.spokenUsual",
            "LogText.relative",
            "LogText.mealTime",
            "LogText.spokenFood",
            "LogText.spokenDay",
            "MacroTodayText.caloriesUnit",
            "MacroTodayText.macro",
            "MacroTodayText.gramsUnit",
            "MacroNumbers.mark",
            "MacroOnboardingText.weightRefused",
            "DayText.month",
            "DayText.weekday",
            "PlanText.nextPhase",
            "PlanText.offer",
            "PlanText.start",
            "PlanText.until",
            "ChooserText.explanation",
            "ChooserText.detail",
            "TodayMoreText.dayStateTitle",
            "TodayMoreText.failed",
            "TodayMoreText.refused",
            "ComposerText.tiles",
            "LoggerText.eatenAt",
            "LoggerText.whichDay",
            "LoggerText.addTo",
            "LoggerText.title",
            "LoggerText.mealsFoods",
            "SelectionText.intent",
            "SelectionText.here",
            "SelectionText.datesTitle",
            "TargetsText.reference",
            "TargetsText.about",
            "TargetsText.back",
            "TargetsText.step",
            "TargetsText.inASentence",
            "TargetsText.label",
            "LifeText.whose",
            "LifeText.field",
            "LifeText.until",
            "LifeText.eyebrow",
            "LifeText.purpose",
            "ProgressText.aWeek",
            "ProgressText.rangeSpoken",
            "ProgressText.rangeName",
            "ProgressText.stillShows",
            "ProgressText.band",
            "ShapeText.app",
            "ShapeText.appSpoken",
            "ShapeText.says",
            "NutrientText.fermentedFrom",
        )

    private fun refused(): MacroProblem {
        val refusal = deleted.copy(kind = MacroReceipts.NOT_SAVED, canRetry = false)
        return MacroProblem("this", BridgeProblem.Storage, MacroTap(MacroDoing.SAVE, null), refusal, again = null)
    }

    @Test
    fun aNumberIsWrittenAsItsSentenceIs() {
        for ((function, lines) in said) {
            for (line in lines) {
                val digits = line.toString().filter { it.isDigit() }
                assertTrue(digits.isNotEmpty(), "$function says no number: $line")
                assertEquals("", digits.filter { it !in '0'..'9' }, "$function: $line")
            }
        }
        // The marks aren't digits.
        assertEquals("1,601 kcal · 1,102 g protein left · 1,624 planned", said.getValue("LogText.line").single())
        // An Arabic percent sign has marks of direction round it, which show nothing.
        val percent = said.getValue("MacroOnboardingText.percent").single().toString()
        assertEquals("22%", percent.filter { it.category != CharCategory.FORMAT })
    }

    /** Android has no English for Brazil, so a number that went by the text's locale would have English's marks here: "1,601.5". */
    @Test
    fun aBrazilianPhoneKeepsItsMarks() {
        phone = Locale.forLanguageTag("pt-BR")
        Locale.setDefault(phone)
        assertEquals("1.601 kcal · 1.102 g protein left · 1.624 planned", said.getValue("LogText.line").single())
        assertEquals("Monday, 2.180 kcal, target 2.200", said.getValue("MacroTodayText.day").first())
        assertEquals("2.670", said.getValue("MacroNumbers.whole").single())
        assertEquals("1.601,5", NumberFormat.getNumberInstance(locale).format(1601.5))
    }

    /** What the phone would write, or the tests above would be about nothing. */
    @Test
    fun thisPhonesOwnDigitsAreOthers() {
        assertTrue(MacroNumbers.whole(1601, Locale.getDefault()).none { it in '0'..'9' })
        assertTrue(String.format(Locale.getDefault(), "%d", 1601).none { it in '0'..'9' })
    }

    /** A sentence added to these goes in one of the two lists above. */
    @Test
    fun everySentenceIsHere() {
        val types =
            setOf(
                String::class.java,
                LogMeasure::class.java,
                Pair::class.java,
                NextWeekWords::class.java,
                TrendWords::class.java,
                UpNextWords::class.java,
                NutrientBandWords::class.java,
                WeekNumberWords::class.java,
                WeekFixWords::class.java,
            )
        val functions =
            listOf(
                LogText,
                ReceiptText,
                FastText,
                MacroTodayText,
                MacroOnboardingText,
                MacroNumbers,
                DayText,
                PlanText,
                ChooserText,
                TodayMoreText,
                ComposerText,
                LoggerText,
                SelectionText,
                MealText,
                TargetsText,
                LifeText,
                ProgressText,
                ShapeText,
                NutrientText,
                WeekFoodText,
                ReminderText,
            ).flatMap { sentences ->
                // What's internal is part of another, and has a "$" in its name here.
                sentences.javaClass.declaredMethods
                    .filter { Modifier.isPublic(it.modifiers) && !it.isSynthetic && it.returnType in types }
                    .filter { '$' !in it.name }
                    .map { "${sentences.javaClass.simpleName}.${it.name}" }
            }
        assertEquals((said.keys + withoutNumbers).sorted(), functions.distinct().sorted())
    }
}
