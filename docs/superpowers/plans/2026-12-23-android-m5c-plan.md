# Stadig on Android, M5c: the plan in Stadig Macro — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Stadig Macro on an Android phone runs the person's plan. The Plan tab shows the assessment, then a recommendation to start, then the plan: its phase, targets, year, next check-in and what it's built on. A person can start it, choose another phase, plan again, answer the week's questions, take or refuse a change, set their own targets (at the end of setup too), and say they're away or ill. Every number, rule and record is the Swift code's, the same as on the iPhone.

**Architecture:**
- **Rules move first, in a lane of their own.** What iOS's `AppModel`, `PlanModel`, `TodayModel` and the Plan views decide moves into NutritionEngine, with tests. Tasks 1 to 3 touch nothing under `Android/`, so they can run beside M5b's Tasks 6 to 12.
- **One handle, whole screens**, as M5a and M5b have it: `MacroApp` answers strict JSON; Kotlin mirrors, view models and words are in `:macro:shared`; Compose is in `:macro:app`, in its own package `plan/`.
- **A tap starts the plan on screen.** MacroCore holds the plans it has offered. A request names one by its id, and one it no longer holds is refused, never replaced by another.
- **A write saves first and deletes after**, each step seen to have landed before the next. Every stamp is later than what the store holds, a deletion included.
- **A plan write analyses in the call.** Only the week's answers follow M5b's quick path: patch, answer, `settle`.

**Tech Stack:** M5b's. No new library.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`: "The bridge", "Moving logic out of the iOS app models", "Screens and layouts".

**Builds on:** M5a (built, but for its gate) and M5b (`docs/superpowers/plans/2026-12-23-android-m5b-logging.md`). M5b's Tasks 1 to 5 are on `claude/android-macro`; Tasks 6 to 12 weren't built when this was written, so `settle`, `records(at:)`, `analysed(at:)`, action ids, `MacroRecords.swift`, the tab bar, `PageSheet` and `MacroUpNextItem` are taken from that plan and from `.superpowers/sdd/2026-12-23-android-m5b-logging/task-6-notes.md`. **Before Task 4, the controller checks this plan's Android tasks against what M5b built.** Line numbers, iOS and Android, are at `d4797ccd`. Earlier work moves some of them, so find code by symbol.

**How claims are marked:** what cites a file and line was read in the code. "(Assumed)" was not checked, and the task that relies on it says what to do if it's wrong. Nothing was built, run, tested or measured for this plan.

Also read before Task 1: `docs/macro.md`'s Plan, Up next, own targets and life mode parts and its debug arguments. Before Task 4: `docs/android.md` whole, `task-6-notes.md`, and M5a's section "A cold checkout", which holds here word for word.

## Global Constraints

From M5b's plan, changed only where a line says "M5c":

- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere, commit messages included.
- No third-party dependencies. The Apple apps use Apple frameworks only. What ships on Android is Google's libraries, Kotlin's and the Swift project's (`stadig.allowed-groups` enforces it), plus the platform's zlib.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. Logic an iOS app model or view holds and Android needs moves into a package first with its body unchanged, and iOS then calls it. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Changing a published shared payload means a schema bump and a migration test. M5c changes none: every record kind here stays at its schema.
- Every user-visible Android string goes in `strings.xml` (M5c: `strings_plan.xml`, `strings_targets.xml` and `strings_life.xml`).
- Interactive elements get `Modifier.testTag` with the iOS identifier.
- Dates pass `now`, `today`, the zone and the calendar in. Many NutritionEngine functions default to `calendar: .current`, and some initializers to `Date()`: MacroCore always passes `Moment.calendar`, and sets `created` and `updatedAt` itself (M5c).
- No reporting: no analytics, crash reporters or ads. No food name, search or weight goes in a log line (M5c: nor a target, an answer, a waist or a life mode).
- Kotlin never decodes a record payload and never calculates. Rounding, units, "left" or "over", a share of a ruler: Swift says each. Kotlin words and draws it, and formats a moment as a time in the phone's 12- or 24-hour setting.
- Every Swift call runs on `SwiftThread`. An error becomes a `BridgeProblem` a screen can show, never a crash.
- **Contract types have no default values.** An optional is nullable, and a missing key decodes as null. An enum crosses as its `rawValue`, a day as `Day.iso`, an id as `UUID.uuidString`, a moment as milliseconds since 1970. Every type is in a golden file `Android/bridge/Contract/macro-….json`, read by Swift's `MacroContractTests` and Kotlin's `MacroContractTest`. A Swift type and its Kotlin mirror change in the same task.
- Labels a package defines and the engine's sentences cross as strings. Words an iOS view writes go in `strings*.xml`. A sentence put together from facts is built in `:macro:shared`, with a JVM test that pins iOS's English.
- What the person types crosses as text, and Swift reads it with `FoodUnits.parseCount`, as every iOS Macro field is read (`Components/Format.swift:97`; X18).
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
| The bottom bar, the snackbar host, `PageSheet`, `SheetHeading`, `STACKED_FONT_SCALE` | `:design` | M5b Task 7 puts them there. Used as they are. |
| Sources (`SourcesButton`, `SourceTopicCard`, `SourceRow`) | `:design/Sources.kt`, there already | Four of this part's places have a link: `plan`, `targets`, `phaseChooser`, `finishLine`. They use the call M5b's Task 7 makes for `today.sources`, each with its topics from `MacroSources`. If M5b left Sources owed, these four are owed with it and no link is drawn (X15). |
| Date picking | `:design/InkDatePicker.kt` (new, over Material's `DatePickerDialog`) | M5b's Task 7 and Lift's life mode sheet each need one. Whoever lands first puts it in `:design`; Task 10 here needs a first selectable day. |
| Life mode editing | `SystemCore/Schedule/LifeModes.swift` | Already shared (`edited`, `moveStart`, `moveEnd`, `editorEnd`, `isValid`, `normalized`, `deleted`). Nothing to move. |
| Lift's new periods and its End (`LiftEngine/LifeModeEditing.swift`) | not shared | Lift's vacation starts a week ahead and its End ends yesterday. Macro's starts today and "End today" keeps today (`SettingsView.swift:264-275`, `450-454`). Two rules on iOS, so two here. |
| Lift's sheet queue (`SheetEditor`, `:lift:shared`) | not shared | It's internal and built on `LiftAppModel`. Macro's life mode sheet has three dates and a switch, and sends one request at a time (Task 10). |
| How a sheet says a problem | the sheet itself | Lift's ruling: the root's snackbar is behind a modal sheet, so a sheet shows its own problem with Try again. Same here. |

## What iOS shows, and where each thing goes

A compact iPhone only. "T6" is Task 6. Paths are under `Apps/MacroTrack/iOS/`.

### The Plan tab's frame (`Plan/PlanView.swift`)

| iOS | M5c |
|---|---|
| The tab itself, third in the bar | T6: `MacroTab.PLAN`, tag `tab.plan` |
| Eyebrow (53-62): "Dec 21 – Jan 17", "Assessment · day 9 of 21", "Your plan"; title "Plan" | T6 |
| Menu `plan.menu` ("Plan options") with Replan… `plan.replan`, only with a plan (72-82) | T7, with the sheet it opens |
| Settings `plan.settings` (83) | M5g: there's no Settings page |
| The composer at the foot (`roomForComposer`, 43) | T6, M5b Task 8's composer |
| Two columns on iPad, the Mac and Vision Pro (26-41, 124-162); the Mac's Plan menu | M5k; a Mac has no Android counterpart |

### Before a plan (`cards`, 108-121)

| iOS | M5c |
|---|---|
| Targets card with the person's own targets on | T6 to see, T9 to change |
| Assessment card `plan.assessmentDay`, its ruler, what's been learned (610-656) | T6 |
| "Set my own targets" `plan.setOwnTargets` (639-651) | T9, drawn from then on |
| Maintenance card with its range (659-744) | T6 |
| Recommendation card: "Recommended" or "Early look", headline, phases, arc, Why?, confidence (747-786) | T6 |
| `plan.start`, `plan.choosePhase`, "Starting it uses the plan's targets in place of your own." | T7 |
| Sources (`plan`) | T6 |
| Finish line row `plan.finishLine` | T10, shown only while a waist can reach the plan (X34) |
| Meal prep card; Supplements card | M5f; M5e: neither has its page |

### With a plan (`cards`, 96-107)

| iOS | M5c |
|---|---|
| Goals changed `plan.goalsChanged`, `plan.goalsReplan` (937-958) | T8 |
| The decision `plan.decision`, `plan.keepCutting` (`DecisionCard.swift`) | T8 |
| Plan check: "Use the updated plan" `plan.useUpdated`, "Keep my plan" `plan.keepPlan` (962-999) | T8 |
| "Plan finished", with what comes next (928-929) | T6 to see, T7 to start |
| Phase card: `plan.currentPhase`, `plan.week`, `plan.pace`, a ruler a week, `plan.nextPhase` (168-273) | T6 |
| `plan.finishLineProgress` | T6; without a waist it isn't there (X35) |
| Targets card: `plan.kcal`, macros, `plan.nextWeek`, the note, the trend and its verdict, `plan.why` (278-476) | T6 |
| `plan.adjust`; `plan.ownTargets` with `plan.usePlans` | T9 |
| Year card `plan.year` (490-540) | T6 |
| Next check-in `plan.checkIn` (543-583) and the Check-ins page behind it (586-608) | T8: the row and the page together, so it's never a row that goes nowhere |
| Deload row `plan.deload` (`DeloadRow.swift`) | M5l: it's read from Stadig Lift's calendar. Nothing stands there: `MacroAnalysis.deload` is nil without one |

### Sheets

| iOS | M5c |
|---|---|
| Choose a phase, `phaseChooser.<kind>`, `phaseChooser.cancel` (839-914) | T7 |
| Mini-cut's length, `phaseChooser.miniCut.<id>`, `.start` (`MiniCutLength.swift`) | T7 |
| Replan: `replan.goals`, `replan.use`, `replan.choose`, `replan.cancel` (`ReplanSheet.swift`) | T7 |
| `replan.working` | Not needed: Change goal analyses before it answers, so the plan is there when the sheet opens. The sheet's first moment is `PageSheet`'s plain wait |
| Your targets, `targets.*` (`TargetsSheet.swift`) | T9 |
| Finish line, `finishLine.*` (`FinishLineSheet.swift`) | T10 |

### Check-ins (`CheckInsScreen` 586-608, `CheckInHistory` 1004-1031)

| iOS | M5c |
|---|---|
| Eyebrow "Plan", title "Check-ins"; maintenance; "Weekly check-ins", "The last 8" | T8 |
| A row: day, "Yours", kcal, reason, "Hunger: A lot · Keep going: Yes" | T8 |
| The week's three questions, `checkIn.<question>.<answer>` (`WeekQuestions.swift`) | T8, here and in Up next |

### Up next's plan rows (`Today/UpNextSection.swift`)

| Row and its actions | M5c |
|---|---|
| Plan check, **Review**; the plan ready or finished, **See plan** | T8 |
| The decision `upNext.decision`: **Keep cutting** `upNext.keepCutting`, or **Change goal** `upNext.changeGoal` with **Not now** `upNext.notNow`, or **See plan** | T8 |
| Goals changed `upNext.goalsChanged`, **Replan** | T8 |
| The weekly check-in, **Got it**, with its questions | T8 |
| A nutrient over its limit; Connect Apple Health; the meal plan's meal | M5d; M5j (Health Connect); M5f |

### Elsewhere

| iOS | M5c |
|---|---|
| Setup's last step: "Set my own targets" `onboarding.ownTargets` (`Onboarding/OnboardingView.swift:359-372`) | T9 |
| Life modes, in **Settings** (`Settings/SettingsView.swift:248-290`): rows `settings.lifeMode`, "Start a life mode" `settings.startLifeMode` with Vacation, Ill, Crunch | T10, on the Plan page until M5g brings Settings (X36) |
| The life mode editor, `lifeMode.*` (397-492) | T10 |
| "Shared with Stadig Lift." in the section's footer (288) | Left out until M5l, when it's true |
| Changing goals, height or sex after setup | M5g. Until then goals change only by **Change goal** |
| A reminder that a check-in is due | iOS has none: its reminders are supplements' and fasts' (`AppModel.swift:755-759`). None here |
| Widgets, the Watch, sharing with Stadig Lift | M5j, M6, M5l |

## What moves out of the iOS app

Bodies unchanged; iOS calls the moved code. `Date()` and `.current` become parameters.

| From | What | To | Task |
|---|---|---|---|
| `Plan/PlanModel.swift:74-87` | `PhasePlan.chosen`, `lowercasingFirst` | `PlanChoice.swift` | 1 |
| `PlanModel.swift:11-19` | `choose`'s weeks (mini-cut 4, reverse diet 6, else 8), snapped to Sundays | `PhasePlan.chosen(_ kind:…today:)` | 1 |
| `PlanModel.swift:91-94` | `replanLine` | `PlanChoice.swift` | 1 |
| `PlanModel.swift:99-130` | `MiniCutChoice` | `PlanChoice.swift` | 1 |
| `App/AppModel.swift:1703-1711` | `holdRecommendations` | `PlanOffers.init` | 1 |
| `AppModel.swift:1719-1723` | `dropOffersRuledOut` | `PlanOffers.dropRuledOut` | 1 |
| `AppModel.swift:1744-1747` | `replanned` | `PlanOffers.replan` | 1 |
| `AppModel.swift:1681-1688, 1692-1695, 1764-1769` | what `keepPlan`, `putAwayCheckIn` and `answer` save | `PlanEdits` | 1 |
| `AppModel.swift:1778-1793, 1832-1836` | what `keepCutting`, `declineFinishOffer` and `save(plan:over:)` save | `PlanEdits` | 1 |
| `AppModel.swift:1799` | the goals after the finish line | `PlanEdits.afterFinish` | 1 |
| `AppModel.swift:1752-1755`, `PlanModel.swift:25-28` | `planDecision`, `planGoalsChange` | `PlanEdits` | 1 |
| `Today/TodayModel.swift:16-28` | `DecisionOffer` | `PlanChoice.swift` | 1 |
| `PlanView.swift:176-208, 262`, `PlanModel.swift:48-52` | the phase card: weeks filled, which are labelled, the pace and when it's shown | `PhaseFacts` | 2 |
| `PlanView.swift:495, 500, 524, 537` | the year: phases still to run, their widths, a date within 45 days else a month | `YearFacts` | 2 |
| `PlanView.swift:407-421` | which of next week's numbers are said, and when none are | `NextWeek.shown(allMacros:)` | 2 |
| `PlanView.swift:458-475` | what the trend line says | `MacroAnalysis.trendLine` | 2 |
| `PlanView.swift:665, 709-712` | how sure maintenance is (350, 200), and its range's bar | `MaintenanceEstimate.sureness`, `.bar` | 2 |
| `PlanView.swift:576-582` | the next check-in as today, a weekday or a date | `NextCheckInFacts` | 2 |
| `PlanModel.swift:61-66` | `finishLineProgress` | `MacroAnalysis.finishLineProgress(in:)` | 2 |
| `TodayModel.swift:72-76` | `answerableCheckIn` | `CheckIns.answerable` | 2 |
| `Plan/WeekQuestions.swift:50-101` | `WeekQuestion` | `WeekQuestion.swift` | 2 |
| `UpNextSection.swift:263-274` | a check-in's place (next week, today, a day) and its change (under 5 kcal it "holds") | `CheckInNote` | 2 |
| `Plan/TargetsSheet.swift:248-257, 286-294, 298-313, 339-343` | the sheet's draft: typing, − and +, "Start from these", the difference | `TargetsDraft` | 3 |
| `SettingsView.swift:249, 264-275, 449` | which life modes are listed, the three new ones, when "End today" is there | `MacroLifeModes` | 3 |

**Not moved, with why**
- `PlanStart`, `CheckInSaves`, `OwnTargets`, `MacroUpkeep`, `MiniCuts`, `FinishWaist`, `PhasePace`, `UpNext`: in NutritionEngine already.
- `upNext(now:)`'s feed (`TodayModel.swift:57-64`): it hands fields over and decides nothing. M5b's Task 12 has its own.
- `PhaseKind.explanation` (`PlanView.swift:824-834`), the basis sentences, the targets sheet's notes: words a view writes. They go in `strings_plan.xml` and `strings_targets.xml`, pinned by a JVM test.
- Colours (`PhaseKind.color`, `Verdict.color`): each app's look.
- The order of the cards, and `PlanView`'s and the sheets' layout.
- NutritionEngine and not SystemCore: Stadig Lift asks none of these questions.

## What Android writes

"Later than the store" is one rule in MacroCore: `max(now, the stored copy's stamp + 1 ms)`, where the stored copy may be a deletion (X37).

| Kind | When | Id and stamp |
|---|---|---|
| `PhasePlan`, new | Start, a phase chosen, a mini-cut, Use this plan | The offered plan's id. `created` is the moment of the tap (X40). `updatedAt`: later than the store's copy of that id **and than every other plan stored**, since the plan in force is the newest stamped (`MacroReading.plan`). iOS stamps `now` (`PlanStart.swift:24`). |
| `PhasePlan`, changed | Use the updated plan, Keep cutting, Not now | The same id and `created`; later than the store, as `AppModel.swift:1832-1836`. |
| `PhasePlan`, deleted | the plans a new one replaces | `RecordDatabase.delete`, once the new plan is `.written`. |
| `CheckIn`, new | a plan's first targets, own targets, back to the plan's | `CheckIn.id(for: day)`, through `CheckInSaves.forItsDay` and `.own`; then later than the store. Monday's follows on a Sunday (`CheckInSaves.swift:33-41`). |
| `CheckIn`, changed | Keep my plan, a week's answer | The same id; later than the store. |
| `CheckIn`, deleted | others on a saved day; the person's own, going back during the assessment (`OwnTargets.Back.remove`) | after the day's own is `.written`; for `.remove`, all of them in one batch. |
| `MacroSettings` | the check-in put away, the finish line, a plan started (`phaseOverride` cleared) | `MacroSettings`'s one id; later than the store. |
| `ProfileRecord` | Change goal | its one id; later than the store. iOS stamps the clock alone (`AppModel.swift:1552`). |
| `LifeModeRecord` | Save, End today, Delete | the period's id; later than the store. A delete is a saved copy with `deletedAt` set to that stamp (`LifeModePeriod.deleted(at:)`), never `RecordDatabase.delete`: a tombstone of the period is what other devices need. |

**Order.** Start: refresh, find the offer, save the plan, delete the plans it replaces, save the check-ins (each day's own, then that day's others deleted), save the settings with `checkInPutAway` from what the store then holds (`CheckInSaves.weekCheckInDay`), read and analyse. iOS deletes first in both places (`AppModel.swift:1629-1630, 1660-1661`).

**A failure half way.** Each step is its own transaction, because `RecordDatabase` takes one record type at a time.
- The plan isn't written: nothing else is touched, and the old plan stands.
- The plan is written and a later step throws: the new plan is in force. Kotlin gets `Failed`, and says "That wasn't saved." with Try again, which sends the same action. MacroCore keeps the plan it was starting with that action until it succeeds, since by then the offer itself is ruled out. Going through it again saves the same records under the same ids.
- A step answers with a row not `.written`: with stamps made as above that can only be a copy from a newer app, or a record that wouldn't encode. The result is `notSaved`, nothing after it runs, and there's no Try again: it would only be skipped again.

**A repeated tap.** Every write carries M5b's `action` (X22). The same action gets the first one's answer. A different action over something already done finds nothing to do and says `nothing`: the offer is gone after Start, `planCheck` is nil after Keep my plan, the decision no longer offers Keep cutting. A week's answer says which answer is wanted, so a second tap can't take it back by accident (X42).

## What the plan does by itself

All of it happens in `MacroApp.analyse` (`MacroApp.swift:228-273`, built in M5a), which runs the rules iOS's `recompute` and `show` run (`AppModel.swift:620-760`). On Android it runs when the app is opened or resumed, on a new day or zone while it's open (`followTheClock`, each minute), when food logged for later comes due, and after writes (`settle`). Nothing runs while the app is closed. On iOS it's the same, but another of the person's devices may have done it and synced; Android has no sync yet.

| What | When | Not opened for weeks |
|---|---|---|
| The weekly check-in: targets step to the trend, 150 kcal or 7.5% at most (`Energy.swift:480`) | From the Sunday before the Monday nearest a week after the last (`CheckIns.isDue`, 418) | One check-in when it's opened, dated that day or the Monday it's due, whichever is later (`dueDay`, 405). One step, however many weeks passed. The missed weeks have none. |
| A plan check on a plan the person runs (`PhasePlanner.check`) | With the check-in; offered until used, kept or replaced | Found by that one check-in |
| A managed cut's pace, from the distance to the finish line | With the check-in | That one check-in sets it. Without a waist it stays 0.5% |
| A week at maintenance after "No" to "Can you keep going?" | At once, when the decision is over 14 days off (`ManagedDecision.swift:94-114`) | Nobody answered, so none |
| The decision: carry on, slow gain, cut again, finish | While its week runs. Without Stadig Lift's deloads that's the last 7 days of each 35 (`ManagedPlan.swift:322-329`); a mini-cut's own last week | A week that passed unopened is never decided. The plan runs on by its dates, and the cut still ends where the forecast ended it, three blocks at most |
| A plan's phases on Sundays (`MacroUpkeep.planOnWeeks`) | Once, over an old plan | The same |
| The plan's last phase is over | The day after; "Plan finished" and Up next's row every day until something's chosen | The last targets hold (`PhasePlan.phase(on:)`) |
| The assessment is over | Its last day passed, logged or not | The recommendation is ready, and says "Early read" when the data is thin |

Known difference, M5a's: Android analyses without Stadig Lift's calendar, tape, strength and steps, so the same week can come out differently from an iPhone's, under the same id and stamp. M5l and M7 have to settle that before any sync. Nothing here makes it worse.

## Safety rules

What iOS applies, and all of it reaches Android because MacroCore calls the same functions. `MacroPlanSafetyTests` (T5, with rows added in T9 and T10) holds each through JSON, so a wrong input from MacroCore would show.

| Rule | Where (NutritionEngine) | Android's test |
|---|---|---|
| A cut never goes under resting burn; a mini-cut under 80% of it | `Targets.swift:98-122` | `aCutNeverGoesUnderRestingBurn`, `aMiniCutStopsAtFourFifthsOfIt` |
| Calories under the floor rise to it at once | `Energy.swift:475-482` | the same tests, over a check-in seeded under it |
| Targets move 150 kcal or 7.5% a week at most | `Targets.swift:66`, `Energy.swift:480` | `weeksAwayMoveTheTargetsOneStep` |
| A managed cut loses 0.5% to 1% a week; a mini-cut 1.5%, for 2 to 6 weeks | `ManagedPlan.swift:173-204`, `MiniCuts.swift:7` | `onlyTwoToSixWeeksCanBeAskedFor` |
| Three blocks of cutting at most, then a slow gain | `ManagedPlan.swift:168`, `ManagedDecision.swift:164-165` | `aThirdBlockEndsInASlowGain` |
| "No" ends the cut, or gives a week at maintenance now | `ManagedDecision.swift:94-114, 188` | `sayingNoBringsAWeekAtMaintenance`, `takingItBackEndsIt` |
| Worst hunger or tiredness twice running ends it; so do falling strength, calories at the floor and lapsed logging | `ManagedDecision.swift:161-206` | `twoWeeksWipedOutEndTheCut` |
| No cut at the lean floor | `Phases.swift:321`, `ManagedDecision.swift:174-177` | Can't arise before M5l: it's Stadig Lift's physique |
| Surplus 500 kcal at most | `Targets.swift:111` | the engine's own |
| Own targets 1,000 to 6,000 kcal, protein within the calories, the grams in step | `OwnTargets.swift:82, 98-106` | `ownTargetsUnderAThousandAreRefusedBySwiftToo` |
| A finish line 40 to 200 cm | `FinishWaist.swift:44-49` | `aWaistNobodyHasIsRefused` |
| No deficit on a day ill, away or in a crunch | `Targets.swift:161-178` | `anIllDayHasNoCalories`, `aCrunchIsAtMaintenance` |

**What isn't there, on iOS either:** no rule about age, pregnancy or being underweight applies to a plan or to own targets. They exist only for long fasts (`Fasting.swift:409-414`: under 18, BMI under 18.5). Someone of 16, or with a BMI of 17, who chose Leaner is recommended a cut (`Phases.swift:286-292`). M5c copies iOS and adds nothing (X46). It's first on the list for the owner.

## Typed numbers

- **Own targets** (T9): calories and grams on the phone's number keyboard. In calories, `, . '` and spaces (plain, no-break, narrow) are dropped before reading, so "2,100", "2.100" and "2 100" are 2100 (`TargetsSheet.swift:288`); so "2100.5" is 21005, which is over 6,000 and refused, as on iOS. Grams are read as they are, so "82,5" and "82.5" are both 82.5; the field shows whole grams once it's left.
- Typing calories moves carbs and fat from where they were when the calories began to change; protein stays. Typing grams moves the calories.
- A text that can't be read, or an emptied field, leaves the numbers as they were; leaving the field shows them again. Nothing turns red.
- Numbers that can't be targets turn "Use these targets" off, and the note under the calories says why in amber (`Ink.ok`): "At least 1,000 kcal a day.", "At most 6,000 kcal a day.", "Protein alone is 1,240 kcal, more than the calories.", "Protein, carbs and fat come to 2,240 kcal."
- **The finish line** (T10): the decimal keyboard, read by `FoodUnits.parseCount`, taken to 0.5 cm or 0.25 in. "82,5" and "32 3/4" both read. Outside 40 to 200 cm, or unreadable, Save is off with no other sign, as on iOS (`FinishLineSheet.swift:61-63, 119`). The default typed back stays the default (`FinishWaist.kept`).
- Units come from the profile: kg or lb for the trend, cm or in for the waist. Targets are kcal and grams everywhere.
- Kotlin writes each number in the phone's locale; what crosses has "." and no grouping.

## New calls and screens, in one place

`MacroApp` gains these public methods, each `(…, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String`; Kotlin one `suspend fun` for each, ending `(…, nowMillis: Long, zoneId: String): BridgeResult<T>`:

| Swift | Kotlin | Answer | Golden files | Task |
|---|---|---|---|---|
| `planJSON()` | `plan()` | `MacroPlanScreen` | `macro-plan-assessment`, `-ready`, `-running`, `-own`, `-finished` | 4 |
| `replanJSON(requestJSON:)` | `replan(MacroReplanRequest)` | `MacroReplanScreen` | `macro-replan-request`, `macro-replan` | 4 |
| `phaseChooserJSON(requestJSON:)` | `phaseChooser(MacroChooserRequest)` | `MacroChooserScreen` | `macro-chooser-request`, `macro-chooser`, `macro-chooser-trip` | 4 |
| `startPlanJSON(requestJSON:)` | `startPlan(MacroPlanStart)` | `MacroPlanResult` | `macro-plan-start`, `macro-plan-result` | 4 |
| `changePlanJSON(requestJSON:)` | `changePlan(MacroPlanChange)` | `MacroPlanResult` | `macro-plan-change` | 5 |
| `checkInsJSON()` | `checkIns()` | `MacroCheckInsScreen` | `macro-check-ins` | 5 |
| `answerWeekJSON(requestJSON:)` | `answerWeek(MacroWeekAnswer)` | `MacroPlanResult` | `macro-week-answer` | 5 |
| `targetsJSON(requestJSON:)` | `targets(MacroTargetsRequest)` | `MacroTargetsScreen` | `macro-targets-request`, `macro-targets`, `macro-targets-refused`, `macro-targets-setup` | 9 |
| `saveTargetsJSON(requestJSON:)` | `saveTargets(MacroTargetsSave)` | `MacroPlanResult` | `macro-targets-save` | 9 |
| `completeOnboarding(answersJSON:)`, its request now a `MacroOnboardingFinish` | `completeOnboarding(MacroOnboardingFinish)` | `MacroAppStatus` | `macro-onboarding-finish` | 9 |
| `finishLineJSON(requestJSON:)` | `finishLine(MacroFinishLineRequest)` | `MacroFinishLineScreen` | `macro-finish-line-request`, `macro-finish-line`, `macro-finish-line-own` | 10 |
| `saveFinishLineJSON(requestJSON:)` | `saveFinishLine(MacroFinishLineSave)` | `MacroPlanResult` | `macro-finish-line-save` | 10 |
| `lifeModeJSON(requestJSON:)` | `lifeMode(MacroLifeModeRequest)` | `MacroLifeModeScreen` | `macro-life-mode-request`, `macro-life-mode-new`, `macro-life-mode-stored` | 10 |
| `saveLifeModeJSON(requestJSON:)` | `saveLifeMode(MacroLifeModeSave)` | `MacroPlanResult` | `macro-life-mode-save` | 10 |

```swift
// PlanContract.swift (T4)
struct MacroPlanScreen: Codable, Equatable {
    var revision: Int; var analysis: Int; var today: String
    var place: MacroPlanPlace; var canReplan: Bool
    var goals: String?                       // GoalsChange.text
    var decision: MacroPlanDecision?; var check: MacroOffer?; var next: MacroOffer?
    var phase: MacroPhaseCard?; var targets: MacroTargetsCard?; var year: MacroYear?; var nextCheckIn: MacroNextCheckIn?
    var assessment: MacroAssessment?; var maintenance: MacroMaintenance?; var recommendation: MacroOffer?
}                                            // T10 adds finishLine: MacroFinishLineRow?, life: [MacroLifeRow]
struct MacroOffer: Codable, Equatable {
    var id: String; var kind: String         // recommended, early, finished, check, replan
    var headline: String; var goals: String? // replanLine, on Replan alone
    var phases: [MacroPhaseChip]; var arc: String?; var reasons: [String]; var confidence: String?
    var givesWay: Bool                       // the person's own targets are on
}
struct MacroTargetsCard: Codable, Equatable {
    var hasPlan: Bool; var kcal: Int?; var allMacros: Bool; var protein: Int?; var carbs: Int?; var fat: Int?
    var nextWeek: MacroNextWeek?; var own: MacroOwnLine?; var note: String?
    var trend: MacroTrend; var reasons: [String]; var confidence: String?
}
struct MacroPlanStart: Codable, Equatable {
    var action: String; var kind: String     // recommendation, next, check, replan, phase, miniCut
    var plan: String                         // the offer's id; for phase and miniCut, the one it's chosen over
    var choice: String?                      // a PhaseKind, or a mini-cut's length: "trip", "weeks.4"
}
struct MacroPlanResult: Codable, Equatable { var result: String; var status: MacroAppStatus }   // saved, nothing, changed, notSaved
// T5
struct MacroPlanChange: Codable, Equatable {
    var action: String; var kind: String     // keepPlan, gotIt, keepCutting, notNow, changeGoal
    var of: String                           // the check-in's or the plan's id it was tapped on
}
struct MacroWeekAnswer: Codable, Equatable { var action: String; var checkIn: String; var question: String; var choice: String? }   // nil takes it back
// TargetsContract.swift (T9)
struct MacroNumbers: Codable, Equatable { var kcal: Double; var protein: Double; var carbs: Double; var fat: Double }
struct MacroTargetsDraft: Codable, Equatable { var numbers: MacroNumbers; var base: MacroNumbers?; var field: String?; var text: String? }
struct MacroTargetsEdit: Codable, Equatable { var kind: String; var field: String?; var text: String?; var direction: Int }   // enter, type, leave, nudge, reference
struct MacroTargetsRequest: Codable, Equatable { var setup: MacroOnboardingAnswers?; var draft: MacroTargetsDraft?; var edit: MacroTargetsEdit? }
struct MacroTargetsSave: Codable, Equatable { var action: String; var numbers: MacroNumbers? }   // nil goes back to the plan's
struct MacroOnboardingFinish: Codable, Equatable { var answers: MacroOnboardingAnswers; var own: MacroNumbers? }
// LifeContract.swift (T10)
struct MacroLifeModeDraft: Codable, Equatable { var id: String; var kind: String; var start: String; var end: String?; var openEnded: Bool }
struct MacroLifeModeRequest: Codable, Equatable { var choice: String?; var id: String?; var draft: MacroLifeModeDraft?; var start: String?; var end: String? }
struct MacroLifeModeSave: Codable, Equatable { var action: String; var kind: String; var draft: MacroLifeModeDraft }   // save, endToday, delete
```

The small types inside them:

| Type | Fields |
|---|---|
| `MacroPlanPlace` | `kind: String` (phase, assessment, plan), `start: String?`, `end: String?`, `day: Int?`, `of: Int?` |
| `MacroPlanDecision` | `plan: String`, `title: String`, `detail: String`, `keepCutting: Bool` |
| `MacroPhaseChip` | `label: String`, `weeks: Int`, `percent: Double?` (signed, two decimals; nil at 0), `energy: String` (deficit, maintenance, surplus) |
| `MacroPhaseCard` | `label: String`, `week: Int`, `weeks: Int`, `percent: Double?`, `filled: [Double]`, `labels: [Int]`, `next: MacroNextPhase?` (`label`, `day`), `progress: String?` |
| `MacroNextWeek` | `day: String`, `kcal: Int?`, `protein: Int?`, `carbs: Int?`, `fat: Int?` |
| `MacroOwnLine` | `since: String?` (nil from today), `source: String` (plan, maintenance), `kcal: Int`, `protein: Int` |
| `MacroTrend` | `kind: String` (none, change, aims), `change: MacroWeight?`, `aim: MacroWeight?`, `verdict: String?`, `words: String?` |
| `MacroYear` | `until: String?`, `parts: [MacroYearPart]` (`label`, `now: Bool`, `weeks: Int`, `weight: Double`, `start: String`, `near: Bool`), `arc: String` |
| `MacroNextCheckIn` | `day: String`, `when: String` (today, week, later), `keepsYours: Bool` |
| `MacroAssessment` | `day: Int`, `of: Int`, `fraction: Double`, `learned: [String]`, `own: Bool` |
| `MacroMaintenance` | `kcal: Int`, `low: Int`, `high: Int`, `label: String`, `sureness: String` (good, fair, wide), `basis: String`, `days: Int`, `bar: MacroRangeBar` (`low`, `high`, `value`, `formula`, 0 to 1) |
| `MacroReplanRequest`, `MacroReplanScreen` | `held: String?`; `offer: MacroOffer?` |
| `MacroChooserRequest`, `MacroChooserScreen` | `over: String`; `over: String`, `own: Bool`, `kinds: [MacroPhaseKind]` (`id`, `label`, `recommended: Bool`), `lengths: [MacroCutLength]` (`id`, `label`, `end: String`, `trip: Bool`, `chosen: Bool`) |
| `MacroCheckInsScreen` | `revision: Int`, `analysis: Int`, `maintenance: MacroMaintenance?`, `more: Bool`, `rows: [MacroCheckInRow]` (`id`, `day`, `own: Bool`, `kcal: Int`, `reason: String`, `said: String?`, `questions: MacroWeekQuestions?`) |
| `MacroWeekQuestions` | `checkIn: String`, `questions: [MacroWeekQuestion]` (`id`, `text`, `spoken`, `choices: [MacroChoice]`, `chosen: String?`) |
| `MacroTargetsScreen` | `draft: MacroTargetsDraft`, `fields: [MacroTargetsField]` (`id`, `text`, `amount: Int`, `percent: Int?`, `share: Double?`), `problem: String?`, `reference: MacroNumbers`, `source: String` (plan, maintenance, startingPoint), `gap: Int`, `same: Bool`, `canSave: Bool`, `canGoBack: Bool` |
| `MacroFinishLineRow` | `text: String`, `unit: String`, `isDefault: Bool` |
| `MacroFinishLineRequest`, `MacroFinishLineSave` | `text: String?`; `action: String`, `text: String?` (nil is the default) |
| `MacroFinishLineScreen` | `text: String`, `unit: String`, `isDefault: Bool`, `standard: String`, `canSave: Bool` |
| `MacroLifeRow` | `id: String`, `label: String`, `end: String?` |
| `MacroLifeModeScreen` | `draft: MacroLifeModeDraft`, `title: String`, `purpose: String` (vacation, ill, crunch), `isNew: Bool`, `canOpenEnd: Bool`, `end: String`, `canEndToday: Bool`, `canSave: Bool`, `gone: Bool` |

`MacroWeight` and `MacroChoice` are M5b's and M5a's. A weekly change is a `MacroWeight` whose text has a sign and two decimals ("-0.40").

The calls sit in `MacroApp+Plan.swift`, `+PlanChanges`, `+Targets`, `+FinishLine` and `+Life`. On the Kotlin side the interfaces are `MacroPlanBridge` (T4, T5), `MacroTargetsBridge` (T9), `MacroFinishLineBridge` and `MacroLifeBridge` (T10), all implemented by `RealMacroAppBridge`.

## Order, and what can run side by side

```
1 → 2 → 3   the rules, out of the iOS app: beside M5b's Tasks 6 to 12
             │
M5b 6 ───────┴─ 4  reading and starting a plan, in MacroCore
                5  changing it, and the week's answers
M5b 7, 8 ────── 6  the Plan tab
                ├─ 7   start, choose, Replan
                ├─ 8   what's to decide, check-ins, Up next (after 7; and M5b 12)
                ├─ 9   own targets, on Plan and in setup
                └─ 10  the finish line and life modes
```

- **1, 2, 3** are one lane, one after another: each edits `AppModel.swift` or `PlanView.swift`. Nothing in M5b blocks them. They need no emulator, but each needs iOS builds, so they wait for the ledger's 25 GB of free disk like any implementer.
- **4** needs 1, 2, 3 (for `readsLift`) and M5b's Task 6. **5** needs 4. While 5 is built, **6** can start from 4 once M5b's 7 and 8 are in: it draws only what 4 answers.
- After 6: **7**, **9** and **10** run side by side; **8** needs 5 and 7 (its rows open Replan). They meet in `RealMacroAppBridge.kt`, `PlanPage.kt`, `LaunchArguments.kt` and `MainScreen.kt`, a few lines each.

**Where the first lane can meet M5b's Tasks 6 to 12**

| File | Who else | What to do |
|---|---|---|
| `docs/package-tests.md` | every M5b task that adds package tests | keep to your own lines; merge both sides |
| `Apps/MacroTrack/iOS/Today/TodayModel.swift` | M5b Task 12, which still owes three rules from the iOS app (the ledger's "To Task 12": when the Weight tile shows, when a day asks if it's done, what Up next is fed) | Tasks 1 and 2 take lines 16-28 and 72-76 and leave 57-64 and the tiles alone |
| `Apps/MacroTrack/iOS/App/AppModel.swift` | M5b Task 12, if a rule comes from there | Task 1 stays within `save(settings:)` (1530-1537), 1649-1836 and the two properties it replaces |
| `Packages/NutritionEngine/Sources/NutritionEngine/DayStateEdit.swift` | M5b Task 6's first commit (a comment) | not touched here |
| `Packages/NutritionEngine/Sources/NutritionEngine/UpNext.swift` | M5b Task 12 perhaps | not touched here |
| `Packages/SystemRecords/Sources/SQLiteStore/RecordDatabase.swift` | nobody after M5b Task 1 | Task 1 adds one method |
| `docs/macro.md` | M5b's gate | left to M5c's gate |

---

### Task 1: What choosing, starting and changing a plan saves

**Files:**
- Create in `Packages/NutritionEngine/Sources/NutritionEngine/`: `PlanChoice.swift`, `PlanOffers.swift`, `PlanEdits.swift`; tests `PlanChoiceTests.swift`, `PlanOffersTests.swift`, `PlanEditsTests.swift`
- Modify: `Packages/SystemRecords/Sources/SQLiteStore/RecordDatabase.swift`, and its tests
- Modify in `Apps/MacroTrack/iOS/`: `App/AppModel.swift` (1530-1537, 1649-1836), `Plan/PlanModel.swift`, `Today/TodayModel.swift` (16-28)
- Modify: `docs/package-tests.md`

**Interfaces produced:**
```swift
extension PhasePlan {
    public static func chosen(_ phase: PlannedPhase, over recommended: PhasePlan?, goals: [OutcomeGoal]?) -> PhasePlan
    public static func chosen(_ kind: PhaseKind, over recommended: PhasePlan?, goals: [OutcomeGoal]?, today: Day) -> PhasePlan
    public var replanLine: String { get }
    /// The same but for its ids and its moments: phases, rates, lengths, words and goals.
    public func saysTheSame(as other: PhasePlan) -> Bool
}
public struct MiniCutChoice: Identifiable, Hashable, Sendable {      // fields, all(today:trip:) and standard(in:) as PlanModel.swift:99-130
    public static let standardWeeks: Int
}
public enum DecisionOffer: Equatable, Sendable { case keepCutting, changeGoal, seePlan; public init(_ decision: PlanDecision) }

public struct PlanOffers: Hashable, Sendable {
    public private(set) var recommendation: PhasePlan?
    public private(set) var nextPlan: PhasePlan?
    public init()
    public init(_ analysis: MacroAnalysis?, plan: PhasePlan?, today: Day)
    public mutating func dropRuledOut(plan: PhasePlan?, today: Day)
    public static func replan(_ plan: PhasePlan?, analysis: MacroAnalysis?, goals: [OutcomeGoal]?) -> PhasePlan?
}

public enum PlanEdits {
    /// `now`, or a millisecond past `stored` when that's later.
    public static func stamp(_ now: Date, after stored: Date?) -> Date
    public static func saved(_ plan: PhasePlan, over stored: PhasePlan, now: Date) -> PhasePlan
    public static func keptCutting(_ stored: PhasePlan?, input: ManagedInput?, now: Date) -> PhasePlan?
    public static func declinedFinish(_ stored: PhasePlan?, now: Date) -> PhasePlan?
    public static func keptPlan(_ checkIns: [CheckIn], today: Day, now: Date) -> CheckIn?
    public static func answered(_ answers: WeekAnswers, _ checkIns: [CheckIn], today: Day, now: Date) -> CheckIn?
    public static func afterFinish(_ profile: SharedProfile) -> SharedProfile
    public static func decision(of plan: PhasePlan?, today: Day) -> PlanDecision?
    public static func goalsChange(_ analysis: MacroAnalysis?, plan: PhasePlan?, nextPlan: PhasePlan?) -> GoalsChange?
}

// SQLiteStore
extension RecordDatabase {
    /// When the stored copy was last written, a deletion's stamp included; nil when there's none.
    public func stamp<T: StoredRecord>(of type: T.Type, id: UUID) throws(SystemStoreError) -> Date?
}
```

**How:**
- iOS's `recommendation` and `nextPlan` stay readable under their names, now from one stored `PlanOffers`. Where iOS calls `holdRecommendations` and `dropOffersRuledOut` doesn't change.
- `save(settings:)` (1534) uses `PlanEdits.stamp` too. `save(profile:)` and the life mode saves keep stamping the clock: that's iOS's behaviour today, and it's on the findings list.
- `ManagedPlan.keepCutting` stamps the device's clock inside the engine (`ManagedDecision.swift:40`); `keptCutting` stamps it again through `saved(_:over:now:)`, as `AppModel` does today.
- `stamp(of:id:)` reads what `stored(kind:id:)` already returns. iOS's `RecordStore` doesn't get one: nothing there would call it.

**Tests first:**
- `PlanChoiceTests`: `aChosenPhaseIsThePersonsPlanMadeForTheirGoals` (`managed` nil, goals kept, "Cut, your choice."); `aReverseDietRunsSixWeeksAndTheOthersEight`; `theReasonQuotesTheRecommendationAndKeepsItsNames` ("You picked this over the recommendation: a cut…", one full stop); `theTripComesFirstAndIsChosen`; `withoutATripFourWeeksAreChosen`; `everyLengthEndsOnASundayButTheTrips`; `replanSaysWhichGoals` ("For Leaner and Bigger and stronger, from today.", "From today, before any goals are chosen.").
- `PlanOffersTests`: `aRecommendationOnlyWithoutAPlan`; `whatComesNextFromTheDayAfterTheLastPhase`; `startingAPlanRulesItsOfferOut`; `aSecondFinishedPlanKeepsTheOffer`; `replanWaitsForAnAnalysisOfTheGoalsAsTheyAre`; `twoAnalysesOfOneDaySayTheSame`; `anotherRateDoesNot`.
- `PlanEditsTests`: `everyEditIsLaterThanACopyStampedAhead` (each of the five, over a copy two hours ahead); `keepCuttingOnlyWhileItsWeekRuns`; `notNowOnlyAtTheFinishLine`; `keepingThePlanTakesTheChangeOffTheNewestCheckIn`; `onSundayAnAnswerGoesOnNextWeeksCheckIn`; `theDecisionStaysOnPlanAfterNotNow`; `aGoalsChangeIsOnlyForThePlanItWasFoundOn`; `afterTheFinishLineLeanerGivesWay`.
- Beside the store's tests: `theStampOfADeletedRecordIsTheDeletions`; `aRecordNobodyWroteHasNone`.
- `PlanAppTests` and `ManagedPlanAppTests` pass without a change to what they expect.

**Run:** the iOS checks, for NutritionEngine and SystemRecords; `Scripts/build.sh android-packages NutritionEngine` and `SystemRecords`.

**Commit:** "Move what choosing and changing a plan saves into NutritionEngine"

---

### Task 2: What the Plan page and a check-in say

**Files:**
- Create in NutritionEngine: `PlanFacts.swift`, `WeekQuestion.swift`, `CheckInNote.swift`; tests `PlanFactsTests.swift`, `WeekQuestionTests.swift`, `CheckInNoteTests.swift`
- Modify in `Apps/MacroTrack/iOS/`: `Plan/PlanView.swift`, `Plan/PlanModel.swift`, `Plan/WeekQuestions.swift`, `Today/UpNextSection.swift` (258-275), `Today/TodayModel.swift` (66-76)
- Modify: `docs/package-tests.md`

**Interfaces produced:**
```swift
public struct PhaseFacts: Hashable, Sendable {
    public var kind: PhaseKind; public var week: Int; public var weeks: Int
    public var filled: [Double]        // a ruler a week, 0 to 1; today counts
    public var labels: [Int]           // the weeks labelled, from 1
    public var pace: Double?           // a fraction of body weight a week; nil when the card shows none
    public init(_ phase: PlannedPhase, today: Day, deliveredRate: Double?)
    public static func pace(_ phase: PlannedPhase, deliveredRate: Double?) -> Double
}
public struct YearFacts: Hashable, Sendable {
    public struct Part: Hashable, Sendable, Identifiable { public var id: UUID; public var kind: PhaseKind; public var now: Bool
        public var weeks: Int; public var weight: Double; public var start: Day; public var near: Bool }
    public var parts: [Part]; public var until: Day?
    public init(_ plan: PhasePlan, today: Day)
}
extension MacroAnalysis.NextWeek {
    public struct Numbers: Hashable, Sendable { public var kcal: Double?; public var protein: Double?; public var carbs: Double?; public var fat: Double? }
    public func shown(allMacros: Bool) -> Numbers?
}
public enum TrendLine: Hashable, Sendable {
    case none
    case change(Double, PhasePace.Verdict?, own: Bool)
    case aims(Double, Double)          // the change, and what the person's own targets aim for
}
extension MacroAnalysis { public var trendLine: TrendLine { get }; public func finishLineProgress(in unit: LengthUnit) -> String? }
extension MaintenanceEstimate {
    public enum Sureness: String, Sendable { case good, fair, wide }
    public struct Bar: Hashable, Sendable { public var low: Double; public var high: Double; public var value: Double; public var formula: Double }
    public var sureness: Sureness { get }
    public var bar: Bar { get }
}
public struct NextCheckInFacts: Hashable, Sendable {
    public enum When: String, Sendable { case today, week, later }
    public var day: Day; public var when: When
    public init(_ checkIns: [CheckIn], today: Day)
}
extension CheckIns { public static func answerable(_ checkIns: [CheckIn], asksHowItFelt: Bool, today: Day) -> CheckIn? }
public struct WeekQuestion: Identifiable, Equatable, Sendable { … }   // WeekQuestions.swift:50-101, public
extension WeekAnswers { public func setting(_ question: String, to choice: String?) -> WeekAnswers? }   // nil for a question or an answer there isn't
public struct CheckInNote: Hashable, Sendable {
    public enum When: String, Sendable { case nextWeek, today, past }
    public var when: When; public var change: Double?   // nil when it holds (under 5 kcal)
    public init(_ checkIn: CheckIn, previous: CheckIn?, today: Day)
}
```

**How:**
- iOS's words stay in its views, built from these facts: `PlanView.nextWeek`, `PhaseCard.rate`, `NextCheckInRow.day`, `CheckIn.eyebrow` and `.change` keep their names and what they return.
- The labels: over 12 weeks, only the first and the current; the first is hidden while the current is week 2 or 3 (`PlanView.swift:200-206`).
- `pace` is nil only when it's 0 and the phase isn't a deficit (262). A cut at 0% shows.

**Tests first:**
- `PlanFactsTests`: `theFirstDayFillsASeventhOfTheFirstWeek`; `aPhaseUnderAFortnightAwayIsStillWeekOne`; `overTwelveWeeksTwoAreLabelled`; `inWeekTwoTheFirstLabelGivesWay`; `aCutHeldAtMaintenanceShowsZero`; `maintenanceShowsNoPace`; `theDeliveredPaceIsToAFifthOfATenth` (0.05%); `aShortPhaseKeepsRoomForItsName` (weight 5); `aPhaseWithin45DaysHasItsDate`; `onePhaseHasNoEndMonth`; `aTripFromMondayHasNoNumbersToShow`; `carbsAndFatOnlyWhereTheyAreShown`; `theTrendUnderOwnTargetsWaitsForAVerdict`; `surenessTurnsAt200And350`; `theBarKeepsTheFormulaInside`; `theNextCheckInAWeekOnIsAWeekday`; `eightDaysOnIsADate`.
- `WeekQuestionTests`: `threeQuestionsWithTheirAnswers`; `whatWasSaidIsListedInOrder`; `nothingSaidIsNothing`; `anAnswerThatIsntOneIsRefused`; `settingNilTakesItBack`.
- `CheckInNoteTests`: `sundaysIsNextWeeks`; `underFiveCaloriesItHolds`; `withoutAnEarlierOneItHolds`; `aPlansFirstTargetsAreNotAnswerable`; `aStartedPlanKeepsTheWeeksAnswersAnswerable`.
- The iOS app tests that pin these words pass unchanged (`ManagedPlanAppTests` 530, 554, 677).

**Run:** the iOS checks, for NutritionEngine; `android-packages NutritionEngine`. **Look:** the iPhone's Plan tab with `-seedSampleData -seedPlan` and with `-seedManagedCut`, before and after; nothing moves.

**Commit:** "Move what Plan and a check-in say into NutritionEngine"

---

### Task 3: The targets sheet's draft, new life modes, and a plan without Stadig Lift

**Files:**
- Create in NutritionEngine: `TargetsDraft.swift`, `MacroLifeModes.swift`; tests `TargetsDraftTests.swift`, `MacroLifeModesTests.swift`, `PlanWithoutLiftTests.swift`
- Modify in NutritionEngine: `Analysis.swift` (`MacroState`, `PlannerInput`'s use at 361), `Phases.swift` (`PlannerInput`, 292), `ManagedPlan.swift` (451, 475, 480, 492), `FinishWaist.swift` (62-76)
- Modify in `Apps/MacroTrack/iOS/`: `Plan/TargetsSheet.swift`, `Settings/SettingsView.swift` (248-290, 449)
- Modify: `docs/package-tests.md`

**Interfaces produced:**
```swift
public struct TargetsDraft: Hashable, Sendable {
    public enum Field: String, CaseIterable, Sendable { case kcal, protein, carbs, fat }
    public var numbers: MacroTargets
    public var base: MacroTargets?
    public init(_ numbers: MacroTargets, base: MacroTargets? = nil)
    public func value(_ field: Field) -> Double
    /// `read` is the app's number reader; a text it can't read changes nothing.
    public mutating func type(_ text: String, in field: Field, read: (String) -> Double?)
    public mutating func nudge(_ field: Field, by direction: Double)
    public mutating func start(from reference: MacroTargets)
    public var problem: String? { get }                       // OwnTargets.problem
    public func gap(from reference: MacroTargets) -> Double    // rounded; 0 is "The same as these"
}
public enum MacroLifeModes: String, CaseIterable, Sendable {
    case vacation, ill, crunch
    public func period(from today: Day, id: UUID, now: Date) -> LifeModePeriod
    public static func listed(_ periods: [LifeModePeriod], today: Day) -> [LifeModePeriod]
    public static func canEndToday(_ period: LifeModePeriod, today: Day) -> Bool
}
extension MacroState { public var readsLift: Bool }           // init gains `readsLift: Bool = true`
extension PlannerInput { public var readsLift: Bool }         // the same
extension FinishLine { public static func canBeSeen(_ input: ManagedInput) -> Bool }   // readsLift, or a check-in carries a tape
```

**How:**
- `TargetsDraft.type` drops `, . '`, no-break, narrow no-break and plain spaces from a calorie text before `read`; a grams text goes as typed. `read` is passed in because `FoodUnits` is FoodDatabase's, which NutritionEngine doesn't depend on.
- **`readsLift`** is whether this app gets Stadig Lift's measurements at all. iOS passes nothing, so its words don't change. With `false`:

| Sentence | With `false` |
|---|---|
| "…% a week until a waist measurement can set the pace." (`ManagedPlan.swift:451`) | ends after "a week" |
| "A waist measurement in Stadig Lift would set the pace and show how far there is to go." (475) | left out |
| "…at the end of a deload week (every 5 weeks without Stadig Lift), so a block is never cut short." (480) | "…at the end of every 5 weeks, so a block is never cut short." |
| "Cuts with a slow gain between them; a waist measurement would show how many it takes." (492) | "Cuts with a slow gain between them." |
| "A waist measurement (in Stadig Lift or here) would make this recommendation much sharper." (`Phases.swift:292`) | left out |
| "Measure your waist in Stadig Lift to see how far your finish line is." (`FinishWaist.swift:68`), and the tape over 8 weeks old (69) | `finishLineProgress` is nil |

- The words are the only thing it changes: the same phases, rates and dates come out either way.

**Tests first:**
- `TargetsDraftTests`: `typingCaloriesMovesCarbsAndFatFromWhereTheyWere` ("2", "24", "240", "2400" ends where "2400" at once does); `aGroupedNumberReadsAsOne` ("2,100", "2.100", "2 100", "2'100"); `gramsKeepTheirDecimals`; `anEmptiedFieldKeepsTheNumber`; `aStepLandsOnRoundNumbers`; `stepsOfCaloriesWorkFromTheSameStart`; `changingGramsForgetsTheStart`; `startingAgainForgetsItToo`; `aCalorieUnderIsUnder`.
- `MacroLifeModesTests`: `aVacationAndACrunchRunAWeekFromToday`; `anIllnessIsOpenEnded`; `aPeriodThatEndsTodayIsStillListed`; `oneThatHasntStartedCantBeEnded`.
- `PlanWithoutLiftTests`: `nothingSaidNamesStadigLift` (the recommendation, Replan and each decision over the sample person, and without goals); `theSamePhasesComeOutEitherWay`; `withLiftEverySentenceIsAsItWas`; `aTapeOnACheckInShowsTheLine`.

**Run:** the iOS checks, for NutritionEngine; `android-packages NutritionEngine`. **Look:** the iPhone's targets sheet, typing over the calories, before and after.

**Commit:** "Move the targets sheet's draft into NutritionEngine, and let a plan do without Stadig Lift"

---

### Task 4: Reading and starting a plan in MacroCore

**Files:**
- Create in `Android/bridge/Sources/MacroCore/`: `MacroApp+Plan.swift`, `PlanWrites.swift`, `PlanContract.swift`, `MacroApp+PlanDebug.swift`; tests `MacroPlanTests.swift`, `MacroPlanStartTests.swift`; the golden files
- Modify: `MacroApp.swift` (`readsLift: false` in `macroState`; `save(_: CheckInSaves…)`'s stamps), `MacroRecords.swift`, `MacroApp+Debug.swift` (its `startRecommendedPlan` and `putAwayTheWeeksCheckIn` go), `MacroContract.swift` (`MacroDebugSeed`)
- Create in `:macro:shared`: `PlanContract.kt`, `MacroPlanBridge.kt`; modify `MacroAppBridge.kt`, `MacroContract.kt`; tests

**Interfaces produced:** the four calls of Task 4 and their types, above. Inside MacroCore:
```swift
/// Later than the stored copy of `id`, a deletion included.
func stamp<Record: StoredRecord>(_ type: Record.Type, id: UUID, _ moment: Moment) throws(MacroCoreError) -> Date
/// One record saved, and whether it landed.
func put<Record: StoredRecord>(_ record: Record) throws(MacroCoreError) -> Bool
func putSettings(_ moment: Moment, _ change: (inout MacroSettings) -> Void) throws(MacroCoreError) -> Bool
func start(_ plan: PhasePlan, fromPlanCheck: Bool, _ moment: Moment) throws(MacroCoreError) -> String   // a MacroPlanResult.result
```

**How:**
- **`readsLift`** is false in one place, `ReadState.macroState`. M5l turns it round there.
- **Offers** are worked out when `planJSON`, `replanJSON`, `phaseChooserJSON` or `startPlanJSON` first needs them after an analysis, not at every `settle`: the forecast isn't free, and logging a coffee needn't pay for it. A new analysis whose plan `saysTheSame(as:)` as the one held keeps the held one, ids and all, so logging from the composer while the card is on screen doesn't change what Start starts (X39).
- **Start** looks for the offer before it refreshes. Held but overtaken by a new day or by other numbers: the result is `changed`, nothing is saved, and Kotlin reads the page again and says so. Not known at all: `nothing`.
- For `phase` and `miniCut`, `plan` names the offer chosen over, and `choice` a phase or a length from the list as it is today. A diet break or a length outside the list is `.invalidRequest`.
- `PlanStart.make` gives what's saved. MacroCore sets `created` (new plans only), then the stamps and the order in "What Android writes".
- **Replan's plan** is made at the first `replanJSON` without a `held` id and kept until a plan starts. Asked with the id it holds it answers the same plan, so a rotation doesn't change it; a new day or other goals make another (X47).
- **Debug seeds.** `MacroDebugSeed` gains `phase: String?` (`-seedPhase`), `checkIn` (`-seedCheckIn`), `managedCut`, `cutDecision`, `finishLine`, `goalsChanged` and `trip`, by iOS's names (`SampleData.swift:76-241`). iOS puts Stadig Lift's tape, strength and deload in the shared container. Android has none, so these are made of check-ins and dates (X48): the cut of `-seedManagedCut` begins 21 days ago with a check-in's tape of 89 cm; `-seedCutDecision` begins it on the Monday four weeks before this week's, so today is in its last 7 of 35 days, with two check-ins whose maintenance is within 100 kcal of resting burn, which decides a slow gain by the data; `-seedFinishLine` the same dates with a tape of 80 cm, under the 83 cm line. A comment by each says what differs from iOS. `-seedDeload` isn't read: it's Stadig Lift's calendar.

**Tests first** (`MacroPlanTests`):
- `theAssessmentShowsItsDayAndAnEarlyLook`; `afterItTheRecommendationIsReady`; `aRunningPlanHasItsPhaseTargetsAndYear`; `onSundayNextWeeksNumbersAreThere`; `ownTargetsSayWhatThePlanWouldSet`; `theDayAfterTheLastPhaseSomethingComesNext`; `nothingOnThePageNamesStadigLift`; `poundsAndInchesFollowTheProfile`; `loggingAFoodKeepsTheOffer`; `aSettleDoesntWorkOutAForecast` (counted by a test hook).

(`MacroPlanStartTests`):
- `startingSavesThePlanItsFirstTargetsAndPutsTheCheckInAway`; `theOwnTargetsGiveWayFromToday`; `theSameActionTwiceStartsOnce`; `aSecondTapFindsNothing`.
- `aPlanStampedAheadOfTheClockIsStillReplaced`; `aCheckInDeletedAheadOfTheClockIsWrittenAgain`; `settingsStampedAheadStillPutItAway`.
- `whenThePlanFailsTheOldOneStands`; `whenTheCheckInFailsTryAgainFinishesIt`; `whenTheDeleteFailsTheNewPlanIsInForce` (each through `beforeSave`); `aNewerAppsPlanSaysNotSaved`.
- `overnightTheOfferHasChanged`; `aPlanIsMadeAtTheTapNotWhenItWasWorkedOut`; `aRotationKeepsReplansPlan`; `aNewDayPlansAgain`.
- `aTripThreeWeeksOutIsOfferedFirst`; `onlyTwoToSixWeeksCanBeAskedFor`; `aDietBreakCantBeChosen`.
- `aTapAtOneInTheMorningStartsTodayInItsZone`: New York's zone on a Mac in another.

**Run:** the Android checks.

**Commit:** "Read and start a plan in Stadig Macro's core on Android"

---

### Task 5: Changing the plan, and the week's answers, in MacroCore

**Files:**
- Create in MacroCore: `MacroApp+PlanChanges.swift`; tests `MacroPlanChangeTests.swift`, `MacroWeekTests.swift`, `MacroPlanSafetyTests.swift`; the golden files
- Modify: `PlanContract.swift`, `MacroRecords.swift`, `MacroPatchTests.swift`
- Modify in `:macro:shared`: `PlanContract.kt`, `MacroPlanBridge.kt`, `MacroAppBridge.kt`; tests

**Interfaces produced:** `changePlanJSON`, `checkInsJSON`, `answerWeekJSON` and their types, above.

**How:**

| Kind | Saves | iOS |
|---|---|---|
| `keepPlan` | the newest check-in without its `planCheck`; then the settings with its day put away | `AppModel.swift:1681-1688` |
| `gotIt` | the settings with the newest check-in's day put away | 1692-1695 |
| `keepCutting` | the plan from `PlanEdits.keptCutting`, over the stored copy | 1778-1782 |
| `notNow` | the plan with `offerDeclined` | 1786-1793 |
| `changeGoal` | the profile with Bigger and stronger in Leaner's place, then a whole read and analysis, so Replan has the new goals | 1797-1802 |

- `of` names what was on screen: the newest check-in for the first two, the plan for the rest. Anything else is `nothing`. So "Got it" tapped as Sunday's check-in lands doesn't put that one away unseen.
- After each, records and analysis both run in the call (X41).
- **`answerWeek`** sets one answer on the answerable check-in (`CheckIns.answerable`), through `WeekAnswers.setting`. All three answered puts the check-in away, as on iOS (1770-1771). It patches the held check-ins and settings, and leaves the analysis to `settle`; a "No" can change the plan there. A check-in that's no longer answerable is `nothing`.
- `checkInsJSON`: the last eight, newest first; `questions` on the answerable one; `said` on the others.

**Tests first:**
- `MacroPlanChangeTests`: `keepingThePlanPutsTheChangeAwayUntilNextWeek`; `gotItIsForTheCheckInOnScreen`; `keepCuttingRunsOneMoreBlock`; `keepCuttingAfterItsWeekFindsNothing`; `notNowKeepsTheExplanationOnPlan`; `changingTheGoalOffersAPlanForTheNewOne`; `aProfileStampedAheadStillTakesTheNewGoal`; `eachTwiceIsOnce`; `aFailedSaveLeavesTheOffer`.
- `MacroWeekTests`: `anAnswerIsThereAtOnceAndAfterARestart`; `theThirdAnswerPutsItAway`; `takingOneBackLeavesTheOthers`; `anAnswerSentTwiceStays`; `onSundayTheyGoOnNextWeeks`; `lastWeeksCantBeAnsweredOnceThisWeeksIsMade`; `threeWeeksAwayMakesOneCheckIn` (dated the day it's opened, one step, and the next due the Monday nearest a week on); `aDecisionWeekThatPassedIsntDecided`; `readingTwiceSavesOnce`.
- `MacroPatchTests` gains an answer and a check-in put away: patched and read afresh are equal.
- `MacroPlanSafetyTests`: the rows marked for it in "Safety rules", but own targets', which is Task 9's, and the waist's, Task 10's.

**Run:** the Android checks.

**Commit:** "Keep, change and answer the plan in Stadig Macro's core on Android"

---

### Task 6: The Plan tab

**Files:**
- Create in `:macro:app`: `plan/{PlanPage,PlanHeader,PhaseCard,TargetsCard,YearCard,AssessmentCard,MaintenanceCard,OfferCard}.kt`, `res/values/strings_plan.xml`, drawable `ic_plan`
- Create in `:macro:shared`: `MacroPlanViewModel.kt`, `PlanText.kt`; tests `MacroPlanViewModelTest.kt`, `PlanTextTest.kt`
- Modify: `MainTabs.kt`, `MainScreen.kt`, `LaunchArguments.kt`
- Test: `PlanPageTest.kt` (device)

**Interfaces produced:** `MacroTab.PLAN`; `@Serializable data object PlanKey : NavKey`; `class MacroPlanViewModel` with `state: StateFlow<PlanState>`, following `MacroLogViewModel`: it asks when the tab is shown and when `revision`, `analysis` or `today` has moved, and drops a late answer.

**How:**
- The tab stands after Log, "Plan", and M5b's composer is at its foot. The page is one column in iOS's order (`PlanView.swift:95-122`), 12 dp apart.
- **Not drawn until their task:** Start and "Choose a different phase" (T7), the change cards and the check-in row (T8), Adjust, "Set my own targets" and "Use the plan's targets" (T9), the finish line and life (T10). The four land on the shared branch together, or the controller accepts a build that only shows the plan.
- **Phase card:** the name at 48 sp heavy, "week 2 of 8", "−0.5% a week"; stacked at `STACKED_FONT_SCALE`. The rulers and labels are one node to TalkBack: "Week 2 of 8". "Cut from Monday".
- **Targets card:** protein always, carbs and fat with `allMacros`, "–" for one that's missing. "From Monday · 2,300 kcal · 180 P · 230 C · 60 F", said as "From Monday: 2,300 kcal, 180 g protein, …". The own line: "From today." or "Since Nov 13.", then "The plan would set 2,150 kcal and 165 g protein." or "The assessment sets no calories; your maintenance is about 2,480 kcal so far."
- **The trend:** "Trend: weigh in each morning and it shows here."; "Trend −0.40 kg a week. On pace.", the verdict's words from Swift in good, amber or red by `verdict`; "Yours aim to hold steady." and "Yours aim for −0.40 kg a week."
- **Why?** opens the reasons and the confidence in place; its state survives a rotation. TalkBack hears it as expanded or collapsed.
- **Year:** `weight` as the row's weights; "Now · 5 weeks", or "Now" where that doesn't fit, "Dec 7", or the month; "To August".
- **Maintenance:** the pill under the title where the two don't fit; the bar isn't read aloud; the three basis sentences word for word (`PlanView.swift:692-696`).
- **Offer card:** the eyebrow by `kind` ("Recommended", "Early look", "Plan finished"), headline, chips that scroll sideways ("8 wk · −0.5%/wk"), arc, Why?; early: "This firms up as the assessment finishes. Keep eating as usual until then."
- A read that fails keeps the page and says so as M5a's Today does.
- **Launch arguments:** `-tab plan`, and Task 4's seeds.

**Tests first:**
- `PlanTextTest` pins every sentence above, the eyebrow's three forms, "0% a week", and "−0,40 kg" in Norwegian.
- `MacroPlanViewModelTest`: `aNewAnalysisAsksOnce`; `aLateAnswerIsDropped`; `aFailureKeepsThePage`; `aHiddenTabDoesntAsk`.
- `PlanPageTest`, over the real bridge: `theAssessmentsPage`; `aRunningPlansPage`; `whyOpensAndStaysOpenThroughARecreate`; `backGoesFromPlanToToday`; `nothingHereDoesNothing` (every clickable node has an effect); `atTwiceTheFontNothingIsCut`; `rightToLeftTheYearRunsTheOtherWay`.

**Look:** `-seedSampleData -tab plan`; with `-seedPlan`; `-seedPlan -seedOwnTargets`; `-seedManagedCut`; `-seedPhase leanBulk -imperial`; each with `NIGHT=yes` and `FONT_SCALE=2.0`. Beside the iPhone's with the same arguments.

**Run:** the Android checks.

**Commit:** "Show the plan in Stadig Macro on Android"

---

### Task 7: Starting, choosing and planning again

**Files:**
- Create in `:macro:app`: `plan/{StartPlan,PhaseChooserSheet,MiniCutLengthPage,ReplanSheet}.kt`; drawables
- Create in `:macro:shared`: `MacroStartPlanViewModel.kt`, `ChooserText.kt`; tests
- Modify: `OfferCard.kt`, `PlanHeader.kt`, `MainScreen.kt` (Replan hangs off the root, as `RootView.swift:68`, since Today opens it too), `strings_plan.xml`, `LaunchArguments.kt`
- Test: `StartPlanTest.kt` (device)

**How:**
- **Start** says "Start cut", by the first phase's name in lower case (`PlanView.swift:767`), under "Starting it uses the plan's targets in place of your own." when `givesWay`. One action id for the card's life. While it runs the button holds its place and takes no second tap. The page then shows the plan; there's no snackbar for it, as on iOS.
- `changed`: the page reads again, and the snackbar says "The plan was worked out again. Check it, then start it." (Android's own words.)
- **The chooser** is a `PageSheet`: "Plan", "Choose a phase", its two details (`PlanView.swift:855-856`), a row a phase with its explanation (824-834) and a "Recommended" pill. A tap starts it and closes the sheet once Swift has answered; a failure is said in the sheet, which stays.
- **Mini-cut** goes on to its length inside the sheet, and back returns to the list: "How long", the trip's chip across the row, the weeks in a wrapping grid, "From today to Wed, Dec 24, the day before your trip.", "Start mini-cut".
- **Replan:** the menu (`plan.menu`, "Plan options") with "Replan…", there only with a plan. The sheet has the offer with its goals line, "Use this plan" and "Choose a different phase", which opens the chooser over this plan. Nothing is saved until one is used.
- **Launch arguments:** `-sheet phase`, `-sheet replan`, `-miniCutLength`, `-seedTrip`.

**Tests first:**
- `MacroStartPlanViewModelTest`: `aDoubleTapSendsOne`; `tryAgainSendsTheSameAction`; `aChangedOfferIsReadAgainAndSaid`; `aSheetClosesOnlyOnAnAnswer`; `aFailureStaysInTheSheet`.
- `ChooserTextTest`: the explanations, the two details, both date lines, "Start lean bulk".
- `StartPlanTest`: `startingShowsThePlan`; `choosingMaintenanceMakesItThePlan`; `aMiniCutUntilTheTrip`; `backFromTheLengthReturnsToThePhases`; `replanSavesNothingUntilUsed`; `replanSurvivesARecreate`; `atTwiceTheFontTheFootIsReachable`.

**Look:** `-seedSampleData -tab plan -sheet phase`; `… -seedTrip -sheet phase -miniCutLength`; `-seedManagedCut -tab plan -sheet replan`; light, dark, 200%.

**Run:** the Android checks.

**Commit:** "Start a plan, choose a phase and plan again in Stadig Macro on Android"

---

### Task 8: What's to decide: the week's check-in, on Plan and Today

**Files:**
- Create in `:macro:app`: `plan/{ChangeCards,CheckInRow,CheckInsPage,WeekQuestions}.kt`; drawable `ic_calendar`, unless M5b's Task 7 has made one
- Create in `:macro:shared`: `MacroCheckInsViewModel.kt`, `CheckInText.kt`; tests
- Modify: `PlanPage.kt`, `MainScreen.kt`, `today/UpNext.kt`, `TodayMoreText.kt`, `MacroTodayViewModel.kt`, `strings_plan.xml`; in MacroCore `MacroApp+TodayMore.swift` with `WeightContract.swift`'s `MacroUpNextItem` and its mirror
- Test: `MacroUpNextPlanTests.swift`; `CheckInsPageTest.kt`, `UpNextPlanTest.kt` (device)

**Interfaces changed:** `MacroUpNextItem` gains `of: String?` (the check-in's or the plan's id), `actions: [String]`, `when: String?`, `day: String?`, `change: Int?` and `questions: MacroWeekQuestions?`, and the kinds `planCheck`, `decision`, `goalsChanged`, `plan`, `checkIn`. `offers` in MacroCore lets those five through too.

**How:** two commits. First Plan: the cards, the row and the page, which need nothing of M5b's Task 12. Then Up next.
- **The cards**, above the phase, in iOS's order (`PlanView.swift:923-931`): Goals changed with Replan; the decision, its title as the eyebrow, with Keep cutting where it's offered; Plan check with "Use the updated plan" and "Keep my plan", side by side or stacked, and "Starting it uses…" when own targets are on.
- "Use the updated plan" is `startPlan` with `kind: "check"`. Its change waits for Monday midweek, and "Keep my plan" is asked again next week: TalkBack's hint says so, in iOS's words ("Asked again at next week's check-in").
- **The row:** "Check-in Sunday", "Check-in today", or a date; "Targets adjust to your trend" or "Learns your maintenance; keeps your targets".
- **The page** is pushed over the tab without the composer, as `CheckInsScreen`.
- **The questions:** each beside its chips where a line has room, over them where not, and the chips one over another at the largest text. A chip is 48 dp to touch, filled with ink when chosen, and is said as "How hungry: A lot". A tap sends the answer wanted; the chip turns at once and goes back if the save fails. A tap on the chosen one sends nil.
- **Up next's rows:**

| Kind | Title, and the line under it | Actions |
|---|---|---|
| `planCheck` | "Plan check"; the headline | `review` → the Plan tab |
| `decision` | the engine's title and detail, in full | `keepCutting`; or `changeGoal`, `notNow`; or `seePlan` |
| `goalsChanged` | "Goals changed"; the change, in full | `replan` |
| `plan` | the engine's | `seePlan` |
| `checkIn` | "Weekly check-in", "Weekly check-in · Monday" or "Next week"; "2,340 kcal a day −100. …", or "holds" | `gotIt`, with the questions when it asks |

- Two actions go under the words. The first row's first button is the accent (`UpNextSection.swift:89-95`). Spoken forms are iOS's ("Not now: keep your goals as they are").
- Change goal opens Replan once it's answered.
- **Launch arguments:** `-seedCheckIn`, `-seedCutDecision`, `-seedFinishLine`, `-seedGoalsChanged`.

**Tests first:**
- Swift: `theWeeksCheckInIsNextWithItsChange`; `whileItAsksItKeepsTheLastPlace`; `atTheFinishLineTwoActions`; `afterNotNowItsGoneFromToday`; `gotItTakesItOffToday`; `whatM5bOfferedIsStillThere`.
- `CheckInTextTest`: each line and spoken form; "−100" said as "100 less"; "holding".
- `MacroCheckInsViewModelTest`: `aTapTurnsTheChipAtOnce`; `aFailedAnswerGoesBack`; `twoQuickTapsLandInOrder`.
- Device: `answerAllThreeOnTodayAndItsPutAway`; `changeAnAnswerOnTheCheckInsPage`; `keepingThePlanTakesTheCardAndTheRowAway`; `keepCuttingFromToday`; `changeGoalOpensReplan`; `atTwiceTheFontTheChipsStack`.

**Look:** each of the four seeds, on Today and with `-tab plan`; dark and 200%.

**Run:** the Android checks.

**Commits:** "Show the week's check-in and what the plan decided on Android's Plan"; "Put the plan's news in Up next on Android"

---

### Task 9: Your own targets, on Plan and at the end of setup

**Files:**
- Create in MacroCore: `MacroApp+Targets.swift`, `TargetsContract.swift`; tests `MacroTargetsTests.swift`; the golden files
- Modify in MacroCore: `MacroApp.swift` (`completeOnboarding`), `MacroApp+Debug.swift` (`setCoachsTargets` uses the real write over a plan), `MacroPlanSafetyTests.swift`
- Create in `:macro:shared`: `TargetsContract.kt`, `MacroTargetsBridge.kt`, `MacroTargetsViewModel.kt`, `TargetsText.kt`; tests. Modify `MacroOnboardingViewModel.kt`, `MacroAppBridge.kt`, `MacroAppModel.kt`
- Create in `:macro:app`: `plan/{TargetsSheet,MacroSplitBar}.kt`, `res/values/strings_targets.xml`. Modify `TargetsCard.kt`, `AssessmentCard.kt`, `onboarding/StartStep.kt` (its private `SplitBar` goes), `onboarding/OnboardingFlow.kt`
- Test: `TargetsSheetTest.kt`, `OnboardingTargetsTest.kt` (device)

**How:**
- **The draft** goes to Swift with each edit and comes back; Kotlin holds it and nothing else (X44). `enter` sets `field` and `text` to the number without grouping; `leave` clears them. The view model sends one edit at a time. A run of typing in one field may skip to its latest text, since the result depends only on `base` and the text; a − or + is never skipped.
- With no draft Swift starts from the person's own numbers, else the plan's; with `setup` from the starting point those answers give, which is also the reference (`OnboardingView.swift:368-370`).
- **The sheet**, in iOS's order and words: "Your targets", the detail, the calories at 56 sp between − and + (50 kcal; stacked at large text), the split bar, the note; "Grams a day" with "Share of calories", three rows with − and + (5 g); the reference with "The same as these" or "Yours: 150 under", and "Start from these" while they differ; "Use the plan's targets" or "Back to eating as usual" when `canGoBack`. − and + repeat while held (`RepeatingClick`).
- **Saving** is `OwnTargets.record` over the analysis, or `OwnTargets.back`, through `CheckInSaves.own`, then the settings with the week put away (`AppModel.swift:1594-1620`). Swift refuses numbers `OwnTargets.problem` names, whatever the button allowed: `.invalidRequest`. For `.remove` the check-ins go in one delete.
- **On Plan:** Adjust, "Your own" with "Use the plan's targets" (one tap, no question, as on iOS), and "Set my own targets" on the assessment card.
- **In setup:** "Set my own targets" (`onboarding.ownTargets`) under "Start logging". The sheet's eyebrow is "Your starting point" and its button "Start logging", which finishes setup.
- **`completeOnboarding`** takes a `MacroOnboardingFinish`. After the profile, settings, weigh-in and the read, `own` is saved as `OwnTargets.record(own, on: today, expenditure: the starting point's kcal, plan: nil)` with `updatedAt` from the moment (`AppModel.swift:1587`), and `finishedSetup` is set only after that. Without a starting point `own` is `.invalidRequest`. A finish that failed after saving `own` and is tried again without it (the person backed out and tapped the page's own button) deletes that check-in; with other numbers, it's saved again. MacroCore keeps its id for that, as it keeps `setupsWeighIn`.
- **Launch arguments:** `-sheet targets`, with `-tab plan` or `-onboardingStep start`.

**Tests first:**
- `MacroTargetsTests`: `typingGoesToSwiftAndBack`; `lettersLeaveTheNumbers`; `aNorwegianCommaReads`; `numbersThatCantBeSayWhy`; `savingPutsThemInForceTodayAndTheCheckInAway`; `onSundayMondaysFollows`; `goingBackPutsThePlansInForce`; `goingBackInTheAssessmentLeavesNone`; `setAgainAfterGoingBackTheyLand` (over a deletion stamped ahead); `theWeeksCheckInKeepsThem`; `setInSetupTheAssessmentRunsUnderThem`; `aFinishThatFailedIsTriedAgainWithOthers`; `backingOutOfThemAfterAFailureLeavesNone`; `finishingTwiceSavesOnce`.
- `MacroPlanSafetyTests`: `ownTargetsUnderAThousandAreRefusedBySwiftToo`.
- `MacroTargetsViewModelTest`: `aRunOfTypingSendsTheLastText`; `everyStepIsSent`; `aStepAfterTypingWaitsForIt`; `aRecreateKeepsTheDraft`; `aDoubleTapOnSaveSavesOnce`.
- `TargetsTextTest`: the three reference titles and notes, both ways back, the difference, "Less calories", "150 grams, 28% of calories".
- Device: `adjustingShowsOnPlanAndToday`; `anEmptyFieldComesBack`; `tooFewCaloriesTurnsSaveOff`; `setupEndsWithACoachsNumbers`; `atTwiceTheFontTheFieldsAreWhole`.

**Look:** `-seedSampleData -seedPlan -tab plan -sheet targets`, with `-seedOwnTargets`; `-onboardingStep start -sheet targets`; the keyboard up at 200% on a small phone.

**Run:** the Android checks.

**Commit:** "Set your own targets in Stadig Macro on Android, in setup and on Plan"

---

### Task 10: The finish line and life modes

**Files:**
- Create in MacroCore: `MacroApp+FinishLine.swift`, `MacroApp+Life.swift`, `LifeContract.swift`; tests `MacroFinishLineTests.swift`, `MacroLifeModeTests.swift`; the golden files. Modify `PlanContract.swift`, `MacroApp+Plan.swift`, `MacroPlanSafetyTests.swift`
- Create in `:macro:shared`: `LifeContract.kt`, `MacroFinishLineBridge.kt`, `MacroLifeBridge.kt`, `MacroFinishLineViewModel.kt`, `MacroLifeModeViewModel.kt`, `LifeText.kt`; tests. Modify `PlanContract.kt`, `MacroAppBridge.kt`
- Create in `:macro:app`: `plan/{FinishLineRow,FinishLineSheet,LifeCard,LifeModeSheet}.kt`, `res/values/strings_life.xml`, drawables `ic_flag`, `ic_airplane`, `ic_thermometer`, `ic_briefcase`. Modify `PlanPage.kt`, `LaunchArguments.kt`
- Create in `:design`, unless it's there: `InkDatePicker.kt`
- Test: `FinishLineTest.kt`, `LifeModeTest.kt` (device)

**How, the finish line:**
- `MacroPlanScreen.finishLine` is there when Leaner is among the goals and `FinishLine.canBeSeen(input)` (X34). Until M5l that means a check-in with a tape: a backup from an iPhone (M5g), or a seed.
- The row: "Finish line · 83 cm · Default" over "0.46 of your height: where cutting stops", or "Your own: where cutting stops". The sheet: iOS's title, detail (`FinishLineSheet.swift:71`), footer (128-133) and "Use the default, 83 cm".
- The save reads the text, checks `FinishWaist.accepts`, and keeps `FinishWaist.kept`. A text it won't take is `.invalidRequest`.

**How, life modes:**
- **The card**, last on the Plan page with or without a plan, titled "Life": a row for each period not over yet ("Vacation", "until Jan 3" or "ongoing"), then "Start a life mode", a menu of Vacation, Ill and Crunch. The footer is iOS's without its first sentence: "Vacation and illness expect no logging and don't count against you; the first days back aren't read as fat gain. Crunch asks only for protein and maintenance calories."
- Tags are iOS's (`settings.lifeMode`, `settings.startLifeMode`, `settings.lifeMode.vacation` …), so M5g can move the card to Settings with its tests.
- **The sheet:** `choice` starts one: Swift makes its id, which comes back in every draft, so saving twice saves one period. `id` opens a stored one. `start` and `end` are a date just picked; Swift applies `moveStart` or `moveEnd` and answers with the draft. The end's picker opens on `end` and allows no day before the start.
- "Starts", "Until it's better" for an illness, "Ends"; for a stored one that has begun, "End today", which keeps today in it; "Delete". Save is off unless the period `isValid`.
- **Saving** reads the stored period by id and changes only its dates, so an illness's kind and a crunch's settings made on another device stay. One deleted meanwhile answers `nothing` and the sheet closes; a late Save doesn't bring it back.
- A period's effect is there when the call answers: today's targets, Today's place ("· Vacation"), and for a vacation 14 to 42 days off, "Until your trip" in the mini-cut's lengths.
- **Launch arguments:** `-sheet finishLine` (with `-seedFinishLine`), `-sheet lifeMode`.

**Tests first:**
- `MacroFinishLineTests`: `withoutATapeTheresNoRow`; `aTapeOnACheckInBringsIt`; `theDefaultTypedBackStaysTheDefault`; `inchesComeBackAsTyped`; `aWaistNobodyHasIsRefused`; `goingBackToTheDefault`.
- `MacroLifeModeTests`: `aVacationRunsAWeekFromToday`; `movingTheStartPastTheEndTakesItAlong`; `endingTodayKeepsToday`; `aPeriodAheadCanOnlyBeDeleted`; `savingTwiceSavesOne`; `aLateSaveDoesntBringADeletedOneBack`; `aCopyStampedAheadIsStillChanged`; `anIllnesssKindSurvivesAnEdit`; `anIllDayHasNoCalories`; `aCrunchIsAtMaintenance`; `aVacationThreeWeeksOutIsATrip`.
- `LifeTextTest`: rows, purposes (`SettingsView.swift:485-491`), the footer without "Shared".
- Device: `startAndEndAnIllness`; `aVacationShowsOnToday`; `theEndCantComeBeforeTheStart`; `setAFinishLineAndGoBack`; `atTwiceTheFontNothingIsCut`.

**Look:** `-seedSampleData -seedPlan -tab plan`, the foot of the page; `-sheet lifeMode`; `-seedFinishLine -sheet finishLine`, with `-imperial`; dark and 200%.

**Run:** the Android checks, with `:design` if the picker is new.

**Commit:** "Say you're away or ill, and set the finish line, in Stadig Macro on Android"

---

### The gate (the controller, after the last task)

1. By hand, on a clean install: set up with a coach's numbers; go back to eating as usual; seed the assessment done; start the plan; plan again and cancel; choose maintenance; start an illness, end it; restart the app. Everything is still there.
2. Time passing: the emulator's clock moved to a Sunday, to the Monday, then three weeks on. One check-in each time it's due, and one after the three weeks.
3. The Android sample beside the iPhone's with the same arguments and no Stadig Lift data: the same phases, targets and dates. The sentences differ only as Task 3's table says.
4. Every screen in light, dark, 200% font and a right-to-left pseudo-locale. TalkBack through one check-in answered and one plan started.
5. `settle` and `planJSON` over the sample and five years, optimized, with M5b's `LogTimingTest` method: the numbers in the report. The forecast is the part to watch.
6. A search of every string that can reach the screen for "Stadig Lift": none on Plan, Today or in these sheets.
7. What iOS changed in the files named here since `d4797ccd`: `git log d4797ccd.. -- Apps/MacroTrack/iOS Packages/NutritionEngine Packages/SystemCore`.
8. Docs: `docs/android.md` (calls, launch arguments and how the seeds differ, `readsLift`), `docs/macro.md` (where rules moved), `docs/package-tests.md`, `agent-docs/decisions.md` (X34 to X48), `agent-docs/verification.md`. No `CHANGELOG.md` line: nothing an iPhone user would notice changed.

## Rulings this part proposes

Each goes in `agent-docs/decisions.md` at the gate. The controller should look at X34, X35, X36, X39 and X46 first.

- **X34** The finish line is on Plan only while a waist can reach the plan: a check-in carries a tape, or (from M5l) Stadig Lift's measurements are read. Why: on Android nothing can measure a waist yet, so "where cutting stops" would be untrue and the setting would do nothing. If wrong: the row shows from the start, one condition.
- **X35** A plan made on Android doesn't send people to Stadig Lift for a tape. NutritionEngine takes `readsLift`, true by default, and leaves those sentences out when it's false. Why: Stadig Lift is on Android, but Stadig Macro can't read it before M5l, so doing as told would change nothing. If wrong: a flag through three types, and plans saved before M5l keep the shorter words until they're next redrawn.
- **X36** Life modes are on the Plan page until Settings exists. Why: iOS has them in Settings, which is M5g, and they change the plan's targets. The other choice is no life modes until M5g. If wrong: M5g moves a card, its tags unchanged.
- **X37** Every plan write is stamped later than what the store holds, a deletion included, which needs `RecordDatabase.stamp(of:id:)`. Why: iOS does this for settings, check-ins and plan edits, and not for a new plan, the profile or life modes; there a copy stamped ahead of the clock silently wins. If wrong: one read more for each write.
- **X38** Save, see that it landed, then delete; the plan before its check-ins, the settings last. Why: iOS's order loses the old plan when the new one's save fails. If wrong: for a moment the store has two plans, and the newer one counts.
- **X39** A tap starts the plan that was on screen or nothing. An offer that says the same after a new analysis keeps its ids; one that changed is read again, with a line saying so. Why: a plan nobody read mustn't start. If wrong: someone taps twice on the rare night the numbers move.
- **X40** A new plan's `created` is the tap; a plan check keeps the old one. Why: `created` decides from which day the plan judges days (`Analysis.swift:413`), and the offer may be hours old. iOS has the moment it was worked out, the same day in practice. If wrong: one line.
- **X41** Starting and changing a plan analyses in the call; a week's answer doesn't. Why: M5b says a plan or profile written still does both, and the page that follows is the analysis. An answer is a chip, and three come in a row. If wrong: Start waits for an analysis over a long history; the gate measures it.
- **X42** An answer crosses as the answer wanted, not as a tap. Why: iOS's chip toggles, and a tap sent twice would take the answer back. If wrong: nothing a person sees.
- **X43** Plan writes answer with a small `MacroPlanResult`, not M5b's `MacroReceipt`, and have no Undo. Why: iOS has none here, every one of them can be done over from the same page, and the food receipt's fields mean nothing for a plan. If wrong: Undo for a plan is a task of its own.
- **X44** The targets draft goes to Swift and back with each edit, as M5b's amount does (X32); typing may skip to the last text. If wrong: a key costs a hop.
- **X45** `completeOnboarding` takes the answers and the person's own numbers in one request. Why: with two calls, an app ended between them would have set up without the numbers it was given. If wrong: a second call.
- **X46** No rule is added for age, pregnancy or low weight, though iOS has none for plans. Why: iOS wins, and what such a rule should say is the owner's to decide, for both platforms at once. If wrong: a cut is recommended to someone it shouldn't be, on one more platform.
- **X47** Replan's plan is kept while its sheet is open, through a rotation, and made again on a new day. Why: iOS keeps it for as long as the sheet is open, so past midnight it would start yesterday. If wrong: one comparison.
- **X48** The debug plans are made of check-ins and dates, not of Stadig Lift's files. Why: Android has no shared container before M5l. If wrong: `-seedCutDecision` looks a little different from iOS's ("After this week" for "After this deload").

## Found against the notes, the spec, the docs and the request

1. **The request and the notes** put the finish line in this part. On Android it can do nothing before M5l: the only waist the plan reads is Stadig Lift's (`Analysis.swift:364`), or one kept on a check-in from it. Built here, shown only when it works (X34).
2. **The request and the notes** list life modes with the plan. iOS has them in Settings (`SettingsView.swift:248`), which the notes give to M5g (X36).
3. **The notes** say 8 tasks. It's 10: three are package moves, which the request asked to have first and on their own.
4. **The notes'** list of what moves (line 136) is the app model's functions. The Plan views decide things too: which weeks are labelled, when a pace shows, what the trend line says, the targets draft. They're in Task 2 and 3.
5. **The ledger's** order for check-ins, save then delete, is the opposite of the comment on `CheckInSaves.deletes` ("each day's go just before its own save"). Both are right for their app. Task 4 says so in a comment on Android's.
6. **M5a's debug seed** deletes the replaced plans before saving the new one (`MacroApp+Debug.swift:62-63`). Harmless there; Task 4 replaces it.
7. **`docs/android.md:102`** says MacroCore "so far only follows the zone". It's M5a's gate that owes this.
8. **NutritionEngine reads the device's clock** in `ManagedDecision.swift:27, 40` and `Phases.swift:405`, which the constraints forbid. None of those stamps reaches the store: each is stamped again before it's saved (`MacroUpkeep.swift:37`, `AppModel.swift:1834`, `PlanStart.swift:24`). Left as they are.

## iOS findings, listed and not planned

1. **No plan rule looks at age, pregnancy or low weight.** Long fasts are refused under 18 and under a BMI of 18.5 (`Fasting.swift:409-414`); a cut isn't, nor are own targets of 1,000 kcal. For the owner.
2. **"Use the updated plan" midweek keeps the person's own targets**, though the card says "Starting it uses the plan's targets in place of your own." (`PlanView.swift:972, 1037`). Midweek `PlanStart` saves no check-in (`PlanStart.swift:29-38`), so theirs stays in force, and Monday's is made to keep it. Read, not run.
3. **Change goal can be dropped.** `save(profile:)` stamps the clock alone (`AppModel.swift:1552`). Over a profile stamped ahead, by a device whose clock runs fast, the save is refused, and Replan waits at "Working out a plan for your goals…" or plans for the old ones.
4. **A life mode's edit or delete can be dropped** the same way (`AppModel.swift:1849, 1860`).
5. **"Use the updated plan" can be dropped** the same way: `PlanStart.make` stamps the plan and the settings with the clock alone (24, 45), and a plan check keeps the plan's id, so it's refused over a copy stamped ahead. Any other start has a new id, so only its settings can be refused: a phase override then stays on, and the check-in isn't put away.
6. **A failed save can lose the plan.** `start` deletes the old plans before it saves the new one, and `save(_: CheckInSaves)` deletes a day's others before its own (`AppModel.swift:1629-1630, 1660-1661`).
7. **Own targets set again soon after going back, during the assessment,** can be dropped when the check-in they replace was stamped ahead: the deletion is stamped past it, and `forItsDay` looks only at live check-ins.
8. **"A waist measurement (in Stadig Lift or here)"** (`Phases.swift:292`): Stadig Macro has no place to type a waist.
9. **A field emptied in the targets sheet keeps its old number**, and Save stays on (`TargetsSheet.swift:283-294`). Someone who clears the calories and taps "Use these targets" saves what was there before.
10. **After Replan or another phase, the last four weeks are judged on protein alone**, since `created` moves to today (`Analysis.swift:413, 434`), so Discipline can change by planning again. Read, not run; it may be meant.
11. **Replan's sheet left open past midnight** offers a plan that began yesterday: it's made once, as the sheet opens (`AppModel.swift:1729-1734`).

## Owner's items

- Finding 1: whether plans should ask about age, pregnancy or low weight, on both platforms.
- X34 and X36: whether the finish line may be missing, and life modes sit on Plan, until M5l and M5g.
- Whether M5c should reach anyone's phone before M5e and M5f: Plan has no meal prep or supplements card until then, and nothing says so.

## Carried on

- **M5d:** the nutrient over its limit in Up next; the phases on Progress.
- **M5e, M5f:** their cards on Plan (after the check-in row and before maintenance, `PlanView.swift:105-106`); the planned meal in Up next.
- **M5g:** the gear on Plan; the life card into Settings; editing goals, height and sex, after which `goals` on Plan has more ways to appear; an erase must clear the held offers, the start being tried again, and setup's own check-in id.
- **M5j:** Up next's Health Connect row.
- **M5k:** the two columns, and Replan from a keyboard.
- **M5l:** `readsLift` true; the deload row and Stadig Lift's decision weeks; the tape on a check-in; "Shared with Stadig Lift."; the shared profile written by Change goal; life modes merged with Stadig Lift's.
- **M7:** two devices making the same week's check-in from different data.

## Not settled from the code

- Every interface of M5b's Tasks 6 to 12, which are plans still. The likeliest to differ: how `MacroRecords` is patched, where the action ids are kept, and what `MacroUpNextItem` looks like.
- How long the managed forecast takes on a phone. iOS keeps it off the main thread "since the forecast isn't free"; there's no number for it.
- Whether Material's date picker, whose days are in UTC, needs care at the edges of a zone. Task 10 sends a day, never a moment, and tests it in New York and Auckland.
- Whether an iPhone's backup carries check-ins with tapes to Android as M5g will read it. The records' format says so; no restore has been tried.
- iOS findings 2 and 10 are from reading. Neither was run.
