# Stadig on Android, M2c: the rest of Today — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On an Android phone, Today is the whole page iOS's compact Today is: the banners for a life mode in force, the scores, the assessment and its page, the next steps (deload now among them), the sauna question, what's later today and outside the gym, and the week's questions. From its Add menu a person logs a class or activity, takes the check-in tests, and sets a vacation, crunch mode, injury or illness, each in a bottom sheet. Left open past midnight, or carried into another time zone, Today moves to the new day by itself.

**Architecture:**
- **Today's rules move into LiftEngine first.** Today they sit in iOS's `AppModel` and in its views:
  - whether Today asks about a sauna; the week's answers as taps; deload now;
  - which next steps, quests and outside rows Today shows, and the four scores;
  - a new life mode as its editor opens, whether it can end and how it ends;
  - the activity sheet's and the check-in's drafts;
  - the basis-none load rule (the M1a carry);
  - and three that Plan needs, which the notes move here: when the next block is offered, when the replan row shows, and the sauna's hour (M2d shows them, P126).

  iOS calls them and behaves exactly as before (one corner case aside, P136).
- **LiftCore's `LiftApp` answers Today whole.** `todayJSON` grows the rest of the page. One `todayAnswerJSON` entry takes every tap that writes (P134). Each sheet has one entry that takes the draft Kotlin proposes and answers the normalized draft and what the sheet shows (P133), as onboarding does.
- **Kotlin holds the page, the sheets and the clock.** `TodayViewModel` sends the page's answers; `TodaySheetsViewModel` owns the open sheet and its editor. `LiftAppModel` reads the status on each whole minute while the app is resumed (P128), and waits for Swift's own zone before its first call (P129).
- **What Android can't do yet isn't shown** (P127): Health's steps, the Plan and Body tabs, Settings, Progress and the injury's exercise list each come with their own part. No row is a dead control.

**Tech Stack:** Swift 6.4.3 (Xcode's toolchain; the Swift SDK for Android), swift-java 0.7.0 (JNI), Kotlin 2.5.0, kotlinx.serialization 1.13.0, Compose BOM 2026.09.00 (Material 3's `DatePicker`, `TimePicker` and `ModalBottomSheet`), Navigation 3 1.2.2, lifecycle 2.10.0, Swift Testing, JUnit 4.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. These sections bind this part:
- "The app model in Kotlin", "Threading" and "The bridge";
- "Screens" (the Ink look, edge-to-edge, predictive back, bottom sheets, snackbars, Material date and time pickers styled with Ink, 200% font, test tags);
- "Text";
- "Data on one device" and "The shared container" (life modes, which M2g shares).

