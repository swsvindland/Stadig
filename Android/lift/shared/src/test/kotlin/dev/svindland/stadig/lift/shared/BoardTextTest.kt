package dev.svindland.stadig.lift.shared

import java.util.Locale
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/**
 * The scoreboard's and the tape's words from the facts Swift sends, held to the strings iOS makes for the same facts, which
 * its ScoreboardTests has too.
 */
class BoardTextTest {
    private val strings = XmlStrings()
    private val uk = Locale.UK

    private fun kg(
        amount: Double,
        kind: LoadKind = LoadKind.External,
    ) = LoadView(kind, amount, WeightUnit.Kg)

    private fun value(
        load: LoadView?,
        reps: Int,
    ) = SetLineView(LineKind.Load, seconds = null, reps = reps, load = load, parts = emptyList(), plus = false)

    private val held =
        SetLineView(LineKind.Duration, seconds = 45, reps = 1, load = null, parts = emptyList(), plus = false)

    private val bench =
        BoardSetView(
            itemID = "a",
            setID = "b",
            style = null,
            superset = false,
            block = "Main lifts",
            muscle = "Chest",
            exercise = 1,
            exercises = 6,
            name = "Bench press",
            warmup = false,
            fast = false,
            number = 1,
            count = 2,
            placeBlock = null,
            strip = listOf(BoardSegment.Now, BoardSegment.Open),
            lastTime = value(kg(70.0), 7),
            supersetLine = null,
            prompt = BoardPrompt.Rate,
            holdSeconds = null,
            plates = null,
        )

    private fun line(
        kind: TapeLineKind,
        warmup: Boolean = false,
        fast: Boolean = false,
        number: Int? = null,
        count: Int? = null,
        style: SetStyle? = null,
        target: SetLineView? = null,
        words: String? = null,
        sets: Int? = null,
        reps: Int? = null,
        seconds: Int? = null,
        styled: String? = null,
        load: LoadView? = null,
    ) = TapeLineView(kind, warmup, fast, number, count, style, target, words, sets, reps, seconds, styled, load)

    private fun said(line: TapeLineView) = BoardText.line(line, strings, uk)

    private val tape =
        TapeView(
            stage = "week",
            blockWeek = 2,
            checkIn = false,
            rows = emptyList(),
            resting = false,
            restAfterSeconds = 90,
            doneByMillis = null,
        )

    @Test
    fun overTheExercisesName() {
        assertEquals("Main lifts · Chest · Exercise 1 of 6", BoardText.eyebrow(bench, strings))
        val curl = bench.copy(style = SetStyle.DropSet, block = null, muscle = "Hamstrings", exercise = 2)
        assertEquals("Drop set · Hamstrings · Exercise 2 of 6", BoardText.eyebrow(curl, strings))
        val pair = bench.copy(superset = true, block = null)
        assertEquals("Superset · Chest · Exercise 1 of 6", BoardText.eyebrow(pair, strings))
        val drill = bench.copy(block = "Mobility", muscle = null, exercise = 6)
        assertEquals("Mobility · Exercise 6 of 6", BoardText.eyebrow(drill, strings))
    }

    @Test
    fun whichSetItIsAndTheLastTime() {
        assertEquals("Set 1 of 2", BoardText.place(bench, strings))
        assertEquals("Warm-up 1 of 2", BoardText.place(bench.copy(warmup = true), strings))
        assertEquals("Fast 1 of 2", BoardText.place(bench.copy(fast = true), strings))
        assertEquals("Mobility", BoardText.place(bench.copy(placeBlock = "Mobility"), strings))
        assertEquals("Last time 70 kg × 7", BoardText.lastTime(bench, strings, uk))
        assertNull(BoardText.lastTime(bench.copy(lastTime = null), strings, uk))
    }

    @Test
    fun whatItAsksFor() {
        val words =
            BoardPrompt.entries.associateWith { BoardText.prompt(bench.copy(prompt = it, holdSeconds = 90), strings) }
        assertEquals(
            mapOf(
                BoardPrompt.Rate to "How did it feel?",
                BoardPrompt.Warmup to "Warm-up: log it when it's done",
                BoardPrompt.Fast to "Lift it as fast as you can with good form. It should feel easy.",
                BoardPrompt.Stop to "Stop when your form slips",
                BoardPrompt.Max to "As many as you can",
                BoardPrompt.Hold to "Hold for 1:30",
                BoardPrompt.Holding to "Holding",
                BoardPrompt.Log to "Log it when it's done",
            ),
            words,
        )
    }

