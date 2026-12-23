# Stadig on Android, M5b: logging food and weight in Stadig Macro — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Stadig Macro on an Android phone becomes something to use every day. A person types a meal on Today and it's logged; looks at any day on the Log tab, and moves, copies, repeats or deletes its food; searches the USDA catalog; sets an amount on a keypad; saves a meal and logs it again; catches up a missed day; and weighs in. Every number, rule and record is the Swift code's, the same as on the iPhone.

**Architecture:**
- **Rules move first.** What iOS's `AppModel`, `TodayComposer`, `LoggerSession` and a few views decide moves into packages, with tests. Rules that need only the log go to NutritionEngine. Rules that need the log and the catalog go to a new package, **FoodLogging**, over both. iOS calls the moved code and behaves as before.
- **One handle, whole screens**, as M5a has it: `MacroApp` in `Android/bridge/Sources/MacroCore` answers strict JSON; Kotlin mirrors, view models and words are in `:macro:shared`; Compose is in `:macro:app` and `:design`.
- **A write doesn't wait for the analysis.** iOS saves, shows the food, and analyses behind it. MacroCore does the same in two calls: the write patches the records it holds and answers at once, and `settle` analyses afterwards.
- **Undo is Swift's.** Each answer to a write carries a token. Swift keeps what the last action needs to be taken back.
- **Search runs on the one Swift thread, and is measured.** Task 8 has the budget, and what replaces it if it's missed.

**Tech Stack:** M5a's: Swift 6.4.3, swift-java 0.7.0 (JNI), Kotlin 2.5.0, kotlinx.serialization 1.13.0, Compose BOM 2026.09.00, Navigation 3 1.2.2, lifecycle 2.10.0, Swift Testing, JUnit 4. One new library, from the same BOM: `androidx.compose.material3:material3-adaptive-navigation-suite`, unless Stadig Lift's M2d has added it.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`: "The bridge", "Moving logic out of the iOS app models", "Screens and layouts" (line 236: "Snackbars, not alerts, for undo").

**Builds on:** M5a (`docs/superpowers/plans/2026-12-23-android-m5a-macro-core.md`). Its Tasks 1 to 5 are on `claude/android-macro`; Tasks 6 and 7 weren't built when this was written, so their interfaces are taken from that plan. iOS line numbers are at `9090d6fb`, Android ones at `4dbb5db3`. Earlier work moves some of them, so find code by symbol.

**How claims are marked:** what cites a file and line was read in the code. "(Assumed)" was not checked, and the task that relies on it says what to do if it's wrong. Nothing was built, run or measured for this plan. Every time budget in it is a proposal.

Also read before Task 1: `docs/android.md` whole; `docs/macro.md`'s Today, Log tab and logger parts and its debug arguments; `docs/testing.md`'s "The log path's budget"; M5a's section "A cold checkout", which holds here word for word.

## Global Constraints

From M5a's plan, changed only where a line says "M5b":

- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere, commit messages included.
- No third-party dependencies. The Apple apps use Apple frameworks only. What ships on Android is Google's libraries, Kotlin's and the Swift project's (`stadig.allowed-groups` enforces it), plus the platform's zlib.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. Logic an iOS app model or view holds and Android needs moves into a package first with its body unchanged, and iOS then calls it. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Changing a published shared payload means a schema bump and a migration test. M5b changes none: every record kind here stays at its schema.
- Every user-visible Android string goes in `strings.xml` (M5b: `strings_log.xml`, `strings_logger.xml` and `strings_weight.xml`, so later parts don't meet in one file).
- Interactive elements get `Modifier.testTag` with the iOS identifier.
- Dates pass `now`, `today`, the zone and the calendar in. Many NutritionEngine functions default to `calendar: .current`: MacroCore always passes `Moment.calendar`.
- No reporting: no analytics, crash reporters or ads. No food name, search or weight goes in a log line.
- Kotlin never decodes a record payload and never calculates. Rounding, units, "left" or "over", a share of a ruler: Swift says each. Kotlin words and draws it, and formats a moment as a time in the phone's 12- or 24-hour setting.
- Every Swift call runs on `SwiftThread` (M5b: unless Task 8's measurement sends search to its own thread). An error becomes a `BridgeProblem` a screen can show, never a crash.
- **Contract types have no default values.** An optional is nullable, and a missing key decodes as null. An enum crosses as its `rawValue`, a day as `Day.iso`, an id as `UUID.uuidString`, a moment as milliseconds since 1970. Every type is in a golden file `Android/bridge/Contract/macro-….json`, read by Swift's `MacroContractTests` and Kotlin's `MacroContractTest`. A Swift type and its Kotlin mirror change in the same task.
- Labels a package defines and the engine's sentences cross as strings. Words an iOS view writes go in `strings*.xml`. A sentence put together from facts is built in `:macro:shared`, with a JVM test that pins iOS's English.
- What the person types crosses as text, and Swift reads it. M5b: with `FoodUnits.parseCount`, as every iOS Macro field is read (`Components/Format.swift:97`), not `TypedNumber`, which refuses fractions (X18).
- The Ink look from `:design`, never dynamic colour. Edge to edge, predictive back, readable at 200% font. No dead control, no icon library: marks are vector drawables. No words promise something the build doesn't do.
- Debug launch arguments are read only when `BuildConfig.DEBUG`, from the string-array extra `args`, with iOS's names.
- Swift 6 strict concurrency, zero warnings, `Scripts/build.sh lint` clean. Android Lint's warnings are errors; ktlint clean.
- Swift Testing. Tests are deterministic: fixed dates, fixed zones, seeded randomness.
- Never edit `*.xcodeproj` by hand: change `Scripts/generate-project.py` and run it.
- A change to an Apple app's model or screens builds for every platform it runs on.
- Commit with explicit paths only (`git add -- <paths>`, `git commit -- <paths>`), never `git add -A` or `commit -a`. End every commit message with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`, or the trailer of the model that wrote it.
- Drive the emulator by this checkout's serial (`Scripts/android.sh android_serial phone`), never the first device.

"**The iOS checks**" below means: `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh test <each package touched>`; `Scripts/build.sh unit macro`; `Scripts/build.sh macro`, `macro-watch`, `mac macro`, `vision macro`. "**The Android checks**" means: `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh android-bridge-test`; `Scripts/build.sh android-build`; `android-lint`; `android-connected :macro:app`, and `:design` when it changed.

## What's shared with Stadig Lift, and who builds it first

| Piece | Where | Rule |
|---|---|---|
| The bottom bar | `design/InkTabBar.kt` over `NavigationSuiteScaffold` | Lift's M2d Task 7 plans it inside `:lift:app`. Whoever lands first puts the bar's look in `:design` with this signature, and the other takes it from there. Each app keeps its own tab enum, keys and stacks. |
| A snackbar with Undo | `design/UndoSnackbar.kt` | Lift's M2e Task 8 (P178) plans it in its `RootScreen`. Same rule. Material's long duration; a newer message replaces the older. |
| The page sheet | `:design`, from `lift/session/SheetScaffold.kt:52` (`PageSheet`, `SheetHeading`) | It exists in `:lift:app` as `internal`. Task 7 here moves it to `:design` unchanged and public, and Lift imports it. Tell Lift's controller before starting. |
| `STACKED_FONT_SCALE` = 1.5 | `:design` | Lift has four private copies. Task 7 adds one public constant; Lift's copies go when Lift next touches those files. |
| Sources (the link and its sheet) | `:design`, its DTO in `BridgeSupport`, its mirror in `:swiftcall` | Lift's M2b2 Task 4 builds it. If M5a hasn't already shown it, Task 7 here adds `onboarding.sources` and `today.sources`. If Lift's isn't on the branch yet, both stay listed as owed. Macro never writes a second one. |
| Steppers that repeat while held, the double-tap guard | `:design` | Lift's M2b2 Task 1, and M5a Task 5's fix. Use what's there on the day. |

M5a's plan said it doesn't edit `Android/design`. M5b does, in the files named above and no others.

## What iOS shows, and where each thing goes

A compact iPhone only. "T7" is Task 7. Paths are under `Apps/MacroTrack/iOS/`.

### The shell

| iOS | M5b |
|---|---|
| Tabs Today and Log (`App/RootView.swift`) | T7 |
| Tabs Supplements, Plan, Progress | M5e, M5c, M5d: each part adds its own tab with its page, so there's no dead tab (X25) |
| Leaving the Log tab puts it back on today, clears the selection and retakes the chips' order (`AppModel.tab`'s `didSet`) | T7; the selection T11 |
| Ten minutes away puts the Log tab back on today, unless a logger is open or foods are picked (`AppModel.swift:1080-1100`) | T7 |
| The toast with Undo (`Toast`, `AppModel.swift:83-122`), 4 seconds | T7, a snackbar at Material's long duration (X21) |
| Failure toasts "Couldn't save X", "Couldn't save N foods" (1334) | T7 |
| The composer at the foot of every tab (`Composer/TabComposer.swift`) | T8, on both tabs |
| The logger, the weigh-in and the amount as sheets over any tab | T10, T12, T9 |
| Sidebar, inspector, keyboard commands, the Mac's menu bar, drag and drop | M5k, wide layouts; M7 for what only a desktop has |

### Today (`Today/TodayView.swift:90-106`)

| iOS | M5b |
|---|---|
| Header, hero, This week | M5a. T7 makes a day of This week a button that opens it on the Log tab |
| Settings gear `today.settings` | M5g. No button until then |
| Up next (`Today/UpNextSection.swift`) | T12, three of its eleven kinds; the table below |
| Weight tile (`Today/GlanceTiles.swift:126-160`) | T12 |
| Water, Supplements and Last meal tiles | M5e |
| This week's food quality card, Your shape | M5d |
| Drinks | M5e |
| Sources | M5a, or T7 (above) |
| "Done logging today?" (`TodayView.swift:287-331`) | T12 |
| Pull to refresh | M5j: it reads Health, and nothing else on the page needs it |

Up next's kinds, each shown only when Android has its action (X26):

| Kind and action | M5b |
|---|---|
| Catch up, "Catch up" | T12: opens yesterday on the Log tab |
| What fits tonight, "Log" | T12 |
| Protein behind, "Log" | T12: opens the logger |
| The check-in, "Got it" and its three questions; Plan check, the plan ready or wanting a look, a deload's decision, goals changed | M5c |
| The meal plan's meal, "Log" | M5f |
| A nutrient over its limit, "Not now" | M5d, with nutrient hiding |
| Connect Apple Health | Never on Android. M5j decides what Health Connect says |

### The composer (`Composer/`)

| iOS | M5b |
|---|---|
| The field, `today.composer` and `tab.composer`; Return logs everything typed | T8 |
| Up to three matches, the best nearest the field with its key, `….match.<i>` | T8 |
| "Also logging" chips for the parts before it (`ComposerViews.swift:136`) | T8 |
| Up to four one-tap foods, "Usually around now" or "Goes with chicken", `….usual.<i>` | T8 |
| The typing header, "1,601 → 1,511 kcal left" (`TypingHeader.swift`) | T8 |
| "Add food to Tuesday" on another day (`TodayComposer.swift:270-274`) | T8 |
| "Quick add 500 kcal"; "Find “words”" when nothing matches | T8; Find opens the logger with the words, T10 |
| Estimates worked out in place, `Looks right` | M5i. iOS without Apple's model says "Find" here too, and Android is that case |
| Camera and microphone in the empty field | M5h and M5i. No buttons; the keyboard's own dictation works in the field |

### The Log tab (`Log/LogTab.swift`, `Log/MealCards.swift`)

| iOS | M5b |
|---|---|
| Header with the day over "Log"; "Today" `log.backToToday`; the calendar `log.title` and its sheet | T7 |
| The week strip, five days back to tomorrow, `log.day` | T7 |
| The day's line, `log.left`, over a thin ruler (383-476) | T7 |
| "Log all N" `catchUp.logAll` | T7 |
| Meal cards, their food rows, "later" | T7 |
| A gap badge `log.gap` | M5e: it shows only while meal timing is on |
| The meal's menu `log.mealMenu`: Add to, Repeat Now, Remove | T7; Select T11; Save as meal and Update T11 |
| Open hours, "Add at", "More", "Earlier", "Later" | T7 |
| The Now row with Log Again chips `log.again`, `log.againMeal` | T7 |
| A usual meal in dashes, `catchUp.time`, `catchUp.log` | T7 |
| The meal plan's meal in dashes (`PlanMealCard`) | M5f |
| Swipe to Delete, swipe for Again | T7 |
| Tap a food for its amount | T9 |
| Hold to select; the selection bar; To Dates | T11 |
| "How complete is this day?" under a past day | T12 |
| A past day's meal timing, doses and drinks (`PastDayTrackers`, 531) | M5e |
| Hours with columns, the Sort menu, the logger's pane | M5k |

### The logger (`Log/LoggerSheet.swift`, `LoggerSearch.swift`, `LoggerComposer.swift`)

