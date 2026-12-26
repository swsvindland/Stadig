package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/**
 * The live session's words from the facts Swift sends, held to the strings iOS makes for the same facts (each test says which
 * file's: Format.swift, SetLogger.swift, SessionScreen.swift, SetDraft.swift). English, with the numbers in the UK's locale.
 */
class LiveTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK

    private fun kg(amount: Double) = LoadView(LoadKind.External, amount, WeightUnit.Kg)

    private fun line(
        kind: LineKind = LineKind.Load,
        reps: Int = 8,
        load: LoadView? = kg(70.0),
        parts: List<PartView> = emptyList(),
        plus: Boolean = false,
        seconds: Int? = null,
    ) = SetLineView(kind = kind, seconds = seconds, reps = reps, load = load, parts = parts, plus = plus)

    private fun burst(reps: Int) = PartView(reps = reps, amount = null, load = null, guess = false)

    private fun drop(
        amount: Double,
        reps: Int,
        guess: Boolean = false,
    ) = PartView(reps = reps, amount = amount, load = null, guess = guess)

    private fun header(
        label: HeaderLabel,
        number: Int? = null,
        count: Int? = null,
        reps: Int? = null,
        stop: Boolean = false,
        style: SetStyle? = null,
        lastTime: SetLineView? = null,
    ) = HeaderView(label, number, count, reps, stop, style, lastTime)

    private fun next(
        warmup: Boolean = false,
        fast: Boolean = false,
        number: Int = 3,
        count: Int = 3,
        style: SetStyle? = null,
        exercise: String? = null,
        repOut: Boolean = false,
        target: SetLineView = line(),
    ) = NextSetView(warmup, fast, number, count, style, exercise, repOut, false, target, null, WeightUnit.Kg, null)

    private fun just(
        warmup: Boolean = false,
        fast: Boolean = false,
        number: Int = 2,
        ratingLabel: String? = null,
        repOutReps: Int? = null,
    ) = JustLoggedView(warmup, fast, number, null, ratingLabel, repOutReps, undoes = "set")

    // Format.words (Format.swift's logged and the set rows).
    @Test
    fun aRestPauseSetReadsLoadRepsAndItsBursts() {
        val set = line(reps = 12, load = kg(180.0), parts = listOf(burst(4), burst(4), burst(3)))
        assertEquals("180 kg × 12 + 4 + 4 + 3", LiveText.setLine(set, strings, uk))
    }

    @Test
    fun aDropSetReadsEachDropsWeightAndReps() {
        val set = line(reps = 12, load = kg(45.0), parts = listOf(drop(35.0, 8), drop(25.0, 7)))
        assertEquals("45 kg × 12 → 35 × 8 → 25 × 7", LiveText.setLine(set, strings, uk))
    }

    @Test
    fun aGuessedDropSaysAbout() {
        val set = line(reps = 12, load = kg(45.0), parts = listOf(drop(35.0, 8, guess = true)))
        assertEquals("45 kg × 12 → 35 × about 8", LiveText.setLine(set, strings, uk))
    }

    @Test
    fun aSetWithNoLoadReadsItsReps() {
        assertEquals("8 reps", LiveText.setLine(line(kind = LineKind.Reps, load = null), strings, uk))
    }

    @Test
    fun aRepOutsRepsEndInAPlus() {
        assertEquals("70 kg × 8+", LiveText.setLine(line(plus = true), strings, uk))
        assertEquals("8+ reps", LiveText.setLine(line(kind = LineKind.Reps, load = null, plus = true), strings, uk))
    }

    @Test
    fun theRestsTargetPutsThePlusAfterTheWords() {
        assertEquals("70 kg × 8+", LiveText.nextTarget(next(target = line(plus = true)), strings, uk))
        assertEquals(
            "8 reps+",
            LiveText.nextTarget(next(target = line(kind = LineKind.Reps, load = null, plus = true)), strings, uk),
        )
        assertEquals("70 kg × 8", LiveText.nextTarget(next(), strings, uk))
    }

    @Test
    fun aTimedSetReadsItsDuration() {
        assertEquals("45 s", LiveText.setLine(line(kind = LineKind.Duration, load = null, seconds = 45), strings, uk))
    }

    @Test
    fun missedWithNoPartsReadsAsOneSet() {
        // A styled set that was missed has no parts to read: it is its first set alone.
        assertEquals("70 kg × 6", LiveText.setLine(line(reps = 6, parts = emptyList()), strings, uk))
    }

    // Format.duration (FormatTests.durations).
    @Test
    fun durationsReadAsIOSReadsThem() {
        assertEquals("45 s", LiveText.duration(45, strings))
        assertEquals("59 s", LiveText.duration(59, strings))
        assertEquals("1 min", LiveText.duration(60, strings))
        assertEquals("1:01", LiveText.duration(61, strings))
        assertEquals("2:30", LiveText.duration(150, strings))
    }

    // Format.clock: minutes and seconds, none before zero. An hour reads as minutes, as iOS's does.
    @Test
    fun aClockReadsMinutesAndSeconds() {
        assertEquals("2:05", LiveText.clock(125))
        assertEquals("0:00", LiveText.clock(0))
        assertEquals("0:00", LiveText.clock(-5))
        assertEquals("62:03", LiveText.clock(3_723))
    }

    // The top bar's timer, as iOS's `Text(startedAt, style: .timer)` reads: an hour runs on as H:MM:SS (P106). The rest timer's
    // `clock` above keeps minutes past an hour.
    @Test
    fun theSessionsElapsedTimeReadsAnHourAsHours() {
        assertEquals("0:00", LiveText.elapsed(0))
        assertEquals("0:59", LiveText.elapsed(59))
        assertEquals("59:59", LiveText.elapsed(3_599))
        assertEquals("1:00:00", LiveText.elapsed(3_600))
        assertEquals("1:02:03", LiveText.elapsed(3_723))
        assertEquals("0:00", LiveText.elapsed(-5))
    }

    // SetValue (SessionFocus.swift): the figures big, the unit and the parts small, and the runs say the line as `setLine` does.
    @Test
    fun aSetLineIsRunsOfFiguresAndSmallWords() {
        fun runs(set: SetLineView) = LiveText.setLineRuns(set, strings, uk).map { it.text to it.figure }
        assertEquals(
            listOf("70" to true, " kg" to false, " × " to true, "8" to true),
            runs(line()),
        )
        assertEquals(listOf("8" to true, " reps" to false), runs(line(kind = LineKind.Reps, load = null)))
        assertEquals(listOf("8+" to true, " reps" to false), runs(line(kind = LineKind.Reps, load = null, plus = true)))
        assertEquals(listOf("45 s" to true), runs(line(kind = LineKind.Duration, load = null, seconds = 45)))
        assertEquals(
            listOf("180" to true, " kg" to false, " × " to true, "12" to true, " + 4 + 4 + 3" to false),
            runs(line(reps = 12, load = kg(180.0), parts = listOf(burst(4), burst(4), burst(3)))),
        )
        assertEquals(
            listOf("45" to true, " kg" to false, " × " to true, "12" to true, " → 35 × 8 → 25 × 7" to false),
            runs(line(reps = 12, load = kg(45.0), parts = listOf(drop(35.0, 8), drop(25.0, 7)))),
        )
    }

    // ScoreboardPlates: the total a side; the plates alongside when there are two.
    @Test
    fun platesAreTheTotalAndTwoPlatesTheirList() {
        assertEquals("25 kg a side · 20 + 5", LiveText.plates(listOf(20.0, 5.0), WeightUnit.Kg, strings, uk))
        assertEquals("20 kg a side", LiveText.plates(listOf(20.0), WeightUnit.Kg, strings, uk))
        assertEquals("27.5 kg a side", LiveText.plates(listOf(20.0, 5.0, 2.5), WeightUnit.Kg, strings, uk))
        assertEquals("45 lb a side", LiveText.plates(listOf(45.0), WeightUnit.Lb, strings, uk))
        assertNull(LiveText.plates(emptyList(), WeightUnit.Kg, strings, uk))
        assertNull(LiveText.plates(null, WeightUnit.Kg, strings, uk))
    }

    @Test
    fun aFoldedWarmupReadsLoadTimesReps() {
        assertEquals("40×5", LiveText.short(ShortView(40.0, 5), strings, uk))
        assertEquals("5", LiveText.short(ShortView(null, 5), strings, uk))
        val warmups = WarmupsView(listOf(ShortView(40.0, 5), ShortView(60.0, 3)), done = false)
        assertEquals("Warm-up · 40×5 · 60×3", LiveText.warmups(warmups, strings, uk))
    }

    // SetLogger.swift:50-52 and :67.
    @Test
    fun theHeaderNamesTheSet() {
        assertEquals("Warm-up 1 of 2", LiveText.header(header(HeaderLabel.Warmup, 1, 2), strings, uk))
        assertEquals("Fast 1 of 2", LiveText.header(header(HeaderLabel.Fast, 1, 2), strings, uk))
        assertEquals("Set 2 of 3", LiveText.header(header(HeaderLabel.Work, 2, 3), strings, uk))
        assertEquals(
            "Drop set · set 2 of 3",
            LiveText.header(header(HeaderLabel.Work, 2, 3, style = SetStyle.DropSet), strings, uk),
        )
        assertEquals(
            "Rest-pause · set 1 of 3",
            LiveText.header(header(HeaderLabel.Work, 1, 3, style = SetStyle.RestPause), strings, uk),
        )
        assertEquals(
            "Finding your weight · set 1 of 3",
            LiveText.header(header(HeaderLabel.FindingWeight, 1, 3), strings, uk),
        )
        assertEquals(
            "Pick a weight you think you can do for 8",
            LiveText.header(header(HeaderLabel.PickWeight, reps = 8), strings, uk),
        )
        assertEquals("Rep-out: as many good reps as you can", LiveText.header(header(HeaderLabel.RepOut), strings, uk))
        assertEquals(
            "Rep-out: stop when your form starts to slip",
            LiveText.header(header(HeaderLabel.RepOut, stop = true), strings, uk),
        )
    }

    @Test
    fun theHeaderCarriesLastTime() {
        val last = line(reps = 5, load = kg(80.0))
        assertEquals(
            "Set 2 of 3 · last time 80 kg × 5",
            LiveText.header(header(HeaderLabel.Work, 2, 3, lastTime = last), strings, uk),
        )
    }

    // SessionScreen.swift:975.
    @Test
    fun theNextSetNamesItself() {
        assertEquals("Next · set 3 of 3", LiveText.nextSet(next(), strings))
        assertEquals("Next · drop set · set 3 of 3", LiveText.nextSet(next(style = SetStyle.DropSet), strings))
        assertEquals(
            "Next · rest-pause · set 2 of 3",
            LiveText.nextSet(next(number = 2, style = SetStyle.RestPause), strings),
        )
        assertEquals("Next · warm-up", LiveText.nextSet(next(warmup = true), strings))
        assertEquals("Next · fast 1 of 2", LiveText.nextSet(next(fast = true, number = 1, count = 2), strings))
        assertEquals("Next · set 3 of 3 · as many as you can", LiveText.nextSet(next(repOut = true), strings))
        assertEquals(
            "Next · set 1 of 3 · Cable row",
            LiveText.nextSet(next(number = 1, exercise = "Cable row"), strings),
        )
    }

    // SetDraft.swift:154.
    @Test
    fun theSetJustLoggedIsNamedWithHowItWent() {
        assertEquals("Set 2 logged · Just right", LiveText.justLogged(just(ratingLabel = "Just right"), strings))
        assertEquals("Set 3 logged · 9 reps", LiveText.justLogged(just(number = 3, repOutReps = 9), strings))
        assertEquals("Warm-up logged", LiveText.justLogged(just(warmup = true, ratingLabel = "Easy"), strings))
        assertEquals("Set 4 logged", LiveText.justLogged(just(number = 4), strings))
        assertEquals("Set 2", LiveText.justLoggedName(just(), strings))
        assertEquals("Warm-up", LiveText.justLoggedName(just(warmup = true), strings))
        assertEquals("Fast 1 logged", LiveText.justLogged(just(fast = true, number = 1), strings))
    }

    private fun focus(
        style: SetStyle? = null,
        superset: Boolean = false,
        block: String = "Main lift",
        muscle: String? = "Chest",
    ) = FocusView(
        itemID = "i",
        exerciseID = "barbell-bench-press",
        name = "Bench press",
        style = style,
        superset = superset,
        block = block,
        muscle = muscle,
        insteadOf = null,
        supersetWarmup = null,
        advice = null,
        conditioning = null,
        conditioningDone = null,
        instructions = null,
        howTo = null,
        warmups = null,
        sets = emptyList(),
    )

    @Test
    fun theEyebrowNamesTheStyleOrTheBlock() {
        assertEquals("Main lift · Chest", LiveText.eyebrow(focus(), strings))
        assertEquals(
            "Drop set · Hamstrings",
            LiveText.eyebrow(focus(style = SetStyle.DropSet, muscle = "Hamstrings"), strings),
        )
        assertEquals("Superset · Chest", LiveText.eyebrow(focus(superset = true), strings))
        assertEquals("Main lift", LiveText.eyebrow(focus(muscle = null), strings))
    }

    private fun other(
        skipped: Boolean = false,
        done: Int? = 2,
        count: Int? = 3,
        conditioning: String? = null,
        block: String? = null,
    ) = OtherRow(
        itemID = "o",
        exerciseID = "barbell-row",
        name = "Row",
        current = false,
        shown = false,
        done = false,
        skipped = skipped,
        conditioning = conditioning,
        block = block,
        setsDone = done,
        setsCount = count,
        options =
            ItemOptionsView(
                doNow = true,
                swap = true,
                addSet = true,
                weightSteps = true,
                split = false,
                straighten = false,
                skip = true,
            ),
    )

    @Test
    fun anotherExercisesProgress() {
        assertEquals("2 of 3 sets", LiveText.otherStatus(other(), strings))
        assertEquals("1 of 1 set", LiveText.otherStatus(other(done = 1, count = 1), strings))
        assertEquals("Skipped", LiveText.otherStatus(other(skipped = true), strings))
        assertEquals("10 min easy", LiveText.otherStatus(other(conditioning = "10 min easy"), strings))
        assertEquals("Accessory", LiveText.otherStatus(other(block = "Accessory"), strings))
    }

    @Test
    fun theNextExercisesLine() {
        fun view(
            sets: Int? = 3,
            reps: Int? = 8,
            styled: String? = null,
            load: LoadView? = kg(60.0),
            timed: SetLineView? = null,
            conditioning: String? = null,
            block: String? = null,
        ) = NextExerciseView("Row", conditioning, block, sets, reps, styled, load, timed)
        assertEquals("3 × 8 · 60 kg", LiveText.itemLine(view(), strings, uk))
        assertEquals(
            "2 × 12, then a drop set · 60 kg",
            LiveText.itemLine(view(styled = "2 × 12, then a drop set"), strings, uk),
        )
        assertEquals("3 × 8", LiveText.itemLine(view(load = null), strings, uk))
        assertEquals(
            "3 × 45 s",
            LiveText.itemLine(
                view(reps = null, load = null, timed = line(kind = LineKind.Duration, load = null, seconds = 45)),
                strings,
                uk,
            ),
        )
        assertEquals(
            "Level 8 until 120 floors · about 15 min",
            LiveText.itemLine(
                view(sets = null, reps = null, conditioning = "Level 8 until 120 floors · about 15 min"),
                strings,
                uk,
            ),
        )
    }

    private fun done(
        summary: String,
        minutes: Int,
        averageHeartRate: Int?,
    ) = ConditioningDoneView(summary, minutes, averageHeartRate, canCorrect = true)

    // CardioControls.swift's Format.cardioDone, and its CardioDoneLine's heart rate.
    @Test
    fun aFinishedCardioPieceSaysWhatWasDone() {
        assertEquals(
            "Done: level 8 · 120 floors · 15 min",
            LiveText.cardioDone(done("Level 8 · 120 floors · 15 min", 15, null), strings),
        )
        assertEquals(
            "Done: level 8 · 120 floors · 15 min · avg 142 bpm",
            LiveText.cardioDone(done("Level 8 · 120 floors · 15 min", 15, 142), strings),
        )
        // Without numbers, and one that begins with one: nothing to make small.
        assertEquals("Done: 15 min", LiveText.cardioDone(done("15 min", 15, null), strings))
        assertEquals(
            "Done: 5.5 km/h · 1.8 km · 20 min",
            LiveText.cardioDone(done("5.5 km/h · 1.8 km · 20 min", 20, null), strings),
        )
    }

    // CardioControls.swift's CardioField: what a screen reader hears for a number.
    @Test
    fun aCardioNumberIsSpokenWithItsUnit() {
        fun field(
            number: String,
            symbol: String?,
            blank: Boolean = false,
        ) = CardioFieldView(CardioField.Amount, "Floors", number, blank, symbol, true, number, "")
        assertEquals("120 floors", LiveText.cardioSpoken(field("120", "floors"), strings))
        assertEquals("8", LiveText.cardioSpoken(field("8", null), strings))
        assertEquals("not filled in", LiveText.cardioSpoken(field("–", "floors", blank = true), strings))
    }

    // SetLogger.swift:760-772.
    @Test
    fun theHeatExplainsItself() {
        fun heat(
            first: Boolean = false,
            minutes: Int = 10,
            shown: Int? = null,
            change: HeatChange? = null,
            today: HeatToday? = null,
        ) = HeatExplanationView(first, minutes, shown, change, today)
        assertEquals(
            "First time: about 10 minutes at 175°F, less when it's hotter. No thermometer? Leave it at 175°F.",
            LiveText.heat(heat(first = true, shown = 175), fahrenheit = true, strings = strings),
        )
        assertEquals(
            "Last time 12 min at 190°F felt easy, so a little more.",
            LiveText.heat(heat(minutes = 12, shown = 190, change = HeatChange.More), true, strings),
        )
        assertEquals(
            "Last time 12 min at the usual heat was too much, so a little less.",
            LiveText.heat(heat(minutes = 12, change = HeatChange.Less), true, strings),
        )
        assertEquals(
            "Last time 10 min at 88°C was right, so the same. Hotter today, so shorter.",
            LiveText.heat(heat(shown = 88, change = HeatChange.Same, today = HeatToday.Hotter), false, strings),
        )
        assertEquals(
            "Last time 10 min at 88°C was right, so the same. Cooler today, so longer.",
            LiveText.heat(heat(shown = 88, change = HeatChange.Same, today = HeatToday.Cooler), false, strings),
        )
    }

    @Test
    fun theThermometerReadsInWholeDegrees() {
        assertEquals("190°F", LiveText.temperature(190, fahrenheit = true, strings = strings))
        assertEquals("88°C", LiveText.temperature(88, fahrenheit = false, strings = strings))
    }

    // P100's tokens: Swift names what it means and Kotlin gives it iOS's words.
    @Test
    fun aChipSaysItsWords() {
        assertEquals("Rest-pause", LiveText.chip(Chip.RestPause, strings))
        assertEquals("Drop set", LiveText.chip(Chip.DropSet, strings))
        assertEquals("To form breakdown", LiveText.chip(Chip.ToFormBreakdown, strings))
        assertEquals("As many as you can", LiveText.chip(Chip.AsManyAsYouCan, strings))
        assertEquals("Find weight", LiveText.chip(Chip.FindWeight, strings))
        assertEquals("Easy", LiveText.chip(Chip.Easy, strings))
        assertEquals("Fast", LiveText.chip(Chip.Fast, strings))
    }

    @Test
    fun anEmptyPartsRowSaysWhy() {
        assertEquals("No bursts after the first set.", LiveText.partsEmpty(PartsEmpty.NoBursts, strings))
        assertEquals("No drops after the first set.", LiveText.partsEmpty(PartsEmpty.NoDrops, strings))
        assertEquals(
            "Nothing lighter to drop to from this weight.",
            LiveText.partsEmpty(PartsEmpty.NothingLighter, strings),
        )
    }

    @Test
    fun theLoadsTitleIsTheCorrectionSheetsToo() {
        assertEquals("Added", LiveText.loadTitle(LoadTitle.Added, strings))
        assertEquals("Assistance", LiveText.loadTitle(LoadTitle.Assistance, strings))
        assertEquals("Each hand", LiveText.loadTitle(LoadTitle.EachHand, strings))
        assertEquals("Weight", LiveText.loadTitle(LoadTitle.Weight, strings))
    }

    @Test
    fun aStylesNameIsIOSs() {
        assertEquals("Rest-pause", LiveText.styleLabel(SetStyle.RestPause, strings))
        assertEquals("Drop set", LiveText.styleLabel(SetStyle.DropSet, strings))
    }

    // The rest-time words (SessionScreen.swift's RestPanel and UndoButton), the logger's buttons (SetLogger.swift), the parts row.
    @Test
    fun theRestsEyebrowNamesTheSetJustLogged() {
        // SessionScreen.swift: Text(logged.map { "Rest · \($0.name) logged" } ?? "Rest")
        assertEquals("Rest · Set 2 logged", LiveText.restEyebrow(just(number = 2, ratingLabel = "Just right"), strings))
        assertEquals("Rest · Warm-up logged", LiveText.restEyebrow(just(warmup = true), strings))
        assertEquals("Rest", LiveText.restEyebrow(null, strings))
    }

    @Test
    fun undoIsSaidWithTheSetItTakesBack() {
        // SessionScreen.swift: "Undo \(logged.name.lowercased())", hint "\(logged.text). Takes it back to log again."
        assertEquals("Undo set 2", LiveText.undoLabel(just(number = 2), strings))
        assertEquals("Undo warm-up", LiveText.undoLabel(just(warmup = true), strings))
        assertEquals(
            "Set 2 logged · Just right. Takes it back to log again.",
            LiveText.undoHint(just(number = 2, ratingLabel = "Just right"), strings),
        )
    }

    @Test
    fun anUndoIsAnnouncedWithTheSetItTookBack() {
        // SetDraft.swift: AccessibilityNotification.Announcement("\(name) undone")
        assertEquals("Set 2 undone", LiveText.undone(just(number = 2), strings))
        assertEquals("Warm-up undone", LiveText.undone(just(warmup = true), strings))
    }

    @Test
    fun theRestsLengthIsItsWholeSecondsAsADuration() {
        // SessionScreen.swift: "of \(Format.duration(Int(total.rounded())))"
        assertEquals("of 1:30", LiveText.restOf(1_000_000, 1_090_000, strings))
        assertEquals("of 2 min", LiveText.restOf(1_000_000, 1_120_000, strings))
        assertEquals("of 45 s", LiveText.restOf(1_000_000, 1_044_600, strings))
        // At least a second, as iOS's max(1, ...).
        assertEquals("of 1 s", LiveText.restOf(1_000_000, 1_000_000, strings))
    }

    @Test
    fun theRepOutsButtonSaysHowManyItLogs() {
        // SetLogger.swift: Text("Log \(draft.reps) reps"); a single rep reads right where iOS says "1 reps"
        assertEquals("Log 9 reps", LiveText.logRepOut(9, strings))
        assertEquals("Log 1 rep", LiveText.logRepOut(1, strings))
    }

    @Test
    fun aMissedChoiceIsItsReps() {
        // SetLogger.swift: Button("\(n) reps")
        assertEquals("5 reps", LiveText.missedReps(5, strings))
        assertEquals("0 reps", LiveText.missedReps(0, strings))
        assertEquals("1 rep", LiveText.missedReps(1, strings))
    }

    @Test
    fun aTimedSetsStartButtonNamesItsLength() {
        // SetLogger.swift: Label("Start \(Format.duration(seconds))", ...)
        assertEquals("Start 45 s", LiveText.startTimer(45, strings))
        assertEquals("Start 1 min", LiveText.startTimer(60, strings))
        assertEquals("Start 1:30", LiveText.startTimer(90, strings))
    }

    @Test
    fun aHoldWithoutAClockIsItsReps() {
        // SetLogger.swift: Measure(value: "\(reps)", unit: unilateral ? "reps each side" : "reps")
        fun runs(each: Boolean) = LiveText.holdReps(8, each, strings).map { it.text to it.figure }
        assertEquals(listOf("8" to true, " reps" to false), runs(false))
        assertEquals(listOf("8" to true, " reps each side" to false), runs(true))
    }

    @Test
    fun theSaunaSaysItsStartAndItsAim() {
        // SetLogger.swift: Label("Start \(minutes) min", ...), Measure(value: "\(minutes)", unit: "min")
        assertEquals("Start 10 min", LiveText.heatStart(10, strings))
        assertEquals(listOf("12" to true, " min" to false), LiveText.heatAim(12, strings).map { it.text to it.figure })
    }

    @Test
    fun theNextSetsTargetIsRunsWithTheRepOutsPlusAfterThem() {
        fun runs(target: SetLineView) =
            LiveText.nextTargetRuns(next(target = target), strings, uk).map {
                it.text to
                    it.figure
            }
        assertEquals(listOf("70" to true, " kg" to false, " × " to true, "8" to true), runs(line()))
        assertEquals(
            listOf("70" to true, " kg" to false, " × " to true, "8" to true, "+" to true),
            runs(line(plus = true)),
        )
        assertEquals(
            listOf("8" to true, " reps" to false, "+" to false),
            runs(line(kind = LineKind.Reps, load = null, plus = true)),
        )
        // The runs joined are the words nextTarget gives.
        for (target in listOf(line(), line(plus = true), line(kind = LineKind.Reps, load = null, plus = true))) {
            assertEquals(
                LiveText.nextTarget(next(target = target), strings, uk),
                LiveText.nextTargetRuns(next(target = target), strings, uk).joinToString("") { it.text },
            )
        }
    }

    @Test
    fun aPartIsNamedByItsStyleAndPlace() {
        // SetPartsRow.swift: "\(isDrop ? "Drop" : "Burst") \(index + 1)"; a drop's label adds its weight
        assertEquals("Burst 2", LiveText.partName(SetStyle.RestPause, 2, strings))
        assertEquals("Drop 1", LiveText.partName(SetStyle.DropSet, 1, strings))
        assertEquals("Burst 2", LiveText.partLabel(SetStyle.RestPause, 2, kg(40.0), uk, strings))
        assertEquals("Drop 1, 35 kg", LiveText.partLabel(SetStyle.DropSet, 1, kg(35.0), uk, strings))
        assertEquals("Drop 1", LiveText.partLabel(SetStyle.DropSet, 1, null, uk, strings))
    }

    @Test
    fun aGuessedPartsRepsSayAbout() {
        // SetPartsRow.swift: "\(guess ? "about " : "")\(part.reps) reps"
        assertEquals("about 8 reps", LiveText.partReps(drop(35.0, 8, guess = true), strings))
        assertEquals("8 reps", LiveText.partReps(burst(8), strings))
        assertEquals("1 rep", LiveText.partReps(burst(1), strings))
    }

    @Test
    fun theFeedbackSheetNamesTheSessionItEnds() {
        // SetLogger.swift: eyebrow: model.live.map { "\($0.plan.title) · Finish" }
        assertEquals("Upper A · Finish", LiveText.feedbackEyebrow("Upper A", strings))
    }

    @Test
    fun theJointsPickedAreCounted() {
        // SetLogger.swift: SectionEyebrow("Any joint pain?", detail: pain.isEmpty ? "None" : "\(pain.count) picked")
        assertEquals("None", LiveText.jointsPicked(0, strings))
        assertEquals("1 picked", LiveText.jointsPicked(1, strings))
        assertEquals("3 picked", LiveText.jointsPicked(3, strings))
    }
}
