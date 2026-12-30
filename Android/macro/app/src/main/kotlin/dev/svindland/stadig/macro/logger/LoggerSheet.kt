package dev.svindland.stadig.macro.logger

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import dev.svindland.stadig.design.HANDLE_ROW
import dev.svindland.stadig.design.HANDLE_WIDTH
import dev.svindland.stadig.design.InkButton
import dev.svindland.stadig.design.SheetFrame
import dev.svindland.stadig.design.UndoPlace
import dev.svindland.stadig.design.ignoringSecondTap
import dev.svindland.stadig.design.rememberRowsFocus
import dev.svindland.stadig.macro.R
import dev.svindland.stadig.macro.amount.amountPage
import dev.svindland.stadig.macro.amount.quickAddPage
import dev.svindland.stadig.macro.composer.ComposerFocus
import dev.svindland.stadig.macro.meals.DeleteMealDialog
import dev.svindland.stadig.macro.meals.MealFoot
import dev.svindland.stadig.macro.meals.MealNameDialog
import dev.svindland.stadig.macro.meals.MealPage
import dev.svindland.stadig.macro.meals.SavedMealFoot
import dev.svindland.stadig.macro.meals.SavedMealPage
import dev.svindland.stadig.macro.shared.LoggerText
import dev.svindland.stadig.macro.shared.MacroAmountViewModel
import dev.svindland.stadig.macro.shared.MacroAppModel
import dev.svindland.stadig.macro.shared.MacroFoodRow
import dev.svindland.stadig.macro.shared.MacroLoggerRow
import dev.svindland.stadig.macro.shared.MacroLoggerRows
import dev.svindland.stadig.macro.shared.MacroLoggerState
import dev.svindland.stadig.macro.shared.MacroLoggerViewModel
import dev.svindland.stadig.macro.shared.MacroMealState
import dev.svindland.stadig.macro.shared.MacroMealViewModel
import dev.svindland.stadig.macro.shared.MacroNumbers
import dev.svindland.stadig.macro.shared.MacroQuickAddViewModel
import dev.svindland.stadig.macro.shared.MealText
import kotlinx.coroutines.flow.first
import dev.svindland.stadig.macro.shared.R as SharedR

/** The pages of the logger's sheet: the search, and over it the clock, the meal so far, a saved meal, a food's amount and calories alone. */
private const val SEARCH = "search"
private const val TIME = "time"
private const val MEAL = "meal"
private const val SAVED_MEAL = "saved meal"
private const val AMOUNT = "amount"
private const val QUICK_ADD = "quick add"

/** How a food of the logger's was found, whichever row it's from, as iOS has it: what its save says for a source. */
private const val FOUND = "search"

/** About how high the field with what's round it and the foot are. Both are a fingertip's height or two, so larger text hardly shows. */
private val FIELD_ROOM = 80.dp
private val FOOT = 118.dp

/** And what does grow with it: what's left of the day, the best match with the next one, that match by itself, and an Undo of two lines. */
private val HEAD = 80.dp
private val ROWS = 130.dp
private val BEST = 72.dp
private val UNDO = 96.dp

/** The field and a row, what's round them, and how wide a sheet has to be to have the field beside its handle. */
private val FIELD_AND_ROW = 110.dp
private val ROUND_THEM = 32.dp
private val WIDE_ENOUGH = 480.dp