| iOS | M5b |
|---|---|
| Search: typed foods, meals and quick add; the suggestion groups with nothing typed | T10 |
| "Favorites" and "My foods" groups | The rows are built in T5 and T10, and are empty until M5g writes such records (X29) |
| "Log again", "My meals", "Same as yesterday" | T10; a saved meal's page T11 |
| Suggestions for the word being typed (`SearchCompletions.swift`) | T10. Their order by Apple's model is M5i's |
| No matches | T10, with other words: "Try fewer words, or add just the calories." (X28) |
| The time chips, the clock, "Eaten at" | T10 |
| The meal so far (`MealTray`) | T10; its sheet T11 |
| Quick Add | T9 |
| Scan a barcode, camera, photo library, label | M5h |
| Describe, and the review of what a model saw | M5i |
| Packaged foods | M5h. Under search results, once: "Packaged foods aren't in this version. Quick add takes the numbers on a label." |

### Sheets

| iOS | M5b |
|---|---|
| Amount (`Log/AmountPanel.swift`): amount, ruler, choices, units, numbers, keypad | T9 |
| Its star `portion.favorite` and pencil `portion.editFood` | M5g. Neither is drawn |
| Its fold of vitamins and minerals (`PortionNutrients`) | M5d, which brings nutrient words to Android |
| "Eaten" and Delete for a logged food | T9 |
| Move and Copy in it | T11 |
| Weigh in (`Log/Editors.swift:132-277`) | T12. A Health reading's heart comes with M5j |
| Saved meal, the meal so far, Save as Meal | T11 |

One thing the request lists isn't in iOS: a food's own name edited for one entry. No screen changes a logged entry's name. `FoodEditor` (`Log/FoodEditor.swift:114-131`) renames the food as a correction, "Foods already logged keep theirs". That is M5g's, and this plan adds nothing in its place.

## What moves out of the iOS app

Bodies move unchanged but for what they read from `model`, which becomes parameters. iOS's methods stay as one-line callers, so its views and tests don't change. All of this is Tasks 2 to 5, which touch nothing under `Android/`.

**Why two packages.** NutritionEngine can't depend on FoodDatabase: the Watch app links NutritionEngine (`Scripts/generate-project.py:305-311`) and would carry the food catalog with it. What needs a `Food` or a `PortionUnit` goes to FoodLogging. What needs only entries stays in NutritionEngine, where the Watch app and the widgets can use it later.

| From | What | To | Task |
|---|---|---|---|
| `App/AppModel.swift:1395-1410, 1449-1455` | `edited`, `restore`, `bringBack`: the stamps of an edit, an Undo and a delete taken back | NutritionEngine `EntryEdits` | 2 |
| `Log/SelectionModel.swift:61-119` | where a move or a copy puts each food, many days included | NutritionEngine `FoodMove` | 2 |
| `App/AppModel.swift:1283-1295`; `Log/LoggerSheet.swift:374-411` | the time food is logged at; the time chips; a picked time that means last night | NutritionEngine `LogTime` | 2 |
| `App/AppModel.swift:1473-1476, 1487-1498`; `Log/CatchUpModel.swift:7-47` | suggestions for a time; what's still to catch up; the usual times to pick; a meal's name | NutritionEngine `TimedSuggestions`, `UsualMeals`, `SavedMeals` | 2 |
| `Log/SavedMealsModel.swift:8-52, 61-107` | a meal new, saved or changed; the now line's meals; saving, renaming, changing one food | NutritionEngine `SavedMealEdits`, `NowLineMeal` | 2 |
| `App/AppModel.swift:1341-1342` | calories, or caffeine for a drink with next to none, after "Logged …" | NutritionEngine `LoggedAmount` | 2 |
| `Today/ThreadRows.swift:40-54` | a food row's line and the macro it's most of (not its colour) | NutritionEngine `FoodRowFacts` | 2 |
| `Log/LogTab.swift:434-450` | the day's line | NutritionEngine `DaySummary` | 3 |
| `App/AppModel.swift:1568-1575`; `Today/TodayView.swift:292-330` | a day marked done; which choices it offers | NutritionEngine `DayStateEdit` | 3 |
| `Log/Editors.swift:169-172, 260-276`; `App/AppModel.swift:1604-1631` | a weigh-in's step, start, limits; ignoring and deleting one | NutritionEngine `WeighInForm` | 3 |
| `Today/TodayModel.swift:15-18, 136-139, 153-158`; `Today/GlanceTiles.swift:42-60` | the Weight tile's facts and its verdict's words | NutritionEngine `WeightGlance` | 3 |
| `Today/TodayModel.swift:102-116` | what's left tonight | NutritionEngine `WhatFits` | 3 |
| `App/AppModel.swift:902-914, 943-955, 1299-1321`; `Log/AmountModel.swift:162-185` | an entry from a food and an amount; corrections put in; an entry at a new amount | FoodLogging `FoodEntries` | 4 |
| `App/AppModel.swift:963-1015` | the person's foods by how often and how lately, with the last portion | FoodLogging `PersonalFoods` | 4 |
| `Log/AmountModel.swift:39-113, 118-150, 188-207` | `AmountDraft`, how it opens, what it saves, the 0.5–2× choices | FoodLogging `AmountDraft`, `AmountChoices` | 4 |
| `Log/Editors.swift:80-87`; `App/AppModel.swift:1502-1509` | quick add's calories and its entry | FoodLogging `QuickAdd` | 4 |
| `Composer/TodayComposer.swift:113-159, 164-205, 239-253, 278-357` | what the composer's words come to, what Return logs, the text kept, the tiles | FoodLogging `ComposerReading`, `ComposerSubmission`, `ComposerTiles` | 5 |
| `Log/LoggerSession.swift:108-166`; `Log/LoggerSearch.swift:50-139`; `Log/SearchCompletions.swift:7-11` | what's typed in the logger, its portion, its groups, the suggested words | FoodLogging `LoggerWords`, `LoggerList` | 5 |

Not moved, with why:
- `Foods/FoodSearchReturn.swift` (a Return held until its rows arrive). Android does the search and the logging in one call (X24).
- `App/StoredRecords.swift` (own foods, favourites, corrections). Their ids need SHA-256, which Lift's M2e moves. M5g takes them.
- `putAwayCheckIn`, `answer`, the plan's actions: M5c, as the notes have it.
- `LogSelection` and its toggles (`SelectionModel.swift:7-57`): which rows are ticked is the screen's state on both platforms (X33). iOS's keeps its own, and takes its `Intent` from `FoodMove`.

## What Android writes

| Kind | When | Id and stamp, as iOS has them |
|---|---|---|
| `FoodEntry` (new) | logged, copied, repeated, quick add | A new UUID. `day` from the date in the call's zone. `loggedAt` and `updatedAt` as `FoodEntry.init` sets them, then `LogAgain.settled` for a batch. `source`: `.search` from search and the composer, `.recent` from Log Again, `.copied` from Again, Repeat and copies, `.quickAdd`. |
| `FoodEntry` (edited) | amount, time, move | The same id. `FoodEntry.edited(at:calendar:change:)`: `updatedAt` is the later of now and the stored stamp plus 1 ms; `loggedAt` stays. |
| `FoodEntry` (deleted) | delete, Undo of a log | A tombstone from `RecordDatabase.delete(_:ids:now:)`. |
| `FoodEntry` (brought back) | Undo of a delete | The same id, `EntryEdits.broughtBack`: stamped now, after the tombstone; `loggedAt` as first logged. |
| `SavedMeal` | save, rename, change, Undo | A new UUID when made; stamped as `SavedMealsModel.swift:102-104`. |
| `DayStatus` | done logging | The day's first record's id, else a new UUID; the day's other records deleted (`AppModel.swift:1568-1575`). |
| `WeighIn` | weigh in, ignore, delete | A new UUID; ignoring sets `excluded` and the stamp. Only a manual one is deleted. |

**A new entry's day.** `FoodEntry.init(day: nil)` and `LogAgain.copy` take the day from the process's zone. MacroCore puts every new entry through one function that sets `day` from `Moment.zone`, so a test in New York passes on a Mac in Oslo.

**A repeated tap.** Each tap on a + logs again, as iOS does ("another tap logs it again", `SavedMealsModel.swift:53`). What must never double is one action sent twice: a retry after a problem, or a second tap on a sheet's button while the sheet goes down. Every write request carries `action`, a UUID Kotlin makes once for a tap or once for an open sheet. MacroCore keeps the answers of the last 32 actions, and answers a repeated one with the answer it gave (X22). A second Delete finds nothing and says so with `kind: "nothing"`. A second Undo of one token does the same.

