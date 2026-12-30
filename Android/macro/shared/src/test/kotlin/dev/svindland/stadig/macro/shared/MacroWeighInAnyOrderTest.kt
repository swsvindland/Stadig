package dev.svindland.stadig.macro.shared

import androidx.lifecycle.SavedStateHandle
import dev.svindland.stadig.swift.BridgeProblem
import dev.svindland.stadig.swift.BridgeResult
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import java.time.LocalDate
import kotlin.random.Random
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertTrue

/**
 * The weigh-in with everything in any order: typed, stepped, picked and saved, closed and opened again, over answers that are slow or don't
 * come, past midnight and with the unit changed. What's saved is what the sheet said as the button was pressed, however late it goes, and
 * one that couldn't be saved is there to try again until its day has another, and is called what it's saved as.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class MacroWeighInAnyOrderTest {
    private val dispatcher = UnconfinedTestDispatcher()

    @BeforeTest
    fun setMain() {
        Dispatchers.setMain(dispatcher)
    }

    @AfterTest
    fun resetMain() = Dispatchers.resetMain()

    @Test
    fun aSaveIsOfWhatWasOnTheSheet() {
        val wrong = (1..RUNS).mapNotNull { seed -> Life(Random(seed)).run { live(STEPS) }?.let { "$seed: $it" } }
        assertTrue(wrong.isEmpty(), "${wrong.size} of $RUNS, such as ${wrong.minByOrNull { it.length }}")
    }

    /** What the person had in front of them as they pressed the button. */
    private data class Seen(
        val moment: Long,
        val text: String?,
        val unit: String,
        /** A step was still on its way: what it comes to is what's saved, unless it was read in another unit. */
        val steps: Boolean,
    )

    private inner class Life(
        private val random: Random,
    ) {
        private var clock = LocalDate.of(2026, 12, 16).toEpochDay() * DAY + 7 * HOUR
        private var unit = "kg"
        private var revision = 1L
        private val handle = SavedStateHandle()
        private val holds = mutableListOf<CompletableDeferred<Unit>>()
        private val story = mutableListOf<String>()
        private val today get() = LocalDate.ofEpochDay(clock / DAY).toString()
        private val fake =
            FakeMacroAppBridge().also {
                it.statusOf = { status() }
                it.weighInOf = ::read
            }

        /** The records whose saves were answered, in order, and whether they were in. */
        private val answers = mutableListOf<Pair<String, Boolean>>()
        private val bridge =
            object : MacroAppBridge by fake {
                override suspend fun saveWeighIn(
                    save: MacroWeighInSave,
                    nowMillis: Long,
                    zoneId: String,
                ) = fake.saveWeighIn(save, nowMillis, zoneId).also {
                    answers += checkNotNull(save.record) to (it is BridgeResult.Ok)
                    if (it is BridgeResult.Failed) failedAs[save.record] = called(save.text, save.unit, save.dateMillis)
                }
            }
        private val model = MacroAppModel(bridge, { clock }, MutableStateFlow("UTC"), {}, CoroutineScope(dispatcher))
        private val sheet = MacroWeighInViewModel(model, handle)

        /** By the record, as each opening has one of its own. */
        private val seen = mutableMapOf<String, Seen>()
        private val opened = mutableListOf<String>()
        private var record = ""
        private var checked = 0

        /** What each that was sent and has failed was, since its button was last pressed. */
        private val failedAs = mutableMapOf<String, String>()
        private var misnamed: String? = null

        private fun status() =
            MacroAppStatus(onboarded = true, revision = revision, analysis = 1, today = today, supplements = false)

        /** Swift as far as this goes. Its own number says what it's in, and a step from one that was typed is in the unit there is. */
        private fun read(request: MacroWeighInRequest): MacroWeighInScreen {
            val from = request.text ?: "last-$unit"
            return WeightFixtures.SHEET.copy(
                text = if (request.nudge != 0) "$from+" else from.takeIf { request.text == null },
                unit = unit,
                dateMillis = request.dateMillis ?: clock,
                recent = emptyList(),
            )
        }

        fun live(steps: Int): String? {
            repeat(steps) {
                act()
                (wrong() ?: lost() ?: misnamed)?.let { return "$it after ${story.joinToString()}" }
            }
            return null
        }

        private fun act() {
            val shown = sheet.state.value
            val problem = shown?.problem
            when (random.nextInt(14)) {
                0 -> {
                    passes(random.nextLong(HOUR))
                }

                1 -> {
                    passes(DAY - clock % DAY + random.nextLong(8 * HOUR))
                }

                2 -> {
                    changesTheUnit()
                }

                3 -> {
                    slow()
                }

                4, 5 -> {
                    if (holds.isNotEmpty()) told("answered") { holds.removeAt(0).complete(Unit) }
                }

                6 -> {
                    if (shown == null) {
                        opens()
                    } else if (random.nextInt(3) == 0) {
                        told("closed") { sheet.close() }
                    }
                }

                7 -> {
                    if (shown == null) opens() else types()
                }

                8 -> {
                    if (shown != null) told("stepped") { sheet.nudge(1) }
                }

                9 -> {
                    if (shown != null &&
                        random.nextInt(3) == 0
                    ) {
                        told("picked") { sheet.pick(clock - random.nextLong(3 * DAY)) }
                    }
                }

                10, 11 -> {
                    if (shown != null) saves(shown)
                }

                12 -> {
                    if (shown != null && problem != null) onTheSheet(shown, problem)
                }

                else -> {
                    model.problem.value?.let(::atTheRoot)
                }
            }
            if (sheet.state.value?.done == true) told("went down") { sheet.close() }
        }

        private fun told(
            what: String,
            does: () -> Unit,
        ) {
            story += what
            fails()
            does()
        }

        /** Half of what's sent next gets no answer. */
        private fun fails() {
            fake.receipts.clear()
            repeat(ENOUGH) {
                fake.receipts +=
                    if (random.nextBoolean()) BridgeResult.Failed(BridgeProblem.Storage) else BridgeResult.Ok(isIn())
            }
            fake.weighInAnswers.clear()
            if (random.nextInt(6) == 0) fake.weighInAnswers += BridgeResult.Failed(BridgeProblem.Storage)
        }

        private fun isIn() =
            LogFixtures.DELETED.copy(kind = MacroReceipts.WEIGHED_IN, name = null, undo = null, status = status())

        private fun passes(millis: Long) =
            told(if (clock / DAY == (clock + millis) / DAY) "later" else "the next day") {
                clock += millis
                model.refresh()
            }

        private fun changesTheUnit() =
            told("the unit") {
                unit = if (unit == "kg") "lb" else "kg"
                revision += 1
                model.refresh()
            }

        private fun slow() {
            val hold = CompletableDeferred<Unit>()
            if (random.nextBoolean()) fake.writeHold = hold else fake.weighInHold = hold
            holds += hold
            story += "slow"
        }

        private fun opens() =
            told("opened") {
                sheet.open()
                record = checkNotNull(handle.get<String>("weighIn.record"))
                opened += record
            }

        private fun types() = told("typed") { sheet.type("typed-${random.nextInt(3)}") }

        private fun saves(shown: MacroSheetState<MacroWeighInShown>) {
            if (shown.saving || !shown.showsAllThatsSet || shown.screen?.comesTo == null) return
            sees(shown)
            told("saved") { sheet.save { weight, millis -> called(weight.text, weight.unit, millis) } }
        }

        private fun called(
            text: String?,
            unit: String?,
            millis: Long?,
        ) = "$text $unit $millis"

        /** One that was never sent, since a step before it couldn't be read, can only be called what the sheet had. */
        private fun atTheRoot(said: MacroProblem) {
            val before = fake.writes.size
            val was = failedAs.toMap()
            told("again at the root") { model.tryAgain(said) }
            val again = fake.writes.getOrNull(before)?.first as MacroWeighInSave? ?: return
            val failed = was[again.record] ?: return
            if (said.tap?.name != failed) misnamed = "${said.tap?.name} for $failed"
        }

        /** Try again is the button of what's on the sheet then, unless there's something behind it to be read first. */
        private fun onTheSheet(
            shown: MacroSheetState<MacroWeighInShown>,
            problem: MacroProblem,
        ) {
            if (problem.tap != null && !shown.waiting && !shown.saving) sees(shown)
            told(
                "again on the sheet",
            ) { sheet.tryAgain(problem) { weight, millis -> called(weight.text, weight.unit, millis) } }
        }

        private fun sees(shown: MacroSheetState<MacroWeighInShown>) {
            val screen = checkNotNull(shown.screen)
            val comesTo = checkNotNull(screen.comesTo)
            val moment = screen.draft.pickedMillis ?: comesTo.dateMillis
            failedAs -= record
            seen[record] = Seen(moment, screen.draft.text, comesTo.unit, shown.waiting)
        }

        /** What's wrong with what has been sent since. */
        private fun wrong(): String? {
            val sent = fake.writes.drop(checked).map { it.first as MacroWeighInSave }
            checked = fake.writes.size
            return sent.firstNotNullOfOrNull { save ->
                val was = checkNotNull(seen[save.record]) { "Nobody pressed Save" }
                val more = save.text.orEmpty().removePrefix(was.text.orEmpty())
                when {
                    save.dateMillis != was.moment -> "${save.dateMillis} for ${was.moment}"
                    save.unit != was.unit -> "${save.text} in ${save.unit} for ${was.text} in ${was.unit}"
                    more.any { it != '+' } || (more.isNotEmpty() && !was.steps) -> "${save.text} for ${was.text}"
                    else -> null
                }
            }
        }

        /** Whether one that couldn't be saved is gone with nothing of its day in, or is still there to be a second. */
        private fun lost(): String? {
            if (holds.isNotEmpty() || sheet.state.value != null) return null
            var left = 0
            model.letGo { false.also { left += 1 } }
            val unsaved = seen.keys.filter { one -> answers.none { it.first == one && it.second } }
            val toDo = unsaved.count { othersIn(it).isEmpty() }
            val over = unsaved.count(::isOver)
            return when {
                left < toDo -> "$left left of $toDo"
                left > unsaved.size - over -> "$left left with $over of ${unsaved.size} over"
                else -> null
            }
        }

        /** Another is in since it failed. One that failed after that has been said since, and one that never went has no answer to go by. */
        private fun isOver(one: String): Boolean {
            val last = answers.indexOfLast { it.first == one }
            return last >= 0 && othersIn(one).any { it > last }
        }

        /** Where among the [answers] those are that later openings had of the same day. */
        private fun othersIn(one: String): List<Int> {
            val day = checkNotNull(seen[one]).moment / DAY
            val later = opened.drop(opened.indexOf(one) + 1).filter { seen[it]?.moment?.div(DAY) == day }
            return answers.indices.filter { answers[it].second && answers[it].first in later }
        }
    }

    private companion object {
        const val RUNS = 2_000
        const val STEPS = 60
        const val ENOUGH = 8
        const val HOUR = 3_600_000L
        const val DAY = 24 * HOUR
    }
}