/**
 * The logger, a sheet over the tabs, as iOS's (LoggerSheet.swift): where what's added goes and what's left of that day, the rows rising
 * from the field, and at the foot the meal so far, the time and the field. Logging keeps it open for the next food, with Undo over it.
 *
 * The time is picked on a page of its own over the search, and so are a food's amount ([amounts]) and calories alone ([quickAdd]), for the
 * day and the time it logs at, the meal so far and a saved one ([meals]). The bar's word and Back go to the page before, and the search
 * has the keyboard again. So it has once something is logged on one of them, which is the end of the words it was found by. A swipe down
 * closes all of it. [opensOnTime] is a debug launch's.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LoggerSheet(
    model: MacroLoggerViewModel,
    amounts: MacroAmountViewModel,
    quickAdd: MacroQuickAddViewModel,
    meals: MacroMealViewModel,
    app: MacroAppModel,
    opensOnTime: Boolean = false,
) {
    val state by model.state.collectAsStateWithLifecycle()
    val opening = state.opening ?: return
    // Opened again, it's another sheet.
    key(opening) {
        var page by rememberSaveable { mutableStateOf(if (opensOnTime) TIME else SEARCH) }
        val field = rememberTextFieldState(state.words)
        val format = loggerFormat()
        val list = rememberLazyListState()
        val place = remember(list) { ListPlace(list) }
        val screen = state.screen
        val clock = if (page == TIME && screen != null) rememberLoggerClock(screen.time.millis) else null
        val open by meals.state.collectAsStateWithLifecycle()
        val amount = amountPage(amounts)
        val calories = quickAddPage(quickAdd)
        val over = amount ?: calories
        val shown =
            when {
                amount != null -> AMOUNT
                calories != null -> QUICK_ADD
                clock != null -> TIME
                !open.open -> SEARCH
                open.saved != null -> SAVED_MEAL
                else -> MEAL
            }
        val back = {
            when (shown) {
                AMOUNT -> amounts.close()
                QUICK_ADD -> quickAdd.close()
                TIME -> page = SEARCH
                else -> meals.close()
            }
        }
        val close = {
            amounts.close()
            quickAdd.close()
            meals.close()
            model.close()
        }
        // As on iOS: a meal that's been logged or deleted is done with, and the search is there for something else. By the model, since the
        // tap can have been on a sheet that's been made again by now, with another field.
        LaunchedEffect(open.done) {
            if (!open.done) return@LaunchedEffect
            field.clearText()
            meals.took()
        }
        // By its page, also one that was there before the system ended the app; the model hears of one that's tried again after it (`whenIn`).
        LaunchedEffect(over?.done) {
            if (over?.done != true) return@LaunchedEffect
            // A food the catalog hasn't got closes as well, with nothing ever on its page: its words stay.
            val isLogged = amount == null || amounts.state.value?.screen != null
            if (isLogged && !open.open) field.clearText()
            back()
        }
        // The search's by the time it's added: midnight takes the logger to today, and drops the time. Nothing is taken while an Add is out.
        LaunchedEffect(state.day, state.pickedMillis, amount?.isRead, amount?.isOut, calories?.isOut) {
            amounts.logAt(state.day, state.pickedMillis)
            quickAdd.logAt(state.day, state.pickedMillis)
        }
        val mark = MacroNumbers.mark(format.numbers)
        // Midnight takes the logger to today, and what's picked with it, from under a meal's page too.
        LaunchedEffect(meals, state.day, state.pickedMillis) { meals.at(state.day, state.pickedMillis) }
        LaunchedEffect(model, field) { snapshotFlow { field.text.toString() }.collect(model::type) }
        LaunchedEffect(state.logged) {
            val words = state.logged ?: return@LaunchedEffect
            if (field.text.toString() == words) field.clearText()
            model.took(words)
        }
        SheetFrame(
            tag = "logger",
            barLabel =
                over?.barLabel ?: stringResource(
                    when (shown) {
                        TIME -> R.string.log_cancel
                        SAVED_MEAL -> R.string.logger_back
                        else -> R.string.logger_done
                    },
                ),
            barTag =
                over?.barTag ?: when (shown) {
                    TIME -> "timePicker.cancel"
                    MEAL -> "mealSheet.done"
                    SAVED_MEAL -> "savedMeal.back"
                    else -> "logger.done"
                },
            onBar = close,
            onDismiss = close,
            // Not the search's rows, which hold what's theirs.
            step = listOf(open.meal?.foods?.map { it.food.id }, open.meal?.save?.state, over?.step),
            page = shown,
            onBack = back.takeIf { shown != SEARCH },
            // The search has none: its field has the focus as it comes up, and says what it is.
            title =
                over?.title ?: when (shown) {
                    TIME -> screen?.let { LoggerText.eatenAt(it.day, format.strings, format.clock) }
                    MEAL -> stringResource(SharedR.string.meal_eyebrow)
                    SAVED_MEAL -> open.meal?.name
                    else -> null
                },
            onKey = { over?.onKey(it) == true },
            foot = {
                val meal = open.meal
                if (over != null) {
                    over.foot(this)
                } else if (clock != null) {
                    InkButton(
                        stringResource(R.string.logger_done),
                        enabled = true,
                        testTag = "timePicker.done",
                        onClick = {
                            model.pick(clock.hour, clock.minute)
                            back()
                        },
                    )
                } else if (shown == SAVED_MEAL && meal != null) {
                    SavedMealFoot(meal, format, onLog = meals::log)
                } else if (shown == MEAL) {
                    meal?.save?.let { MealFoot(it, onSave = meals::askName, onUpdate = meals::update) }
                }
            },
        ) {
            when {
                over != null -> {
                    over.body(this)
                }

                clock != null && screen != null -> {
                    TimePage(screen, clock, format, onTime = {
                        model.pick(it)
                        back()
                    })
                }

                shown == MEAL || shown == SAVED_MEAL -> {
                    MealPages(
                        open,
                        meals,
                        app,
                        format,
                        onOpen = { food, saved ->
                            if (saved == null) amounts.openLogged(food) else amounts.openInMeal(food, saved)
                        },
                    )
                }

                else -> {
                    SearchPage(
                        state,
                        model,
                        app,
                        field,
                        format,
                        place,
                        onClock = { page = TIME },
                        onMeal = { meals.open(it, state.day, state.pickedMillis) },
                        onAmount = { row, food ->
                            val whenIn = model.whenIn(field.text.toString())
                            amounts.openFood(food, row.fullName, FOUND, state.day, state.pickedMillis, whenIn)
                        },
                        onQuickAdd = {
                            // What's typed goes with it as far as it's calories.
                            val typed = screen?.takeIf { it.text == field.text.toString() }?.quickAdd
                            quickAdd.open(
                                mark,
                                state.day,
                                state.pickedMillis,
                                typed?.kcal.orEmpty(),
                                typed?.name.orEmpty(),
                                model.whenIn(field.text.toString()),
                            )
                        },
                    )
                }
            }
        }
    }
}

/** The meal that's open, with what couldn't be done to it over it, Undo at its foot, and what asks for its name or before it's deleted. */
@Composable
private fun MealPages(
    state: MacroMealState,
    model: MacroMealViewModel,
    app: MacroAppModel,
    format: LoggerFormat,
    onOpen: (food: MacroFoodRow, saved: String?) -> Unit,
) {
    val failed by app.problem.collectAsStateWithLifecycle()
    var deleting by rememberSaveable { mutableStateOf(false) }
    val focus = rememberRowsFocus()
    val meal = state.meal
    val said = failed ?: state.problem
    val problem: @Composable () -> Unit = {
        failed?.let { Problem(loggerFailure(it, app, format)) }
        if (state.problem != null) {
            val words = stringResource(R.string.logger_problem)
            Problem(LoggerProblem(words, "meal.readProblem", onRetry = model::retry, onDismiss = null))
        }
    }
    UndoPlace(Modifier.fillMaxSize()) {
        if (state.saved != null) {
            SavedMealPage(
                state,
                model,
                focus,
                format,
                onOpen = { onOpen(it, state.saved) },
                onDelete = { deleting = true },
                said,
                problem,
            )
        } else {
            MealPage(state, model, focus, format, { onOpen(it, null) }, said, problem)
        }
    }
    if (state.naming && meal != null) {
        val isNew = state.saved == null
        val title = if (isNew) SharedR.string.meal_save else SharedR.string.saved_meal_rename_title
        MealNameDialog(
            stringResource(title),
            note = MealText.nameNote(meal.foods.size, format.strings).takeIf { isNew },
            name = if (isNew) "" else meal.name.orEmpty(),
            suggested = if (isNew) meal.save?.suggestedName.orEmpty() else meal.name.orEmpty(),
            onClose = model::dropName,
            onSave = model::name,
        )
    }
    if (deleting && meal != null) {
        DeleteMealDialog(meal.name.orEmpty(), onClose = { deleting = false }, onDelete = {
            deleting = false
            model.delete()
        })
    }
}