    @Test
    fun theBar() {
        val bar = PlatesView(listOf(25.0, 1.25), listOf(25.0, 1.25), side = 26.25, bar = 20.0, unit = WeightUnit.Kg)
        assertEquals("26.25 kg a side", BoardText.plates(bar, strings, uk))
        assertEquals("25 + 1.25 · bar 20", BoardText.plateList(bar, strings, uk))
        val pounds = listOf(45.0, 45.0, 10.0)
        val heavy = PlatesView(pounds, listOf(20.4, 20.4, 4.5), side = 100.0, bar = 45.0, unit = WeightUnit.Lb)
        assertEquals("100 lb a side", BoardText.plates(heavy, strings, uk))
        assertEquals("45 + 45 + 10 · bar 45", BoardText.plateList(heavy, strings, uk))
        assertEquals("10 · bar 20", BoardText.plateList(bar.copy(perSide = listOf(10.0)), strings, uk))
    }

    @Test
    fun overTheRest() {
        val rest = BoardRestView(exercise = 2, exercises = 6, name = "Seated leg curl", nextPlates = null)
        assertEquals("Rest · exercise 2 of 6", BoardText.restEyebrow(rest, strings))
        assertEquals("Rest", BoardText.restEyebrow(rest.copy(exercise = null), strings))
        assertEquals("Rest after", BoardText.restTitle(tape, strings))
        assertEquals("Resting", BoardText.restTitle(tape.copy(resting = true), strings))
    }

    @Test
    fun overTheSessionsName() {
        assertEquals("Block week 2", BoardText.tapeEyebrow(tape, strings))
        assertEquals("Block week 2 · Check-in", BoardText.tapeEyebrow(tape.copy(checkIn = true), strings))
        val deload = tape.copy(stage = "deload", blockWeek = null, checkIn = true)
        assertEquals("Deload · Check-in", BoardText.tapeEyebrow(deload, strings))
        assertEquals("Assessment · Check-in", BoardText.tapeEyebrow(deload.copy(stage = "assessment"), strings))
        assertEquals("Today", BoardText.tapeEyebrow(tape.copy(stage = null, blockWeek = null), strings))
    }

    @Test
    fun theSetInFrontOfYou() {
        val warmup = line(TapeLineKind.Set, warmup = true, number = 1, count = 1, target = value(kg(40.0), 5))
        assertEquals("Warm-up 1 of 1 · 40 kg × 5", said(warmup))
        val drop = line(TapeLineKind.Set, number = 3, count = 3, style = SetStyle.DropSet, target = value(kg(45.0), 12))
        assertEquals("Set 3 of 3 · Drop set · 45 kg × 12", said(drop))
        assertEquals("Set 1 of 2 · 45 s", said(line(TapeLineKind.Set, number = 1, count = 2, target = held)))
        val rest = drop.copy(kind = TapeLineKind.RestThenSet, target = null)
        assertEquals("Rest, then set 3 of 3 · Drop set", said(rest))
        val fast = line(TapeLineKind.RestThenSet, fast = true, number = 1, count = 2)
        assertEquals("Rest, then fast 1 of 2", said(fast))
        assertEquals("Rest, then warm-up 1 of 1", said(warmup.copy(kind = TapeLineKind.RestThenSet, target = null)))
    }

    @Test
    fun whatIsStillToDoAndWhatIsDone() {
        val sets = line(TapeLineKind.Sets, sets = 3, reps = 8, load = kg(60.0))
        assertEquals("3 × 8 · 60 kg", said(sets))
        assertEquals("3 × 8", said(sets.copy(load = null)))
        assertEquals("3 × 8 · 20 kg each", said(sets.copy(load = kg(20.0, LoadKind.PerHand))))
        assertEquals("2 × 45 s", said(line(TapeLineKind.Sets, sets = 2, reps = 1, seconds = 45)))
        val styled = line(TapeLineKind.Sets, sets = 3, reps = 12, styled = "3 × 12, then a drop set", load = kg(45.0))
        assertEquals("3 × 12, then a drop set · 45 kg", said(styled))
        assertEquals("20 min · steady", said(line(TapeLineKind.Cardio, words = "20 min · steady")))
        assertEquals("Mobility", said(line(TapeLineKind.Block, words = "Mobility")))
        assertEquals("Mobility test", said(line(TapeLineKind.MobilityTest)))
        assertEquals("Rest, then mobility", said(line(TapeLineKind.RestThenMobility)))
        assertEquals("Rest, then cardio", said(line(TapeLineKind.RestThenCardio)))
        assertEquals("Done", said(line(TapeLineKind.Done)))
        assertEquals("Skipped", said(line(TapeLineKind.Skipped)))
    }

    @Test
    fun aRowReadAloud() {
        val row =
            TapeRowView(
                itemID = "a",
                name = "Bench press",
                startMillis = null,
                warmups = emptyList(),
                ticks = emptyList(),
                line = line(TapeLineKind.Set, number = 2, count = 3, target = value(kg(60.0), 8)),
                current = true,
                shown = true,
                done = false,
            )
        assertEquals("Bench press, Set 2 of 3 · 60 kg × 8, now", BoardText.spoken(row, strings, uk))
        val done = row.copy(line = line(TapeLineKind.Done), current = false, done = true)
        assertEquals("Bench press, Done", BoardText.spoken(done, strings, uk))
    }
}