**A row that was skipped, and one that failed.** Task 1 settles what `RecordDatabase` answers; Task 6 uses it:
- The call throws: nothing of the batch was written. Kotlin gets `Failed(Storage)` or `Failed(NewerData)`, the screen keeps what was typed, and the snackbar says "Couldn't save Yogurt, Greek, plain, nonfat" (iOS uses the whole name here) with Try again, which sends the same action.
- The call answers, and a row is missing from what it stored: the database skipped it, and its outcome says why (its id is taken by a newer copy, that copy is from a newer app, or the row couldn't be encoded). Trying again would skip it again, so there's no Try again. `foods` in the receipt counts what was stored. With none stored, the receipt's kind is `notSaved` and the words are iOS's "Couldn't save …".

## Typed amounts

- **The keypad** (T9) holds what iOS's holds: digits, one decimal mark, ½ ¼ ¾ ⅓, delete; six whole digits and two decimals (`AmountEntry.swift:30-33`). The mark's key and the numeral show the locale's separator (`AmountEntry.display(locale:)`); the state that crosses keeps ".". The fraction keys are off while the unit is fine-grained (`unit.isFine`: grams, millilitres). It can't hold a wrong number: at nothing or 0 the numeral shows "0" and Add is off.
- **Units** are `FoodUnits.units(for:)`'s, the one it opened in first. Changing the unit converts an amount that was offered and keeps one that was typed (`AmountEntry.swift:20-22`).
- **In words** (composer and logger): "2 eggs", "chick 200", "oats 1 cup", "1½ cups rice", read by `AddFoodText` and turned into a unit of that food by the moved `portion(_:food:usual:)`. Ounces of a drink are fluid ounces. A unit the food can't be counted in falls back to the usual amount.
- **Fields** (Quick add, Weigh in): the phone's decimal keyboard, read by `FoodUnits.parseCount`: "82,5", "82.5", ".5", "1½", "1 1/2" and other scripts' digits.
- **A number it can't read** looks as it does on iOS. In Weigh in, Save is off. In Quick add it counts as 0, so the button says what will be logged ("Add 0 kcal", off while calories and protein are both 0). There's no red field in either. iOS's silence in Quick add is on the list of iOS findings.

## Search, and the one Swift thread

**How a query crosses.** The view model holds the text. Each change cancels the job before it (`collectLatest`), and does two things:
1. At once, `composer` or `logger` with `search: false`. Swift reads the words and answers from the person's own foods and the answers it has kept. The catalog isn't touched.
2. After iOS's 90 ms (`TodayComposer.swift:99`, `LoggerSession.swift:68`), the same call with `search: true`. Swift searches for the words it has no answer to, and keeps up to 40 answers. A write that changes the person's foods drops them.

**What cancels an older one.** `swiftCall` is `withContext(SwiftThread.dispatcher)`: a call still queued when its job is cancelled never runs. One that has begun runs to its end, and its answer is dropped. Each answer carries the text it was for, and the view model uses only the answer for the text on screen. So at most one search runs and one waits.

**How long it holds the thread.** One search at most, since a queued one is dropped. A tap on + waits for the search under way. `FoodCatalog.search` splits its work over the cores (`Search/CatalogSearch.swift:166, 961`) and also looks ahead on a background queue (993), so the time is not the CPU time.

**The budget (proposed), and how it's measured.** Task 6 adds `OPTIMIZED=1`, which builds the debug app's Swift with `-c release` (a debug build of Swift runs several times slower than what ships; `docs/testing.md` says the same of iOS's). Task 6 also adds `LogTimingTest`, a device test that only runs when asked and fails on nothing but a missing number, as iOS's `LogPathBenchmarkTests` does. It runs over the sample person and over `LongHistory(years: 5)` (about 21,900 entries) and prints p50, p95 and the longest:

| Call | p95 on the emulator |
|---|---|
| `composer` or `logger`, `search: false` | 16 ms |
| the same, `search: true`: a list of 40 queries typed letter by letter, from cold and from warm | 100 ms, and none over 250 ms |
| a key on the keypad | 16 ms |
| log one food, until its answer | 50 ms |
| the Log tab's day | 30 ms |
| `settle` | 400 ms |

An emulator on a Mac is quicker than a phone. The numbers go in `agent-docs/verification.md`, with "emulator, not a phone" beside them, and the owner is asked for one run on a phone.

**If search misses it**, Task 8 does this before it's called done, in this order:
1. Call `prewarm()` once after the first status, if the misses are only the first searches.
2. Put search on a second thread. `MacroFoodSearch`, a second public class in MacroCore, opens `FoodCatalog` alone (the class is `Sendable` and locks its own caches; read-only) and answers `searchJSON(query:limit:)` with food ids and scores. The person's foods reach it as JSON from `MacroApp.personalFoodsJSON()`, sent when they change. `MacroApp` then takes the answers as input. In `:swiftcall`, `SwiftThread` gains a sibling and `SwiftHandle` is told which thread is its own. The rule that `setenv` never races `getenv` (`SwiftThread.kt:12-14`) still has to hold: nothing in `Search/` or `Catalog/` names a time zone, a calendar or a locale (checked by grep), but Foundation's own string calls weren't checked. So `DeviceZone` waits for the search thread to be idle before it changes `TZ`.
3. Record which of the two it took, with the numbers, as X19's outcome.

**If `settle` misses it:** wait until 500 ms after the last call that came from typing or the keypad. If that isn't enough, say so in the report and leave the analysis's own cost to M7. Don't move the analysis to another thread: it reads the process's zone.

## Long histories

Nothing about a long history crosses the bridge. Swift holds the records; the screens get a day, a list with iOS's limits, or numbers:

- the Log tab: one day and seven days' "logged or not", about 10 KB for twelve foods;
- the composer: 3 matches and 4 tiles; the logger: 60 foods, 20 meals, 12 to log again, 20 favourites, 30 own foods, about 20 KB at most;
- Weigh in: the last 10 readings.

What a write costs inside Swift is the risk. Today `MacroApp.save` marks everything stale, and the next call reads and decodes every record of every kind (`MacroApp.swift`, `reload`). At five years that is some 21,900 entries for one coffee. Task 6 patches the records it holds instead, as iOS does (`AppModel.swift:539-558`).

## New calls and screens, in one place

`MacroApp` gains these public methods, each `(…, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String`, and `MacroAppBridge` one `suspend fun` for each, returning `BridgeResult<T>`:

| Swift | Kotlin | Answer | Golden file | Task |
|---|---|---|---|---|
| `settleJSON()` | `settle()` | `MacroAppStatus` (gains `analysis: Int`) | `macro-app-status` | 6 |
| `logDayJSON(requestJSON:)` | `logDay(MacroLogRequest)` | `MacroLogDay` | `macro-log-request`, `macro-log-day`, `macro-log-day-past` | 6 |
| `logAgainJSON(requestJSON:)` | `logAgain(MacroAgainRequest)` | `MacroReceipt` | `macro-again-request`, `macro-receipt` | 6 |
| `deleteFoodsJSON(requestJSON:)` | `deleteFoods(MacroFoodsRequest)` | `MacroReceipt` | `macro-foods-request`, `macro-receipt-deleted` | 6 |
| `undoJSON(token:)` | `undo(token: Int)` | `MacroReceipt` | | 6 |
| `composerJSON(requestJSON:)` | `composer(MacroComposerRequest)` | `MacroComposerScreen` | `macro-composer-request`, `macro-composer`, `macro-composer-empty` | 8 |
| `composerLogJSON(requestJSON:)` | `composerLog(MacroComposerLog)` | `MacroComposerLogged` | `macro-composer-log`, `macro-composer-logged` | 8 |
| `amountJSON(requestJSON:)` | `amount(MacroAmountRequest)` | `MacroAmountScreen` | `macro-amount-request`, `macro-amount-screen`, `macro-amount-screen-entry` | 9 |
| `saveAmountJSON(requestJSON:)` | `saveAmount(MacroAmountSave)` | `MacroReceipt` | `macro-amount-save` | 9 |
| `quickAddJSON(requestJSON:)` | `quickAdd(MacroQuickAdd)` | `MacroQuickAddScreen` | `macro-quick-add`, `macro-quick-add-screen` | 9 |
| `saveQuickAddJSON(requestJSON:)` | `saveQuickAdd(MacroQuickAdd)` | `MacroReceipt` | | 9 |
| `loggerJSON(requestJSON:)` | `logger(MacroLoggerRequest)` | `MacroLoggerScreen` | `macro-logger-request`, `macro-logger-typed`, `macro-logger-empty` | 10 |
| `loggerAddJSON(requestJSON:)` | `loggerAdd(MacroLoggerAdd)` | `MacroReceipt` | `macro-logger-add` | 10 |
| `loggerTimeJSON(requestJSON:)` | `loggerTime(MacroPickedTime)` | `MacroLoggerTime` | `macro-picked-time`, `macro-logger-time` | 10 |
| `placeFoodsJSON(requestJSON:)` | `placeFoods(MacroPlaceRequest)` | `MacroReceipt` | `macro-place-request`, `macro-receipt-moved` | 11 |
| `mealJSON(requestJSON:)` | `meal(MacroMealRequest)` | `MacroMealScreen` | `macro-meal-request`, `macro-meal-saved`, `macro-meal-so-far` | 11 |
| `changeMealJSON(requestJSON:)` | `changeMeal(MacroMealChange)` | `MacroReceipt` | `macro-meal-change` | 11 |
| `todayMoreJSON()` | `todayMore()` | `MacroTodayMore` | `macro-today-more`, `macro-today-more-weighed` | 12 |
| `logFitsJSON(requestJSON:)` | `logFits(MacroFitsRequest)` | `MacroReceipt` | `macro-fits-request` | 12 |
| `dayStateJSON(requestJSON:)` | `setDayState(MacroDayStateRequest)` | `MacroAppStatus` | `macro-day-state-request` | 12 |
| `weighInJSON(requestJSON:)` | `weighIn(MacroWeighInRequest)` | `MacroWeighInScreen` | `macro-weigh-in-request`, `macro-weigh-in` | 12 |
| `saveWeighInJSON(requestJSON:)` | `saveWeighIn(MacroWeighInSave)` | `MacroReceipt` | `macro-weigh-in-save` | 12 |
| `releaseMemory()` (no answer) | `releaseMemory()` | none | | 8 |

The small types inside them, field by field:

| Type | Fields |
|---|---|
| `MacroStripDay` | `day: String`, `logged: Bool` |
| `MacroDaySummary` | `kcal: Int`, `reading: String` (left, over, eaten, logged, planned), `protein: Int?`, `proteinOver: Bool`, `planned: Int?`, `fraction: Double?` |
| `MacroCatchUpAll` | `meals: Int`, `kcal: Int` |
| `MacroWeight` | `text: String` (rounded in the person's unit, "." as the mark; Kotlin writes the locale's), `unit: String` ("kg", "lb") |
| `MacroTypingHeader` | `reading: String` (left, logged), `now: Int`, `after: Int?`, `fraction: Double?`, `protein: Int?`, `carbs: Int?`, `fat: Int?` (grams left after it, never below 0) |
| `MacroComposerPart` | `text: String`, `name: String?`, `amount: String?`, `kcal: Int?`, `unmatched: Bool` |
| `MacroTile` | `id: String`, `name: String`, `amount: String`, `kcal: Int`, `marker: String` |
| `MacroAmountChoice` | `value: Double`, `label: String`, `chosen: Bool` |
| `MacroAmountRuler` | `value: Double`, `most: Double`, `step: Double`, `label: String` |
| `MacroMealFood` | `row: MacroFoodRow`, `kept: Bool` |
| `MacroWeighInRow` | `id: String`, `day: String`, `weight: MacroWeight`, `ignored: Bool`, `canDelete: Bool` |

The calls sit in files of their own, `MacroApp+Log.swift`, `+Composer`, `+Amount`, `+Logger`, `+Meals` and `+TodayMore`, with contracts beside them (`LogContract.swift` and so on). On the Kotlin side they are small interfaces (`MacroLogBridge`, `MacroFoodBridge`, `MacroWeightBridge`) that `RealMacroAppBridge` implements, so M5c to M5f don't meet in one file.

## Order, and what can run side by side

```
1  what a write did (SystemRecords) ───────────┐
2 → 3 → 4 → 5  the rules, out of the iOS app ──┤
                                               6  the log path in MacroCore
                                               7  tabs, Undo and the Log tab
                                               ├─ 8  the composer and search
                                               ├─ 9  the amount and quick add
                                               └─ 12 Today and the weigh-in
                                               10 the logger (after 8 and 9)
                                               11 moving, copying, saved meals (after 10)
```

- **Task 1** runs beside 2 and can start today. **Tasks 2 to 5** are one lane, one after another: each edits `App/AppModel.swift`. M5a's Tasks 6 and 7 edit it too, and Task 3 here uses `DayIntake` from M5a's Task 7. So the lane starts from M5a's Task 7, or Task 2 starts now and rebases once.
- **Task 6** needs 1 and 2. **Task 7** needs 6 and M5a's Task 7. 3, 4 and 5 can still be under way while 6 and 7 are built.
- After 7, **8** (needs 5), **9** (needs 4) and **12** (needs 3) run side by side in three worktrees. They meet in `RealMacroAppBridge.kt`, `MainScreen.kt` and `LaunchArguments.kt`, a few lines each.
- The controller's gate follows Task 12 and whatever finished last.

---

### Task 1: What a write did

**Files:**
- Modify: `Packages/SystemRecords/Sources/SQLiteStore/RecordDatabase.swift` (`save` 119, `insert` 160, `version(_:)` 290)
- Test: `Packages/SystemRecords/Tests/SystemRecordsTests/RecordDatabaseTests.swift`; `RecordDatabaseParityTests.swift`
- Modify: `docs/android.md` (the store's paragraph)

**Interfaces produced:**
```swift
/// What a write did with one record.
public enum RecordOutcome: Hashable, Sendable {
    case written
    case notNewer             // the stored copy is as new or newer, a deletion included
    case newerSchemaStored    // the stored copy is from a newer version of the app
    case notEncoded           // the record couldn't be written as JSON
}
/// Records just made, as stored, and what happened to the ones that weren't.
public struct RecordInsert<Record: StoredRecord>: Sendable {
    public var stored: [Record]
    public var skipped: [UUID: RecordOutcome]
}
@discardableResult public func save<T: StoredRecord>(_ records: [T]) throws(SystemStoreError) -> [UUID: RecordOutcome]
@discardableResult public func insert<T: StoredRecord>(_ records: [T]) throws(SystemStoreError) -> RecordInsert<T>
```
- The contract, in `insert`'s comment: **a throw means nothing of the batch was written; an answer means the rest was, and every record is in `stored` or in `skipped`.**
- What is written doesn't change, only what's reported. No source calls `insert` today (checked); its two tests change with it.
- `Int(row.int(3))` traps on a 32-bit phone (`armeabi-v7a`, which the release packs) if a file holds a version past `Int32`. It becomes `Int(exactly:) ?? Int.max`: such a row then reads as a newer app's, isn't shown, and isn't written over.

**Tests first:**
- `everyRecordIsStoredOrSkipped`: a fresh id, a taken id with an older stamp, one over a newer schema, and one with a NaN → `written` in `stored`, the other three in `skipped` by reason.
- `aSaveSaysWhatItIgnored`.
- `aFailedCommitThrowsAndWritesNothing`: with the store's existing way of failing a commit in tests.
- `aVersionTooBigReadsAsNewer`, on the helper that turns the column into an `Int`, with `Int64.max`. On a 64-bit Mac this proves the rule and not the trap; no emulator here runs 32-bit code.
- Parity with `RecordStore`, `insertsReadTheSame`: fresh ids → the same records from both; a taken id → `all` reads the same newest record from both, though `RecordStore` answers with the record and keeps two rows, and `RecordDatabase` answers `notNewer` and keeps one; a record that can't be encoded → both store the rest.

**Run:** `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh test SystemRecords`, `SystemStore`; `Scripts/build.sh unit lift`, `unit macro`; `Scripts/build.sh ios`, `watch`, `macro`, `macro-watch`; `STRICT=1 Scripts/build.sh android-bridge-test`; `Scripts/build.sh android-test SystemRecords`.

**Commit:** "Have the Android store say which records a write skipped, and why"

---

### Task 2: The log's rules into NutritionEngine

**Files:**
- Create in `Packages/NutritionEngine/Sources/NutritionEngine/`: `EntryEdits.swift`, `FoodMove.swift`, `LogTime.swift`, `TimedSuggestions.swift`, `SavedMealEdits.swift`, `FoodRowFacts.swift`; a test file for each
- Modify: `UsualMeals.swift`, `Meals.swift` (one function each)
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift`, `Log/{SelectionModel,CatchUpModel,SavedMealsModel,LoggerSheet,LoggerComposer}.swift`, `Today/ThreadRows.swift`
- Modify: `docs/package-tests.md`

**Interfaces produced:**
```swift
public enum EntryEdits {
    public static func edited(_ edits: [FoodEntry], over stored: [FoodEntry], at now: Date, calendar: Calendar) -> [FoodEntry]
    /// As they were, each on the day it was on, stamped now.
    public static func restored(_ versions: [FoodEntry], over stored: [FoodEntry], at now: Date, calendar: Calendar) -> [FoodEntry]
    public static func broughtBack(_ deleted: [FoodEntry], at now: Date, calendar: Calendar) -> [FoodEntry]
}
/// Where a move or a copy puts each food: `moved` at their new times, `copies` as new entries.
public struct FoodMove: Hashable, Sendable {
    public enum Intent: String, Sendable { case move, copy }
    public var moved: [FoodEntry]; public var copies: [FoodEntry]
    public init(_ chosen: [FoodEntry], _ intent: Intent, to placement: Placement, calendar: Calendar)
    public init(_ chosen: [FoodEntry], _ intent: Intent, on days: [Day], calendar: Calendar)
}
public enum LogTime {
    public static let recent = [30, 60, 120]; public static let lastNight: TimeInterval
    public enum Label: Hashable, Sendable { case now, ago(minutes: Int), at(Date), onDay(Date) }
    public static func date(picked: Date?, day: Day, today: Day, now: Date, calendar: Calendar) -> Date
    public static func onDay(_ day: Day, at time: Date, calendar: Calendar) -> Date
    public static func label(picked: Date?, day: Day, today: Day, now: Date, calendar: Calendar) -> Label
    public static func nearest(_ picked: Date, now: Date, calendar: Calendar) -> Date
}
public struct TimedSuggestions: Sendable {
    public var time: Date; public var logAgain: [LogAgainItem]; public var meals: [MealSuggestion]; public var usual: Moment?
    public init(at time: Date, now: Date, today: Day, entries: [FoodEntry], asLogged: [FoodEntry], meals: [SavedMeal], calendar: Calendar)
}
public enum MealSaveState: Hashable, Sendable { case new, saved(SavedMeal), changed(SavedMeal) }
public enum NowLineMeal: Hashable, Identifiable, Sendable { case sameAs(Moment), saved(SavedMeal) }
public enum SavedMealEdits {
    public enum Change: Hashable, Sendable { case save(SavedMeal), delete(SavedMeal), nothing }
    public static func state(of entries: [FoodEntry], in meals: [SavedMeal]) -> MealSaveState
    public static func made(named name: String, from entries: [FoodEntry]) -> SavedMeal
    public static func updated(_ meal: SavedMeal, from entries: [FoodEntry]) -> SavedMeal
    public static func renamed(_ meal: SavedMeal, to name: String) -> Change
    public static func replacing(food id: UUID, in meal: SavedMeal, with food: FoodEntry?) -> Change
    public static func stamped(_ meal: SavedMeal, at now: Date) -> SavedMeal
    public static func nowLine(at now: Date, usual: Moment?, suggestions: [MealSuggestion]) -> [NowLineMeal]
}
public enum LoggedAmount: Hashable, Sendable { case kcal(Double), caffeine(Double); public init(_ entries: [FoodEntry]) }
public enum FoodRowFacts {
    public enum Lead: String, Sendable { case protein, carbs, fat }
    public static func caption(_ entry: FoodEntry, estimate: Bool) -> String
    public static func lead(_ n: Nutrients) -> (macro: Lead, grams: Double)?
}
extension UsualMeals {
    public static func missing(_ usual: [UsualMeal], on day: Day, today: Day, state: DayState?) -> [UsualMeal]
    public static func times(_ usual: [UsualMeal], on day: Day, today: Day, now: Date) -> [Date]
}
extension SavedMeals { public static func name(of moment: Moment, in meals: [SavedMeal]) -> String }
```
- The words stay in the apps: iOS keeps its toasts, `LogTime.ago` and `short`, and its eyebrow, and reads the facts from here.
- iOS's `LogSelection.Intent` becomes a typealias of `FoodMove.Intent`, so its views don't change.

**Tests first** (NutritionEngine, New York, fixed dates):
- `anEditIsStampedPastItsCopy` (a clock an hour behind the stored stamp → the stamp plus 1 ms) and `anEditKeepsWhenItWasFirstLogged`.
- `restoringPutsEachFoodOnItsDay`; `broughtBackBeatsItsDeletion`.
- `toAnHourKeepsTheGaps`, `aMoveToThreeDaysMovesToTheFirstAndCopiesToTheRest`, `aCopyMovesNothing`, `daysOutOfOrderAreSorted`.
- Time: another day with nothing picked → that day at the clock's time; 23:30 picked at 00:10 → yesterday; 18:30 picked at 06:00 → tonight; a time 31 minutes ago → `ago(minutes: 30)`, 40 → `at`; the night the clocks change.
- `aDayMarkedCompleteHasNothingMissing`, fasting the same, partly logged still does; today's usual times stop at now.
- `lastFoodOutDeletesTheMeal`; a blank name takes the suggested one; a rename to the same name is `nothing`.
- An espresso (2 kcal, 63 mg) → `caffeine(63)`; 15 kcal → `kcal`.
- iOS's `SelectionAppTests`, `CatchUpAppTests`, `SavedMealAppTests`, `EntryEditAppTests`, `FoodLogAppTests`, `FutureDayAppTests`, `LogTabTests` and `LoggerSessionTests` pass unchanged.

**Look:** the iPhone's Log tab with `-seedSampleData -tab log`: move a food, undo, log yesterday's lunch again. Nothing should differ.

**Run:** the iOS checks (NutritionEngine); `Scripts/build.sh android-test NutritionEngine`.

**Commit:** "Move the log's rules into NutritionEngine"

---

### Task 3: The day's line, the weigh-in and Up next's rules into NutritionEngine

**Files:**
- Create: `DaySummary.swift`, `DayStateEdit.swift`, `WeighInForm.swift`, `WeightGlance.swift` in NutritionEngine; tests
- Modify: `UpNext.swift`, `WhatFits.swift`, their tests
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift`, `Log/{LogTab,Editors}.swift`, `Today/{TodayModel,TodayView,GlanceTiles}.swift`

**Interfaces produced:**
```swift
/// The Log tab's line: what's left, over, or the day's own calories, as whole numbers.
public struct DaySummary: Hashable, Sendable {
    public enum Reading: String, Sendable { case left, over, eaten, logged, planned }
    public var kcal: Int; public var reading: Reading
    public var protein: Int?; public var proteinOver: Bool
    public var planned: Int?          // today's food for later, from half a kilocalorie
    public var fraction: Double?      // of the ruler; nil without a calorie target
    public init(_ intake: DayIntake, targets: DailyTargets?, day: Day, today: Day)
}
public enum DayStateEdit {
    public static func choices(hasEntries: Bool) -> [DayState]
    /// Nil for a day to come. `delete` are the day's records now; `save` the one to write.
    public static func change(to state: DayState?, on day: Day, today: Day, stored: [DayStatus]) -> (delete: [UUID], save: DayStatus?)?
}
public enum WeighInForm {
    public static let recent = 10
    public static func nudged(_ value: Double?, by direction: Double, in unit: WeightUnit) -> Double
    /// Kilograms, when a person could weigh it.
    public static func kg(_ value: Double?, in unit: WeightUnit) -> Double?
    /// The last weight kept, in `unit`, and when: now, or 7:00 on another day.
    public static func start(_ weighIns: [WeighIn], in unit: WeightUnit, day: Day, today: Day, now: Date, calendar: Calendar) -> (value: Double?, date: Date)
    public static func weighIn(kg: Double, at date: Date, now: Date) -> WeighIn?      // nil for a time to come
    public static func excluding(_ excluded: Bool, _ weighIn: WeighIn, at now: Date) -> WeighIn
    public static func canDelete(_ weighIn: WeighIn) -> Bool                           // typed by hand
}
public enum WeightGlance: Hashable, Sendable {
    case weighIn(last: WeighIn?), weighed(WeighIn, weeklyChange: Double?)
    public init(_ weighIns: [WeighIn], today: Day, weeklyChange: Double?)
}
extension PhasePace.Verdict { public var asEnding: String { get }; public var asWord: String { get } }  // "slower than planned", "slower"
extension UpNext {
    // One more parameter on `items`, applied before `limit`: which kinds this app can act on.
    // offers: (Item) -> Bool = { _ in true }
}
extension WhatFits {
    public static func left(_ targets: DailyTargets, counted: Nutrients) -> Nutrients?   // nil without a calorie target
    public static let historyDays = 56
}
```
- The weigh-in's text is read by the caller (`FoodUnits.parseCount`), because NutritionEngine has no FoodDatabase.
- `offers` runs before the limit of two. Filtering after it would leave Up next empty whenever two things Android can't do come first.
- iOS passes no `offers`, so its Up next can't change.

**Tests first:**
- `DaySummaryTests`: target 2,200 and 180 g, counted 599 and 78 → 1,601 left, 102 g; counted 2,250 → 50 over; no protein target → `protein` nil; no targets on a day to come → `planned`; 0.4 kcal for later → none.
- `aDayToComeCantBeMarked`; `markingADayWithTwoRecordsKeepsTheFirstsId`; `unmarkingDeletesBoth`; with no entries the choices are fasting and partial.
- A nudge of 82.3 kg → 82.4; 181.4 lb → 181.6; from nothing → 0.1; never below 0. 20 kg and 400 kg refused, 20.1 taken.
- `anotherDayStartsAtSeven`; ignored readings aren't the start; `aTimeToComeIsNoWeighIn`.
- `theFilterComesBeforeTheLimit`: a plan check, a goals change and protein behind, with only protein offered → protein.
- iOS's `TodayDashboardTests`, `AppModelTests` and `FutureDayAppTests` pass unchanged.

**Run:** the iOS checks (NutritionEngine); `Scripts/build.sh android-test NutritionEngine`.

**Commit:** "Move the day's line, weighing in and the Weight tile's rules into NutritionEngine"

---

### Task 4: FoodLogging: entries, a person's foods and amounts

Use the `new-package` skill. Its watchOS platform isn't needed here: the Watch app must not get this package.

**Files:**
- Create: `Packages/FoodLogging/{Package.swift, Sources/FoodLogging/{FoodEntries,PersonalFoods,AmountDraft,AmountChoices,QuickAdd}.swift, Tests/FoodLoggingTests/…}`. Tools 6.2; iOS, macOS and visionOS 26, as MealPlanner; depends on SystemCore, NutritionEngine and FoodDatabase
- Modify: `Packages/FoodDatabase/Sources/FoodDatabase/AmountEntry.swift` (the initializer below)
- Modify: `Scripts/generate-project.py` (`MACRO_PACKAGES`, line 305), then run it; `Scripts/android.sh` (the package lists at 252 and 402)
- Modify: iOS's `App/AppModel.swift`, `Log/{AmountModel,AmountPanel,Editors}.swift`
- Modify: `docs/architecture.md` (table and diagram), `README.md` (lines 9 and 64, and its diagram), `CLAUDE.md` (line 3), each from ten packages to eleven; `docs/ci-cd.md` (Xcode Cloud's file filter; the owner changes the real one, so say so in the report); `docs/package-tests.md`

**Interfaces produced:**
```swift
public enum FoodEntries {
    public static func entry(for food: Food, count: Double, unit: PortionUnit, source: EntrySource, confidence: Double? = nil, date: Date) -> FoodEntry
    public static func rescaled(_ entry: FoodEntry, food: Food?, unit: PortionUnit?, count: Double) -> FoodEntry
    public static func corrected(_ matches: [FoodMatch], by corrections: [String: Food]) -> [FoodMatch]
    public static func withCorrection(_ entry: FoodEntry, from corrections: [String: Food]) -> FoodEntry
}
public struct PersonalFoods: Sendable {
    public static let limit = 400
    public var foods: [PersonalFood]
    public var read: [String: Food]      // the catalog's foods looked up, for the caller to keep
    /// Nil when `isCancelled` said so part-way.
    public static func ranked(
        _ entries: [FoodEntry], favorites: Set<String>, own: [Food], corrections: [String: Food], known: [String: Food], now: Date,
        food: (String) -> Food?, isCancelled: () -> Bool = { false }) -> PersonalFoods?
    public static func portion(of food: Food, in foods: [PersonalFood]) -> (unit: PortionUnit, count: Double)
}
public struct AmountDraft: Sendable {        // as iOS's, public, and:
    public init(editing entry: FoodEntry, food: Food?)
    public init(adding food: Food, last: PersonalFood?)
    public init(entry: FoodEntry?, food: Food?, amount: AmountEntry, original: (unitID: String?, count: Double))   // as it stood
    public func edited(at date: Date, now: Date) -> FoodEntry?
    public var ruler: (most: Double, step: Double)? { get }        // AmountPanel.swift:59-60
}
public enum AmountChoices { … }              // as iOS's, public
public enum QuickAdd {
    public static func nutrients(kcal: String, protein: String, carbs: String, fat: String) -> Nutrients
    public static func entry(name: String, nutrients: Nutrients, date: Date) -> FoodEntry
}
// FoodDatabase: an amount as it stood, for a screen that was put away part-way through.
extension AmountEntry { public init(text: String, unit: PortionUnit?, isSelected: Bool, isTyped: Bool, base: Double) }
```
- `AppModel.entry(for:…)` keeps its own default date (`logDate()`), and the detached task in `refreshPersonal` keeps its cancelling and its main-actor hop.
- M5a's sample builds entries with `FoodUnits` and `extras(for:)` in two places "until M5b gives that code a home". Both callers take `FoodEntries.entry` only if `SampleData`'s pinned numbers stay as they are. If they move, leave the sample alone and report it.

**Tests first:**
- `anEntryCarriesItsAmount`; `aLatteKeepsItsFluidAndCaffeine`; `oilByTheMillilitreIsntADrink`; an estimate's label has "≈".
- `rescaledCaffeineFollowsTheAmount`; `aFoodThatsGoneScalesByItsCount`: "2 × 1 serving".
- `aCorrectedFoodIsLoggedAtItsNumbers`, keeping id, day and `loggedAt`; an entry with no amount keeps its own.
- `aFoodEatenLatelyRanksOverOneEatenOften`; favourites add 2; no more than 400; a cancelled ranking is nil.
- `AmountDraftTests` moves from the app's tests with its cases, plus `aDraftComesBackAsItStood`: rebuilt from its text, unit and flags, the next key does what it would have done.
- Quick add: "2,5" is 2.5, "1½" is 1.5; no calories → 4, 4 and 9 a gram; unreadable text is 0; a blank name is "Quick add".
- iOS's `FoodCorrectionAppTests`, `PortionTests`, `EntryEditAppTests` and `AppModelTests` pass unchanged.

**Run:** the iOS checks (FoodLogging, FoodDatabase); `python3 Scripts/generate-project.py` leaves nothing more to change; `Scripts/build.sh android-packages FoodLogging`; `Scripts/build.sh android-test FoodLogging`.

**Commit:** "Add FoodLogging, and build entries and amounts there"

---

### Task 5: FoodLogging: the composer and the logger

**Files:**
- Create: `Sources/FoodLogging/{ComposerReading,ComposerSubmission,ComposerTiles,LoggerWords,LoggerList}.swift`; tests
- Modify: iOS's `Composer/{TodayComposer,ComposerViews}.swift`, `Log/{LoggerSession,LoggerSearch,SearchCompletions}.swift`, `docs/package-tests.md`

**Interfaces produced:**
```swift
/// What the words typed come to, from the answers known so far.
public struct ComposerReading: Sendable {
    public struct Candidate: Hashable, Identifiable, Sendable {
        public enum Kind: Hashable, Sendable { case food, quickAdd, unmatched(String) }
        public var id: String; public var entry: FoodEntry; public var food: Food?; public var kind: Kind
    }
    public struct Resolved: Hashable, Identifiable, Sendable { public var id: Int; public var entry: FoodEntry?; public var unmatched: String? }
    public var parts: [AddFoodPart]; public var matches: [Candidate]; public var earlier: [Resolved]; public var adding: Nutrients?
    public var unanswered: Set<String> { get }     // the queries still to search for
    public init(_ text: String, answers: [String: [FoodMatch]], personal: [PersonalFood], date: Date)
    public static func search(_ query: String, in catalog: FoodCatalog, personal: [PersonalFood]) -> [FoodMatch]    // 12, ranked
    public static func searchable(_ part: AddFoodPart) -> Bool
    public static func portion(_ amount: AddFoodAmount, food: Food, usual: (unit: PortionUnit, count: Double)) -> (unit: PortionUnit, count: Double)
    public static func quickAdd(_ part: AddFoodPart, kcal: Double, date: Date) -> FoodEntry
}
/// What Return logs.
public struct ComposerSubmission: Sendable {
    public var entries: [FoodEntry]; public var unmatched: [String]; public var keeping: String
    public static func unanswered(_ text: String, answers: [String: [FoodMatch]]) -> Set<String>
    public init(_ text: String, answers: [String: [FoodMatch]], personal: [PersonalFood], date: Date)
    /// A second apart from `start`, so a meal keeps the order it was typed in.
    public static func timed(_ entries: [FoodEntry], from start: Date, calendar: Calendar) -> [FoodEntry]
    /// What stays in the field, when the person typed on while the foods were found.
    public static func left(in text: String, submitted: String, keeping: String) -> String
}
public struct ComposerTiles: Sendable {
    public var goesWith: String?          // the meal's main food, lowercased; nil is "Usually around now"
    public var foods: [LogAgainItem]      // four at most
    public init(today: [FoodEntry], entries: [FoodEntry], logAgain: [LogAgainItem], now: Date, calendar: Calendar)
}
public struct LoggerWords: Sendable {
    public var query: String               // what to search for: "chick" of "chick 200"
    public var part: AddFoodPart?; public var quickAdd: (part: AddFoodPart, kcal: Double)?
    public init(_ text: String)
    public func portion(of food: Food, personal: [PersonalFood]) -> (unit: PortionUnit, count: Double)
    public func adding(_ first: Food?, personal: [PersonalFood]) -> Nutrients?
    public static func completions(for text: String, in matches: [FoodMatch]) -> [String]
}
public enum LoggerList {
    public enum Item: Hashable, Sendable {
        case quickAdd(Double), usual(Moment), meal(SavedMeal), food(Food, best: Bool), again(LogAgainItem), favorite(PersonalFood), mine(Food)
    }
    public enum Title: Hashable, Sendable { case sameAs(Day), myMeals, logAgain, logAgainFor(Date), favorites, myFoods, foods }
    public struct Group: Hashable, Sendable { public var title: Title?; public var items: [Item] }
    public static func typed(_ words: LoggerWords, results: [FoodMatch], meals: [SavedMeal], bestNearField: Bool) -> [Group]
    public static func suggested(usual: Moment?, meals: [SavedMeal], again: [LogAgainItem], at time: Date?, favorites: [PersonalFood], own: [Food], saved: [SavedMeal]) -> [Group]
}
```
- **One body is split, not moved whole.** `TodayComposer.submit()` searches inside its loop. Here iOS first searches for everything in `unanswered`, then makes the submission. The foods, their order and the text kept are the same. `TodayComposerTests` holds it to that.
- Finding a food for a review (`finding`) stays in iOS's `LoggerSession`: only M5i needs it.
- iOS turns `Title` into its words, and keeps `order(_:fromBottom:)`.

**Tests first:**
- "2 eggs and toast" with nothing answered → the person's own egg at once, toast unanswered; answered with nothing → "toast" unmatched.
- "2 eggs, t" on Return → eggs, `keeping` "t"; "special k", a food of theirs, logs whole.
- `aSecondReturnDoesntLogTwice`: submitted "2 eggs", now "2 eggs, toast" → "toast" is left.
- Portions: "chick 200" → 200 g; 8 oz of a drink counted in millilitres → fluid ounces; 2 cups of a food with no cup → 480 of its millilitres, else grams; "300 g" of a food counted only in servings → its usual amount.
- "coffee 120 cal" → "Coffee", 120 kcal; a tile isn't offered for what the open meal has; at 46 minutes the meal isn't open.
- The logger: groups in iOS's order with 60, 20, 12, 20 and 30 at most; calories typed as calories come first; a usual moment that is a saved meal isn't offered twice.
- iOS's `TodayComposerTests`, `LoggerSessionTests` and `FoodSearchReturnTests` pass unchanged.

**Run:** the iOS checks (FoodLogging); `Scripts/build.sh android-test FoodLogging`. **Look:** the iPhone's composer and logger, typed into by hand.

**Commit:** "Move what the composer and the logger make of the words into FoodLogging"

---

### Task 6: The log path in MacroCore

**Files:**
- Create in `Android/bridge/Sources/MacroCore/`: `MacroApp+Log.swift`, `MacroRecords.swift` (the read state, patched), `MacroActions.swift` (action ids and Undo), `LogContract.swift`; tests `MacroLogTests.swift`, `MacroUndoTests.swift`, `MacroPatchTests.swift`; the golden files in the table
- Modify: `MacroApp.swift` (what the extensions need becomes internal; `refresh` in two halves), `TodayScreen.swift` (M5a's), `MacroApp+Debug.swift`, `Android/bridge/Package.swift` and `Android/macro/swift/build.gradle.kts` (FoodLogging)
- Create in `:macro:shared`: `LogContract.kt`, `MacroLogBridge.kt`, `ReceiptText.kt`; tests. Modify `MacroContract.kt`, `MacroAppBridge.kt`, `MacroAppModel.kt`
- Modify: `Android/build-logic/…/stadig.swift-bridge.gradle.kts` (`OPTIMIZED=1`)
- Create: `Android/macro/app/src/androidTest/…/LogTimingTest.kt`

**Interfaces produced:**
```swift
struct MacroLogRequest: Codable, Equatable { var day: String?; var visit: Int }      // nil is today
struct MacroLogDay: Codable, Equatable {
    var day: String; var today: String; var revision: Int; var analysis: Int
    var week: [MacroStripDay]              // day, logged; five back to tomorrow
    var summary: MacroDaySummary           // DaySummary, field for field
    var catchUpAll: MacroCatchUpAll?       // meals, kcal; more than one
    var items: [MacroDayItem]; var opening: String?
}
struct MacroDayItem: Codable, Equatable {
    var id: String; var kind: String       // meal, held, now, hours
    var timeMillis: Int64                  // where its + logs
    var meal: MacroMealCard?; var usual: [MacroUsualMeal]; var chips: [MacroNowChip]; var hours: MacroHours?
}
struct MacroMealCard: Codable, Equatable {
    var title: String; var startMillis: Int64; var kcal: Int; var protein: Int; var carbs: Int; var fat: Int
    var later: Bool; var foods: [MacroFoodRow]
}
struct MacroFoodRow: Codable, Equatable {
    var id: String; var name: String; var fullName: String; var caption: String; var marker: String
    var kcal: Int; var estimate: Bool; var later: Bool; var leadMacro: String?; var leadGrams: Int?; var timeMillis: Int64
}
struct MacroUsualMeal: Codable, Equatable { var title: String; var timeMillis: Int64; var sameAs: String; var kcal: Int; var foods: [String] }
struct MacroNowChip: Codable, Equatable { var id: String; var kind: String; var name: String; var detail: String?; var sameAs: String?; var kcal: Int }
struct MacroHours: Codable, Equatable { var offered: [Int64]; var earlier: [Int64]; var shown: [Int64]; var later: [Int64] }

struct MacroAgainRequest: Codable, Equatable {
    var action: String; var day: String?; var visit: Int
    var kind: String                       // food, meal, chip, usual, allUsual
    var ids: [String]; var toMillis: Int64?     // nil: now, or the day on screen at this time
}
struct MacroFoodsRequest: Codable, Equatable { var action: String; var ids: [String] }
struct MacroReceipt: Codable, Equatable {
    var kind: String        // logged, loggedAgain, loggedMeal, loggedMeals, moved, copied, deleted, mealSaved, mealUpdated,
                            // mealDeleted, weighedIn, saved, undone, nothing, notSaved
    var name: String?; var foods: Int; var of: Int?; var meals: Int?; var kcal: Int; var caffeine: Int?
    var toDay: String?; var toMillis: Int64?; var toNow: Bool; var toDays: Int?      // where a move or a copy went
    var weight: MacroWeight?                                                          // text, unit
    var undo: Int?; var status: MacroAppStatus
}
```
**How:**
- **Two halves of `refresh`.** `records(at:)` reads the store once and is then patched by each write; `analysed(at:)` runs the analysis when it's due. A new day, a new zone, or a plan or profile written still does both. `logDay` and the receipts need only the records and the last analysis's targets. `todayJSON` answers from the same: what's eaten is up to date, and This week follows with `settle`, as on iOS (X20).
- **`settle`** analyses if a write is waiting for it, saves what M5a's `saveDue` saves, ranks Log Again and the saved meals, and moves `analysis`. Kotlin calls it 150 ms after the last write, once however many there were. The view models ask again when `revision`, `analysis` or `today` moves.
- **A write**: one transaction; the held records patched from what was stored; the receipt made from those. Nothing after the commit reads the store, so a call that saved never throws.
- A patched state equals a fresh read. `MacroPatchTests` compares them after every kind of write.
- **Undo**: `UndoStep` holds the ids added, the entries as they were, the entries deleted or the meal. Only the last is kept. An Undo's own receipt has no token.
- **The Now row's chips** hold still for a visit, as iOS's do (`AppModel.swift:704-707`): Swift takes the order once for each `visit`, a number the view model raises when the tab is left or the app goes to the background.
- **`debugSeed`** gains `upcoming` (`-seedUpcoming`) and `longHistoryYears` (`-seedLongHistory`), with iOS's data (`SampleData.swift:343-400`).
- **Words** in `ReceiptText`: "Logged Greek yogurt · 165 kcal"; "Logged Espresso · 63 mg caffeine"; "Logged 3 foods · 520 kcal"; "Logged 3 foods again · 520 kcal"; "Logged Lunch · 650 kcal"; "Logged 3 meals · 1,840 kcal"; "Deleted Yogurt, Greek, plain, nonfat"; "Deleted 3 foods"; "Couldn't save Yogurt, Greek, plain, nonfat"; "Couldn't save 3 foods". "· ended your 14 h fast" comes with M5e, since no fast can be started here before it.

**Tests first:**
- `aFoodForLaterIsInItsDayAndNotEatenYet`; `yesterdaysUsualMealsAreHeldInTheirHours`; `theDayAheadHasNothingToCatchUp`; `theOpeningItemIsTheHourItIs`.
- `aWriteReadsNothingAgain` (`beforeRead` isn't called) and `aPatchedReadEqualsAFreshOne`, for a log, an edit, a move past midnight, a delete and an Undo.
- `theSameActionTwiceLogsOnce`; `twoTapsLogTwice`.
- `undoOfALogDeletesIt`; `undoOfADeleteBeatsTheDeletion`; `undoTwiceDoesNothing`; `onlyTheLastActionCanBeUndone`.
- `aFailedSaveAnswersWithAProblemAndLeavesTheDay`; `aSkippedRowSaysNotSaved`.
- `aTapAtOneInTheMorningIsTodays`, New York's zone on a Mac in another.
- `settleFollowsTheWrites`: three writes, one analysis.
- `ReceiptTextTest` pins every line above. `MacroAppModelTest`: one `settle` for a run of writes; an answer reaches the app after its screen has gone.

**Run:** the Android checks. Then `OPTIMIZED=1` and `LogTimingTest` over the sample and five years; the numbers go in the report against the budget.

**Commit:** "Log, repeat, delete and undo food in Stadig Macro's core on Android"

---

### Task 7: The tab bar, Undo and the Log tab

**Files:**
- Create in `:design`: `InkTabBar.kt`, `UndoSnackbar.kt`, `PageSheet.kt` (moved from `:lift:app`), the constant `STACKED_FONT_SCALE`; modify Lift's imports only
- Modify: `Android/gradle/libs.versions.toml`, `verification-metadata.xml` (keep the hand-written Linux `aapt2` entry), unless Lift has
- Create in `:macro:app`: `MainTabs.kt`, `log/{LogPage,LogHeader,WeekStrip,DayLine,MealCard,FoodRow,HourSlots,NowRow,UsualMealCard,DayPicker}.kt`, drawables; `res/values/strings_log.xml`
- Create in `:macro:shared`: `MacroLogViewModel.kt`, `LogText.kt`; tests
- Modify: `RootScreen.kt`, `MainScreen.kt`, `today/WeekCard.kt`, `LaunchArguments.kt`
- Test: `MainTabsTest.kt`, `LogPageTest.kt` (device)

**Interfaces produced:**
```kotlin
// :design
data class InkTab(val label: String, @DrawableRes val icon: Int, val testTag: String)
@Composable fun InkTabBar(tabs: List<InkTab>, selected: Int, onSelect: (Int) -> Unit, visible: Boolean, modifier: Modifier = Modifier, content: @Composable () -> Unit)
@Composable fun UndoSnackbarHost(state: SnackbarHostState, modifier: Modifier = Modifier)
// :macro:app
enum class MacroTab { TODAY, LOG }
@Serializable data object LogKey : NavKey
```
**How:**
- **Tabs** as Lift's M2d has them (P163, P164): a bottom bar at every width until M5k; one saved back stack for each tab; Back from the Log tab goes to Today, then leaves; a tap on the tab shown goes to its root. Tags `tab.today`, `tab.log`. The bar hides while the keyboard is up.
- **The page:** eyebrow "Thu, Nov 12" over "Log"; "Today" when it isn't; the calendar button, "Choose a day", opening Material's date picker (iOS offers days ahead too); the week strip with "Logged" as a day's value; the line; then the list, opened at `opening` once for each day.
- **The line:** "1,601 kcal · 102 g protein left", "1,601 kcal left" without a protein target, "50 kcal over", "12 g protein over", "· 624 planned", and without a target "599 kcal eaten", "logged" or "planned". Its parts stack at `STACKED_FONT_SCALE`.
- **A row:** a tap does nothing until Task 9, and has no click action or ripple until then. A swipe towards the start deletes (`log.entry.delete`), one towards the end logs it again (`log.entry.again`), with Material's `SwipeToDismissBox` ((Assumed) it needs no opt-in; if it does, take it in that file only). Both are TalkBack actions too.
- **The card's menu** in this task: "Repeat Now" and "Remove". "Add to Lunch", and every hour's +, open the logger, which is Task 10's: until it lands they aren't drawn. The controller merges 7 to 10 to the shared branch together, or accepts a build without them (X25).
- **Hours:** "Add at" and three hours with "More"; four to a row when unfolded, two at `STACKED_FONT_SCALE`; "Earlier" and "Later". Built and tested here, shown from Task 10.
- **The snackbar** is the root's one host: a receipt with Undo at Material's long duration, a failure with Try again, a read problem as M5a has it. A new receipt replaces the one showing. It sits over the bar and the composer.
- **A while away:** the view model keeps when the app went to the background; ten minutes on, it's back on today unless a sheet is open or foods are picked. The ten minutes is a constant in the view model, with a comment naming iOS's `awayLimit` (`AppModel.swift`): it's how the app model treats the app's own comings and goings, on both platforms, and not a rule about food.
- **Launch arguments:** `-tab log`, `-daysAgo <n>`, `-seedUpcoming`, `-seedLongHistory <years>`.

**Tests first:**
- `MacroLogViewModelTest`: `leavingTheTabGoesBackToToday`; `tenMinutesAwayGoesBackToToday`; `aNewRevisionAsksOnce`; `aLateAnswerForAnotherDayIsDropped`; `aFailureKeepsTheDay`.
- `LogTextTest`: the line's forms above; "Same as yesterday · 650 kcal"; "Lunch · 12:30"; "Log all 3 · 1,840 kcal"; "Remove".
- `MainTabsTest`: `switchingTabsKeepsEachPlace`; `backGoesFromLogToToday`; `aRecreateKeepsTheTabAndTheDay`.
- `LogPageTest`, over the real bridge: `theSampleDayShowsItsMeals`; `aDeleteIsUndoneFromTheSnackbar`; `aSecondDeleteReplacesTheFirst`; `againAddsACopyToday`; `catchUpLogsAllAndUndoTakesThemBack` (`-sampleEmptyYesterday -daysAgo 1`); `aDayOfThisWeekOpensInLog`; `atTwiceTheFontNothingIsCut`; `talkBackCanDeleteAndRepeat`.

**Look:** `APP=macro SIZE=phone`, `-seedSampleData -seedPlan -tab log`; with `-seedToday -seedUpcoming`; `-sampleEmptyYesterday -daysAgo 1`; each with `NIGHT=yes` and `FONT_SCALE=2.0`. Beside the iPhone's with the same arguments.

**Run:** the Android checks, and `android-connected :lift:app` for the sheet that moved.

**Commit:** "Give Stadig Macro on Android its tabs and the Log tab, with Undo"

---

### Task 8: The composer, and search

**Files:**
- Create in MacroCore: `MacroApp+Composer.swift`, `FoodSearch.swift` (the catalog, the person's foods and the kept answers), `ComposerContract.swift`; tests `MacroComposerTests.swift`, `MacroSearchTests.swift`
- Create in `:macro:shared`: `ComposerContract.kt`, `MacroFoodBridge.kt`, `MacroComposerViewModel.kt`, `ComposerText.kt`; tests
- Create in `:macro:app`: `composer/{Composer,ComposerField,ComposerMatches,UsualTiles,TypingHeader}.kt`; test `ComposerTest.kt`
- Modify: `MainScreen.kt`, `MacroApplication.kt` (`onTrimMemory`), `LogTimingTest.kt`; `docs/android.md`, `agent-docs/verification.md`

**Interfaces produced:**
```swift
struct MacroComposerRequest: Codable, Equatable { var text: String; var day: String?; var search: Bool; var submitted: String?; var keeping: String? }
struct MacroComposerScreen: Codable, Equatable {
    var text: String                    // the text this is for; what's left of it when `submitted` is sent
    var searching: Bool                 // some words have no answer yet
    var matches: [MacroMatch]; var earlier: [MacroComposerPart]
    var tiles: [MacroTile]; var goesWith: String?
    var header: MacroTypingHeader       // left or logged now and after, the ruler, the macros left
    var foods: Int                      // how many Return would log
}
struct MacroMatch: Codable, Equatable {
    var id: String; var kind: String    // food, quickAdd, unmatched
    var name: String; var rest: String?; var amount: String?; var kcal: Int; var protein: Int; var marker: String?
}
struct MacroComposerLog: Codable, Equatable { var action: String; var text: String; var day: String?; var pick: String?; var tile: String? }
struct MacroComposerLogged: Codable, Equatable { var receipt: MacroReceipt?; var keeping: String; var find: String? }
```
**How:**
- "Search, and the one Swift thread" above is this task's design. `FoodSearch` holds the kept answers and an immutable copy of the person's foods, and reads nothing else of `MacroApp`, so it can move to a second thread whole.
- The person's foods are ranked again when first needed after a write. Favourites, own foods and corrections go in empty (X29).
- **Return** sends `composerLog` with the text. Swift searches for what it hasn't, and logs, in one call. `keeping` goes back in the field; if the person typed on meanwhile, one more `composer` call with `submitted` and `keeping` says what's left. While it runs, a match, a tile and Return do nothing.
- `find` is what nothing matched: the logger opens with it (Task 10). Until then the row "Find “…”" isn't shown, and Return leaves those words in the field.
- **On screen**, from the bottom: the field (54 dp, `imePadding`; the manifest already has `adjustResize`), the matches with the best nearest it, "return" on the one Return logs or "return · logs 3", "Also logging" chips, tiles while nothing's typed. While typing, the page gives way to the typing header. The placeholder is "Add food", or "Add food to Tuesday" within six days, or "Add food to Nov 12" (X28). A send arrow, "Log it", shows once something's typed; Return with nothing typed closes the keyboard.
- Tags `today.composer`, `.closeKeyboard`, `.send`, `.match.<i>`, `.usual.<i>`, with `tab.` in place of `today.` on the Log tab; `today.typingHeader`.
- `onTrimMemory` at `TRIM_MEMORY_UI_HIDDEN` or worse calls `releaseMemory`.

**Tests first:**
- `aWordSearchesTheCatalog` ("greek yog" finds a Greek yogurt over the real `usda.db`); `theFirstAnswerDoesntSearch`; `anAnswerIsKeptUntilTheFoodsChange`.
- `returnLogsEveryPart`: "2 eggs, toast, 300 kcal" → three entries a second apart, one receipt, one Undo; on another day they land on it.
- `returnWithAStrangeWordKeepsIt`; `aSecondReturnDoesntLogTwice`; `aTileLogsItsUsualAmount`.
- `withNoCatalogQuickAddStillWorks`.
- `MacroComposerViewModelTest`: `aNewKeyDropsTheSearchBefore` (a queued call never reaches the bridge); `anOldAnswerIsntShown`; `typedOnWhileLoggingKeepsTheRest`.
- `ComposerTextTest`: "1,601 → 1,511 kcal left"; "Then 82 g protein · 168 g carbs · 54 g fat left"; "1,601 kcal left, 1,511 after it"; "Goes with chicken"; "Quick add 500 kcal"; "Just the number, no food".
- `ComposerTest` (device): type, Return, the snackbar, Undo; the keyboard doesn't cover the field, light and dark, at 200%.

**Look:** `APP=macro SIZE=phone -seedSampleData -seedPlan -seedToday`: "2 eggs, toa" typed on Today and on the Log tab's yesterday; nothing typed, with the tiles; each with `NIGHT=yes` and `FONT_SCALE=2.0`. A real keyboard, up and down.

**Run:** the Android checks; then the timing, `OPTIMIZED=1`, and the choice in "If search misses it", made and written down.

**Commit:** "Type a meal on Android and log it, with search over the USDA catalog"

---

### Task 9: The amount, and quick add

**Files:**
- Create in MacroCore: `MacroApp+Amount.swift`, `AmountContract.swift`; test `MacroAmountTests.swift`
- Create in `:macro:shared`: `AmountContract.kt`, `MacroAmountViewModel.kt`, `MacroQuickAddViewModel.kt`, `AmountText.kt`; tests
- Create in `:macro:app`: `amount/{AmountSheet,AmountKeypad,AmountRuler,QuickAddSheet}.kt`; test `AmountSheetTest.kt`; modify `log/LogPage.kt` (a row's tap)

**Interfaces produced:**
```swift
struct MacroAmountRequest: Codable, Equatable {
    var entry: String?; var food: String?; var meal: String?     // a logged food, a catalog food, or a food of a saved meal
    var state: MacroAmountState?; var key: MacroAmountKey?       // nil state: open it
}
struct MacroAmountState: Codable, Equatable {
    var text: String; var unit: String?; var selected: Bool; var typed: Bool; var base: Double; var openedUnit: String?; var openedCount: Double
}
struct MacroAmountKey: Codable, Equatable { var kind: String; var value: String? }   // digit, point, fraction, delete, less, more, choose, ruler, unit
struct MacroAmountScreen: Codable, Equatable {
    var state: MacroAmountState; var name: String; var brand: String?; var marker: String; var source: String?
    var shown: String; var unitLabel: String; var units: [MacroChoice]; var choices: [MacroAmountChoice]
    var ruler: MacroAmountRuler?; var kcal: Int; var protein: Int; var carbs: Int; var fat: Int
    var canSave: Bool; var fractions: Bool; var changed: Bool; var timeMillis: Int64?; var editing: Bool
}
struct MacroAmountSave: Codable, Equatable { var action: String; var request: MacroAmountRequest; var toMillis: Int64?; var day: String?; var source: String }
struct MacroQuickAdd: Codable, Equatable { var action: String; var kcal: String; var protein: String; var carbs: String; var fat: String; var name: String; var day: String?; var atMillis: Int64? }
struct MacroQuickAddScreen: Codable, Equatable { var kcal: Int; var canAdd: Bool; var day: String }
```
**How:**
- The state crosses with each key, and Swift keeps nothing between keys, so a recreated activity goes on where it was. Keys are sent one after another, each with the state the last one answered. A drag on the ruler keeps only the newest value waiting.
- An amount saved says nothing, as on iOS: its receipt's kind is `saved`, and no snackbar shows (`AppModel.update` without a message). A food added says "Logged …" with Undo.
- Saving an entry that was moved or deleted meanwhile saves nothing and says `nothing` (iOS's `current(_:)`, `AppModel.swift:1542`).
- **The sheet** (`amount.panel`), a `PageSheet`: − and + (`amount.minus`, `.plus`, repeating while held), the numeral (`amount.quantity`), the ruler (`amount.ruler`, TalkBack's adjustable), the 0.5–2× chips (`portion.quick`), the units (`portion.unit`), what it comes to (`amount.summary`), then for a logged food "Eaten" (`entryEditor.eaten`: Material's date and time pickers) and Delete (`entryEditor.delete`), and the keypad (`amount.key.<id>`). The main button: "Add · 165 kcal" or "Add at 12:30 · 165 kcal" (`portion.add`), "Save · 165 kcal" (`entryEditor.save`). At 200% font the keypad stays in view and what's over it scrolls.
- **Quick add** (`quickAdd.kcal`, `.protein`, `.carbs`, `.fat`, `.name`, `.next`, `.add`): "Add 300 kcal", "Optional" over the last three, and the footer "Quick adds count toward today but aren't suggested again." with the day the food lands on. A test launch (`-log quickAdd`) opens it here; its buttons come with Task 10.

**Tests first:**
- `theFirstKeyReplacesTheAmount`; `aHalfAfterAWholeNumber` ("1½" cups); `aUnitConvertsAnOfferedAmountAndKeepsATypedOne`; `gramsHaveNoFractions`; `nothingTypedCantBeSaved`.
- `aCommaIsShownInNorwegian`: "0,5" on screen, the same amount saved.
- `aChangeOfTimeAloneKeepsTheNumbers`; `movingAFoodPastMidnightPutsItOnThatDay`; `aFoodDeletedMeanwhileIsntSavedBack`.
- `aFoodWithNoCatalogRowScalesByTimes`: "2×".
- `aDoubleTapOnAddLogsOnce`.
- Quick add: "2,5" and "1½" read; no calories and 30 g protein → "Add 120 kcal"; a blank name logs "Quick add"; both at 0 → off.
- `AmountSheetTest` (device): open a row, 1 5 0, Save, the row says 150 g; the ruler by TalkBack; 200% font.

**Run:** the Android checks. **Look:** the sheet for eggs, rice and a quick add, beside iOS's.

**Commit:** "Set an amount and quick add calories on Android"

---

### Task 10: The logger

**Files:**
- Create in MacroCore: `MacroApp+Logger.swift`, `LoggerContract.swift`; test `MacroLoggerTests.swift`
- Create in `:macro:shared`: `LoggerContract.kt`, `MacroLoggerViewModel.kt`, `LoggerText.kt`; tests
- Create in `:macro:app`: `logger/{LoggerSheet,LoggerList,LoggerRows,LoggerTimeBar,MealTray}.kt`, `res/values/strings_logger.xml`; test `LoggerTest.kt`
- Modify: `log/{LogPage,HourSlots,MealCard}.kt`, `composer/Composer.kt` (Find), `LaunchArguments.kt`

**Interfaces produced:**
```swift
struct MacroLoggerRequest: Codable, Equatable { var text: String; var day: String?; var pickedMillis: Int64?; var search: Bool }
struct MacroLoggerScreen: Codable, Equatable {
    var text: String; var searching: Bool; var timeMillis: Int64; var time: MacroLoggerTime; var header: MacroTypingHeader
    var groups: [MacroLoggerGroup]; var completions: [String]; var noMatches: Bool; var tray: MacroMealTray?; var usualTimes: [Int64]
}
struct MacroLoggerTime: Codable, Equatable { var kind: String; var minutes: Int?; var millis: Int64; var day: String }   // now, ago, at, onDay
struct MacroLoggerGroup: Codable, Equatable { var kind: String?; var day: String?; var timeMillis: Int64?; var rows: [MacroLoggerRow] }
struct MacroLoggerRow: Codable, Equatable {
    var kind: String; var id: String; var name: String; var caption: String; var amount: String?
    var kcal: Int; var protein: Int?; var foods: Int?; var marker: String?; var best: Bool
}
struct MacroMealTray: Codable, Equatable { var name: String?; var startMillis: Int64; var foods: Int; var names: [String]; var kcal: Int }
struct MacroLoggerAdd: Codable, Equatable { var action: String; var kind: String; var id: String?; var text: String; var day: String?; var pickedMillis: Int64? }
struct MacroPickedTime: Codable, Equatable { var day: String?; var hour: Int; var minute: Int }
```
**How:**
- A full-height sheet over the tabs, one `ModalBottomSheet` at a time: the amount opens over it as a second page of the same sheet, not a second sheet.
- **Return** and a row's + are `loggerAdd`. For Return the `kind` is `best`: Swift finds the best match for the text and logs it, or logs the calories when that's what was typed, or opens nothing when there's no match (X24). The field clears and keeps the keyboard.
- The rows grow up from the field, the best one on it, as iOS has them.
- **The time bar:** "Now", "30m ago", "1h ago", "2h ago" today; on another day its usual times (`logger.usualTime`) or its name; the clock (`logger.pickTime`) opens "Eaten at" with Material's time picker, following the phone's 12- or 24-hour setting.
- **Words** (`LoggerTextTest`): "Today · Now", "Yesterday · 7:30 PM", "Same as yesterday", "Log again for 12:30 PM", "Add 1 container of Greek yogurt" for TalkBack, "5 foods · 405 kcal · 40 P" and "1 food · …" (X30), "Quick add 300 kcal", "Just the number, no food", "No matches", "Try fewer words, or add just the calories.", "Quick add", and the packaged-foods line under any results or none.
- The buttons Task 7 left out arrive here: every hour's +, "Add to Lunch", the logger from Up next's protein (Task 12), Quick add in the logger's head (`logger.quickAdd`). The tray opens the meal's sheet in Task 11; until then it's a line, not a button.
- Tags as iOS's: `logger.search`, `.clearSearch`, `.results`, `.food`, `.addFood`, `.recent`, `.logAgain`, `.savedMeal`, `.logMeal`, `.sameAsUsual`, `.quickAddRow`, `.logQuickAdd`, `.noMatchesQuickAdd`, `.when`, `.done`, `.meal`; `search.completion`. `-log search|quickAdd`, `-logHour <h>` and `-sheet time` open it there.

**Tests first:**
- `theSuggestionsFollowTheTime`: noon at 9 PM offers lunch's foods; `nothingTypedListsTheGroupsInOrder`.
- `theAmountTypedIsLogged` ("chick 200" → 200 g of chicken); `returnLogsTheBestMatch`; `returnOnCaloriesIsAQuickAdd`; `returnWithNoMatchLogsNothing`.
- `aFoodAddedJoinsTheTray`; `halfPastElevenPickedAfterMidnightIsLastNight`; `anotherDaysUsualTimesAreOffered`.
- `anOwnFoodsGroupIsntThereWithoutOne`.
- View model: `typingOnDropsTheReturnThatHasntStarted`; `aTimePickedLastsWhileTheLoggerIsOpen`.
- `LoggerTest` (device): search "chicken", +, the snackbar over the sheet's foot, the tray; a row to its amount and back; 200% font; TalkBack's names.

**Look:** `-seedSampleData -log search`, empty and with "chicken" and "zzzz" typed; `-daysAgo 1 -log search -logHour 15`; `NIGHT=yes`, `FONT_SCALE=2.0`; beside iOS's with the same arguments.

**Run:** the Android checks, and `LogTimingTest` again with the logger's lists.

**Commit:** "Search, pick a time and log food on Android"

---

### Task 11: Moving, copying and saved meals

**Files:**
- Create in MacroCore: `MacroApp+Meals.swift`, `MacroApp+Place.swift`, `MealContract.swift`; tests `MacroPlaceTests.swift`, `MacroMealTests.swift`
- Create in `:macro:shared`: `MealContract.kt`, `MacroMealViewModel.kt`, `SelectionText.kt`; tests. Modify `MacroLogViewModel.kt`
- Create in `:macro:app`: `log/{SelectionBar,DatesSheet}.kt`, `meals/{MealPage,SavedMealPage,SaveMealDialog}.kt`; tests `SelectionTest.kt`, `SavedMealTest.kt`

**Interfaces produced:**
```swift
struct MacroPlaceRequest: Codable, Equatable { var action: String; var ids: [String]; var intent: String; var toMillis: Int64?; var now: Bool; var days: [String] }
struct MacroMealRequest: Codable, Equatable { var saved: String?; var atMillis: Int64?; var day: String?; var skipping: [String] }
struct MacroMealScreen: Codable, Equatable {
    var name: String?; var suggestedName: String; var state: String          // new, saved, changed
    var startMillis: Int64?; var foods: [MacroMealFood]; var kept: Int; var kcal: Int; var logMillis: Int64?; var savedID: String?
}
struct MacroMealChange: Codable, Equatable { var action: String; var kind: String; var meal: String?; var foods: [String]; var name: String?; var atMillis: Int64?; var day: String?; var amount: MacroAmountRequest? }
    // kind: save, update, rename, replace, remove, delete, log
```
**How:**
- **Selecting:** a hold on a row (the system's long press; iOS's is 0.4 s), "Select to Move or Copy" in a card's menu, and Move or Copy in the amount sheet, which saves a changed amount first (`AmountModel.swift:153-157`). The ids are Kotlin's, saved across a recreate and a change of day. A food deleted meanwhile leaves the selection.
- **The bar** takes the composer's place: `selection.clear`, `selection.intent` (Move or Copy), `selection.to.now`, `.today`, `.tomorrow` ("Now", "Today", "Tmrw", said "To Tomorrow"), `selection.dates`, `selection.delete`. At `STACKED_FONT_SCALE` the targets fold into a menu (`selection.targets`), as iOS's minimised bar has them. Every + on the page becomes "Move here, 9:00" or "Copy here, 9:00".
- **To Dates** is a month drawn here, since Material's picker takes one day or a range: `toDates.previousMonth`, `.nextMonth`, `.day`, `.done`, `.cancel`; "Done" or "3 days".
- A move to several days logs the copies first. If they aren't all stored, what was is deleted and nothing moves.
- **Words:** "Moved 1 food to today, 9:00", "Copied 3 foods to tomorrow", "Moved 2 foods to 3 days", "Saved Lunch · 4 foods", "Updated Lunch", "Deleted Lunch", "Logged Lunch, 2 of 3 · 410 kcal".
- **Meals:** the meal so far (`mealSheet.*`), a saved meal's page (`savedMeal.*`), and "Save as Meal" (`saveMeal.name`, `.save`), with iOS's texts (`MealViews.swift:88-425`). A saved meal's food opens the amount sheet with `meal` set, which hands the amount back. Deleting asks first, as iOS does: "Delete Lunch?", "Foods already logged from it stay in your log."; it can be undone as well.

**Tests first:**
- `aMovePutsFoodsWhereTheyWereToldAndUndoPutsThemBack`; `aMoveToThreeDaysLeavesCopies`; `undoTakesTheCopiesToo`; `copiesThatFailMoveNothing`.
- `aMovedFoodKeepsWhenItWasFirstLogged`; `toNowEndsAtNow`.
- `aMealIsLoggedWholeOrInPart`; `aChangedAmountOffersAnUpdate`; `theLastFoodOutDeletesTheMealAndUndoBringsItBack`; `aBlankNameTakesTheSuggestedOne`.
- View model: `aMoveEndsTheSelectionACopyKeepsIt`; `aPartlySelectedMealSelectsTheRest`; `theSelectionSurvivesARecreate`.
- Device: hold two foods, Tmrw, Undo; save lunch as a meal and log it without one food; TalkBack can select without a hold.

**Look:** the bar with one food and with five, light and dark; To Dates across a year's end; a saved meal's page with a food left out; 200% font.

**Run:** the Android checks.

**Commit:** "Move and copy food, and save meals, on Android"

---

### Task 12: Today's tile, Up next, weighing in and done logging

**Files:**
- Create in MacroCore: `MacroApp+TodayMore.swift`, `WeightContract.swift`; tests `MacroTodayMoreTests.swift`, `MacroWeighInTests.swift`
- Create in `:macro:shared`: `WeightContract.kt`, `MacroWeightBridge.kt`, `MacroWeighInViewModel.kt`, `TodayMoreText.kt`; tests. Modify `MacroTodayViewModel.kt`
- Create in `:macro:app`: `today/{UpNext,GlanceTiles,DayState}.kt`, `weight/WeighInSheet.kt`, `res/values/strings_weight.xml`; tests. Modify `TodayPage.kt`, `log/LogPage.kt` (the foot)

**Interfaces produced:**
```swift
struct MacroTodayMore: Codable, Equatable { var upNext: [MacroUpNextItem]; var weight: MacroWeightTile?; var dayState: MacroDayState? }
struct MacroUpNextItem: Codable, Equatable {
    var id: String; var kind: String                 // catchUp, whatFits, protein
    var title: String?; var detail: String?          // the engine's own words, for catchUp and protein
    var foods: [String]; var kcal: Int?; var leaves: Int?; var onTarget: Bool
}
struct MacroWeightTile: Codable, Equatable {
    var kind: String; var weight: MacroWeight?; var day: String?     // weighIn (the last), weighed (today's)
    var weekly: String?; var pace: String?; var paceShort: String?; var tone: String?
}
struct MacroDayState: Codable, Equatable { var day: String; var chosen: String?; var choices: [MacroChoice] }
struct MacroWeighInRequest: Codable, Equatable { var day: String?; var text: String?; var nudge: Int; var dateMillis: Int64? }
struct MacroWeighInScreen: Codable, Equatable { var text: String; var unit: String; var dateMillis: Int64; var canSave: Bool; var later: Bool; var recent: [MacroWeighInRow] }
struct MacroWeighInSave: Codable, Equatable { var action: String; var kind: String; var text: String?; var dateMillis: Int64?; var id: String? }   // save, ignore, use, delete
struct MacroFitsRequest: Codable, Equatable { var action: String; var id: String }
struct MacroDayStateRequest: Codable, Equatable { var day: String; var state: String? }
```
**How:**
- `MacroLogDay` gains `dayState: MacroDayState?` for a past day, in both languages, with its golden files.
- **Up next** passes `offers` for the three kinds. The first row's button is the accent, the second's quiet. Words from iOS: "What fits tonight", "Greek yogurt + Banana · 280 kcal · on target" or "· leaves 120". The row stacks at `STACKED_FONT_SCALE`. Not there at all with nothing waiting.
- **The Weight tile** (`today.glance.weight`) is the only tile, so it's across both columns: "Weigh in" over "Last 82.3 kg, yesterday" or "First thing, after the bathroom"; after today's reading, the weight and "−0.45 a week, slower than planned" in the pace's colour. It opens the weigh-in both times until M5d brings the trend's page (X27). Away with nothing weighed, it isn't there.
- **The sheet** (`weighIn.*`): the number at 48 sp between − and + (0.1 kg or 0.2 lb, repeating while held), "When" with Material's date and time pickers up to now, the footer "Daily, first thing, after the bathroom and before eating. Single readings are mostly water; the trend is what counts.", and Recent, ten at most, with a swipe or a menu to Ignore, Use or Delete (typed ones only). A time later than now turns Save off and says "That's later than now." The number is ready with the last weight; with none, the keyboard is up.
- **Done logging:** "Done logging today?" on Today and "How complete is this day?" under a past day, two choices (`today.dayState.<raw>`), a tap on the chosen one clears it, and the note under them word for word.
- `-sheet weighIn` opens the sheet.

**Tests first:**
- `upNextOffersOnlyWhatCanBeDone`; `whatFitsLogsItsFoodsInOneGo` at 18:00 with `-seedToday`; `protein` and `catchUp` carry the engine's words.
- `weighingInShowsOnTheTile`; `poundsAreKeptAsKilograms`; `aWeightNobodyHasCantBeSaved`; `yesterdaysWeighInIsAtSeven`; `ignoringTheLastReadingShowsTheOneBefore`; `aDoubleTapOnSaveWeighsInOnce`.
- `markingYesterdayPartialAndClearingItLeavesNothing`; `aCompleteDayHasNothingToCatchUp`.
- `TodayMoreTextTest`: every line above, "82,3" in Norwegian included.
- Device: weigh in from the tile, the snackbar "Weighed in · 82.3 kg", the tile; ignore one; mark a day; 200% font and dark.

**Run:** the Android checks. **Look:** Today at 18:00 with `-seedSampleData -seedPlan -seedToday`, beside iOS's.

**Commit:** "Weigh in, mark a day done and see what's next on Android's Today"

---

### The gate (the controller, after the last task)

1. A walk on a clean install by hand: set up, type a breakfast, undo it, look up a lunch, change its amount, move it to yesterday, save it as a meal, weigh in, mark yesterday done, restart the app. Everything is still there.
2. The same with the USDA copy failing (the test hook of M5a's Task 6): the app opens, says nothing it can't do, and quick add works.
3. All timing numbers, optimized, over five years, against the table; a phone's if the owner runs one.
4. Every screen of this part in light, dark, 200% font and a right-to-left pseudo-locale, beside iOS's. TalkBack through one meal logged and moved.
5. `Scripts/build.sh android-size`: what FoodLogging added.
6. What iOS changed in the files named here since `9090d6fb`: `git log 9090d6fb.. -- Apps/MacroTrack/iOS Packages/NutritionEngine Packages/FoodDatabase`.
7. Docs: `docs/android.md` (calls, launch arguments, the search thread, `OPTIMIZED=1`), `docs/macro.md` (where rules moved), `docs/package-tests.md`, `agent-docs/decisions.md` (X17 to X33), `agent-docs/verification.md`. No `CHANGELOG.md` line: nothing an iPhone user would notice changed.

## Rulings this part proposes

Each goes in `agent-docs/decisions.md` at the gate. The controller should look at X19, X20, X25 and X29 first.

- **X17** FoodLogging holds what needs both the log and the catalog: entries, a person's foods, amounts, and what the composer and the logger make of words. Everything else of the log goes to NutritionEngine. Why: the Watch app and the widgets can use the second half and never carry the catalog. If wrong: files move between two packages.
- **X18** Typed amounts are read by `FoodUnits.parseCount`, not `TypedNumber`. Why: iOS reads every Macro field with it, and "1½" is a normal thing to type for food. `TypedNumber` refuses it. If wrong: one call changes in three places.
- **X19** Search stays on the one Swift thread if it holds it no longer than 100 ms at p95 and 250 ms at worst; otherwise it gets a thread and a read-only handle of its own. Why: one thread is what keeps `setenv` and the store safe, and a second is only worth its rules if it's needed. If wrong: a tap on + lags behind typing on a slow phone, and the second thread is built later from the same files.
- **X20** A write answers from the records in memory, and the analysis follows in `settle`. Today shows the food at once and This week a moment later. Why: iOS does the same, and reading five years again for one coffee can't be quick. If wrong: a screen shows a target that's one write old until `settle` ends.
- **X21** Undo is a snackbar for the last action, held in Swift's memory by a token, for Material's long duration (10 s; iOS's toast has 4). After the app is ended by the system there's nothing to undo. Why: the spec's line 236 and Lift's P178. If wrong: one step more to keep.
- **X22** Every write carries an action id, and a repeated one gets the first one's answer. A tap on a + is its own action. Why: a retry after a lost answer mustn't log lunch twice, and iOS wants a second tap to log again. If wrong: a set of 32 ids goes.
- **X23** `RecordDatabase` says for each record whether it was written, and why not. A throw means nothing was. Why: iOS reads an empty answer as a failed save, which on this store could also be a skipped row. If wrong: two return types change back.
- **X24** Return in the logger is one call that finds the best match and logs it. iOS holds the Return until the rows arrive and drops it if the person types on. Here typing on drops it only before the call has begun. Why: the search and the write are on one thread anyway, and the held Return's state isn't needed. If wrong: someone who presses Return and types on within a tenth of a second logs what they pressed Return on; Undo is there.
- **X25** Two tabs, Today and Log, until M5c to M5e each bring one. Tasks 7 to 10 reach the shared branch together, so no build has an hour's + without a logger. If wrong: a build with fewer buttons for some days.
- **X26** Up next shows three of its kinds, and the choice is made before its limit of two. Why: a row whose button does nothing is worse than no row. If wrong: a person whose plan needs a look isn't told on Android before M5c, which has the page to look at.
- **X27** After today's reading, the Weight tile opens the weigh-in, where iOS opens the trend. Why: there's no trend page until M5d, and the sheet has the last ten readings. If wrong: one line, which M5d changes anyway.
- **X28** Words that name what Android hasn't got are changed: "Add food" for "Add food, or say what you ate"; "Try fewer words, or add just the calories." for the line that offers the barcode and a description; one plain line that packaged foods aren't in this version. If wrong: three strings.
- **X29** Own foods, favourites and corrections aren't read on Android until M5g, which can also write them. Their groups, the star and the pencil aren't shown. Why: nothing on Android can make one before then, a restored backup included. If wrong: nothing until M5g; then `FoodSearch` is given three more lists.
- **X30** One food is "1 food" everywhere on Android, where iOS can say "1 foods" (below). If wrong: one plural.
- **X31** Weigh in refuses a time later than now in words. iOS's picker stops at now; Material's time picker can't. If wrong: one string.
- **X32** The amount's keypad state goes to Swift and back with each key. Swift keeps nothing. Why: the rules are `AmountEntry`'s, a rotation keeps the amount, and it's how onboarding works. If wrong: a key costs a hop, which Task 6's budget would show.
- **X33** Which foods are picked out is Kotlin's own state, like a scroll position. What a move does with them is Swift's. If wrong: iOS's `LogSelection` moves to NutritionEngine and crosses.

## Found against the notes, the spec, the docs and the request

1. **The request** asks for "a food's own name edited for one entry". iOS has no such thing (above, under Sheets). Nothing is planned for it.
2. **The notes** say search should tell people that packaged foods "come later". That's a promise in the app's words. X28 says what's true of the version instead.
3. **The notes** ask for `Int(exactly:)` with a test. The trap it avoids is only on 32-bit phones, and no emulator test here runs 32-bit code.
4. **The notes** put about 10 tasks here. It's 12, since the package moves are four of them.
5. **M5a's plan** says typed text is read by `TypedNumber`. That's right for setup's whole and decimal numbers, and wrong for food (X18).
6. **M5a's plan** has `todayJSON` run the whole of `refresh`. With writes on the page that makes every tap wait for an analysis. Task 6 changes it (X20). If M5a's Task 7 isn't written yet, tell its implementer.
7. **`RecordDatabase.insert`'s own comment** says a taken id "follows the same newest-wins order as an import", and leaves out that the caller isn't told. Task 1 settles it.
8. **CLAUDE.md, README.md and `docs/architecture.md`** say ten packages. FoodLogging is the eleventh. The `new-package` skill adds watchOS to every package; this one must not have it.
9. **iOS's camera, microphone, star and pencil** sit in screens M5b builds. Each is left out, and none is drawn dead.

## iOS findings, listed and not planned

1. **"1 foods".** A saved meal can be cut down to one food (Remove, `MealViews.swift:405-411`), and then its row says "1 foods · …" and its button "Log 1 foods" (`MealViews.swift:257, 415`). `saveMeal`'s toast has the same form (`SavedMealsModel.swift:72`).
2. **An edit that isn't saved isn't said.** `log` checks that food was stored; `update`, `delete`, saving a meal and `weighIn` don't, because `RecordStore.save` returns nothing (`RecordStore.swift:287-291`). A move that fails still says "Moved 1 food to today" (`AppModel.swift:1376-1388`).
3. **Quick add takes a number it can't read as 0**, with no sign of it (`Editors.swift:80-87`). Unreadable calories with 20 g of protein log 80 kcal.
4. **A food is logged by its short name and deleted by its whole one**: "Logged Greek yogurt", "Deleted Yogurt, Greek, plain, nonfat" (`AppModel.swift:1340, 1422`). It may be on purpose, so Android keeps it.
5. **A weigh-in for a day to come closes as if saved.** With a future day selected the sheet starts at 7:00 on that day (`Editors.swift:264-266`), and `weighIn` returns without a word (`AppModel.swift:1605`). The menu command is off on such a day, and leaving the Log tab goes back to today, so I found no way to reach it on an iPhone.

## Owner's items

- Add `Packages/FoodLogging/` to Xcode Cloud's file filter (`docs/ci-cd.md`).
- One run of `LogTimingTest` on a real phone, or a word that the emulator's numbers will do for now.
- Whether M5b should reach anyone's phone before M5c: until then the app logs, and only shows the plan.

## Carried on

- **M5c:** its tab; Up next's plan kinds and the check-in; `putAwayCheckIn`.
- **M5d:** its tab; the Weight tile opening the trend; vitamins and minerals in the amount sheet; the nutrient over its limit.
- **M5e:** its tab; the other tiles; a past day's doses, drinks and meal timing; gap badges; "ended your 14 h fast" in a receipt, and what its Undo does to the fast.
- **M5f:** the plan's meal, on the Log tab and in Up next.
- **M5g:** own foods, favourites and corrections in search and the logger; the star and the pencil; Settings' hours for the Log tab (`logFirstHour`, `logLastHour`), which Swift already reads.
- **M5h, M5i:** scanning, photos, descriptions, estimates in place; "Estimate" in place of "Find".
- **M5j:** pull to refresh; food and weight to Health Connect (what iOS does in `syncHealth`, `AppModel.swift:1356`), and the heart on a reading that came from it.
- **M5k:** hours in columns, sorting, the pane, ⇧-click and a rail in place of the bar.

## Not settled from the code

- Every time in the budget table. Nothing has been measured on Android for Macro.
- Whether Material's `SwipeToDismissBox` and Navigation 3's several back stacks work as Lift's plans assume. Lift meets both first if it's ahead.
- Whether anything Foundation does inside a search reads the environment, which a second thread would need to know.
- Whether the Watch app's and the widgets' code would rather call `FoodMove` and `SavedMealEdits` too. Not looked into.