/**
 * What there is to log over the field. The day and the time, and Quick add, are always in sight. What's left of the day and the foot are where
 * the rows have room for them, and else in among the rows. With words typed the best match is next to the field then: it's what Return logs,
 * and goes before the foot, and before the last food's Undo, which waits. On a phone on its side the keyboard leaves about as much as the
 * field, and it goes up beside the handle.
 */
@Composable
private fun SearchPage(
    state: MacroLoggerState,
    model: MacroLoggerViewModel,
    app: MacroAppModel,
    field: TextFieldState,
    format: LoggerFormat,
    place: ListPlace,
    onClock: () -> Unit,
    onMeal: (saved: String?) -> Unit,
    onAmount: (row: MacroLoggerRow, food: String) -> Unit,
    onQuickAdd: () -> Unit,
) = BoxWithConstraints(Modifier.fillMaxSize()) {
    val input = LocalInputModeManager.current
    val held = remember(input) { ComposerFocus(input) }
    val scale = LocalDensity.current.fontScale
    val screen = state.screen
    val typed = field.text.isNotBlank()
    val isLow = maxHeight < ROUND_THEM + FIELD_AND_ROW * scale && maxWidth >= WIDE_ENOUGH
    val top = screen?.takeUnless { isLow }?.let { loggerWhen(it.time, format, maxWidth) }
    val failed by app.problem.collectAsStateWithLifecycle()
    val problems = loggerProblems(state, failed, app, format, model)
    val said = failed ?: state.unpicked?.let { state.failedPicks } ?: state.problem
    val free = maxHeight - (top?.height ?: 0.dp) - FIELD_ROOM - heightOf(problems, maxWidth)
    val pinsFoot = free >= FOOT + ROWS * scale
    val pinsHead = free >= FOOT + (ROWS + HEAD) * scale
    val rowsRoom = free - (if (pinsFoot) FOOT else 0.dp) - (if (pinsHead) HEAD * scale else 0.dp)
    val showsUndo = !typed || rowsRoom >= (BEST + UNDO) * scale
    val head: @Composable () -> Unit = { if (screen != null) LoggerHead(screen, format, onQuickAdd, isLow) }
    val foot: @Composable () -> Unit = {
        LoggerFoot(
            state,
            typed,
            format,
            model,
            onClock,
            onMeal = { onMeal(null) },
            onComplete = {
                field.setTextAndPlaceCursorAtEnd(it)
                held.backToTheField()
            },
        )
    }
    val footIsFirst = !typed && !isLow
    val nextToTheField: @Composable () -> Unit = {
        Column {
            if (problems.isNotEmpty()) LoggerProblems(problems, isLow)
            if (pinsFoot || footIsFirst) foot()
        }
    }
    val rows: @Composable () -> Unit = {
        // They're others by themselves when an answer comes, and under the finger that logged one of them or let go of what's said. From further
        // up they are for all that comes to be said, the same words again too: the list goes to its foot. What's over and beside them isn't, so
        // the arrow logs the moment the last letter is typed.
        val step =
            listOf(
                screen?.groups?.map { group ->
                    group.rows.map { it.key }
                },
                state.logs,
                problems.map { it.shape },
                said,
                isLow,
            )
        Column(Modifier.ignoringSecondTap(step, fromTheFirst = false)) {
            if (pinsHead) head()
            UndoPlace(Modifier.weight(1f), showsUndo) {
                if (screen != null) {
                    LoggerList(
                        screen,
                        format,
                        place,
                        onAdd = { row ->
                            held.backToTheField()
                            model.log(row, field.text.toString())
                        },
                        onOpen = { row ->
                            val food = row.food
                            val meal = row.meal
                            when {
                                row.kind == MacroLoggerRows.QUICK_ADD -> onQuickAdd
                                food != null -> ({ onAmount(row, food) })
                                meal != null -> ({ onMeal(meal) })
                                else -> null
                            }
                        },
                        onQuickAdd,
                        said,
                        under = nextToTheField.takeUnless { pinsFoot || (problems.isEmpty() && !footIsFirst) },
                        afterTheFirst = foot.takeUnless { pinsFoot || footIsFirst },
                        over = head.takeUnless { pinsHead },
                        isLow,
                    )
                } else if (!pinsFoot && problems.isNotEmpty()) {
                    // The first look-up failed: there's no list for it to be in.
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomStart) {
                        Column(Modifier.verticalScroll(rememberScrollState())) { LoggerProblems(problems, isLow) }
                    }
                }
            }
            if (pinsFoot) nextToTheField()
        }
    }
    // Beside the handle, where the day would be, the field says which one it adds to.
    val prompt =
        screen?.takeIf { isLow }?.let { LoggerText.addTo(it.time.day, format.strings, format.clock) }
            ?: stringResource(R.string.logger_search)
    // One around it all: the rows' own can be too low for the message with the keyboard up.
    UndoPlace(Modifier.inTheField(held), showsUndo) {
        Column(Modifier.fillMaxSize()) {
            if (top != null) LoggerTop(top, onQuickAdd)
            RowsAndField(isLow, rows, Modifier.weight(1f)) {
                LoggerField(field, prompt, held, onLog = model::log, isLow)
            }
        }
    }
}