Also read:
- the master plan, `docs/superpowers/plans/2026-12-11-android-apps.md` (M2);
- `.superpowers/sdd/2026-12-11-android-apps/m2-planning-notes.md` (the M2c row, section 2's M2c moves, Rulings M2.1–M2.12);
- M2b's plan, `docs/superpowers/plans/2026-12-12-android-m2b-session.md`, for the patterns this part extends (moves with iOS calling them, `LiftApp` entries, the contract files, `LiftAppModel`, `PageSheet`, `android-shot`) and Rulings P57–P83;
- `.superpowers/sdd/2026-12-11-android-apps/m2b-ledger.md` for P84–P124;
- `docs/android.md` and `docs/lift.md` (Today, life modes, the week's questions, DEBUG launch arguments);
- `docs/superpowers/specs/2026-12-13-monday-weeks-sunday-check-in-design.md`: weeks run Monday to Sunday, and Lift's week questions are asked on Sunday about the week ending.

**M2 is seven parts; this is the third.** M2a and M2b are on `claude/android-apps` at 4a7c8fe2, with main's Monday weeks and Sunday check-in merged in (0e8282f7). The plan is written against that code.

## Global Constraints

From the master plan, verbatim:
- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere.
- No third-party dependencies. The Apple apps use Apple frameworks only. What ships on Android is Google's libraries, Kotlin's and the Swift project's (`stadig.allowed-groups` enforces it), plus the platform's zlib.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. When an iOS app model holds logic that Android needs, the logic moves into the package first, and the iOS app then uses it from there. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Changing a published shared payload means a schema bump and a migration test (`docs/shared-container.md`).
- Every user-visible Android string goes in `strings.xml`.
- Interactive elements get `Modifier.testTag` with the iOS identifier.
- Dates pass `now`, `today` and the zone in. Foundation never reads `TimeZone.current` in an Android process until M1's fix lands.
- No reporting: no analytics, crash reporters or ads.

From the spec, for this part:
- Kotlin never decodes a record payload and never calculates anything. It holds screens, ViewModels and platform glue.
- ViewModels hold bridged state as `StateFlow`. Every Swift call runs on `SwiftThread`, off the main thread.
- Errors become `BridgeProblem`s the screens can show, never a crash.
- The Ink look from `:design`, never dynamic colour; edge-to-edge; predictive back; bottom sheets and snackbars, not dialogs, where Android has them; readable at 200% font.
- Health has no Android source until M3: where Today needs Health, Android shows nothing (iOS shows no steps row on a device without Health either), never a dead control.
- Each move out of an iOS app is a refactor with no change in behaviour. A function that moves keeps its body, and iOS calls the package's version. Each task that moves one names the iOS lines it came from.

From M2, M2a and M2b's rulings, which bind this part:
- **M2.1** One process-wide `LiftApp` handle. Screens pull their JSON when the revision or the day moves.
- **M2.3** Swift decides what is said. Package labels (`ActivityType.label`, `Joint.label`, `InjurySeverity.label`, `IllnessKind.label` and `.detail`, `EquipmentAccess.label`, `FoodControl.label`, `MobilityTest.label` and `.instructions`, `EnduranceBenchmark.label` and `.instructions`, `StatKind.label`, `Apparatus.label`, `TimeOfDay.label`, `SessionEffort.label`, `Recovered.label`, `MartialArtsClass.label`) and engine sentences (`NextAction` titles, details and actions, `Quest` titles and details, `AssessmentStatus.learned`, plan notes, `WeekAnswers.recoveredQuestion`) cross as strings. View copy goes in `strings.xml`. Sentences assembled from facts are built in `:lift:shared` text objects, and their JVM tests pin iOS's English.
- **Contract DTOs have no default values.** An optional is nullable, and a missing key decodes as null. Every DTO has a golden file in `Android/bridge/Contract/`, read by Swift's `ContractTests` and Kotlin's `ContractTest`. **Every Swift DTO change lands with its Kotlin mirror in the same task (F1).**
- **Launch arguments** are read only when `BuildConfig.DEBUG`, from the `args` extra, with iOS's names.
- **P31/P44/P46.** A write a person can repeat (a double tap, a retry) never doubles a row.
- **P39.** `LiftApp` builds `LiftState` from the call's `today` and `now`; nothing in LiftCore reads the clock.
- **P41.** Recreate tests launch `MainActivity` through `ActivityScenario` with launch arguments and `createEmptyComposeRule()`.
- **P42/F18.** Swift sends nil for a fact with nothing to show, and Kotlin repeats no test of it.
- **P45/P47/P50/P66.** A typed number is read by LiftCore's `TypedNumber`: any script's decimal digits and at most one '.', ',' or U+066B. A field keeps what the person types while it has focus and shows Swift's value otherwise.
- **P49.** No icon library. Marks are vector drawables in the repo.
- **P51.** A ± within Swift's bounds and step is view logic; Swift clamps what it keeps.
- **P52.** Dates and day names use `textLocale()`. Numbers keep the device's locale.
- **P77.** A read or write that fails while Ready keeps the screen; the problem goes out once on `LiftAppModel.problems` as a snackbar.
- **P80.** At wider widths the compact column is centred at 560 dp; the wide layouts are M3's.
- **P105.** 200% font is checked with the `isCut` semantics test, not by eye alone.
- **P107.** Back is Navigation 3's own; no `BackHandler`.
- **P118/P119.** Shots of the phone use `SIZE=phone`; by-hand checks pin `adb` to this checkout's emulator serial.

From CLAUDE.md:
- Swift 6 strict concurrency, with zero warnings. `Scripts/build.sh lint` clean. Lint `warningsAsErrors` and ktlint clean.
- Swift Testing, and deterministic tests (fixed dates, fixed zones, seeded randomness).
- No `*.xcodeproj` edits by hand.
- A change to an app's screens builds for every platform it runs on (`ios`, `watch`, `mac lift`, `vision lift`) and gets looked at in the running app (the `run-app` skill).
- No force unwraps or `try!` on data. Errors that matter are logged (iOS's `appLog`) or shown, never swallowed.
- Commits go through this worktree's own index, with explicit paths only (`git add -- <paths>`, `git commit -- <paths>`). End every commit message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Rulings this part proposes

This part's rulings run from P125 to P138. Task 11 writes them into `agent-docs/decisions.md`, with P124's note (`-locale` is Android's own). The full list, with why and what each costs if wrong, is under "Rulings" at the end. Each task's steps already follow them.

## Review Focus

1. **Today left open across midnight.** At 23:59:30 the page shows the 13th; within a minute of midnight the status says the 14th and Today pulls once, without a resume. A week-question tap made just after midnight lands in the week the screen showed. Tests:
   - Task 1: `LiftAppModelTest.theDayMovesAtMidnightWithTheAppOpen`, `theClockStopsWhenItsScopeEnds`; `TodayViewModelTest.aNewDayPullsTodayOnce`;
   - Task 4: `TodayScreenTests.oneHandleAcrossMidnightAnswersTheNewDay`;
   - Task 5: `TodayAnswersTests.aWeekTapLandsInTheWeekItNamed`.
2. **A time-zone change, and a zone Foundation doesn't know.** No call goes to Swift before Swift has said which zone it uses; every call then carries Swift's id, so a zone newer than Foundation's tables never becomes `unknownTimeZone` ("Couldn't open your data"). A change while Today is open re-reads it. Tests:
   - Task 1: `LiftAppModelTest.theFirstCallWaitsForSwiftsZone`, `everyCallCarriesSwiftsZone`; `DeviceZoneTest.startNormalizesThroughSwift`, `anUnknownZoneReadsAsFoundationsOwn`.
3. **Ending a life mode near its first day.** Ended on its first day, a vacation or crunch is called off (a tombstone), while an injury or illness keeps today. One still to come can't be ended, only deleted. One that started earlier ends yesterday. Tests:
   - Task 3: `LifeModeEditingTests.endingOnTheFirstDay`, `onlyAStartedPeriodCanEnd`, `endingEndsYesterday`;
   - Task 6: `TodaySheetsTests.endingAVacationOnItsFirstDayCallsItOff`, `endingAnInjuryOnItsFirstDayKeepsToday`.
4. **A check-in typed in another locale, and pain without a result.** "12,5" on a Norwegian keyboard and "١٢٫٥" read as 12.5; "12,5,0" is refused and leaves the draft as it was; a test marked as hurting with no result can't be saved; changing the benchmark drops the old one's value. Tests:
   - Task 3: `CheckInDraftTests.painNeedsAResult`, `changingTheBenchmarkClearsItsValue`;
   - Task 6: `TodaySheetsTests.aCommaValueReadsInEveryScript`, `aRefusedValueKeepsTheDraft`;
   - Task 10: `CheckInSheetTest.aCommaDistanceUnderNorwegianSaves`.
5. **A tap repeated before the page catches up.** Went twice logs the class once; Didn't twice keeps one skip; an effort tapped twice is taken back, as on iOS; the sauna answered twice saves the gym once; deload now twice changes the block once; Save twice in a sheet writes one row. Tests:
   - Task 2: `WeekAnswersTests.aSecondTapTakesTheEffortBack`, `didntOnceIsEnough`;
   - Task 5: `TodayAnswersTests.wentTwiceLogsOnce`, `theSaunaAnsweredTwiceSavesOnce`, `deloadNowWithoutAnOfferChangesNothing`;
   - Task 6: `TodaySheetsTests.savingTwiceKeepsOnePeriod`, `anActivitySavedTwiceIsOneLog`, `aCheckInSavedTwiceWritesTheSameRows`.

## Files this part touches

| Area | Files |
|---|---|
| LiftEngine | new `Sources/LiftEngine/{TodayRows,LifeModeEditing,ActivityDraft,CheckInDraft}.swift`; `WeekAnswers.swift`, `WeekReview.swift`, `Gym.swift`, `LoadReading.swift`, and a `Mesocycle` extension for deload now; tests for each |
| Lift iOS app | `App/AppModel.swift`, `Today/{TodayView,WeekQuestions}.swift`, `LifeModes/LifeModeViews.swift`, `Plan/PlanView.swift`, `Activities/ActivityViews.swift`, `CheckIn/CheckInView.swift`, `Session/{SetLogger,ScoreboardSet,FloorScreen}.swift`; `Tests/AppModelTests.swift` (the new-period call) |
| Bridge | new `Sources/LiftCore/{LiftApp+Today,LiftApp+Sheets,SheetsContract}.swift`; `LiftApp.swift`, `TodayScreen.swift`, `LiftApp+Debug.swift`, `SessionContract.swift` (`DebugSession`), `SessionScreen.swift` and `LiveSessionScreen.swift` (P125); tests `TodayScreenTests.swift`, new `TodayAnswersTests.swift`, `TodaySheetsTests.swift`, `ContractTests.swift`; `Contract/*.json` (new and updated) |
| `:swift` | `DeviceZone.kt`, `DeviceZoneTest.kt` |
| `:design` | `Components.kt` (`AnswerChip`), new `res/drawable/ic_plus.xml` |
| `:lift:shared` | `LiftAppModel.kt`, `LiftAppBridge.kt`, `TodayContract.kt`, `SessionContract.kt` (`DebugSession`), new `SheetsContract.kt`, `TodayViewModel.kt`, new `TodaySheetsViewModel.kt`, `TodayText.kt`, new `{LifeModeText,ActivityText,CheckInText,DayText}.kt`, `SummaryText.kt` (its day pattern moves to `DayText`), `res/values/strings.xml`; tests |
| `:lift:app` | `MainActivity.kt`, `LaunchArguments.kt`, `MainScreen.kt`, `RootScreen.kt`, `today/TodayPage.kt`, new `today/{TodayHeader,LifeModeBanner,ScoresCard,NextRows,RecoveryQuestion,WeekQuestionsCard,AssessmentPage}.kt`, new `lifemodes/LifeModeSheet.kt`, `activities/ActivityLogSheet.kt`, `checkin/CheckInSheet.kt`; device tests (every `LiftAppModel(...)` construction passes `inFront`) |
| Docs | `docs/lift.md`, `docs/android.md`, `docs/package-tests.md`, `docs/architecture.md`, `agent-docs/decisions.md`, `agent-docs/verification.md` |

---

### Task 1: Today's clock: the minute, midnight and the zone

Today moves to a new day without a resume, and no call reaches Swift before Swift has said which zone it uses. Two carries land here: the zone normalized through Swift before the first call (P53), and `inFront` made required.

**Files:**
- Modify: `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/DeviceZone.kt`
- Modify: `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/LiftAppModel.kt`
- Modify: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/MainActivity.kt` (start the clock; drop the "comes with M2c" comment)
- Modify (every `LiftAppModel(...)` gains `inFront = { true }` or its own): `LiftApplication.kt`; device tests `OnboardingFinishTest`, `RootLayoutDirectionTest`, `SummaryPageTest`, `OnboardingProblemTest`, `OnboardingStepsTest`, `SessionPageTest`, `TodayPageTest`, `RestAlarmDeviceTest` (which took the default), and `LiftAppDeviceTest` (its `zoneBefore` is nullable now)
- Test: `Android/lift/shared/src/test/.../LiftAppModelTest.kt`, `TodayViewModelTest.kt`; `Android/swift/src/androidTest/.../DeviceZoneTest.kt`

**Interfaces:**
- Produces:
  ```kotlin
  object DeviceZone {
      /** Null until Swift's first answer, which [start] queues on SwiftThread; after it, the id Swift last said (P129). */
      val zone: StateFlow<String?>
  }

  class LiftAppModel(
      bridge: LiftAppBridge,
      clock: () -> Long,
      zone: StateFlow<String?>,   // a StateFlow<String> still passes: StateFlow is covariant
      scope: CoroutineScope,
      restAlarm: RestAlarm,
      inFront: () -> Boolean,     // required now: a missed wire-up is a compile error
  ) {
      /**
       * Reads the status on each whole minute of [clock] until the caller's scope ends (P128): Swift says what today is,
       * so a day that changed (midnight, a clock set by hand) reaches the screens within a minute. Never returns.
       */
      suspend fun followTheClock(): Nothing
  }
  ```
- Every call in `LiftAppModel` takes the zone from `zone.filterNotNull().first()`, not `zone.value`. The zone watcher compares non-null ids only, so the first answer doesn't count as a change.
- `MainActivity.onCreate`: `lifecycleScope.launch { repeatOnLifecycle(Lifecycle.State.RESUMED) { model.followTheClock() } }`, where `model` is the activity's `LiftAppModel`.
- The whole minute is `clock() % 60_000`: epoch minutes fall on the clock's minute in every zone with a whole-minute offset, which is all of them now (iOS's `EveryMinute` says the same).

- [ ] **Step 1: Write the failing tests.**
  - `LiftAppModelTest` (virtual time; `clock = { base + testScheduler.currentTime }`; the fake bridge's status answers the date of the clock in the zone it was given):
    - `theFirstCallWaitsForSwiftsZone`: zone `MutableStateFlow<String?>(null)`; after `advanceUntilIdle()` the fake saw 0 status calls; set `"Europe/Oslo"` → exactly 1 status call, with `"Europe/Oslo"`.
    - `everyCallCarriesSwiftsZone`: zone `"Etc/GMT"` (what Foundation answers for a zone it doesn't know) → `today(null)` and `session(...)` both pass `"Etc/GMT"`.
    - `theDayMovesAtMidnightWithTheAppOpen`: base 2026-12-13T22:59:30Z, zone `"Europe/Oslo"` (23:59:30 there). After the first read `status.today == "2026-12-13"`. Launch `followTheClock()`; `advanceTimeBy(30_000); runCurrent()` → `"2026-12-14"`.
    - `theClockReadsOnceAMinute`: from 2026-12-13T10:00:10Z, five minutes of virtual time → 5 status reads past the first.
    - `theClockStopsWhenItsScopeEnds`: cancel the job → five more minutes → no more reads.
  - `TodayViewModelTest.aNewDayPullsTodayOnce`: Ready with revision 4 and today `"2026-12-13"`, then revision 4 and `"2026-12-14"` → `today()` pulled exactly once more.
  - `DeviceZoneTest`:
    - `startNormalizesThroughSwift`: after `start`, `withTimeout(30_000) { zone.filterNotNull().first() }` equals `LiftCore.systemZoneChanged()`'s answer, read on SwiftThread.
    - `anUnknownZoneReadsAsFoundationsOwn`: `apply("Mars/Olympus")` returns an id that isn't `"Mars/Olympus"`, and a `RealLiftAppBridge("", inMemory = true).status(now, thatId)` is `Ok`. The test puts the device's zone back after.
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest`; `Scripts/build.sh android-connected :swift`.
- [ ] **Step 3: Implement it.** `DeviceZone.start` queues `apply(ZoneId.systemDefault().id)` on `SwiftThread.scope` after registering its receiver; `zone` starts null. Update every construction site for `inFront`.
- [ ] **Step 4: Run them and check that they pass.** Also `Scripts/build.sh android-connected :lift:app` (the constructions changed).
- [ ] **Step 5: Run the checks.** `Scripts/build.sh android-build`, `android-lint` → BUILD SUCCESSFUL.
- [ ] **Step 6: Commit.** "Move Today to a new day within a minute, and wait for Swift's own zone before the first call".

Apple: none.

---

### Task 2: LiftEngine — Today's rules; iOS uses them

The rules Today's page needs that sit in iOS's app model and views, and the basis-none load rule carried from M1a (P125). Three of Plan's small rules move too, as the notes ask: the next block's offer, the replan row's, and the sauna's hour. Android shows them with M2d (P126).

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/TodayRows.swift`
- Modify: `Packages/LiftEngine/Sources/LiftEngine/{WeekAnswers,WeekReview,Gym,LoadReading,Replan,HeatDose}.swift`; a `Mesocycle` extension for deload now and a `LiftAnalysis` extension for the next block (in `TodayRows.swift`, or beside each type)
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/{TodayRowsTests,WeekAnswersTests}.swift` (new or extended), `LoadReadingTests.swift`, `GymTests.swift`, `ReplanTests.swift`, `HeatDoseTests.swift`
- Modify (iOS, each calling the package):
  - `Apps/LiftTrack/iOS/App/AppModel.swift`: `replanTarget` (135), `asksAboutRecovery` (565), `answer(_:went:)`'s Didn't (615–624), `putWeekAway` (627–631), `deloadNow` (799–805), `nextBlockOffered` (816–821), `heatOffer(minutes:)` (1285–1287). Each keeps its name, now one line calling the package, so `PlanView`, `ProgramView`, `ProgramDesk`, `RootView` and `Commands` don't change;
  - `Apps/LiftTrack/iOS/Today/TodayView.swift`: the assessment note (102, 128), moved quests (280), `actions.prefix(3)` (291), `actionable` (323), `outsideRows` (326–365), `ScoresCard.shown` (586);
  - `Apps/LiftTrack/iOS/Today/WeekQuestions.swift`: the effort tap (32), the recovered tap (44–46), "Log something else"'s start (84);
  - `Apps/LiftTrack/iOS/Session/SetLogger.swift:81`, `ScoreboardSet.swift:171,185`, `FloorScreen.swift:215`: `LoadBasis.showsLoad`.
- Modify (bridge, P125): `Android/bridge/Sources/LiftCore/SessionScreen.swift:75–81` (`LoadView(kg:basis:unit:)`) and `LiveSessionScreen.swift:219,228,352,359` call `LoadReading.shown`. No golden changes.

**Interfaces:**
- Produces (LiftEngine, public):
  ```swift
  public enum TodayRows {
      /// The stats Today's card shows, in order; the rest are on Progress.
      public static let scores: [StatKind] = [.strength, .endurance, .agility, .discipline]
      /// The next steps Today shows: the first three.
      public static func actions(_ actions: [NextAction]) -> [NextAction]
      /// Whether Today does a next step itself when it's tapped: deload now, the check-in, measuring.
      public static func actionable(_ kind: NextAction.Kind) -> Bool
      /// Quests the plan moved out of today's session that aren't the day's own already.
      public static func moved(plan: SessionPlan?, dayQuests: [Quest]) -> [Quest]
      /// What this week of the assessment is for: the plan's first note, which the hero leaves to the assessment's page.
      public static func assessmentNote(plan: SessionPlan?) -> String?
      /// The classes declared for today, each with whether one of its kind is logged today, then today's other logs.
      /// A log's day is `Day(log.start, timeZone:)`, which is `ActivityLog.day` when the zone is `.current`.
      public static func outside(profile: SharedProfile?, activities: [ActivityLog], today: Day, timeZone: TimeZone) -> OutsideToday
  }
  extension LiftAnalysis {
      /// Whether "Plan the next block" is offered: the assessment done (or able to finish early), or the block over or in
      /// the last two days of its deload, and no next block waiting (AppModel.swift:816–821).
      public func nextBlockOffered(today: Day) -> Bool
  }
  extension Replan {
      /// What the replan row offers: what the last analysis found, but nothing while a session is under way (it's saved
      /// to the block it started in).
      public static func offered(_ found: ReplanTarget?, sessionRunning: Bool) -> ReplanTarget?
  }
  extension HeatDose {
      /// The sauna or steam room after a session of `minutes`: offered from an hour (`SessionLength.offersHeat`).
      public static func offered(_ offer: Offer?, afterMinutes minutes: Int) -> Offer?
  }
  public struct OutsideToday: Hashable, Sendable {
      public struct Declared: Hashable, Sendable { public var activity: RecurringActivity; public var logged: Bool }
      public var declared: [Declared]
      public var others: [ActivityLog]
  }
  extension Gym {
      /// Whether Today asks about a sauna or steam room: never for a stand-in gym, whose answer would be saved over the
      /// person's own still on its way.
      public func asksAboutRecovery(saved: Bool) -> Bool
  }
  extension Mesocycle {
      /// Deload now: the early deload's dates the analysis offers (`suggested`, `LiftAnalysis.suggestedDeload`), worked out
      /// in the stored block's own dates, and why. Nil when none is offered. The caller stamps `updatedAt`.
      public func deloadingNow(suggested: TrainingBlock?, reason: String) -> Mesocycle?
  }
  extension WeekAnswers {
      /// The newest answers saved for `week`, or new ones: `WeekReview.due`'s own lookup (WeekReview.swift:78), which it now calls.
      public static func saved(for week: Day, in answers: [WeekAnswers]) -> WeekAnswers
      /// A tap on a session's effort: sets it, or takes it back when it's the one given.
      public func tapping(_ effort: SessionEffort, for session: UUID) -> WeekAnswers
      /// A tap on how recovery went: sets it, or takes it back.
      public func tapping(_ recovered: Recovered) -> WeekAnswers
      /// Didn't: the class kept, once, so it isn't asked about again.
      public func skipping(_ classDay: ClassDay) -> WeekAnswers
      /// Done: put away, answered or not.
      public func puttingAway() -> WeekAnswers
  }
  extension WeekReview {
      /// Where "Log something else" starts: the week's last day at 18:00, or now if that's still to come.
      public func logOtherStart(now: Date, timeZone: TimeZone) -> Date
  }
  extension WeekReview.Class {
      /// Logged within a day of it, as Discipline reads a class (WeekReview.swift:92, which `due` now calls): what Went
      /// checks before it saves.
      public func isLogged(in activities: [ActivityLog], timeZone: TimeZone) -> Bool
  }
  extension LoadBasis {
      /// An exercise that takes no load shows none, whatever weight its set carries (P16, P125).
      public var showsLoad: Bool
  }
  extension LoadReading {
      /// A set's load as its face shows it: nil for an exercise that takes no load, decided before the weight is read;
      /// otherwise `LoadReading(kg:unit:basis:)`.
      public static func shown(kg: Double?, unit: WeightUnit, basis: LoadBasis) -> LoadReading?
  }
  ```
- iOS passes `.current` for each `timeZone`; LiftCore passes the call's zone.

- [ ] **Step 1: Write the failing tests.** Fixed dates, Europe/Oslo.
  - `TodayRowsTests`:
    - `todayShowsTheFirstThreeNextSteps`: five actions `a`–`e` → `[a, b, c]`; two → both.
    - `todayDoesThreeKindsItself`: `actionable` is true for `.deloadEarly`, `.checkIn` and `.measure`, false for the other seven kinds.
    - `questsMovedOutOfTheSessionAreTheOnesNotTheDays`: plan quests `[x, y]`, day quests `[y]` → `[x]`; no plan → `[]`.
    - `theAssessmentsNoteIsThePlansFirst`: an assessment plan with notes `["Find working weights", "Other"]` → `"Find working weights"`; a block plan → nil.
    - `aClassLoggedTodayIsLogged`: a profile with BJJ on Tuesdays and Thursdays, today 2026-12-15 (a Tuesday), a BJJ log at 19:00 → declared `[BJJ, logged true]`, others `[]`; the same with only yesterday's BJJ → logged false; a run today → others `[run]`.
    - `theScoresAreFour`: `scores == [.strength, .endurance, .agility, .discipline]`.
    - `deloadingNowTakesTheOfferedDates`: a block starting 2026-11-30 and an offered `TrainingBlock` with `deloadStart` 2026-12-14 and `endOverride` 2026-12-20 → the mesocycle's block has both and `deloadReason == "Fatigue is high"`; nothing offered → nil.
    - `theNextBlockIsOfferedNearTheEnd`: a four-week block from 2026-11-02 to 2026-11-29, its last week the deload, no assessment. Today 2026-11-26 (three days left) → false; 2026-11-27 (two days) → true; 2026-11-30 → true. With a next block waiting → false on every day.
    - `theNextBlockIsOfferedAfterTheAssessment`: an assessment that can finish early → true mid-block; one that can't and isn't complete → false.
  - `ReplanTests.noReplanWhileASessionRuns`: a found target with a session running → nil; without → the target; nothing found → nil.
  - `HeatDoseTests.theSaunaComesAfterAnHour`: an offer after 60 minutes → the offer; after 59 → nil; no offer → nil.
  - `WeekAnswersTests`:
    - `aTapSetsTheEffort` and `aSecondTapTakesTheEffortBack`: `.hard` for `s1` → `effort(for: s1) == .hard`; `.hard` again → nil; `.hard` then `.easy` → `.easy`.
    - `recoveredTogglesTheSameWay`.
    - `didntOnceIsEnough`: skipping a class day twice → `skipped` holds it once.
    - `doneIsPutAway`.
    - `savedIsTheNewestForTheWeek`: two answers for 2026-12-07 stamped 10:00 and 11:00 → the 11:00 one; none → `WeekAnswers(week: 2026-12-07)`, not put away.
    - `logSomethingElseStartsOnTheWeeksLastEvening`: the week of 2026-12-07; now 2026-12-15 10:00 → 2026-12-13 18:00 Oslo; now 2026-12-13 12:00 (that Sunday) → 12:00 itself.
    - `aClassLoggedTheDayAfterCounts`: BJJ declared for Thursday 2026-12-10, logged Friday 2026-12-11 → `isLogged` true; logged 2026-12-12 → false.
  - `GymTests.onlyASavedGymNeverAnsweredIsAsked`: a preset never answered: saved → true, not saved → false; answered "neither" → false; with a sauna → false.
  - `LoadReadingTests.aSetOfAnUnloadedExerciseShowsNoLoad`: `showsLoad` is false for `.none` only; `shown(kg: 40, unit: .kg, basis: .none) == nil`; `shown(kg: nil, …, .external) == .pickWeight`; `shown(kg: 0, …, .bodyweightPlus) == .bodyweight`; `shown(kg: 12, unit: .kg, basis: .perHand) == .perHand(12)`; `shown(kg: 20, unit: .lb, basis: .external) == LoadReading(kg: 20, unit: .lb, basis: .external)`.
- [ ] **Step 2: Run them and check that they fail.** `cd Packages/LiftEngine && swift test --filter "TodayRows|WeekAnswers|Gym|LoadReading|Replan|HeatDose"`.
- [ ] **Step 3: Implement it.** Move each body as it is; `WeekReview.due` calls `saved(for:in:)` and `isLogged`. Then change the iOS and LiftCore callers listed above.
- [ ] **Step 4: Run them and check that they pass.** `STRICT=1 Scripts/build.sh test LiftEngine`; `STRICT=1 Scripts/build.sh android-bridge-test` (goldens unchanged).
- [ ] **Step 5: Apple.** `Scripts/build.sh unit lift` → TEST SUCCEEDED, with `WeekQuestionsTests`, `RecoveryQuestionTests` and `PlanningTests.deloadNowNeedsASuggestion` unchanged; `Scripts/build.sh ios`, `mac lift`, `vision lift` → BUILD SUCCEEDED. (main's `PlanningTests` fail on a Sunday, P123: run on another day, or note it.)
- [ ] **Step 6: Run the checks.** `Scripts/build.sh lint` → clean.
- [ ] **Step 7: Commit.** "Move Today's rules into LiftEngine: the sauna question, the week's taps, deload now, the rows and scores, the next block's offer, and the unloaded set's face".

---

### Task 3: LiftEngine — the sheets' rules; iOS uses them

The life-mode editor's rules, the activity sheet's draft and the check-in's draft. Each draft carries the ids of what it saves, so a second Save writes the same rows (P31).

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/{LifeModeEditing,ActivityDraft,CheckInDraft}.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/{LifeModeEditingTests,ActivityDraftTests,CheckInDraftTests}.swift`
- Modify (iOS, each calling the package):
  - `Apps/LiftTrack/iOS/LifeModes/LifeModeViews.swift`: `LifeModeKindChoice` (6–22) goes, for `LifeModeChoice`; the crunch minutes (198); the set-aside count (238);
  - `Apps/LiftTrack/iOS/App/AppModel.swift`: `canEnd` (694–696) and `end(lifeMode:)` (701–716);
  - `Apps/LiftTrack/iOS/Plan/PlanView.swift` (11, 53, 57) and `Today/TodayView.swift` (17, 47): `LifeModeChoice`;
  - `Apps/LiftTrack/iOS/Activities/ActivityViews.swift`: `ActivityLogSheet` (163–275) keeps one `ActivityDraft` in state; its credit line, `effortWord` and Save come from it;
  - `Apps/LiftTrack/iOS/CheckIn/CheckInView.swift`: one `CheckInDraft` in state; `hasBenchmark`, `canSave`, the pain warning's condition, the benchmark change (`onChange`) and `save()` come from it;
  - `Apps/LiftTrack/Tests/AppModelTests.swift:255`: `LifeModeChoice.vacation.newPeriod(today: .today, app: .liftTrack)`.

**Interfaces:**
- Produces (LiftEngine, public):
  ```swift
  public enum LifeModeChoice: String, CaseIterable, Identifiable, Sendable {
      case vacation, crunch, injury, illness
      public var id: String { rawValue }
      /// A new period as its editor opens: a vacation a week from now for a week; a crunch from today for a week, with the
      /// default dials; an injury (no part yet, mild) or a head cold from today, open-ended.
      public func newPeriod(today: Day, app: AppID) -> LifeModePeriod
      /// Crunch mode's "Free per session" choices in minutes, 0 for none.
      public static let crunchMinutes = [0, 15, 20, 30, 45]
  }
  extension LifeModePeriod {
      /// Whether "End it now" applies: started, and not ended. One still to come is deleted instead.
      public func canEnd(today: Day) -> Bool
      public enum Ending: Hashable, Sendable { case ends(LifeModePeriod), callsOff }
      /// Ends it yesterday. One that started today is called off, but an injury or illness keeps today.
      public func ending(today: Day) -> Ending
  }
  extension Injury {
      /// The strength exercises it sets aside, as the editor counts them.
      public func setAside(from catalog: ExerciseCatalog) -> [Exercise]
  }

  public enum ActivityEffort: String, Sendable { case easy, moderate, hard, allOut }   // ≤3, 4–6, 7–8, 9–10

  public struct ActivityDraft: Hashable, Sendable {
      public var id: UUID
      public var type: ActivityType
      public var start: Date
      public var minutes: Int
      public var intensity: Int
      public var classType: MartialArtsClass
      public var rounds: Int
      public var gassed: Int?
      public var note: String
      public var declared: RecurringActivity?
      public static let minutesRange = 5...300, minutesStep = 5, intensityRange = 1...10, roundsRange = 0...30
      /// As the sheet opens: a declared class as it was declared, else `type` at its usual effort for 60 minutes; technique.
      public init(id: UUID = UUID(), type: ActivityType = .bjj, declared: RecurringActivity? = nil, start: Date)
      /// In range: minutes and rounds clamped (not snapped: a declared 47 stays 47), intensity 1–10, the start no later than
      /// now, "gassed after" only within the rounds (P136).
      public func normalized(now: Date) -> ActivityDraft
      public var effort: ActivityEffort { get }
      /// The stats an hour of it feeds, sorted by their label, for "toward Agility and Endurance".
      public var credits: [StatKind] { get }
      /// What Save keeps, normalized: martial-arts details only for a martial art; declared or manual.
      public func log(now: Date) -> ActivityLog
  }

  public struct CheckInDraft: Hashable, Sendable {
      public var values: [MobilityTest: Double]
      public var painful: Set<MobilityTest>
      public var benchmark: EnduranceBenchmark
      public var benchmarkValue: Double?
      public var recordTime: Bool
      public var minutes: Int
      public var seconds: Int
      /// The ids the results are saved under, made when the sheet opens.
      public var ids: [MobilityTest: UUID]
      public var benchmarkID: UUID
      public static let minutesRange = 3...29, secondsRange = 0...59
      /// As the sheet opens: the benchmark last used, 8:00, nothing entered.
      public init(benchmark: EnduranceBenchmark)
      public var hasBenchmark: Bool { get }
      /// Something to save, and no pain flag that would be lost for want of a result.
      public var canSave: Bool { get }
      /// Marked as hurting with no result yet: the warning under the test.
      public func needsResult(_ test: MobilityTest) -> Bool
      /// A different benchmark drops the old one's value and the Record it switch (80 floors aren't 80 metres).
      public mutating func choose(_ benchmark: EnduranceBenchmark)
      /// The results entered, from 0 up (iOS's rule, kept: P137).
      public func results(day: Day) -> [MobilityResult]
      public func benchmarkResult(day: Day) -> BenchmarkResult?
      /// The settings with this benchmark remembered, when it was recorded and differs; nil otherwise.
      public func remembering(in settings: LiftSettings) -> LiftSettings?
  }
  ```

- [ ] **Step 1: Write the failing tests.** Today 2026-12-16 (a Wednesday), Europe/Oslo.
  - `LifeModeEditingTests`:
    - `newPeriodsOpenAsTheEditorsDo`: vacation 2026-12-23 to 2026-12-29; crunch 2026-12-16 to 2026-12-22 with `CrunchDials()`; injury from 2026-12-16, open, no parts, mild; illness `.aboveNeck` from 2026-12-16, open; each `createdBy` the app passed.
    - `onlyAStartedPeriodCanEnd`: 12-10 to 12-20 → true; from 12-17 → false; 12-01 to 12-15 → false; open from 12-01 → true; from today → true.
    - `endingEndsYesterday`: from 12-10 → `.ends` with end 12-15.
    - `endingOnTheFirstDay`: a vacation or crunch from today → `.callsOff`; an injury or illness from today → `.ends` with end 2026-12-16.
    - `crunchMinutesAreTheEditors`: `[0, 15, 20, 30, 45]`.
    - `aKneeSetsAsideSquatsNotPresses`: a mild left-knee injury sets aside `barbell-back-squat` (knee stress high) and not `barbell-bench-press`, and every exercise it returns is strength work.
  - `ActivityDraftTests`:
    - `aDeclaredClassOpensAsDeclared`: BJJ, 75 minutes, intensity 7 → those, and the start given.
    - `aNewOneOpensAtItsUsual`: running → 60 minutes, intensity 6; the default type is BJJ at 8.
    - `effortWords`: 1 and 3 easy; 4 and 6 moderate; 7 and 8 hard; 9 and 10 all out.
    - `normalizedKeepsItInRange`: minutes 2 → 5, 301 → 300, 47 → 47; intensity 0 → 1, 11 → 10; rounds 31 → 30; gassed 4 with 3 rounds → nil; gassed 2 with 0 rounds → nil; a start an hour from now → now.
    - `theLogIsWhatTheSheetSaid`: BJJ sparring, 5 rounds, gassed 4, note "Rolled" → that `MartialArtsDetails`, source `.manual`, the draft's id; declared → `.declared(itsID)`; running → no martial-arts details.
    - `creditsAreTheStatsByName`: BJJ → `[.agility, .endurance]`; climbing → `[.agility, .endurance, .strength]`.
  - `CheckInDraftTests`:
    - `nothingToSaveUntilSomethingIsEntered`: new → `canSave` false; hip 90/90 at 2 → true.
    - `painNeedsAResult`: knee-to-wall marked hurting with no value → `needsResult` true, `canSave` false; 0 entered → true.
    - `aTimedBenchmarkCountsOnceRecorded`: the 2 km row with Record it off → no result; on at 7:32 → value 452.
    - `aDistanceBenchmarkCountsWithAValue`: the 12-minute bike at 5400 → 5400.
    - `changingTheBenchmarkClearsItsValue`: 5400 and Record it on, then `choose(.row2k)` → value nil, Record it off; `choose` the same → unchanged.
    - `resultsAreTheValuesEntered`: hip 90/90 at 2 and sit-and-reach at 3 marked hurting → two results on the day, the second painful, each under its draft id; sit-and-reach at −4 → no result (P137).
    - `theBenchmarkIsRemembered`: settings on the stairs and a recorded row → settings with the row; the same benchmark → nil; not recorded → nil.
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it, then move iOS onto it.** iOS's sheets keep their own controls and words; only their rules come from the drafts.
- [ ] **Step 4: Run them and check that they pass.** `STRICT=1 Scripts/build.sh test LiftEngine`.
- [ ] **Step 5: Apple.** `Scripts/build.sh unit lift` → TEST SUCCEEDED (`SharedContainerTests`' end and canEnd cases, `AppModelTests.aNewVacationSaves`); `ios`, `mac lift`, `vision lift` → BUILD SUCCEEDED. With the `run-app` skill, open `-seedSampleData -sheet logActivity` and `-sheet checkIn`: each reads and saves as on `main`.
- [ ] **Step 6: Run the checks.** `Scripts/build.sh lint` → clean.
- [ ] **Step 7: Commit.** "Move the life-mode editor's, the activity sheet's and the check-in's rules into LiftEngine".

---

### Task 4: LiftCore — Today's whole page, with its Kotlin mirror

`todayJSON` answers the rest of the page. Two carries: the gym's `isSaved` reaches the read state, and `todayJSON`'s doc stops saying "Nothing is saved" (P123's note).

**Files:**
- Modify: `Android/bridge/Sources/LiftCore/TodayScreen.swift`, `LiftApp.swift` (`ReadState.gymIsSaved`; `todayJSON`'s doc)
- Modify: `Android/bridge/Contract/today-screen.json` (every new field filled), `today-screen-empty.json`
- Test: `Android/bridge/Tests/LiftCoreTests/TodayScreenTests.swift`, `ContractTests.swift`
- Modify (Kotlin, F1): `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/TodayContract.kt`; `ContractTest.kt`; every `TodayScreen(...)` built in tests (`TodayViewModelTest`, `FakeLiftAppBridge`, `TodayPageTest`'s `RestDayToday`)

**Interfaces:**
- `todayJSON`'s doc: "Nothing is saved, but for the one-time move of blocks planned before weeks began on Mondays to a Sunday end (`LiftReading.weekAligned`) on the first read, which moves the revision once." The first pull after that rule lands sees one extra revision, and Today pulls once more.
- `TodayScreen` gains (Swift, then the same in Kotlin):
  ```swift
  var banners: [LifeModeBannerView]        // analysis.life.active, in order
  var reentry: Bool                        // analysis.life.reentry
  var assessment: AssessmentView?
  var actions: [ActionView]                // TodayRows.actions
  var recovery: RecoveryQuestionView?      // nil unless Gym.asksAboutRecovery(saved:)
  var quests: [QuestView]                  // the day's, then TodayRows.moved (moved: true)
  var declared: [DeclaredView]             // TodayRows.outside
  var logged: [LoggedView]
  var week: WeekQuestionsView?             // analysis.week
  var scores: [ScoreView]                  // TodayRows.scores, from StatsBoard.lines (P131)

  struct LifeModeBannerView { var id: String; var kind: String /* vacation|crunch|injury|illness */; var until: String?
                              var parts: [String] /* InjuredPart.label */; var severity: String? /* label */
                              var crunchMinutes: Int?; var equipment: String? /* label */; var exempt: Bool?
                              var illness: String? /* aboveNeck|systemic */; var illnessLabel: String? }
  struct AssessmentView { var week: Int; var totalWeeks: Int; var complete: Bool; var canFinishEarly: Bool
                          var progress: Double; var learned: [String]; var note: String? /* TodayRows.assessmentNote */ }
  struct ActionView { var id: String; var kind: String; var title: String; var detail: String; var action: String
                      var actionable: Bool /* TodayRows.actionable, and false for measure until M2e (P127) */ }
  struct RecoveryQuestionView { var rooms: [ChoiceOption] /* Apparatus.isRecovery, label */
                                var popUp: Bool /* asked, analysed, and no session running */ }
  struct QuestView { var id: String; var title: String; var detail: String; var minutes: Int?; var moved: Bool }
  struct DeclaredView { var recurringID: String; var activity: String; var timeOfDay: String /* label */; var logged: Bool }
  struct LoggedView { var id: String; var activity: String; var minutes: Int; var intensity: Int }
  struct WeekQuestionsView { var week: String /* the Monday */; var end: String /* the Sunday */
                             var sessions: [WeekSessionView]; var efforts: [ChoiceOption] /* SessionEffort */
                             var recoveredQuestion: String? /* WeekAnswers.recoveredQuestion when asksRecovered */
                             var recovered: String?; var recoveredChoices: [ChoiceOption]
                             var classes: [WeekClassView]; var logOtherStartMillis: Int64 }
  struct WeekSessionView { var id: String; var day: String; var title: String; var effort: String? }
  struct WeekClassView { var recurringID: String; var day: String; var activity: String; var timeOfDay: String }
  struct ScoreView { var stat: String; var label: String; var score: Int?; var trend: String /* Trajectory raw */ }
  ```
- The scores: `StatsBoard.lines(lift: summary, macro: nil, histories: [], today:, timeZone: moment.zone)` with `summary = Analyst.summary(liftState, analysis)` and `summary.updated = moment.now` (P39: the package's `Date()` default never decides freshness here), filtered to `TodayRows.scores` in that order.
- Before onboarding every list is empty and every optional nil. With a session running, `recovery.popUp` is false; the rows, banners, scores and week stay.

- [ ] **Step 1: Write the failing tests.** `TodayScreenTests`, at 2026-12-16 12:00 Europe/Oslo unless named:
  - `aVacationInForceIsABanner`: a vacation 2026-12-14 to 2026-12-20 → one banner, `kind "vacation"`, `until "2026-12-20"`.
  - `aCrunchBannerCarriesItsDials`: 20 minutes, hotel gym, not exempt → `crunchMinutes 20`, `equipment "Hotel gym"`, `exempt false`.
  - `theFirstWeekBackSaysSo`: a vacation 2026-12-07 to 2026-12-13 → `reentry` true.
  - `theAssessmentShowsItsWeekAndNote`: right after onboarding → `assessment.week 1`, `complete false`, and `note` the plan's first note.
  - `aStandInGymIsNeverAsked`: settings and a profile but no stored gym → `recovery` nil; a stored gym from before setup asked → `recovery.rooms` ids `["sauna", "steamRoom"]`, `popUp` true; with a session running → `popUp` false.
  - `aClassLoggedTodayShowsLogged` (2026-12-15, a Tuesday, BJJ declared): before a log `declared[0].logged` false; after one, true; a run today is in `logged` as `"Running"`, its minutes and intensity.
  - `theWeeksQuestionsAskAboutLastWeek`: sessions on 2026-12-08 and 2026-12-10 → `week.week "2026-12-07"`, `end "2026-12-13"`, two sessions in order, `recoveredQuestion "Did you recover between sessions?"`.
  - `theScoresAreFourAndLiftsOwn`: `scores` stats `["strength", "endurance", "agility", "discipline"]`; a stat nothing scored has `score` nil.
  - `oneHandleAcrossMidnightAnswersTheNewDay`: sessions on 2026-12-08 and 2026-12-10; one handle read at 2026-12-13 23:59:30 then 2026-12-14 00:00:30 → `today` moves to `"2026-12-14"`, the week strip starts on 2026-12-14, and the week's questions ask about 2026-12-07 both times (Sunday asks about the week ending, Monday about the one before).
  - `ContractTests`: the two updated files.
  - Kotlin `ContractTest`: the same files, strictly, with `kotlinHasNoFieldTheFilesLack` and `noDtoHasADefault` covering the new DTOs.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh android-bridge-test`.
- [ ] **Step 3: Implement it.** Write the goldens with `UPDATE_CONTRACT=1 STRICT=1 Scripts/build.sh android-bridge-test` and read the diff. Mirror every field in `TodayContract.kt` with a KDoc line each.
- [ ] **Step 4: Run them and check that they pass.** Also `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest`.
- [ ] **Step 5: Run the checks.** `android-build`, `android-lint` → BUILD SUCCESSFUL; `Scripts/build.sh lint` → clean.
- [ ] **Step 6: Commit.** "Give Android's Today the rest of its page: banners, the assessment, next steps, the sauna question, outside the gym, the week's questions and the scores".

Apple: none.

---

### Task 5: LiftCore — Today's answers and the debug states, through to `LiftAppModel`

One entry for every tap on Today that writes (P134), and the debug states Today's shots and device tests need (P135).

**Files:**
- Create: `Android/bridge/Sources/LiftCore/LiftApp+Today.swift`
- Modify: `Android/bridge/Sources/LiftCore/TodayScreen.swift` (`TodayRequest`), `LiftApp+Debug.swift`, `SessionContract.swift` (`DebugSession`), `LiftApp.swift` (a `delete(_:ids:)` beside `save`, counted the same way)
- Create/modify: `Android/bridge/Contract/today-request.json`; `debug-session.json`
- Test: `Android/bridge/Tests/LiftCoreTests/TodayAnswersTests.swift`, `ContractTests.swift`
- Modify (Kotlin, F1): `TodayContract.kt` (`TodayRequest`), `SessionContract.kt` (`DebugSession`), `LiftAppBridge.kt` (`todayAnswer`; `RealLiftAppBridge`), `LiftAppModel.kt`, test `FakeLiftAppBridge.kt`, `LiftAppModelTest.kt`, `ContractTest.kt`; `MainActivity.kt` passes the new `DebugSession` fields as false until Task 7 reads them.

**Interfaces:**
- Produces (LiftCore, public):
  ```swift
  extension LiftApp {
      /// A tap on Today that writes (a `TodayRequest`), as `BridgeJSON` of the `AppStatus` after it. A tap that no longer
      /// applies (the sauna answered, the class logged, deload now not offered) saves nothing and answers the status as it is.
      public func todayAnswerJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
  }
  struct TodayRequest {
      var action: String            // recovery | effort | recovered | class | putAway | deloadNow
      var rooms: [String]?          // recovery: Apparatus raw values, [] for neither
      var week: String?             // effort, recovered, class, putAway: the Monday the screen showed
      var sessionID: String?        // effort
      var effort: String?           // effort: SessionEffort raw
      var recovered: String?        // recovered: Recovered raw
      var recurringID: String?      // class
      var day: String?              // class
      var went: Bool?               // class
      var actionID: String?         // deloadNow: the NextAction's id
  }
  struct DebugSession { var seedSampleData: Bool; var forgotClass: Bool; var askRecovery: Bool
                        var startSession: Bool; var sessionAt: String?; var gymSauna: Bool }
  ```
- Each action, in Swift:
  - `recovery`: only while `gym.asksAboutRecovery(saved:)`; `answeringRecovery`, saved as iOS's `save(gym:)` (AppModel.swift:572–583: `updatedAt` now, the settings pointed at it).
  - `effort` / `recovered`: `WeekAnswers.saved(for: week, …).tapping(…)`, stamped `moment.now`, saved. The week is the request's, not today's.
  - `class`: Went saves `WeekReview.Class(classDay:activity:).log(timeZone: moment.zone)` unless `isLogged` already; Didn't saves `skipping`. The activity is the profile's recurring one with that id; none → nothing.
  - `putAway`: `puttingAway()`, stamped and saved.
  - `deloadNow`: only when the analysis's actions hold a `deloadEarly` with that id; `deloadingNow(suggested: analysis.suggestedDeload, reason: action.detail)` on the stored current mesocycle, `updatedAt` now, saved.
- Debug, in iOS's order (LiftTrackApp.swift:21–64), each a no-op where iOS's is:
  - `seedSampleData`: on an empty store only, iOS's `SampleData.seedIfEmpty` (SampleData.swift:12–91) as LiftCore's own copy (P135): the same profile, gym, measurements, the assessment moved back 20 days, every training day before today run through `SessionPlanner` and `SampleLifter.perform`, the Tuesday and Thursday BJJ, the mobility results and the stairs benchmark. No steps (Health, M3) and no score days (M2e).
  - `forgotClass`: deletes the BJJ within a day of the asked week's Thursday and moves `onboardedAt` 21 days back.
  - `gymSauna` (as now), then `askRecovery`: the gym without rooms and never answered.
  - then `startSession` and `sessionAt` as now.
- Produces (Kotlin):
  ```kotlin
  interface LiftAppBridge { suspend fun todayAnswer(request: TodayRequest, nowMillis: Long, zoneID: String): BridgeResult<AppStatus> }
  class LiftAppModel {
      /** A tap on Today that writes. An answer sets Ready with its status; a failure goes out on [problems] (P77). */
      suspend fun todayAnswer(request: TodayRequest): BridgeResult<AppStatus>
  }
  ```

- [ ] **Step 1: Write the failing tests.** `TodayAnswersTests`, at 2026-12-16 12:00 Europe/Oslo unless named:
  - `theSaunaAnsweredTwiceSavesOnce`: a gym never asked; `recovery ["sauna"]` → the gym has a sauna, `recoveryAnswered`, today's `recovery` nil; again → `revision` unchanged.
  - `neitherIsAnAnswer`: `recovery []` → no rooms, answered.
  - `anEffortTapSetsAndASecondTakesBack`: `effort hard` for a session of the asked week → that session's `effort "hard"`; again → nil.
  - `aWeekTapLandsInTheWeekItNamed`: on Saturday 2026-12-12 Today asks about 2026-11-30. A tap at Sunday 2026-12-13 00:00:30 naming week `"2026-11-30"` saves answers for 2026-11-30, and none for 2026-12-07.
  - `wentTwiceLogsOnce`: BJJ declared on Thursday, nothing logged on 2026-12-10 → Went twice → one BJJ log, starting 2026-12-10 18:00 Oslo (an evening class), declared; the class leaves the week.
  - `didntTwiceSkipsOnce`.
  - `putAwayEndsTheQuestions`: `week` nil after.
  - `deloadNowWithoutAnOfferChangesNothing`: an `actionID` that isn't offered → `revision` unchanged, the block as it was.
  - `theSeedIsTheSampleLifter`: an empty in-memory store at 2026-12-16 12:00 → onboarded; the assessment starts 2026-11-26; six BJJ logs at 19:00 Oslo (11-26, 12-01, 12-03, 12-08, 12-10, 12-15); a session at 17:30 on each training day (Monday, Tuesday, Thursday and Friday for four days a week) from 11-26 to 12-15, twelve in all, unless the analysis offers no session on one, in which case the test pins the count iOS's seed makes on the same date; five mobility results on 11-29; the stairs at 52 on 11-30; measurements on 11-26 and 12-14. Seeding again → `revision` unchanged. iOS's `day.date()` and `Day.today` become the call's zone and today.
  - `forgotClassLeavesThursdaysClassToAsk`: seeded, then `forgotClass` → today's `week.classes` is `[BJJ on 2026-12-10]`.
  - `askRecoveryMakesTodayAsk`: seeded, then `askRecovery` → `recovery.popUp` true.
  - `ContractTests`: `today-request.json`, `debug-session.json`.
  - `LiftAppModelTest`: `aTodayAnswerSetsTheStatus`; `aFailedTodayAnswerKeepsReadyAndSaysSo` (Ready stays, one problem on `problems`).
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it.** Goldens with `UPDATE_CONTRACT=1`.
- [ ] **Step 4: Run them and check that they pass.** `STRICT=1 Scripts/build.sh android-bridge-test`; `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest`.
- [ ] **Step 5: Run the checks.** `android-build`, `android-lint`; `Scripts/build.sh lint`.
- [ ] **Step 6: Commit.** "Answer Today's taps on Android, and seed the sample lifter, a forgotten class and the sauna question for debug launches".

Apple: none.

---

### Task 6: LiftCore — the sheets: a life mode, an activity and the check-in, through to `LiftAppModel`

Each sheet has one entry. Kotlin proposes the draft and says what moved; Swift answers the normalized draft and what the sheet shows; Save answers the status too, and the sheet closes (P133).

**Files:**
- Create: `Android/bridge/Sources/LiftCore/{LiftApp+Sheets,SheetsContract}.swift`
- Create: `Android/bridge/Contract/{life-mode-request,life-mode-screen,activity-request,activity-screen,check-in-request,check-in-screen}.json`
- Test: `Android/bridge/Tests/LiftCoreTests/TodaySheetsTests.swift`, `ContractTests.swift`
- Create/modify (Kotlin, F1): `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/SheetsContract.kt`; `LiftAppBridge.kt` (`lifeMode`, `activity`, `checkIn`), `LiftAppModel.kt` (the same; a Save's answer sets Ready), `FakeLiftAppBridge.kt`, `LiftAppModelTest.kt`, `ContractTest.kt`

**Interfaces:**
- Produces (LiftCore, public): `lifeModeJSON`, `activityJSON` and `checkInJSON`, each `(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String`.
- DTOs:
  ```swift
  // Life modes
  struct LifeModeRequest { var action: String /* show|save|end|delete */; var periodID: String?; var choice: String?
                           var draft: LifeModeDraftView?; var moved: String? /* start|end */ }
  struct LifeModeDraftView { var id: String; var kind: String; var start: String; var end: String?; var openEnded: Bool
                             var crunch: CrunchView?; var injury: InjuryDraftView?; var illness: String? }
  struct CrunchView { var minutes: Int; var equipment: String; var food: String; var exempt: Bool }
  struct InjuryDraftView { var parts: [InjuredPartView]; var severity: String; var note: String }
  struct InjuredPartView { var joint: String; var side: String }
  struct LifeModeScreen { var draft: LifeModeDraftView; var isNew: Bool; var title: String /* kind.label */
                          var allowsOpenEnd: Bool; var until: String /* editorEnd */; var canSave: Bool; var canEnd: Bool
                          var setAside: Int? /* an injury with a part */; var minutes: [Int]; var equipment: [ChoiceOption]
                          var food: [ChoiceOption]; var joints: [JointOption]; var sides: [ChoiceOption]
                          var severities: [ChoiceOption]; var illnesses: [ChoiceOption] /* detail: IllnessKind.detail */
                          var done: AppStatus? /* after a save, end or delete that happened: the sheet closes */ }
  struct JointOption { var id: String; var label: String; var paired: Bool }

  // An activity
  struct ActivityRequest { var save: Bool; var declaredID: String?; var startMillis: Int64?; var draft: ActivityDraftView? }
  struct ActivityDraftView { var id: String; var type: String; var startMillis: Int64; var minutes: Int; var intensity: Int
                             var classType: String; var rounds: Int; var gassed: Int?; var note: String; var declaredID: String? }
  struct ActivityScreen { var draft: ActivityDraftView; var activities: [ChoiceOption]; var credits: [String] /* labels */
                          var effort: String /* ActivityEffort raw */; var martialArt: Bool; var classTypes: [ChoiceOption]
                          var gassedAfter: [Int]; var minutes: Bounds; var intensity: Bounds; var rounds: Bounds
                          var latestStartMillis: Int64; var done: AppStatus? }

  // The check-in
  struct CheckInRequest { var save: Bool; var changed: String? /* benchmark */; var draft: CheckInDraftView? }
  struct CheckInDraftView { var tests: [MobilityEntryView]; var benchmark: String; var recordTime: Bool; var minutes: Int
                            var seconds: Int; var benchmarkText: String?; var ids: [String: String]; var benchmarkID: String }
  struct MobilityEntryView { var test: String; var quality: Int?; var text: String?; var painful: Bool }
  struct CheckInScreen { var draft: CheckInDraftView; var tests: [MobilityTestView]; var qualityLabels: [String]
                         var benchmarks: [ChoiceOption] /* detail: instructions */; var benchmarkMeasure: String
                         var benchmarkValue: Double?; var benchmarkRefused: Bool; var minutes: Bounds; var seconds: Bounds
                         var canSave: Bool; var done: AppStatus? }
  struct MobilityTestView { var id: String; var label: String; var instructions: String; var measure: String; var unit: String
                            var value: Double?; var refused: Bool; var needsResult: Bool }
  ```
- Life modes:
  - `show` with no draft opens the stored period by `periodID` (from the merged, live periods) or `LifeModeChoice(rawValue: choice).newPeriod(today:app: .liftTrack)`.
  - With a draft, `moved "start"` applies `moveStart(to: draft.start)`, and `moved "end"` applies `moveEnd(to: draft.end)`; `canSave` is `edited(openEnded:).normalized().isValid`.
  - `save` saves an edit over the stored period, so an injury's `allowed` and `removed` (M2d's overrides) and `createdBy` are kept; `updatedAt` now. A draft that isn't valid isn't saved, and `done` stays nil.
  - `end` takes `ending(today:)`: `.ends` saves, `.callsOff` saves the tombstone. `delete` saves the tombstone (`deleted(at: moment.now)`).
  - Before M2g these are Lift's own records; they reach Stadig Macro with the shared container (P132).
- An activity: the first `show` builds `ActivityDraft(declared:start:)` from the profile's recurring id and `startMillis ?? now`; each answer is `normalized(now:)`; `save` saves `log(now:)` as an `ActivityRecord` (its id the draft's, so a second save is the same row).
- Produces (Kotlin):
  ```kotlin
  interface LiftAppBridge {
      suspend fun lifeMode(request: LifeModeRequest, nowMillis: Long, zoneID: String): BridgeResult<LifeModeScreen>
      suspend fun activity(request: ActivityRequest, nowMillis: Long, zoneID: String): BridgeResult<ActivityScreen>
      suspend fun checkIn(request: CheckInRequest, nowMillis: Long, zoneID: String): BridgeResult<CheckInScreen>
  }
  class LiftAppModel {
      /** Each answers the sheet; one whose `done` is set also sets Ready with that status. A failure goes out on [problems]. */
      suspend fun lifeMode(request: LifeModeRequest): BridgeResult<LifeModeScreen>
      suspend fun activity(request: ActivityRequest): BridgeResult<ActivityScreen>
      suspend fun checkIn(request: CheckInRequest): BridgeResult<CheckInScreen>
  }
  ```
- The check-in: the first `show` is `CheckInDraft(benchmark: settings.benchmark)`. Typed values are read by `TypedNumber.decimal`, and a refused one keeps the draft's last value with `refused` set. `changed "benchmark"` runs `choose`. `save` writes `results(day: today)`, `benchmarkResult(day: today)` and `remembering(in: settings)`.

- [ ] **Step 1: Write the failing tests.** `TodaySheetsTests`, at 2026-12-16 12:00 Europe/Oslo:
  - Life modes:
    - `aNewVacationOpensAWeekOut`: `start "2026-12-23"`, `end "2026-12-29"`, `isNew`, `canEnd` false, `canSave` true.
    - `movingTheStartPastTheEndTakesTheEndAlong`: start moved to 2026-12-31 → end 2026-12-31.
    - `movingTheEndBeforeTheStartStopsAtTheStart`: end moved to 2026-12-20 → end 2026-12-23.
    - `anInjuryNeedsAPart`: no parts → `canSave` false, `setAside` nil; a left knee → true, `setAside` above 0.
    - `savingTwiceKeepsOnePeriod`: one `LifeModeRecord`; today's banners hold it once.
    - `anEditKeepsTheInjurysOverrides`: a stored injury with `allowed ["a"]` and `removed ["b"]`, saved with the severity moved to severe → still both.
    - `endingAVacationOnItsFirstDayCallsItOff`: a vacation saved from today → `end` → a tombstone, no banner.
    - `endingAnInjuryOnItsFirstDayKeepsToday`: end 2026-12-16.
    - `endingOneThatStartedEarlierEndsYesterday`: from 2026-12-10 → end 2026-12-15.
    - `deleteLeavesATombstone`: `deletedAt` is the call's now.
  - An activity:
    - `aDeclaredClassOpensAsDeclared`: BJJ at 75 minutes and 7; saved with source declared.
    - `anActivitySavedTwiceIsOneLog`.
    - `aStartInTheFutureIsNow`: `startMillis` an hour ahead → now.
    - `theEffortWordFollows`: intensity 9 → `"allOut"`.
    - `gassedAfterNeedsRounds`: 0 rounds → `gassedAfter` empty and `gassed` nil; 3 rounds → `[1, 2, 3]`.
  - The check-in:
    - `aCommaValueReadsInEveryScript`: knee-to-wall `"12,5"` → 12.5; `"١٢٫٥"` → 12.5.
    - `aRefusedValueKeepsTheDraft`: `"12,5,0"` after `"9"` → `refused` true, `value` 9.
    - `painWithoutAResultCantSave`.
    - `aTimeIsMinutesAndSeconds`: the row at 7:32, recorded → saved value 452.
    - `changingTheBenchmarkClearsItsValue`.
    - `aCheckInSavedTwiceWritesTheSameRows`: the same ids, one row each.
    - `aNewBenchmarkIsRemembered`: settings' benchmark becomes the one recorded.
  - `ContractTests`: the six files. Kotlin `ContractTest`: the same.
  - `LiftAppModelTest`: `aSaveThatWorksSetsTheStatus`; `aShowSetsNothing`.
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it.** Goldens with `UPDATE_CONTRACT=1`.
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Run the checks.** `android-bridge-test`, `:lift:shared:testDebugUnitTest`, `android-build`, `android-lint`, `lint`.
- [ ] **Step 6: Commit.** "Give Android Today's sheets: a life mode, an activity and the check-in".

Apple: none.

---

### Task 7: Kotlin — Today's ViewModels, launch arguments and words

Everything below the screens. M2b's deferred minors that touch these files land here: Start answered without a session pulls Today again, and the status-to-(revision, day) mapping both ViewModels repeat becomes one function.

**Files:**
- Modify: `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/TodayViewModel.kt`, `LiveSessionViewModel.kt` (the shared mapping), `TodayText.kt`, `SummaryText.kt` (its day pattern moves)
- Create: `.../shared/{TodaySheetsViewModel,LifeModeText,ActivityText,CheckInText,DayText}.kt`
- Modify: `Android/lift/shared/src/main/res/values/strings.xml`
- Modify: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/{LaunchArguments,MainActivity}.kt`
- Test: `Android/lift/shared/src/test/.../{TodayViewModelTest,TodaySheetsViewModelTest,TodayTextTest,LifeModeTextTest,ActivityTextTest,CheckInTextTest,DayTextTest}.kt`; `Android/lift/app/src/test/.../LaunchArgumentsTest.kt`

**Interfaces:**
- Produces:
  ```kotlin
  class TodayViewModel {   // gains
      fun answerRecovery(rooms: List<String>)
      fun tapEffort(week: String, sessionID: String, effort: String)
      fun tapRecovered(week: String, recovered: String)
      fun answerClass(week: String, recurringID: String, day: String, went: Boolean)
      fun putWeekAway(week: String)
      fun deloadNow(actionID: String)
  }

  /** The sheet open over Today and its editor. One sheet at a time; its draft is in SavedStateHandle, so a recreate keeps it. */
  class TodaySheetsViewModel(model: LiftAppModel, saved: SavedStateHandle) : ViewModel() {
      val sheet: StateFlow<TodaySheet?>
      fun open(sheet: TodaySheet)
      fun close()
      val lifeMode: StateFlow<SheetState<LifeModeScreen>?>
      fun editLifeMode(draft: LifeModeDraftView, moved: String?)
      fun saveLifeMode(); fun endLifeMode(); fun deleteLifeMode()
      val activity: StateFlow<SheetState<ActivityScreen>?>
      fun editActivity(draft: ActivityDraftView); fun saveActivity()
      val checkIn: StateFlow<SheetState<CheckInScreen>?>
      fun editCheckIn(draft: CheckInDraftView, changed: String?); fun saveCheckIn()
  }
  sealed interface TodaySheet {
      data class LifeMode(val periodID: String?, val choice: String?) : TodaySheet
      data class LogActivity(val declaredID: String?, val startMillis: Long?) : TodaySheet
      data object CheckIn : TodaySheet
  }
  data class SheetState<T>(val screen: T?, val problem: BridgeProblem?, val saving: Boolean)

  data class LaunchArguments(/* gains */ val seedSampleData: Boolean, val forgotClass: Boolean, val askRecovery: Boolean,
                             val sheet: String?, val todayPage: String?, val lifeMode: String?)
  ```
- Answers and edits go to Swift one at a time, in order. While an edit is out, a newer one replaces the one waiting: only the newest waits. A Save waits for the edit before it. A `done` status closes the sheet. A refused Save or a failed call keeps the sheet open with its problem.
- `MainActivity`: `-seedSampleData`, `-forgotClass` and `-askRecovery` go to `debugSession` with the session's, on a fresh launch; `skipOnboarding` runs only without `-seedSampleData`.
- Words, each pinned in a JVM test to iOS's English (and the dates in `en-GB` and `en-US`):
  - `DayText` (SummaryText's day pattern, moved): `"EEE d"` and `"d MMM"` skeletons. `until("2026-12-20")` → "Sun 20"; `range("2026-12-07", "2026-12-13")` → "7 Dec – 13 Dec" (`en-GB`), "Dec 7 – Dec 13" (`en-US`).
  - `TodayText`:
    - banner titles: "Vacation until Sun 20", "Crunch mode until Sun 20", "Injury: Left knee, Lower back", "Head cold".
    - banner details:
      - vacation: "No logging expected anywhere. These days never count as misses.";
      - crunch at 0: "No training expected; nothing counts as a miss.";
      - crunch at 20, hotel gym, not exempt: "20-minute minimum-dose sessions with hotel gym equipment. Discipline counts the reduced plan."; exempt: the same ending "Exempt from Discipline.";
      - injury, moderate: "Moderate: exercises that load it are swapped; everything else keeps progressing. Persistent or worsening pain means a physio or doctor.";
      - head cold: "Light work only. Exempt from Discipline."; properly sick: "Rest. Nothing is expected. A lighter week follows."
    - reentry: "First week back: easing in, a little lighter."
    - the assessment row: "Week 2 of 3 · what we've learned"; done: "Done · plan your first block".
    - a next step: "Do this next · " and the action.
    - quests: the title, then a line "Later today · " or "Moved out of today's session · " and the detail ("Later today" alone when the detail is empty); "20 min".
    - outside: "BJJ evening"; "Logged"; "Log it after class: rounds, effort, how long you lasted."; "45 min · effort 6".
    - scores: "Your scores"; trend words "rising", "on pace", "steady", "slipping", none for not enough data; "–" without a score; spoken "57" and "Not measured yet".
    - the week:
      - "How was the week?", then the range; "Your answers decide whether the coming weeks get more sets.";
      - "How hard was each session?"; "Mon · Upper A"; "Nothing logged for these. Did you go?"; "Thu · BJJ, evening";
      - "Went", "Didn't", "Log something else", "Done", "Stops asking about this week.";
      - spoken: "How hard was Monday's Upper A", "Did you recover between sessions", "Did you go to Thursday's BJJ".
    - the sauna question: "A sauna or steam room at your gym?", "Sessions can end with one, its minutes set by the thermometer.", "Neither".
    - the Add menu: "Add", "Log a class or activity", "Check-in tests", "Vacation", "Crunch mode", "Injury", "Illness".
    - the assessment page: "Today", "Assessment", "This week" or "Done", "of 3 weeks", "What we've learned".
  - `LifeModeText`:
    - "Life mode · new" or "Life mode";
    - purposes:
      - vacation: "Time away. Nothing is expected in any app, and the plan works around it.";
      - crunch: "A busy stretch. Sessions shrink to what keeps you moving forward.";
      - injury: "Something hurts. What loads it is swapped out; everything else keeps progressing.";
      - illness: "Under the weather. Light work or rest, and an easier week back.";
    - "From", "Until it's better", "Until"; the vacation footer "Near a planned deload, the trip becomes the deload. Early in a block, the block ends there and a fresh one starts after. The first week back eases in."; "No logging expected in any app."; "Excluded from Discipline entirely.";
    - "Free per session", "None", "30 min", "Equipment", "Food", "Exempt from Discipline", and the crunch footer "Sessions become a minimum effective dose: short, far fewer sets, the big lifts kept. Conditioning and accessories go first. Crunch periods never count as failure.";
    - "Where it hurts", "Severity", "What happened (optional)", "12 exercises set aside", and the injury footer "Filtering uses the joints each exercise loads. Add any back or take more out by hand. Persistent or worsening pain means a physio or doctor, not more training around it." On Android its second sentence waits for M2d's list (P127): the footer reads "Filtering uses the joints each exercise loads. Persistent or worsening pain means a physio or doctor, not more training around it.";
    - the illness footer "Exempt from Discipline. Coming back counts as stress too, so the first week back is lighter.";
    - "It's better: ramp back in", "I'm better", "End it now", "Delete", "Cancel", "Save".
  - `ActivityText`: "Outside the gym", "Log an activity", "Counts against the same recovery budget as lifting, and toward Agility and Endurance." (climbing: "…toward Agility and Endurance and Strength.", as iOS joins them); "When"; "60 minutes"; "Effort"; "8" and "of 10"; "Easy", "Moderate", "Hard", "All out"; "Class"; "5 sparring rounds"; "Gassed after", "Never", "Round 3"; "Note"; "Cancel", "Save".
  - `CheckInText`:
    - "Body · end of the block", "Check-in", "Take them fresh, the same way every time. Pain during a test means a physio, not more stretching.";
    - "Held", "Distance", "It hurt";
    - the warnings "Pick what you managed (Can't counts) so the pain is recorded." and "Enter what you managed, even 0, so the pain is recorded.";
    - "Conditioning benchmark", "Time", "Metres", "Floors", "Record it";
    - the footer "Every four weeks or so, the same test. A stalled benchmark puts intervals in the post-lift block.";
    - "8 min", "32 s"; "Cancel", "Save".

- [ ] **Step 1: Write the failing tests.**
  - `TodayViewModelTest`:
    - `aTapIsSentAsATap`: `tapEffort("2026-12-07", "s1", "hard")` sends `TodayRequest(action = "effort", week = "2026-12-07", sessionID = "s1", effort = "hard", …)`.
    - `answersGoOneAtATimeInOrder`: three taps → three requests in order, never two at once.
    - `aFailedAnswerKeepsThePage`.
    - `startWithoutASessionPullsAgain` (the M2b carry): Start answered with `live == null` → `today()` pulled once more.
  - `TodaySheetsViewModelTest`:
    - `openingAVacationAsksSwiftForItsDraft`: `open(LifeMode(null, "vacation"))` → `LifeModeRequest(action = "show", choice = "vacation", draft = null)`.
    - `anEditSendsTheDraftAndWhatMoved`.
    - `onlyTheNewestEditWaits`: three edits while one is out → two requests in all, the second with the third's draft.
    - `aSaveThatWorksClosesTheSheet`; `aRefusedSaveKeepsItOpen`.
    - `theDraftSurvivesARecreate`: a new ViewModel over the same `SavedStateHandle` shows the edited draft without asking Swift.
  - The text tests, one per line above, plus `DayTextTest`.
  - `LaunchArgumentsTest`: the six new arguments parse; a release build reads none.
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest :lift:app:testDebugUnitTest`.
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Run the checks.** `android-build`, `android-lint`.
- [ ] **Step 6: Commit.** "Give Today's page and sheets their ViewModels and words, and read Today's debug launch arguments".

Apple: none.

---

### Task 8: Compose — Today's page: the Add menu, banners, scores, the rows, the sauna question, the week's questions and the assessment page

Today's column follows iOS's compact one, top to bottom: the header (the date over "Today", and Add), the week strip, the banners, the hero and its note, the scores card, the rows card, and the week's questions card.

**Files:**
- Modify: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/today/TodayPage.kt` (the column; its long KDoc line at :88, an M2b minor)
- Create: `.../lift/today/{TodayHeader,LifeModeBanner,ScoresCard,NextRows,RecoveryQuestion,WeekQuestionsCard,AssessmentPage}.kt`
- Modify: `MainScreen.kt` (`AssessmentKey`; `arguments` without a default, an M2b minor), `RootScreen.kt` (`-todayPage assessment` opens it over Today)
- Modify: `Android/design/src/main/kotlin/dev/svindland/stadig/design/Components.kt` (`AnswerChip`); create `Android/design/src/main/res/drawable/ic_plus.xml`
- Test: `Android/lift/app/src/androidTest/.../TodayPageTest.kt`

**Interfaces:**
- Produces: `@Serializable data object AssessmentKey : NavKey`. Its page reads `TodayScreen.assessment` through its own `TodayViewModel` and shows iOS's `AssessmentPage` with `AssessmentCard(titled: false)`, but not the two "on the Plan tab" lines (P127).
- The header: the date eyebrow and "Today", with a round plus button (`today.add`, P120's round look). It opens a `DropdownMenu` with iOS's six items, words only, a divider after the check-in, and iOS's tags: `today.logActivity`, `today.checkIn`, `today.addVacation`, `today.addCrunch`, `today.addInjury`, `today.addIllness`.
- Banners: one `inkCard` per life mode in force (`today.lifeMode`), its title and detail from `TodayText`; a tap opens its editor. The reentry line (`today.reentry`).
- The scores card (`today.scores`): "Your scores", two columns of cells, one at 1.5× font and above (as the hero's `STACKED_FONT_SCALE`). Each cell (`today.score<Stat>`) is the label, the trend word in its colour, the numeral at 30 sp or "–" in `Ink.text3`, and a thin ruler at score/100. No tap and no "All progress" until M2e (P127).
- The rows card (rows between hairlines; not shown when it has none), in iOS's order:
  - the assessment row (`today.assessment` → `AssessmentKey`);
  - up to three next steps (`today.action<Kind>`): actionable ones have a chevron, deload now calls `deloadNow` and the check-in opens its sheet; the others have neither;
  - the sauna row (`today.recoveryQuestion`, buttons `today.recoverySauna`, `today.recoverySteamRoom`, `today.recoveryNeither`);
  - quests (`today.quest`);
  - declared classes (`today.declared`, Log: `today.logDeclared`, which opens the activity sheet as declared) and today's other logs (`today.logged`), with the green dot.
- The sauna question pops up as a small `ModalBottomSheet` (`today.recoveryPrompt`, buttons `today.recoveryPrompt<Room>` and `today.recoveryPromptNeither`) when `recovery.popUp` is true and no sheet is open, once per visit to Today. Swiped away, it's asked again on the next visit; the row stays meanwhile (P138).
- The week's questions (`today.week`, P130; the week strip becomes `today.weekStrip`):
  - chips are `AnswerChip`s, filled with ink when on and outlined otherwise, 34 dp tall in a 48 dp target, `Role.RadioButton` with `selected`;
  - their tags are `week.effort.<i>.<raw>`, `week.recovered.<raw>` and `week.class.<i>.went|didnt`;
  - "Log something else" (`week.logOther`) opens the activity sheet at `logOtherStartMillis`; Done is `week.done`.

- [ ] **Step 1: Write the failing tests.** `TodayPageTest`, over the real bridge in memory, seeded through `debugSession(seedSampleData = true, …)`:
  - `theSeededTodayShowsItsCards`: `today.scores` holds four cells; `today.assessment`'s text starts "Week " and ends " · what we've learned"; `today.week` is there.
  - `anEffortTapFillsTheChipAndASecondEmptiesIt`: `week.effort.0.hard` becomes selected, then not.
  - `wentLogsTheClassAndItGoes` (with `forgotClass`): `week.class.0.went` → no `week.class.0.went`.
  - `doneTakesTheWeekAway`.
  - `theSaunaQuestionPopsUpAndAnAnswerEndsIt` (with `askRecovery`): `today.recoveryPrompt` shows; `today.recoveryPromptSauna` → neither the prompt nor `today.recoveryQuestion` remain.
  - `theAssessmentRowOpensItsPage`: `today.assessmentPage` shows "What we've learned".
  - `aCrunchInForceIsABanner`: a crunch saved through `model.lifeMode(...)` → `today.lifeMode` reads "Crunch mode until " and the day's "EEE d".
  - `theAddMenuOffersSix`: `today.add` → `today.logActivity`, `today.checkIn`, `today.addVacation`, `today.addCrunch`, `today.addInjury` and `today.addIllness`.
  - `theScoresCardIsNotATap` (P127): `today.scores` has no click action.
  - `atTwiceTheFontNothingIsCut`: the scores card, the rows and the week's questions pass the `isCut` check at font scale 2.0.
  - The `today.week` → `today.weekStrip` rename in the existing tests.
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-connected :lift:app`.
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Shots.** `Scripts/build.sh android-gradle :lift:app:installDebug`. Then `SIZE=phone`:
  - `today-seeded` (`-seedSampleData`) and `today-seeded-rows` (`SCROLL=1`);
  - `today-week` (`-seedSampleData -forgotClass SCROLL=2`);
  - `today-sauna` (`-seedSampleData -askRecovery`);
  - `today-assessment` (`-seedSampleData -todayPage assessment`).

  Take each again at `FONT_SCALE=2.0` and with `NIGHT=yes`. Compare with iOS's (the `run-app` skill: `-seedSampleData`, `-forgotClass`, `-askRecovery`, `-todayPage assessment`): the same order, words and weights, the Ink look, nothing cut.
- [ ] **Step 6: Run the checks.** `android-build`, `android-lint`.
- [ ] **Step 7: Commit.** "Show the rest of Today on Android: the Add menu, banners, scores, next steps, the sauna question, the week's questions and the assessment".

Apple: none.

---

### Task 9: Compose — the life mode sheet

**Files:**
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/lifemodes/LifeModeSheet.kt`
- Modify: `today/TodayPage.kt` (the four menu items and a banner's tap open it; `-lifeMode <kind>` opens a new one once on a fresh launch, P135)
- Test: `Android/lift/app/src/androidTest/.../LifeModeSheetTest.kt`

**Interfaces:**
- Consumes: `TodaySheetsViewModel.lifeMode` and its edits; `PageSheet` (`session/SheetScaffold.kt`, module-internal).
- The sheet is iOS's `LifeModeEditor`: the heading, then the dates (From; "Until it's better" where the kind allows it; Until while not open-ended), then the kind's section, then End and Delete for a stored period, with Save in the foot.
- Dates use Material 3's `DatePickerDialog` with Ink colours. Until's selectable dates start at From. A pick sends the draft with `moved`. The picker's UTC midnight becomes the ISO day, which is picker glue.
- Crunch: "Free per session" as `InkSegmented` over Swift's minutes; equipment as chips (`lifeMode.equipment<Access>`); food as `InkSegmented`; the exempt switch.
- Injury: joint chips (`lifeMode.joint<Joint>`), adding or removing a part in the draft; one side picker per paired joint; severity; the note (`lifeMode.note`, kept as typed while focused); "N exercises set aside" as a line, not a button (`lifeMode.injuryExercises`, P127).
- Illness: the two kinds as `InkSegmented`, with the chosen one's detail under it.
- Tags (Android's own where iOS's controls have none): `lifeMode.from`, `lifeMode.until`, `lifeMode.openEnded`, `lifeMode.minutes<N>`, `lifeMode.food<Id>`, `lifeMode.exempt`, `lifeMode.side<Joint><Side>`, `lifeMode.severity<Id>`, `lifeMode.illness<Id>`. iOS's own: `lifeMode.save`, `lifeMode.cancel`, `lifeMode.endNow`, `lifeMode.delete`.
- Save is disabled unless `canSave`. End is shown only with `canEnd`.

- [ ] **Step 1: Write the failing tests.** `LifeModeSheetTest`, seeded:
  - `aCrunchSavesAndShowsItsBanner`: Add → Crunch mode → `lifeMode.minutes30` → Save → `today.lifeMode`'s detail starts "30-minute minimum-dose sessions".
  - `anInjuryCantSaveWithoutAJoint`: Save disabled; `lifeMode.jointKnee` → enabled, and `lifeMode.sideKneeLeft` shows.
  - `itsBetterEndsTheInjury`: an injury saved today → its banner → `lifeMode.endNow` reads "It's better: ramp back in" → the banner goes.
  - `aVacationAheadCanOnlyBeDeleted`: a new vacation saved, then opened again through `model` → no `lifeMode.endNow`, and `lifeMode.delete`.
  - `editsSurviveARecreate` (P41): crunch at 45 minutes, recreate → still 45.
  - `atTwiceTheFontNothingIsCut`: the injury form.
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Shots.** `SIZE=phone`, `-seedSampleData -lifeMode vacation|crunch|injury|illness`; crunch and injury again at `FONT_SCALE=2.0` and `NIGHT=yes`; the From picker open, by hand (`adb exec-out screencap`). Compare with iOS's `-seedSampleData -tab plan -lifeMode <kind>`.
- [ ] **Step 6: Run the checks.** `android-build`, `android-lint`.
- [ ] **Step 7: Commit.** "Set a vacation, crunch mode, injury or illness from Today on Android".

Apple: none.

---

### Task 10: Compose — log an activity, and the check-in

**Files:**
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/activities/ActivityLogSheet.kt`, `checkin/CheckInSheet.kt`
- Modify: `today/TodayPage.kt` (the menu's two items, a declared class's Log, the week's "Log something else", the check-in next step; `-sheet logActivity|checkIn` opens one once on a fresh launch)
- Test: `Android/lift/app/src/androidTest/.../{ActivityLogSheetTest,CheckInSheetTest}.kt`

**Interfaces:**
- The activity sheet is iOS's `ActivityLogSheet`:
  - the heading with the credit line;
  - the activity in a `DropdownMenu` (`logActivity.activity`);
  - When (`logActivity.when`): a Material date picker up to today, then a time picker; the picked date and time in the device's zone become the start, and Swift caps it at now;
  - minutes as an `InkStepper` within Swift's bounds (`logActivity.minutes.up|down`);
  - Effort: the numeral, "of 10" and the word, over a `Slider` from 1 to 10 (`logActivity.effort`);
  - for a martial art: the class type (`logActivity.classType`), rounds (`logActivity.rounds.up|down`), and "Gassed after" when there are rounds (`logActivity.gassed`);
  - the note (`logActivity.note`);
  - Cancel and Save (`logActivity.cancel`, `logActivity.save`).
- The check-in is iOS's `CheckInView` without its Tape section (P127):
  - each test with its instructions;
  - a quality test as `InkSegmented` over "—" and the four labels (`checkIn.<test>.quality<N>`, `-1` for "—");
  - a held or distance test as an `InkTextField` with its unit (`checkIn.<test>.value`), refused text shown as onboarding shows it;
  - "It hurt" (`checkIn.<test>.hurt`), with the warning when `needsResult`;
  - the benchmark picker (`checkIn.benchmark`); the time as two `InkStepper`s (`checkIn.minutes`, `checkIn.seconds`) or the value field (`checkIn.benchmarkValue`); Record it (`checkIn.record`);
  - Cancel and Save (`checkIn.cancel`, `checkIn.save`).

- [ ] **Step 1: Write the failing tests.**
  - `ActivityLogSheetTest`, seeded:
    - `aRunLoggedFromTheMenuShowsOnToday`: Add → Log a class or activity → Running → Save → `today.logged` reads "Running" and "60 min · effort 6".
    - `theWordFollowsTheSlider`: effort 9 → "All out".
    - `gassedAfterNeedsRounds`: BJJ with 0 rounds → no `logActivity.gassed`; 3 rounds → it offers Never and Rounds 1–3.
    - `aDoubleSaveLogsOnce`: two taps on Save → one "Running" row.
    - `editsSurviveARecreate`.
  - `CheckInSheetTest`, seeded:
    - `aCommaDistanceUnderNorwegianSaves`: under `-locale nb-NO`, `checkIn.kneeToWall.value` "12,5" → Save enabled → the sheet closes with no problem.
    - `painNeedsAResult`: `checkIn.hip9090.hurt` → the quality warning shows and Save is disabled; `checkIn.hip9090.quality1` → enabled.
    - `aRecordedTimeSaves`: the row, 7 min 32 s, Record it → Save enabled → closes.
    - `editsSurviveARecreate`: a typed value is still there.
    - `atTwiceTheFontNothingIsCut`.
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Shots.** `SIZE=phone`: `-seedSampleData -sheet logActivity` and `-sheet checkIn` (with `SCROLL=1` and `2`), each again at `FONT_SCALE=2.0` and `NIGHT=yes`. Compare with iOS's `-seedSampleData -sheet logActivity|checkIn`.
- [ ] **Step 6: Run the checks.** `android-build`, `android-lint`.
- [ ] **Step 7: Commit.** "Log an activity and take the check-in tests from Today on Android".

Apple: none.

---

### Task 11: The M2c gate

The final whole-branch review is the executor's, before this task (P116). This task is the docs, every check, and the look.

**Files:**
- Modify: `agent-docs/decisions.md`:
  - an entry, "Android M2c: the rest of Today", with Rulings P125–P138 below, each with what was decided, why, and what it costs if wrong;
  - P124: `-locale` is Android's own debug argument (iOS's UI tests set no locale by argument, and Apple's `-AppleLocale` has no Android equivalent before API 33's per-app locales). Onboarding reads `Locale.getDefault()` and `LocalResources`, which `-locale` doesn't reach: it sets only `LocalConfiguration`.
- Modify: `agent-docs/verification.md`:
  - what ran, what was looked at and with which shots, and what wasn't run;
  - the by-hand checks below;
  - the owner's items: P137's negative sit-and-reach; the stair-machine name (carried); a real phone; Play Console; one TalkBack pass (Today's rows and the sheets now among it).
- Modify `docs/lift.md`:
  - Android's launch arguments for Today: `-seedSampleData` (without steps or score days), `-forgotClass`, `-askRecovery`, `-sheet logActivity|checkIn`, `-todayPage assessment`, and `-lifeMode <kind>` (over Today until M2d);
  - what Android's Today leaves out for now (P127), and where each comes.
- Modify `docs/android.md`:
  - Today's tags: `today.weekStrip`, and the Android-only ones from Tasks 8–10;
  - the minute clock (P128) and the zone (P129), in place of "comes with M2c" and "carried to M2c";
  - life modes before M2g (P132);
  - the sheets' propose-and-normalize (P133).
- Modify `docs/package-tests.md`: LiftEngine's `TodayRowsTests`, `LifeModeEditingTests`, `ActivityDraftTests`, `CheckInDraftTests` and the additions to `WeekAnswersTests`, `GymTests` and `LoadReadingTests`; LiftCore's `TodayAnswersTests` and `TodaySheetsTests`.
- Modify `docs/architecture.md`: LiftEngine's new jobs (Today's rows, the life-mode editor's rules, the activity and check-in drafts).
- No CHANGELOG line: nothing someone using the Apple apps would notice changed (P136's corner case aside, which no one can reach without first picking a later round).

- [ ] **Step 1: Swift.**
  - `Scripts/build.sh lint` → clean.
  - `STRICT=1 Scripts/build.sh test` → every package passes.
  - `STRICT=1 Scripts/build.sh android-bridge-test` → pass.
- [ ] **Step 2: Android.**
  - `Scripts/build.sh android-build` and `android-lint` → BUILD SUCCESSFUL; `checkAllowedGroups` clean.
  - `Scripts/build.sh android-packages` → builds.
  - `Scripts/build.sh android-test` → every package under both zones, the new LiftEngine suites among them.
  - `Scripts/build.sh android-connected` → pass, with a count above zero for `:swift` and `:lift:app`. Record both.
- [ ] **Step 3: Apple.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED. SystemCore doesn't change in this part; if a task changed it after all, `unit macro` too.
  - `Scripts/build.sh ios`, `watch`, `macro`, `macro-watch`, `mac lift`, `mac macro`, `vision lift` and `vision macro` → BUILD SUCCEEDED, no warnings.
- [ ] **Step 4: Look at it on the emulator.** `SHOT_DIR=.superpowers/sdd/2026-12-11-android-apps/m2c-shots`.
  - Retake Tasks 8–10's shots on the phone, then the seeded Today and the activity sheet with `SIZE=foldable` and `SIZE=tablet` (the column centred, P80).
  - Read each: nothing cut at 200%, the insets right, the Ink look, no dynamic colour.
  - Then by hand, with `adb` pinned to this checkout's serial (P119):
    - **Midnight.** The Play image has no `adb root` (docs/android.md), so set the clock in the emulator's own Settings (System → Date & time, automatic off) to 23:59, go back to Today, and watch the date and week strip move within a minute of midnight without touching the phone. Put the clock back to automatic after.
    - **A zone change.** With the app open behind Settings, change the zone (Date & time → Time zone, automatic off) from Oslo to Pacific/Kiritimati. Back on Today, its date is Kiritimati's. Put it back after.
    - **A life mode round trip.** Add → Crunch mode → Save. The banner shows; screencap it. Tap it, End it now: the banner goes.
    - **The week's questions.** On `-seedSampleData -forgotClass`, tap an effort, take it back, Went, then Done.
    - **Deload now.** If the seed offers it, tap it; the hero says Deload. If it doesn't, record that it wasn't reached.
- [ ] **Step 5: Look at iOS** (the `run-app` skill). Check these read and behave as on `main`:
  - Today (`-seedSampleData`, then with `-forgotClass` and with `-askRecovery`);
  - the assessment page (`-todayPage assessment`);
  - the activity sheet and the check-in (`-sheet logActivity|checkIn`), saving each;
  - a life mode from Plan (`-tab plan -lifeMode crunch`), saved, then ended.

  Take shots into the same folder.
- [ ] **Step 6: Commit the docs**, with explicit paths. Message: "Record M2c's rulings and checks".
- [ ] **Step 7: Push and watch CI.**
  - `git push origin claude/android-apps`.
  - `gh run watch <id> --exit-status` for ci.yml and android.yml on the head.
  - Then `gh workflow run android.yml --ref claude/android-apps` and watch both emulator legs, API 36 and API 31, green, with the device-test counts above zero in each leg's log.
- [ ] **Step 8: Report.**
  - The head commit, the green run ids, the device-test counts.
  - What wasn't run, and why.
  - The rulings, and the owner's items.
  - Whether M2c lands on `main` with M2d (M2.11's pairing), since an assessment finished on Android has no way to plan the first block until M2d.

---

## Rulings

Decisions made without the owner. Task 11 copies them into `agent-docs/decisions.md`.

- Ruling P125: the basis-none rule lands as `LoadBasis.showsLoad` and `LoadReading.shown(kg:unit:basis:)` in LiftEngine. LiftCore's three load sites call `shown`, and iOS's phone set faces (`SetLogger`, `ScoreboardSet`, `FloorScreen`) gate on `showsLoad`. — The M1a carry's "scoreboard" is the session's set face, not Today's scores card, and M2c is where the notes put it. — Cost if wrong: a few call sites; the Watch's own gates stay as they are.
- Ruling P126: `replanTarget`'s rule, `nextBlockOffered` and `heatOffer(minutes:)` move into LiftEngine in M2c, as the notes say, and iOS calls them. Android shows them with M2d: the replan row opens Replan, and the other two are Plan's and Program's. — The moves are a few lines each, and doing them now keeps M2d to screens. Nothing on Android can put a block out of step before M2f's settings and M2g's Macro plan, so leaving the row out costs nothing yet. — Cost if wrong: none seen.
- Ruling P127: Android's Today leaves out what it can't do yet, never showing a dead control:
  - the settings button (M2f), and the sauna prompt's "Settings → Gym changes it later." (M2f);
  - steps (M3's Health Connect);
  - the measure step's tap and the check-in's Tape section (M2e's Body);
  - the scores card's tap and "All progress" (M2e's Progress);
  - the injury's exercise list (M2d), with its count shown as a line and the footer's "Add any back" sentence left out;
  - the replan row (M2d);
  - the assessment page's two "on the Plan tab" lines (M2d).

  — Each needs a screen a later part brings. — Cost if wrong: someone on Android meets fewer rows than on iOS until those parts land.
- Ruling P128: Today's day moves with a minute clock while the activity is resumed: on each whole minute the model reads the status, and Swift says what today is. Kotlin does no date arithmetic. — Swift decides "today"; a clock set by hand or a DST change needs no extra receiver; it's iOS's `EveryMinute` cadence. — Cost if wrong: one status call a minute in front (about 1 ms), and Today can be up to a minute late past midnight.
- Ruling P129: `DeviceZone.zone` is null until Swift's first answer, which `start` queues on SwiftThread, and `LiftAppModel` waits for it before any call. — A zone Foundation doesn't know then reads as Foundation's own, never `unknownTimeZone` (P53's carry). — Cost if wrong: the first status waits one SwiftThread hop, which the library load needed anyway.
- Ruling P130: the week's questions take iOS's `today.week`, and Android's week strip becomes `today.weekStrip` (Android's own; iOS's strip has none). — Tags are iOS's identifiers. — Cost if wrong: a rename.
- Ruling P131: Android's scores come from Lift's own summary alone (`StatsBoard.lines(lift:macro: nil, histories: [])`) until M2e records score days and M2g reads Stadig Macro's summary. The card shows trend words ("rising"), not "+2", and Discipline is training's alone. — No histories and no Macro file exist on Android yet. — Cost if wrong: the card says less than iOS's until M2e and M2g.
- Ruling P132: life modes set on Android are saved in Lift's store (made by Stadig Lift) and apply to Lift's analysis at once. They reach Stadig Macro with M2g's shared container, through Swift's merge and write-back. Until then Android reads only its own. — The shared container is M2g's. — Cost if wrong: none on one device today, since there's no Android Macro yet.
- Ruling P133: the sheets work as onboarding does (Kotlin proposes, Swift normalizes). Each sheet's draft lives in `TodaySheetsViewModel` and `SavedStateHandle`; Kotlin sends it with what moved; Swift answers the normalized draft and what the sheet shows, and Save sends it. An injury's overrides never cross: Swift saves an edit over the stored period. Drafts carry the ids they save under, so a second Save writes the same rows. — One place for each rule, with no edit vocabulary (M2 notes, section 4), and P31. — Cost if wrong: a round trip per change, about 2 ms.
- Ruling P134: Today's writes go through one `todayAnswerJSON`. Each tap is evaluated in Swift against what's stored, for the week the screen named; one that no longer applies saves nothing. — Two quick taps behave as iOS's do, and a tap after midnight lands in the week the person saw. Went checks `isLogged`, the sauna checks that it's still asked, and deload now checks that it's still offered, so a repeat never doubles a row (P31). — Cost if wrong: none found.
- Ruling P135: Android's `-seedSampleData` is LiftCore's own copy of iOS's `seedIfEmpty`, the same lifter without Health's steps and without score days. DEBUG seeding is the app layer's (CLAUDE.md), and P73 still moves the seed into `SampleLifter` with M2e. `-forgotClass`, `-askRecovery`, `-sheet logActivity|checkIn` and `-todayPage assessment` keep iOS's names. `-lifeMode <kind>` opens the editor over Today until M2d brings Plan, where iOS opens it. — Today's rows need a lifter three weeks in, and shots need these states. — Cost if wrong: the two seeds can drift until M2e; shots compare unlike data if they do.
- Ruling P136: `ActivityDraft.normalized` drops "gassed after" past the rounds and caps the start at now; iOS's sheet uses it. — A class "gassed after round 5" of 3 is a slip of the picker, not data, and Android's stepper can produce it. — Cost if wrong: none found; iOS saved it as typed before.
- Ruling P137: the check-in keeps iOS's rule that a value below 0 isn't saved, byte for byte, though sit-and-reach is negative when short of the toes (its own instructions say so). — A move doesn't change behaviour; the fix is the owner's call. The fix is one line: drop the guard, which was for the quality picker's "—" and never sees it. — Cost if wrong: a negative sit-and-reach is dropped on both platforms until the owner rules.
- Ruling P138: the sauna question pops up as a small bottom sheet over Today, not a dialog, once per visit while it's asked. Swiped away, the row stays and it's asked on the next visit. — The spec prefers bottom sheets to dialogs. iOS's alert forces an answer, which Android's manners don't. — Cost if wrong: someone who swipes it away answers from the row instead.

## Carried items

| Carried item | From | Task |
|---|---|---|
| The zone normalized through Swift before the first call | M2a final review (P53) | 1 (P129) |
| Today's clock at midnight | M2.8 | 1 (P128) |
| `inFront` made required (`RestAlarmDeviceTest` took the default) | M2b Task 12 | 1 |
| The basis-none rule into LiftEngine with the scoreboard | M1a review | 2 (P125) |
| `todayJSON`'s "Nothing is saved" against the one-time `weekAligned` write (the first read after it moves the revision once) | M2b (P123) | 4 |
| Start answered with `live == null` does nothing | M2b Task 7 minor | 7 |
| The status-to-(revision, day) mapping in both ViewModels | M2b Task 7 minor | 7 |
| `MainScreen`'s `arguments` defaults to `NONE` | M2b Task 11 minor | 8 |
| `TodayPage.kt:88`'s long KDoc line | M2b Task 11 minor | 8 |
| `-locale` recorded as Android's own; its reach (not onboarding's `Locale.getDefault()` or `LocalResources`) | M2b (P124) | 11 |
| `seedIfEmpty` into `SampleLifter` | M2b (P73) | Stays M2e; Android's own copy meanwhile (P135) |
| `replanFound`'s rule, `nextBlockOffered`, `heatOffer` | M2 notes, section 2 | 2 (moved); shown with M2d (P126) |