/**
 * The [rows] over the [field], or under it with the field up beside the handle, which is outside of what this has. The field is the same one in
 * both: made again elsewhere it would lose the focus, and with it the keyboard, whose coming up is what puts it there. Where it's low and not
 * wide enough for that, what's round the field gives way, and then the rows.
 */
@Composable
private fun RowsAndField(
    isLow: Boolean,
    rows: @Composable () -> Unit,
    modifier: Modifier,
    field: @Composable () -> Unit,
) = Layout(listOf(rows, field), modifier.fillMaxSize()) { (rows, field), room ->
    val side = 16.dp.roundToPx()
    val across = if (isLow) (room.maxWidth - HANDLE_WIDTH.roundToPx()) / 2 - side else room.maxWidth - 2 * side
    val up = if (isLow) HANDLE_ROW.roundToPx() else 0
    val words = field.single().measure(Constraints(across, across, minHeight = 0, room.maxHeight + up))
    val below = if (isLow) 0 else minOf(side, room.maxHeight - words.height)
    val between = if (isLow) 0 else minOf(8.dp.roundToPx(), room.maxHeight - words.height - below)
    // What's higher than the handle's row goes on under it.
    val takes = if (isLow) maxOf(0, words.height - up) else between + words.height + below
    val list = rows.single().measure(Constraints.fixed(room.maxWidth, room.maxHeight - takes))
    layout(room.maxWidth, room.maxHeight) {
        val top = if (isLow) takes - words.height else room.maxHeight - below - words.height
        list.placeRelative(0, if (isLow) takes else 0)
        words.placeRelative(room.maxWidth - side - across, top)
    }
}

/**
 * The search opens with the field in use, also when it's come back to from the page over it. It has it again when what a key was on goes by
 * itself, as Undo does once it has faded: Android gives the focus to the first thing in the window then, and in a sheet that's the handle,
 * where Enter closes the sheet.
 */
@Composable
private fun Modifier.inTheField(held: ComposerFocus): Modifier {
    val window = LocalWindowInfo.current
    LaunchedEffect(Unit) {
        // A sheet's window has no focus to give until it's up.
        val _ = snapshotFlow { window.isWindowFocused }.first { it }
        held.field.requestFocus()
    }
    LaunchedEffect(held.isOwed) { if (held.isOwed) held.field.requestFocus() }
    val view = LocalView.current
    return onFocusChanged { held.isOverIt(it.hasFocus) }.onPreviewKeyEvent {
        held.hearsAKey(view)
        false
    }
}
