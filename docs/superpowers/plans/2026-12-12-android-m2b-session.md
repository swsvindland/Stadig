# Stadig on Android, M2b: the session — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On an Android phone, a person starts today's session from Today (or a shorter one), logs every set with the same Swift rules the iOS app uses, rests to a countdown that tells them when it's up, finishes, and reads what the session taught. If the app dies mid-set, the session is still there.

**Architecture:**
- **The session's rules move into LiftEngine first.** Today they live in iOS's app model and views:
  - the live-session file and its restore rule;
  - finishing, with its empty-session discard rule;
  - the set in front of you (the draft, its styled parts, the starting load, last time, the logger's header);
  - the next set and the set just logged; the mobility question;
  - typed entry; the sauna's rules;
  - the set lines;
  - the session page's facts;
  - the summary's facts;
  - the sample lifter.

  iOS calls them and behaves exactly as before.
- **LiftCore's `LiftApp` holds the session.** That is the one handle from M2.1. It keeps the session, its draft and the live file, and answers every request with the whole session screen. Kotlin holds no numbers. A ± or a typed value is a bridge call, about 2 ms.
- **The rest alarm follows the screen.** After each answer, Kotlin's `LiftAppModel` sets AlarmManager's alarm for the rest's end or cancels it. A receiver posts "Rest's up" when the app isn't in front.
- **Navigation 3 grows two keys.** `SessionKey` and `SummaryKey` sit over Today. Back from the session minimizes it, and Today then offers Resume.

**Tech Stack:** Swift 6.4.3 (Xcode's toolchain; the Swift SDK for Android), swift-java 0.7.0 (JNI), Kotlin 2.5.0, kotlinx.serialization 1.13.0, Compose BOM 2026.09.00, Navigation 3 1.2.2, lifecycle 2.10.0, Swift Testing, JUnit 4.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. These sections bind this part:
- "The app model in Kotlin", "Threading" and "The bridge";
- "Data on one device";
- "Screens" (the Ink look, edge-to-edge, predictive back, bottom sheets, snackbars, 200% font, test tags);
- "Text";
- "Notifications" (the rest-end notification only: the ongoing one and Live Updates are M3's).

Also read:
- the master plan, `docs/superpowers/plans/2026-12-11-android-apps.md` (M2);
- `.superpowers/sdd/2026-12-11-android-apps/m2-planning-notes.md` (the M2b row, section 2's M2b moves, section 8 on tests);
- M2a's plan, `docs/superpowers/plans/2026-12-12-android-m2a-app-model-first-run.md`, for the patterns this part extends: `LiftApp`, the contract files, `LiftAppModel`, the screen ViewModels and `android-shot`;
- `docs/android.md` (the bridge, the contract, threads);
- `docs/lift.md` (the live session, mobility, the sauna, rest-pause and drop sets).

**M2 is seven parts; this is the second.** M2a is on `claude/android-apps` at ae03afa9. M2c (the rest of Today) comes next.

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
- Kotlin never decodes a record payload and never calculates anything. It holds screens, ViewModels and platform glue. The live file is a record payload: Kotlin never reads it.
- ViewModels hold bridged state as `StateFlow`. Every Swift call runs on `SwiftThread`, off the main thread.
- Errors become a small set of typed results the screens can show (`BridgeProblem`), never a crash.
- The Ink look from `:design`, never dynamic colour; edge-to-edge; predictive back; bottom sheets and snackbars, not dialogs, where Android has them; readable at 200% font.
- Each move out of an iOS app is a refactor with no change in behaviour. A function that moves keeps its body, and iOS calls the package's version.

From M2 and M2a's rulings, which bind this part:
- **M2.1** One process-wide `LiftApp` handle. Screens pull their JSON when the revision or the day moves.
- **M2.3** Swift decides what is said. These cross as strings: package labels (`SetRating.label`, `SetStyle.label`, `SessionBlockKind.singular`, `Joint.label`, `StrengthStandards.level`), engine sentences (`mobilityPromptText`, `SessionLessons` titles and details, `SwapReason.line`, `SetStyles.summary`, `ConditioningPlan.summary`, adjustment messages) and exercise names. View copy goes in `strings.xml`. Sentences assembled from facts are built in `:lift:shared` text objects, and their JVM tests pin iOS's English.
- **Contract DTOs have no default values.** An optional is nullable, and a missing key decodes as null. Every DTO has a golden file in `Android/bridge/Contract/`. Both `ContractTests` read it.
- **Launch arguments** are read only when `BuildConfig.DEBUG`, from the `args` extra, with iOS's names.
- **P26.** `LiftApplication` holds one model per store, and a recreate keeps the model it has.
- **P31/P44/P46.** A write a person can repeat (a double tap, a retry) never doubles a row.
- **P39.** `LiftApp` builds `LiftState` from the call's `today` and `now`.
- **P41.** Recreate tests launch `MainActivity` through `ActivityScenario` with launch arguments and `createEmptyComposeRule()`.
- **P42/F18.** Swift sends nil for a fact with nothing to show, and Kotlin repeats no test of it.
- **P45/P47/P50.** A typed number is read whole. That means any script's decimal digits and at most one '.', ',' or U+066B, the same on every platform and in every locale. A trailing mark is allowed ("80," is 80).
- **P49.** No icon library. The few marks this part needs are vector drawables in the repo.
- **P52.** Dates and day names use `textLocale()`: the app's text language with the device's region. Numbers keep the device's locale.
- **P53.** Normalizing the zone is M2c's, with the midnight clock.
- **P55.** A test that the app left the screen checks for a lifecycle state below STARTED, not DESTROYED.

From CLAUDE.md:
- Swift 6 strict concurrency, with zero warnings. `Scripts/build.sh lint` clean. Lint `warningsAsErrors` and ktlint clean.
- Swift Testing, and deterministic tests (fixed dates, fixed zones, seeded randomness).
- No `*.xcodeproj` edits by hand.
- A change to an app's screens builds for every platform it runs on (`ios`, `watch`, `mac lift`, `vision lift`) and gets looked at in the running app (the `run-app` skill).
- No force unwraps or `try!` on data. Errors that matter are logged (iOS's `appLog`) or shown, never swallowed.
- Commits go through this worktree's own index, with explicit paths only. End every commit message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Rulings this part proposes

This part's rulings run from P57 to P83. Task 12 writes them into `agent-docs/decisions.md`. The full list, with why and what each costs if wrong, is under "Rulings" at the end. Each task's steps already follow them.

P56 is the run controller's, not this part's: a device-test run that ran nothing fails. Task 1's Part A carries it out.

## Review Focus

1. **Process death mid-set.** The app dies with a set half-changed and two sets logged. Reopened, the session is at the same set, with the same set id and both logged sets. The draft starts again from the prescription. With saved state, the back stack reopens the session page; on a cold start, Today says Resume. Tests:
   - Task 5: `aNewHandleRestoresTheSessionAtTheSameSet` and `aFailedWriteLeavesTheSessionAsItWas`;
   - Task 7: `LiftAppDeviceTest.aSessionSurvivesANewHandle`;
   - Task 12: by hand, with `am kill` on the backgrounded app.
2. **The rest notification firing after the session is finished.** Finish and discard cancel the alarm before Swift's call, and set it again only if the call fails. A stale alarm (another session, another end, or one cancelled) posts nothing. Tests:
   - Task 7: `finishCancelsTheAlarmBeforeSwift`, `aFailedFinishSetsTheAlarmAgain` and `discardCancelsTheAlarm`;
   - Task 11: `RestAlarmReceiverTest.aStaleAlarmPostsNothing` and `RestAlarmDeviceTest.nothingIsPostedAfterTheSessionEnds`.
3. **Rotation or a fold mid-rest.** The rest panel stays, and its countdown runs on from Swift's `endsAtMillis`, not from zero. An open correction keeps its numbers because Swift holds them. The Undo for the set just logged is still there. Tests:
   - Task 9: `DockTest.aRecreateMidRestKeepsTheRest` and `aFoldMidRestKeepsTheRest` (a real configuration change through `wm size`);
   - Task 10: `SessionSheetsTest.anOpenCorrectionSurvivesARecreate`.
4. **A set typed in another locale.** "82,5" on a Norwegian keyboard, "82.5", Arabic-Indic digits with U+066B, and pounds all read as the same load. A slip ("82,5,0", "1e2", 10,000 kg) is refused and leaves the draft as it was. Tests:
   - Task 5: `aTypedLoadReadsTheSameInEveryLocale` and `aRefusedLoadKeepsTheDraft`;
   - Task 2: `SessionEntryTests` (the range and rounding);
   - Task 9: `DockTest.aCommaLoadUnderNorwegianLogsThatLoad`.
5. **Resume after a day change.** A session started at 23:00 and reopened at 00:30 resumes, still within six hours of its last change. Today shows it in progress, not the new day's plan. Finished, its record stays on the start's day in the zone passed, whatever the device's zone. Tests:
   - Task 5: `aSessionPastMidnightResumesOnItsOwnDay`;
   - Task 6: `todayAfterMidnightShowsTheSessionInProgress`;
   - Task 1: `theDayIsTheStartsInTheZoneGiven`;
   - Task 7: `LiftAppDeviceTest.aSessionFinishedInTokyoStaysOnItsDayOnALosAngelesPhone`.

## Files this part touches

| Area | Files |
|---|---|
| LiftEngine | new `Sources/LiftEngine/{LiveSessionFile,SessionEnding,SessionDraft,DockFacts,HeatEntry,SetLine,SessionPageFacts,SummaryFacts,SampleLifter}.swift`; `LiveSession.swift` (`activeRest(now:)`), `SessionLength.swift` (`shortOnTime`); tests for each |
| Lift iOS app | `App/AppModel.swift`, `App/SampleData.swift`, `App/LiftTrackApp.swift`, `Session/{SetDraft,SetLogger,SessionScreen,SessionFocus,SessionSummaryView,MobilityPrompt}.swift`, `Today/TodayView.swift`, `Components/Format.swift`; `Watch/Views/WatchFormat.swift` (`setPosition`'s line) |
| Bridge | new `Sources/LiftCore/{LiftApp+Session,SessionContract,LiveSessionScreen,SummaryScreen,SwapScreen,TypedNumber,HeatDraft,LiftApp+Debug}.swift`; `LiftApp.swift`, `AppContract.swift`, `TodayScreen.swift`, `Onboarding+Answers.swift`; tests `{LiveSessionTests,LiveSessionToolsTests,SummaryScreenTests}.swift`, `ContractTests.swift`; `Contract/*.json` (new and updated); delete `{LiftStore,HistoryScreen,SampleSession+Store}.swift`, `LiftStoreTests.swift`, `Contract/history-screen.json` |
| `:design` | `Strings.kt` (remembered), `Ruler.kt` (ThinRuler tests), `Components.kt` (`InkStepper`), new `res/drawable/{ic_chevron_down,ic_more}.xml` |
| `:lift:shared` | new `SessionContract.kt`, `SummaryContract.kt`, `LiveSessionViewModel.kt`, `SummaryViewModel.kt`, `LiveText.kt`, `SummaryText.kt`, `RestAlarm.kt`, `Rating.kt`; `LiftAppBridge.kt`, `LiftAppModel.kt`, `AppContract.kt`, `TodayContract.kt`, `TodayViewModel.kt`, `TodayText.kt`, `LoadText.kt`, `SampleSessionViewModel.kt`; delete `StoreBridge.kt`, `HistoryScreen.kt`; tests |
| `:lift:app` | `MainActivity.kt`, `LiftApplication.kt`, `LaunchArguments.kt`, `RootScreen.kt`, `MainScreen.kt`, `today/TodayPage.kt`, new `session/*.kt`, `rest/*.kt`; `AndroidManifest.xml`, `res/values/strings.xml`, new `res/drawable/ic_stat_rest.xml`; delete `SampleSessionScreen.kt`; device tests |
| Scripts | `Scripts/android.sh`: `android_connected_counts`, `android_connected`'s check (Task 1), and `android_shot`'s `SIZE` (Task 8) |
| Docs | `docs/lift.md`, `docs/android.md`, `docs/package-tests.md`, `docs/architecture.md`, `docs/ci-cd.md`, `agent-docs/decisions.md`, `agent-docs/verification.md`, `CLAUDE.md` and `CONTRIBUTING.md` (`SIZE`, the device-test check) |

---

### Task 1: A device-test run that ran nothing fails; LiftEngine's live-session file and finishing, which iOS uses

Two parts, two commits. Part A comes first because every device test this part adds (Tasks 7–11), and four of the five Review Focus items, rely on a green device run meaning that tests ran.

#### Part A: a device-test run that ran nothing fails (Ruling P56, the run controller's)

**The problem.** In CI, `:swift`'s `connectedDebugAndroidTest` passed after reporting 0 tests. Its test APK never installed, because the emulator's package service broke, and Gradle counted that as a pass. So a device-test run can go green having run nothing.

**Files:**
- Modify: `Scripts/android.sh`:
  - a new function, `android_connected_counts`, added to the header's list of functions and to the dispatch's;
  - `android_connected` clears each module's old results before Gradle runs, and calls `android_connected_counts` after Gradle passes.
- No test harness exists for the scripts (`buildLogicTest` covers Gradle's build-logic, not the shell), so Step A3 is a probe by hand.
- CI needs no change. Its step "The app's device tests on the emulator" runs `Scripts/build.sh android-connected`, which now does the check.

**Interfaces:**
- Produces (`Scripts/android.sh`, zsh):
  ```zsh
  # The device tests each module's last connected run ran, from its results XML: every TEST-*.xml at any depth under
  # Android/<module path>/build/outputs/androidTest-results/connected/ (AGP nests them by variant and device), summing
  # each <testsuite>'s tests minus its skipped. Prints ":swift: 12 device tests" for each module. Returns 1 when a
  # module has no results file or ran none, naming the module and saying its test APK may not have installed:
  # Gradle passes such a run with 0 tests, so a green Gradle run alone proves nothing.
  android_connected_counts() { … }   # arguments: module paths, as android_connected takes them
  ```
- `android_connected` works in three steps:
  1. It runs `rm -rf` on each module's `build/outputs/androidTest-results/connected`, so an earlier run's file can't stand in for this run.
  2. It runs Gradle, as it does today.
  3. Only when Gradle passed, it runs `android_connected_counts` on the same modules.

  It returns Gradle's failure, or else the counts' result.
- A module path maps to its folder by turning `:` into `/` under `Android/` (`:lift:app` is `Android/lift/app`). This works because `settings.gradle.kts` includes every module with no `projectDir`.

- [ ] **Step A1: Read the layout of the results.** On the current head, run `Scripts/build.sh android-connected :swift`. Then `find Android/swift/build/outputs/androidTest-results/connected -name 'TEST-*.xml'` lists the file AGP 9.5.3 wrote, and `grep -o '<testsuite[^>]*>'` on that file shows its `tests=` and `skipped=`. Write the function to that layout.
- [ ] **Step A2: Implement it**, as the Interfaces above say.
- [ ] **Step A3: Probe it by hand**, with this checkout's phone emulator booted.
  1. **A real run.** `Scripts/build.sh android-connected :swift :lift:app` gives BUILD SUCCESSFUL, then ":swift: N device tests" and ":lift:app: M device tests", and exits 0. N and M must match the counts in each module's `build/reports/androidTests/connected/` report.
  2. **No results.** `rm -rf Android/swift/build/outputs/androidTest-results/connected; zsh Scripts/android.sh android_connected_counts :swift; echo $?` prints the line saying `:swift` left no results, then 1.
  3. **Zero tests.** Make that folder again, and write a `TEST-probe.xml` in it holding `<testsuite name="probe" tests="0" failures="0" errors="0" skipped="0"/>`. The counts say `:swift` ran no device tests, and exit 1. With `tests="3" skipped="3"` instead, the result is the same.
  4. **Gradle's own zero, the CI case.** First, `grep -rn LargeTest Android/swift/src/androidTest` must find nothing. Then run `ANDROID_SERIAL=$(zsh Scripts/android.sh android_serial phone) Scripts/build.sh android-gradle :swift:connectedDebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.annotation=androidx.test.filters.LargeTest`. It gives BUILD SUCCESSFUL with 0 tests run. After it, `zsh Scripts/android.sh android_connected_counts :swift` fails with 1.
  5. **Back to normal.** Run case 1 again: it passes.
- [ ] **Step A4: Check that zsh parses the script.** `zsh -n Scripts/android.sh` prints nothing.
- [ ] **Step A5: Commit.** "Fail a device-test run that ran no tests, as one whose test APK never installed does".
- [ ] **Step A6: Prove it in CI.**
  - Run `git push origin claude/android-apps`. `Scripts/android.sh` changed, so the `changes` job runs both emulator legs.
  - Take the run ids with `gh run list --branch claude/android-apps --limit 3`.
  - In each emulator leg's log, the device-test step must end with ":swift: N device tests" and ":lift:app: M device tests", both above zero.
  - Don't wait on it: go on with Part B, and look at the run before Task 5 starts. If a leg fails at the check, fix the cause before any device test is added.

#### Part B: LiftEngine's live-session file and finishing; iOS uses them

A move with no change in behaviour. LiftEngine now decides:
- how the session in progress is written and read back;
- what a session left too long becomes;
- what finishing keeps.

The baseline the summary measures a session against moves too.

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/LiveSessionFile.swift`, `SessionEnding.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/{LiveSessionFileTests,SessionEndingTests}.swift`
- Modify: `Apps/LiftTrack/iOS/App/AppModel.swift`:
  - `finish(feedback:)`, `lessons(for:session:)`, `persistLive()` and `restoreLive()` call the package;
  - `liveRestoreWindow` goes;
  - `persistLive` keeps its heart-rate throttle.
- Modify: `Apps/LiftTrack/iOS/Session/SessionSummaryView.swift`: `SummaryBaseline` moves out whole.

**Interfaces:**
- Produces (LiftEngine, public):
  ```swift
  public enum LiveSessionFile {
      public static let name = "live-session.json"
      public static let unreadableName = "live-session.unreadable.json"
      /// How long a session left open stays open, counted from the last thing done in it.
      public static let restoreWindow: TimeInterval = 6 * 3600
      public enum Found: Equatable, Sendable {
          case nothing                                   // no file
          case open(LiveSession)                         // now - updatedAt < restoreWindow: carry on
          case left(LiveSession)                         // past it: keep what was logged (SessionEnding.closing)
          case unreadable(reason: String, setAside: Bool)  // moved to unreadableName beside it (an older one there removed first)
      }
      /// Reads the session at `url`. A file that doesn't decode is moved aside, never deleted or written over.
      public static func read(_ url: URL, now: Date) -> Found
      /// Writes the session with SystemJSON, atomically, making the folder; nil removes the file. Throws what the file system threw.
      public static func write(_ session: LiveSession?, to url: URL) throws
  }
  public struct SummaryBaseline: Equatable, Sendable {   // moved whole from SessionSummaryView.swift
      public var sessionID: UUID; public var plannedMinutes: Int; public var plannedSets: Int; public var strength: Double?
      public var lessons: [SessionLesson]
      public init(record: SessionRecord, session: LiveSession, strength: Double?)   // lessons = []
  }
  /// A session ended: its record, whether it's kept, and what its summary is measured against.
  public struct SessionEnding: Sendable {
      public var record: SessionRecord
      public var session: LiveSession
      public var baseline: SummaryBaseline
      /// An incomplete session is kept when anything is in it; one with no lifting, conditioning, mobility or heat is
      /// thrown away, not saved.
      public var keeps: Bool { record.hasContent }
      /// Finished at `now`, with how it felt. Its day is its start's in `timeZone`.
      public static func finish(_ session: LiveSession, feedback: SessionFeedback?, now: Date, timeZone: TimeZone, strength: Double?) -> SessionEnding
      /// Left past the window: what was logged, ending at its last change (`updatedAt`), with no feedback.
      public static func closing(_ session: LiveSession, timeZone: TimeZone, strength: Double?) -> SessionEnding
      /// What it taught, once saved and analysed: AppModel.lessons(for:session:)'s body. None when it isn't kept.
      public func lessons(state: LiftState?, analysis: LiftAnalysis?, zones: HeartRateZones, catalog: ExerciseCatalog, unit: WeightUnit) -> [SessionLesson]
  }
  ```
- iOS passes `timeZone: .current` and `now: Date()`, as `record(feedback:)`'s defaults did. Its `appLog` lines for an unreadable file, and for a move aside that failed, read from `.unreadable`.

- [ ] **Step B1: Write the failing tests.** Fixtures: `Fixture.profile()` and an assessment plan from `LiftSnapshot.plan()`. Sessions start at 17:30 on `Fixture.start` (2026-10-19) in `"Europe/Oslo"`. Files go in the temporary folder SystemRecords' file tests use, removed after.
  - `LiveSessionFileTests`:
    - `aSessionWrittenReadsBackOpen`. Write a session with two sets logged, then read at `updatedAt + 2 h`. The result is `.open`, equal to the session as stored (compare SystemJSON bytes, as iOS's test does).
    - `sixHoursOnItIsLeft`. At exactly `updatedAt + 6 h` it's `.left` (iOS's `>=`); at `+ 6 h − 1 s` it's `.open`.
    - `noFileIsNothing`.
    - `anUnreadableFileIsSetAside`. `{"not": "a session"}` gives `.unreadable(_, setAside: true)`. The aside file holds those bytes, and nothing is left at the url.
    - `anOlderAsideIsReplaced`.
    - `writingNilRemovesTheFile`.
    - `aWriteMakesItsFolder`.
  - `SessionEndingTests`:
    - `aSessionWithNothingInItIsNotKept`: `keeps == false`, and `lessons(...)` is empty.
    - `oneSetLoggedIsKept`.
    - `aSessionLeftEndsAtItsLastChange`: `record.end == session.updatedAt`, and `record.feedback == nil`.
    - `theDayIsTheStartsInTheZoneGiven`. A start at 2026-06-09T20:00Z gives day 2026-06-10 with Tokyo, and `timeZoneID == "Asia/Tokyo"`. With Los Angeles it gives 2026-06-09.
    - `theBaselineCountsMobilityOnlyWhenDone`: `plannedMinutes` is `estimatedMinutes` until a mobility set is logged, then plus `mobilityMinutes`.
    - `theBaselineCountsAStyledSetAsTwo`: a plan with a drop set gives `plannedSets` equal to the sum of the work sets' `volumeSets`.
- [ ] **Step B2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh test LiftEngine` → compile errors.
- [ ] **Step B3: Implement them**, moving `persistLive`'s write, `restoreLive`'s read and window, `finish`'s record and `SummaryBaseline` out of the app, each with its body. A `.left` session's record comes from `SessionEnding.closing`.
- [ ] **Step B4: Run them and check that they pass.**
- [ ] **Step B5: Point iOS at them.**
  - `finish(feedback:)` becomes `SessionEnding.finish(...)` → `finishedBaseline = ending.baseline` → `keep(ending.record, savedByWatch:)` → `finishedBaseline?.lessons = ending.lessons(...)`, in today's order. Its Watch messages are unchanged.
  - `restoreLive()` switches on `LiveSessionFile.read`. `.left` goes through `SessionEnding.closing`, `keep` and `finished`, as today.
- [ ] **Step B6: Run the checks.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED. These tests pin the move:
    - `LiveSessionFileTests` (all six);
    - `AppModelTests`: "Finishing a session with nothing logged keeps nothing and shows no summary", "A session with only the sauna in it is kept", "Discarding a session keeps nothing from it" and "Plan, start, log and finish records a session that's there after a relaunch";
    - `WatchAndHealthTests`.
  - `Scripts/build.sh ios`, `watch`, `mac lift` and `vision lift` → BUILD SUCCEEDED, no warnings.
  - `Scripts/build.sh android-packages LiftEngine` → builds.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step B7: Commit.** "Move the session-in-progress file and finishing's rules into LiftEngine".

---

### Task 2: LiftEngine — the dock's rules; iOS uses them

A move with no change in behaviour. These rules all decide what the dock at the bottom of the session shows and logs:
- the set in front of you, with its styled parts;
- where its load starts;
- last time;
- the logger's header;
- the next set and the set just logged;
- the mobility question;
- typed entry;
- the sauna's rules.

iOS's `SetDraft` class becomes a thin observable wrapper around LiftEngine's `SessionDraft` value.

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/SessionDraft.swift` (`SessionDraft`, and `PartsDraft` moved whole from `SetDraft.swift`), `DockFacts.swift`, `HeatEntry.swift`
- Modify: `Packages/LiftEngine/Sources/LiftEngine/LiveSession.swift`: `activeRest(now:)`.
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/{SessionDraftTests,DockFactsTests,SessionEntryTests,HeatEntryTests}.swift`
- Modify iOS:
  - `Session/SetDraft.swift`:
    - `SetDraft` keeps its API (`load`, `reps`, `timerStart`, `styledParts`, `parts`, `partsEdited`, `prepare`, `log`, `logTimed`, `undo`) over one stored `SessionDraft`;
    - `JustLogged` builds its words from `JustLoggedFacts`;
    - `PartsDraft.spoken` stays as an iOS extension, since it's VoiceOver's words.
  - `Session/SetLogger.swift`:
    - the header reads `LoggerHeader`;
    - `LoadControl.typedLoad` and `Stepperish.typedReps` read their text as today, then call `SessionEntry`;
    - `startingLoad` calls `StartingLoad.forSet`;
    - `HeatControls` and `Thermometer` call `HeatEntry` and `SessionEntry.temperature`.
  - `Session/SessionScreen.swift`: `nextSet(after:)` builds `NextSet` from `NextSetFacts`.
  - `Session/SessionFocus.swift`: `lastTime` calls `LastTime.set`.
  - `App/AppModel.swift`: `activeRest`; `mobilityReached` and `mobilityAccepted` become one `MobilityQuestion`.

**Interfaces:**
- Produces (LiftEngine, public). Every body is the iOS code it replaces.
  ```swift
  public struct PartsDraft: Equatable, Sendable { /* moved whole: style, parts, touchedReps/Loads, resized, the three inits,
      asLogged, correcting, worked, edited, isGuess, guesses, canAddBurst, done, set(reps:of:), set(loadKg:of:), addBurst,
      removeLastBurst, burstsAt, follow */ }
  /// The numbers for the set in front of you: the dock's, and a correction's.
  public struct SessionDraft: Sendable {
      public private(set) var setID: UUID?
      public private(set) var loadKg: Double
      public var reps: Int
      public var timerStart: Date?
      public var parts: PartsDraft?                     // iOS's styledParts
      public init()
      /// From the set's prescription and where its load starts; the same set again keeps what was changed.
      public mutating func prepare(_ set: LiveSet, startingLoad: Double, increments: GymIncrements)
      /// A new weight; a styled set's parts follow it (PartsDraft.follow with PartsDraft.worked).
      public mutating func setLoad(_ kg: Double)
      /// What `LiveSession.log` gets: load 0 for an exercise loaded by nothing; the parts filled in here only for this set.
      public func logArguments(for set: LiveSet, basis: LoadBasis) -> (reps: Int, loadKg: Double, parts: [SetPart]?)
      /// A timed set's seconds: since its clock started, else as prescribed.
      public func timedSeconds(_ prescription: SetPrescription, now: Date) -> Int?
      /// After `undoLastSet`: the set's numbers as logged, its parts as logged against its plan.
      public mutating func undone(set: LiveSet, logged: LoggedSet, prescription: SetPrescription, increments: GymIncrements)
      /// A correction's numbers for a logged set: as logged, the parts through PartsDraft.correcting.
      public static func correcting(_ set: LiveSet, logged: LoggedSet, increments: GymIncrements) -> SessionDraft
  }
  extension StartingLoad {
      /// AppModel.startingLoad(for:at:of:exercise:)'s body.
      public static func forSet(_ set: LiveSet, at index: Int, of item: LiveItem, exercise: Exercise, increments: GymIncrements,
                                lastLoadKg: Double?, bodyweightKg: Double?, profile: SharedProfile?, gymUnit: WeightUnit) -> Double
  }
  public enum LastTime {
      /// The same set the last session before `today` (days read in `timeZone`), or that session's last when this one has more.
      public static func set(_ history: [LoggedSet], setNumber: Int, today: Day, timeZone: TimeZone) -> LoggedSet?
  }
  public struct LoggerHeader: Equatable, Sendable {
      public enum Label: Equatable, Sendable {
          case warmup(number: Int, count: Int)
          case repOut(stopAtFormBreakdown: Bool)
          case pickWeight(reps: Int)
          case findingWeight(number: Int, count: Int)
          case work(number: Int, count: Int, style: SetStyle?)
      }
      public var label: Label
      public var lastTime: LoggedSet?              // nil for a warm-up
      public var platesPerSide: [Double]?          // plate-paired strength work, at the draft's load
      public static func of(_ item: LiveItem, set index: Int, exercise: Exercise, draftLoadKg: Double, increments: GymIncrements,
                            lastTime: (_ setNumber: Int) -> LoggedSet?) -> LoggerHeader
  }
  public struct NextSetFacts: Equatable, Sendable {
      public var warmup: Bool; public var number: Int; public var count: Int; public var style: SetStyle?
      public var exerciseID: String; public var otherExercise: Bool   // named when it isn't the rest's exercise
      public var repOut: Bool; public var stopAtFormBreakdown: Bool
      public var target: SetPrescription                               // its first set alone
      public var platesPerSide: [Double]?; public var plateUnit: WeightUnit; public var barWeight: Double?   // in plateUnit
      public static func after(_ rest: RestState, in live: LiveSession, catalog: ExerciseCatalog, increments: (Exercise) -> GymIncrements) -> NextSetFacts?
  }
  public struct JustLoggedFacts: Equatable, Sendable {
      public var warmup: Bool; public var number: Int                  // work sets counted from 1
      public var rating: SetRating?; public var repOutReps: Int?; public var undoable: Bool
      public static func of(item: Int, set: Int, in live: LiveSession) -> JustLoggedFacts?
      public static func after(_ rest: RestState, in live: LiveSession) -> JustLoggedFacts?
      public static func undoable(in live: LiveSession) -> JustLoggedFacts?
  }
  /// When each session reached mobility and whether Do it was said here (AppModel's two dictionaries and their rules).
  public struct MobilityQuestion: Equatable, Sendable {
      public init()
      public mutating func note(_ live: LiveSession?)        // noteMobilityReached's body
      public mutating func accept(_ live: LiveSession?)      // acceptMobility's
      public func asks(_ live: LiveSession?) -> Bool         // asksMobility's
      public func text(_ live: LiveSession?, now: Date) -> String?   // mobilityPromptText's
  }
  public enum SessionEntry {
      /// A typed load in kg, from a number in `unit`: as typed to a hundredth of the unit, off the gym's steps too;
      /// nil when negative or past GymIncrements.maximumLoadKg.
      public static func load(_ value: Double, unit: WeightUnit) -> Double?
      /// Typed reps: from 0, at most 100; nil when negative.
      public static func reps(_ value: Int) -> Int?
      /// The thermometer's typed reading, in °C: from °F when `fahrenheit`, then held within 30...120.
      public static func temperature(_ value: Double, fahrenheit: Bool) -> Double
  }
  public enum HeatEntry {
      /// The thermometer's − and +: 2 °C or 5 °F a step, onto round readings (Thermometer.step's body).
      public static func step(_ celsius: Double, fahrenheit: Bool, by direction: Double) -> Double
      /// What's logged: the timer's minutes when it ran (at least 1), else the minutes aimed for; to the half minute.
      public static func minutesSpent(started: Date?, ended: Date, aimed: Int) -> Double
      public enum Explanation: Equatable, Sendable {
          case first(minutes: Int, celsius: Double)
          case last(minutes: Int, celsius: Double?, change: HeatDose.Plan.Change, today: Comparison?)
          public enum Comparison: Sendable { case hotter, cooler }   // 2 °C or more either way
      }
      public static func explanation(_ plan: HeatDose.Plan, today celsius: Double, room: String) -> Explanation
  }
  extension LiveSession {
      /// The rest being taken: nil once its time is up, though the session keeps it until the next set (AppModel.activeRest's rule).
      public func activeRest(now: Date) -> RestState?
  }
  ```

- [ ] **Step 1: Write the failing tests.** Fixtures: an assessment session from `LiftSnapshot.plan()` and a `SessionEnvironment` over `Fixture` records. Styled sets come from `SetStyles.styled` on a `seated-leg-curl` (a drop set) and a `lat-pulldown` (rest-pause), as iOS's `SampleData.styledSet` builds them.
  - `SessionDraftTests`:
    - `prepareTakesThePrescription`.
    - `theSameSetAgainKeepsWhatWasChanged`.
    - `aNewWeightWorksTheDropsOutAgain`: iOS's `draftDropsFollowTheWeight` case, same inputs and outputs.
    - `aDropSetAtTheLightestWeightHasNoDrops`.
    - `nothingToLoadLogsZero`.
    - `anotherSetsPartsAreLoggedAsPlanned`.
    - `aTimedSetLogsItsClock` (90 s after `timerStart`) and `aTimedSetWithNoClockLogsItsPrescription`.
    - `undoBringsBackTheLoggedNumbers`.
    - `aCorrectionOfADropSetWithoutDropsGuessesThem`.
    - `aPickWeightSetNeverLogsANilLoad`: a finding-weight set with no prescribed load gives `logArguments(...).loadKg == startingLoad`, never the "0 kg × 6" M1 showed.
  - `DockFactsTests`:
    - `theStartingLoadOrder`. Prescribed first. Then this session's own earlier set of this exercise (not one from before a swap). Then the history's last. Then a guess rounded down to the gym's steps. Then the basis default: 0 bodyweight; 8 kg / 8.5 lb per hand; 1.5 × the bar for plate-paired work; 20 kg otherwise.
    - `lastTimeIsTheSameSetBeforeToday`: iOS's `TodayAndShapeTests` "Last time…" case. Add one with the day boundary read in Tokyo, where the device's zone would say otherwise.
    - The header labels, one test each: `warmup(1, 2)`, `repOut(stopAtFormBreakdown: true)`, `pickWeight(reps: 7)`, `findingWeight(1, 3)`, and `work(2, 3, style: .dropSet)`. A warm-up has no `lastTime`. A plate-paired lift has `platesPerSide` at the draft's load.
    - `theNextSetNamesAnotherExerciseOnly`.
    - `theNextSetIsItsFirstSetAlone`.
    - `justLoggedCountsWorkSets`: "Set 2", a warm-up, and a rep-out's reps.
    - `mobilityIsAskedOnlyWhenReachedLate`, and `doItStopsTheQuestion`: iOS's `PlanningTests` mobility cases, with the same inputs.
    - `activeRestEndsWithItsTime`: at `endsAt − 1 s` it's the rest; at `endsAt` it's nil.
  - `SessionEntryTests` (iOS's `FormatTests.typedLoads` and `typedReps` tables, one row each):
    - 82.5 kg kept as typed;
    - 185.5 lb read in kg to a hundredth of a pound;
    - −1 refused;
    - past the maximum refused;
    - reps 101 → 100, and −1 refused;
    - 200 °F → 93.33 °C;
    - 10 °C → 30 °C.
  - `HeatEntryTests`:
    - `stepsOntoRoundReadings`: iOS's `thermometerSteps` table;
    - `theTimerOrTheAim`: 9 min 40 s gives 9.5, and no timer with an aim of 10 gives 10;
    - `theFirstTimeSaysTheFirstDose`;
    - `hotterTodaySaysShorter`.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh test LiftEngine` → compile errors.
- [ ] **Step 3: Implement them** by moving each body out of the app.
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Point iOS at them.** The dock, floor mode, the scoreboard, the Mac and the Watch hand-off must behave as before, byte for byte.
- [ ] **Step 6: Check the iOS Watch** (an M1 carry). Read every `log(` call in `Apps/LiftTrack/Watch/Model/WatchModel.swift`. A strength set must pass the crown's load. The only `loadKg: nil` is the timed log at line 376, which shows its duration. Note the result for Task 12's `verification.md`. If a strength set logs nil, give it the prescription's or the crown's load, with a Watch test.
- [ ] **Step 7: Run the checks.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED. These tests pin the move:
    - `FloorModeTests` (all five);
    - `SessionToolsTests` (the starting load, the styled sets, and "Correcting a drop set logged without drops…");
    - `FormatTests` (`typedLoads`, `typedReps`, `thermometerSteps`);
    - `PlanningTests` (the two mobility cases);
    - `TodayAndShapeTests` ("Last time…");
    - `WatchAndHealthTests`.
  - `Scripts/build.sh ios`, `watch`, `mac lift` and `vision lift` → BUILD SUCCEEDED, no warnings.
  - `Scripts/build.sh android-packages LiftEngine` → builds.
  - `Scripts/build.sh lint` → clean.
  - Look at the dock in the iOS simulator (the `run-app` skill). Use `-seedSampleData -startSession -sessionAt set`, `-sessionAt rest`, `-sessionAt rest-pause`, `-sessionAt drop-set` and, with `-gymSauna`, `-sessionAt heat`. Log a set, undo it, and step a drop set's weight. Everything reads and behaves as on `main`.
- [ ] **Step 8: Commit.** "Move the session dock's rules into LiftEngine: the draft, the starting load, the header, the next set, the mobility question, typed entry and the sauna".

---

### Task 3: LiftEngine — set lines, the session page's facts and Today's start; iOS uses them

A move with no change in behaviour. LiftEngine now decides:
- what a set line holds (iOS's `Format.set`, `firstSet`, `logged`, `parts` and `short`);
- the session page's facts:
  - the exercise strip;
  - the focused exercise's eyebrow, "Instead of" and advice;
  - the set list's rows and folded warm-ups;
  - the next exercise's line;
  - the other exercises' rows and the menu items each allows;
- Short on time's options.

iOS's words stay its own, built from these facts.

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/SetLine.swift`, `SessionPageFacts.swift`
- Modify: `Packages/LiftEngine/Sources/LiftEngine/SessionLength.swift`: `shortOnTime(budget:picked:)`.
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/{SetLineTests,SessionPageFactsTests}.swift`; `SetPositionTests.swift` (new cases), `LiftSnapshotTests.swift` (two new cases), `SessionLengthTests.swift` (one)
- Modify iOS:
  - `Components/Format.swift`: `set`, `firstSet`, `logged` and `parts` word a `SetLine`.
  - `Session/SessionFocus.swift`:
    - `Format.short`, `ExerciseStrip.done`, the eyebrow, `advice`, `summary` and `nextIndex`;
    - `SetListCard`'s fold and rows;
    - `OtherExerciseRow`'s line and menu conditions.
  - `Session/SessionScreen.swift`: the options menu's conditions.
  - `Today/TodayView.swift`: `shortOnTime`'s options.
- Modify: `Apps/LiftTrack/Watch/Views/WatchFormat.swift:103`: `setPosition`'s one-line ternary becomes an `if`/`else` (an M1 carry). Its words don't change.

**Interfaces:**
- Produces (LiftEngine, public):
  ```swift
  public struct SetLine: Equatable, Sendable {
      public enum Amount: Equatable, Sendable {
          case duration(seconds: Int)              // a timed or non-strength set: "45 s"
          case reps(Int)                           // loaded by nothing: "8 reps"
          case load(LoadReading, reps: Int)        // "80 kg × 5"
      }
      public struct Part: Equatable, Sendable {
          public var reps: Int
          public var amount: Double?               // a drop's weight in the unit, nil for a burst
          public var guess: Bool                   // "about 8"
      }
      public var amount: Amount
      public var parts: [Part]                     // after the first set; none for a straight set or one with none done
      public static func prescribed(_ p: SetPrescription, exercise: Exercise, unit: WeightUnit) -> SetLine
      public static func firstSet(_ p: SetPrescription, exercise: Exercise, unit: WeightUnit) -> SetLine
      public static func logged(_ s: LoggedSet, exercise: Exercise, unit: WeightUnit) -> SetLine
      public static func parts(_ parts: [SetPart]?, style: SetStyle?, unit: WeightUnit, guessed: Set<Int>) -> [Part]
      /// Format.short's amount: the load in the unit, nil when the reps stand alone.
      public static func shortAmount(loadKg: Double?, exercise: Exercise, unit: WeightUnit) -> Double?
  }
  public enum ExerciseStrip {
      public static let rulersUpTo = 10
      public static func done(_ item: LiveItem) -> Double
  }
  public struct FocusFacts: Equatable, Sendable {
      public var style: SetStyle?                  // an open styled set's, ahead of the pair or the block
      public var superset: Bool
      public var block: SessionBlockKind
      public var muscle: String?                   // the first primary muscle's label, for strength
      public var insteadOf: String?                // the planned exercise's name after a swap
      public var advice: String?                   // the slot's reason and note, else the cue; nil while resting
      public static func of(_ item: LiveItem, exercise: Exercise, catalog: ExerciseCatalog, resting: Bool) -> FocusFacts
  }
  public struct SetListFacts: Equatable, Sendable {
      public enum State: Equatable, Sendable { case logged, skipped, now, upNext, open }
      public struct Row: Equatable, Sendable {
          public var index: Int; public var warmup: Bool; public var number: Int   // counted apart, as SetPosition does
          public var state: State; public var line: SetLine; public var rating: SetRating?
          public var doneOn: String?               // a set logged on the exercise swapped out: its name
          public var style: SetStyle?; public var note: String?; public var editable: Bool
      }
      public var foldedWarmups: [Int]?             // more than one warm-up and none of them now: one line
      public var warmupsDone: Bool
      public var rows: [Row]
      public static func of(_ item: LiveItem, exercise: Exercise, catalog: ExerciseCatalog, unit: WeightUnit, current: Int?, message: String?, resting: Bool) -> SetListFacts
  }
  public enum ItemLine: Equatable, Sendable {      // SessionFocus.summary's choice
      case conditioning(String)                    // ConditioningPlan.summary
      case block(SessionBlockKind)                 // no work sets: the block's label
      case sets(count: Int, reps: Int, styled: String?, load: LoadReading?)   // styled: SetStyles.summary's words
      case timed(count: Int, line: SetLine)
      public static func of(_ item: LiveItem, exercise: Exercise, unit: WeightUnit) -> ItemLine
  }
  public struct ItemOptions: Equatable, Sendable {  // what an exercise's menu offers (SessionScreen's and OtherExerciseRow's conditions)
      public var doNow: Bool; public var swap: Bool; public var addSet: Bool; public var split: Bool; public var straighten: Bool; public var skip: Bool
      public static func of(_ index: Int, in live: LiveSession, current: Bool) -> ItemOptions
  }
  extension LiveSession {
      /// The first exercise after `index` not done, else any other not done (SessionFocus.nextIndex).
      public func nextItem(after index: Int) -> Int?
  }
  extension SessionLength {
      /// Short on time's offer: [30, 45, 60, 75] under the block's own length, and the one picked.
      public static func shortOnTime(budget: Int, picked: Int?) -> [Int]
  }
  ```

- [ ] **Step 1: Write the failing tests.**
  - `SetLineTests`: iOS's `FormatTests` set cases as facts. Each one is checked by `Format` building the same string (Step 6).
    - `aRestPauseSetHasItsBursts`: 180 kg × 12 with bursts 4, 4 and 3.
    - `aDropSetsDropsAreBareAmounts`: 45 → 35 × 8 → 25 × 7 in kg, with the first drop a guess.
    - `aMissedFirstSetWithNoPartsIsOneSet`.
    - `aTimedSetIsADuration`.
    - `nothingToLoadIsReps`.
    - `perHandAtZeroKilograms` (an M1 carry): `LoadReading.perHand(0)` for a dumbbell set logged at 0 kg.
    - `aShortSetWithNoLoadIsItsReps`.
  - `SetPositionTests` (an M1 carry): `aSingleSetIsOneOfOne`, `aWarmupOnlyListCountsWarmups`, and `anIndexMissingFromItsGroupFallsBackToOne` (the `?? 0` branch).
  - `SessionPageFactsTests`:
    - `theStripFillsByDoneSets`, and a skipped item reads 1.
    - `aStyledSetNamesTheEyebrow`: an open drop set gives `style == .dropSet` ahead of `superset`.
    - `adviceIsHiddenWhileResting`.
    - `warmupsFoldWhenNoneIsNow`.
    - `theLoggedSetsRowIsEditable`.
    - `aRowLoggedBeforeASwapSaysItsExercise`.
    - `theRestsMessageGoesUnderTheSetNow`.
    - `theNextLineCountsAStyledSetAsTwo`.
    - `onlyAnUnfinishedSupersetSplits` (`ItemOptions.split`).
    - `aDoneItemOffersNoSkip`.
  - `SessionLengthTests.shortOnTimeOffersLessThanTheBlock`: a budget of 60 gives `[30, 45]`; picked 45 with a budget of 45 gives `[30, 45]`; a budget of 30 gives `[]`.
  - `LiftSnapshotTests` (an M2a carry): `gymForTodayUnderALifeMode` and `planIsCappedAtItsMaxMinutes`. Each mirrors the iOS case that pins it today; read it from the iOS suites before writing.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh test LiftEngine`.
- [ ] **Step 3: Implement them**, moving each rule out of the views.
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Point iOS at them.** `Format`'s strings, the strip, the eyebrow, the set list, the Next line, the rows, the menus and Today's chips must come out byte for byte the same.
- [ ] **Step 6: Run the checks.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED. These tests pin the move:
    - `FormatTests`: `loads`, `loadsInEveryBasis`, `styledSetsReadOnOneLine`, `missedWithNoPartsReadsAsOneSet` and `durations`;
    - `SessionToolsTests` (`setLineSplit`, the Lock Screen cases);
    - `TodayAndShapeTests`;
    - `FloorModeTests`.
  - `Scripts/build.sh ios`, `watch`, `mac lift` and `vision lift` → BUILD SUCCEEDED, no warnings.
  - `Scripts/build.sh android-packages LiftEngine` → builds.
  - `Scripts/build.sh lint` → clean.
  - Look at the session page and Today's Short on time in the iOS simulator (`-seedSampleData -startSession -sessionAt set`, then `-sessionAt drop-set`). They read as on `main`.
- [ ] **Step 7: Commit.** "Move set lines, the session page's facts and Short on time's options into LiftEngine".

---

### Task 4: LiftEngine — the summary's facts and the sample lifter; iOS uses them

A move with no change in behaviour, in two halves.
- **The summary's facts.** What moved, Strength's move, how estimates and the weight lifted are shown, and the lifted change.
- **The sample lifter.** Its performer, today's good day and the debug session points that `-sessionAt` moves a session to. Android's debug builds reach the same states by the same names.

`SampleData.seedIfEmpty`, its scores and its steps stay in iOS until M2e (Ruling P73).

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/SummaryFacts.swift`, `SampleLifter.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/{SummaryFactsTests,SampleLifterTests}.swift`
- Modify iOS:
  - `Session/SessionSummaryView.swift`: `moved`, `estimates`, `strengthMove`, `lifted` and `liftedLine`'s percent.
  - `App/SampleData.swift`:
    - `truth`, `growth`, `perform`, `attempt`, `done`, `Pulse` and `defaultTruth` move;
    - `finishToday` and `styledSet` call the package;
    - `seedIfEmpty`, `scores` and `steps` stay.
  - `App/LiftTrackApp.swift`: the `-sessionAt` branch calls `SampleLifter.advance`.

**Interfaces:**
- Produces (LiftEngine, public):
  ```swift
  public enum SummaryFacts {
      public enum LiftedUnit: String, Sendable { case tonnes = "t", kilograms = "kg", thousandPounds = "k lb", pounds = "lb" }
      public struct Lifted: Equatable, Sendable { public var amount: Double; public var unit: LiftedUnit; public var digits: Int }
      /// "6.9 t", or pounds in thousands past 10,000; nil for nothing lifted.
      public static func lifted(_ kg: Double, unit: WeightUnit) -> Lifted?
      /// SessionTally.liftedChange as a whole percent.
      public static func liftedChangePercent(_ change: Double?) -> Int?
      public struct Best: Equatable, Sendable {
          public var exerciseID: String; public var name: String       // the score's short name when it's that lift's and unique
          public var before: Double; public var after: Double         // in the unit, shown to one digit (estimates)
          public var bestShortAmount: Double?; public var bestReps: Int?   // "70 × 9 best set"
      }
      public static func moved(_ record: SessionRecord, analysis: LiftAnalysis, catalog: ExerciseCatalog, unit: WeightUnit) -> [Best]
      public static func estimates(from before: Double, to after: Double, unit: WeightUnit) -> (before: Double, after: Double)
      public struct StrengthMove: Equatable, Sendable {
          public var before: Int; public var after: Int; public var level: String; public var points: Int; public var nextLevel: String
          public var lowerName: String; public var lowerScore: Int; public var upperName: String; public var upperScore: Int
          public var fromFraction: Double; public var toFraction: Double
      }
      public static func strengthMove(before: Double?, now: Double?) -> StrengthMove?
  }
  public enum SampleLifter {
      public static let truth: [String: Double]
      public static func growth(after sessions: Int) -> Double
      @discardableResult
      public static func perform(_ live: inout LiveSession, growth: Double, mainLifts: Double = 1, environment: SessionEnvironment,
                                 begin: Date, timed: Bool = false, heartRate zones: HeartRateZones? = nil) -> Date
      /// `-sessionAt summary`: today's session done whole on the smallest good day that moves Strength, begun so it ends at `now`.
      public static func doneToday(_ started: LiveSession, state: LiftState, analysis: LiftAnalysis, environment: SessionEnvironment,
                                   zones: HeartRateZones, sessionsDone: Int, now: Date) -> LiveSession
      public static let todaysFeedback: SessionFeedback       // soreness 1, no joints, energy 4
      public enum Point: String, CaseIterable, Sendable {
          case lift, set, rest, mobility, heat, summary, restPause = "rest-pause", dropSet = "drop-set"
      }
      /// `-sessionAt <point>` for every point but summary: LiftTrackApp's branches and SampleData.styledSet, with `now` for Date().
      public static func advance(_ live: inout LiveSession, to point: Point, environment: SessionEnvironment, catalog: ExerciseCatalog,
                                 startingLoad: (LiveSet, Int, LiveItem, Exercise) -> Double, now: Date)
  }
  ```
  - `SampleLifter` is compiled in every configuration (Ruling P73). Its doc comment says that only debug builds call it.

- [ ] **Step 1: Write the failing tests.**
  - `SummaryFactsTests`:
    - `liftedReadsInTonnesPastATonne`: 6,900 kg gives `(6.9, .tonnes, 1)`; 950 kg gives `(950, .kilograms, 0)`; 0 gives nil.
    - `poundsGoToThousandsPastTenThousand`.
    - `estimatesRoundToTheHalfKilogram`, and `aMoveTheRoundingWouldHideShowsTenths`.
    - `strengthMovesOnlyUp`.
    - `strengthsLevelsBracketTheScore`: before 58 and after 61 give lower 60 and upper 80, with fractions clamped.
    - `aNewBestByMoreThanOnePercentMoved`, built over a fixture history with two earlier sessions of bench.
    - `aLiftsScoreNameIsUsedWhenUnique`.
  - `SampleLifterTests`:
    - `theSampleLifterIsTheSameEveryRun`: performing the same plan twice from the same start gives equal sessions.
    - `setStopsAtTheFirstWorkSet`.
    - `restIsTheRestAfterIt`: `activeRest(now:)` isn't nil, and one work set is logged.
    - `mobilityIsAskedAt0055`: `MobilityQuestion().asks` is true after `note`.
    - `aDropSetIsInFront`: the current set's style is `.dropSet`, swapping to `seated-leg-curl` when needed.
    - `heatSkipsToTheSauna`.
    - `doneTodayEndsNow`: the session ends within a second of `now`.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh test LiftEngine`.
- [ ] **Step 3: Implement them**, moving each body out of the app.
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Point iOS at them.**
- [ ] **Step 6: Run the checks.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED. `AppModelTests` "Sample data gives an analysis, a history and today's plan, which -sessionAt summary does whole, ending now" pins the sample lifter.
  - `Scripts/build.sh ios`, `watch`, `mac lift` and `vision lift` → BUILD SUCCEEDED, no warnings.
  - `Scripts/build.sh android-packages LiftEngine` → builds.
  - `Scripts/build.sh lint` → clean.
  - Look at the summary in the iOS simulator (`-seedSampleData -startSession -sessionAt summary`): the same numbers, What moved, Strength's move and lessons as on `main`. Then look at `-sessionAt mobility` and `-sessionAt rest-pause`.
- [ ] **Step 7: Commit.** "Move the summary's facts and the sample lifter into LiftEngine".

---

### Task 5: LiftCore — the session: start, the dock, the live file, finish and the summary

The Swift side of the session on Android. `LiftApp` holds:
- the session and its draft;
- the mobility question;
- the endings this handle made;
- the live file beside the store.

It answers every request with the whole session screen. Every change is in the file before the call returns (Ruling P59). The draft isn't written to the file (P60).

This task removes nothing. Task 7 removes the M1 store path together with its Kotlin wrappers.

**Files:**
- Create: `Android/bridge/Sources/LiftCore/LiftApp+Session.swift` (the calls), `SessionContract.swift` (the DTOs), `LiveSessionScreen.swift` (the screen built from Tasks 2–3's facts), `SummaryScreen.swift`, `TypedNumber.swift` (P47's reader, moved out of `Onboarding+Answers.swift`)
- Modify: `Android/bridge/Sources/LiftCore/LiftApp.swift`:
  - the live file's url is `LiveSessionFile.name` beside `path`, or none when `inMemory` (P61);
  - the file is restored on the first call that has a moment (P62);
  - session changes move `revision` without making the records stale (P64).
- Modify: `Android/bridge/Sources/LiftCore/AppContract.swift`: `AppStatus` gains `summary: String?` (P76).
- Modify: `Android/bridge/Sources/LiftCore/Onboarding+Answers.swift`: it calls `TypedNumber`.
- Modify: `Android/bridge/Sources/LiftCore/SessionScreen.swift`: `LoadView`'s initializers throw `LiftCoreError.storage` for a non-finite amount (P78; an M1 carry).
- Create: `Android/bridge/Contract/{session-request,live-session-logger,live-session-rest,live-session-none,finish-request,finish-result,summary-screen}.json`; update `app-status.json`.
- Test: `Android/bridge/Tests/LiftCoreTests/{LiveSessionTests,SummaryScreenTests}.swift`, `ContractTests.swift`, `LiftCoreSuites.swift` (new suites serialized with the rest)

**Interfaces:**
- Consumes: Tasks 1–4's LiftEngine types; M2a's `LiftApp`, `Moment`, `ReadState`, `save`, `reload` and `current`.
- Produces (LiftCore, public):
  ```swift
  extension LiftApp {
      /// The session after a request (a `SessionRequest`), as `BridgeJSON` of a `LiveSessionScreen`. Every change is in the
      /// live file before this returns; a request about a set that isn't in front changes nothing (P63).
      public func sessionJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
      /// Finishes the session the request names (a `FinishRequest`), as `BridgeJSON` of a `FinishResult`. Saves the record
      /// when it keeps (`SessionEnding.keeps`), then removes the file. A second finish of the same session saves nothing more
      /// and answers the first's summary id, whatever its time.
      public func finishSession(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
      /// A finished session's summary, as `BridgeJSON` of a `SummaryScreen`: with this handle's baseline and lessons
      /// when it has them, else what the stored record says (P75). Clears `AppStatus.summary` for that id.
      public func summaryJSON(sessionID: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
  }
  /// What a person typed, read whole (P45, P47, P50): any script's decimal digits, at most one '.', ',' or U+066B.
  enum TypedNumber {
      static func decimal(_ text: String) -> Double?
      static func whole(_ text: String) -> Int?
  }
  ```
  - Sessions record `device: "Android"` (P65).
  - `start` plans with `LiftSnapshot.plan(minutes:)`. A start while a session runs answers that session (it's never a second one).
  - A stale session closed on open ends through `SessionEnding.closing` with the call's zone. It is kept when it has something in it, and its id becomes `AppStatus.summary`.
  - A failed write throws `.storage`, and the session in memory stays as it was before the request.
- Internal DTOs (`Codable, Equatable`). Ids cross as UUID strings, times as epoch milliseconds, days as `Day.iso`, and enums as raw values (ratings `green|orange|red`, styles `restPause|dropSet`). Package labels and engine sentences cross as strings (M2.3). Task 6 implements the fields marked "(T6)": this task sends nil for them, and the goldens carry them from Task 6 on.
  ```swift
  struct SessionRequest {
      var action: String     // show | start | load | reps | typeLoad | typeReps | startTimer | log | logTimed | undo
                             // | restLess | restMore | restSkip | mobilityDo | mobilitySkip | discard   (Task 6 adds more)
      var itemID: String?; var setID: String?
      var minutes: Int?      // start: Short on time's pick; nil is the block's own length
      var rating: String?    // log
      var reps: Int?         // log: a missed set's reps, picked from LoggerView.missed
      var step: Int?         // load, reps: -1 or 1 (the gym's steps; reps by one)
      var text: String?      // typeLoad, typeReps
      var draft: String?     // (T6) dock | edit
      var part: Int?         // (T6)
      var exerciseID: String?   // (T6) swap
  }
  struct LiveSessionScreen { var status: AppStatus; var live: LiveView?; var ended: String?; var typedInvalid: Bool; var edit: EditView? /* (T6) */ }
  struct LiveView {
      var id: String; var title: String; var startedMillis: Int64
      var progress: Double                   // LiveSession.progress (an M1 carry: never the sample's count)
      var exercise: Int?; var exercises: Int // "exercise 3 of 7"; nil once every set is done
      var strip: [StripRuler]?               // one per exercise up to ExerciseStrip.rulersUpTo; nil past it (the bar is `progress`)
      var focus: FocusView?; var next: NextExerciseView?; var others: [OtherRow]; var notes: [String]
      var dock: DockView; var options: ItemOptionsView?   // the current exercise's menu
      var joints: [ChoiceOption]              // the feedback sheet's: Joint.allCases, raw value and label
  }
  struct StripRuler { var done: Double; var skipped: Bool }
  struct FocusView {
      var itemID: String; var name: String; var style: String?; var superset: Bool; var block: String /* singular */
      var muscle: String?; var insteadOf: String?; var advice: String?
      var conditioning: String?; var conditioningDone: ConditioningDoneView?   // (T6)
      var warmups: WarmupsView?; var sets: [SetRowView]
  }
  struct WarmupsView { var sets: [ShortView]; var done: Bool }         // "Warm-up · 40×5 · 60×3"
  struct ShortView { var amount: Double?; var reps: Int }
  struct SetRowView { var setID: String; var warmup: Bool; var number: Int; var state: String /* logged|skipped|now|upNext|open */
                      var line: SetLineView; var rating: String?; var ratingLabel: String?; var doneOn: String?; var style: String?
                      var note: String?; var editable: Bool }
  struct SetLineView { var kind: String /* duration|reps|load */; var seconds: Int?; var reps: Int; var load: LoadView?
                       var parts: [PartView]; var plus: Bool /* a rep-out's target */ }
  struct PartView { var reps: Int; var amount: Double?; var guess: Bool }
  struct NextExerciseView { var name: String; var conditioning: String?; var block: String?; var sets: Int?; var reps: Int?
                            var styled: String?; var load: LoadView?; var timed: SetLineView? }
  struct OtherRow { var itemID: String; var name: String; var current: Bool; var done: Bool; var skipped: Bool
                    var conditioning: String?; var block: String?; var setsDone: Int?; var setsCount: Int?; var options: ItemOptionsView }
  struct ItemOptionsView { var doNow: Bool; var swap: Bool; var addSet: Bool; var split: Bool; var straighten: Bool; var skip: Bool }
  struct DockView { var kind: String /* logger|rest|mobility|done */; var logger: LoggerView?; var rest: RestView?
                    var mobility: String? /* the engine's words, as of now */; var undo: JustLoggedView? /* done: what Undo takes back */ }
  struct LoggerView {
      var itemID: String; var setID: String
      var controls: String                   // strength | timed | conditioning (T6) | heat (T6)
      var header: HeaderView; var platesPerSide: [Double]?; var plateUnit: String
      var load: LoadView?; var loadTitle: String?   // added | assistance | eachHand | weight; nil when loaded by nothing
      var reps: Int; var kind: String        // warmup | repOut | rated
      var styled: Bool; var parts: PartsView?
      var missed: [Int]                      // "How many did you get?": target−1 down to max(0, target−6)
      var seconds: Int?; var timerStartedMillis: Int64?; var unilateral: Bool
      var conditioning: ConditioningView?; var heat: HeatView?   // (T6)
  }
  struct HeaderView { var label: String /* warmup|repOut|pickWeight|findingWeight|work */; var number: Int?; var count: Int?
                      var reps: Int?; var stopAtFormBreakdown: Bool; var style: String?; var lastTime: SetLineView? }
  struct PartsView { var style: String; var parts: [PartView]; var canAddBurst: Bool; var canRemoveBurst: Bool }
  struct RestView { var startedMillis: Int64; var endsAtMillis: Int64; var filler: String? /* the drill's name */
                    var logged: JustLoggedView?; var message: String?; var next: NextSetView?; var upNext: String? /* the alarm's "Next:" */ }
  struct JustLoggedView { var warmup: Bool; var number: Int; var rating: String?; var ratingLabel: String?; var repOutReps: Int?; var undoable: Bool }
  struct NextSetView { var warmup: Bool; var number: Int; var count: Int; var style: String?; var exercise: String?; var repOut: Bool
                       var stopAtFormBreakdown: Bool; var target: SetLineView; var platesPerSide: [Double]?; var plateUnit: String; var bar: Double? }
  struct FinishRequest { var sessionID: String; var energy: Int; var soreness: Int; var joints: [String] }
  struct FinishResult { var status: AppStatus; var summaryID: String? }   // nil: nothing was in it, so there's no summary
  struct SummaryScreen {
      var id: String; var title: String; var day: String
      var minutes: Int; var underPlan: Int?; var sets: Int; var plannedSets: Int?
      var lifted: LiftedView?; var liftedChange: Int?; var disciplineRate: Double?   // the rate shows when nothing was lifted
      var moved: [MovedView]; var strength: StrengthMoveView?; var lessons: [LessonView]
      var unit: String; var nextDay: String?; var nextName: String?
  }
  struct LiftedView { var amount: Double; var unit: String; var digits: Int }
  struct MovedView { var name: String; var before: Double; var after: Double; var bestAmount: Double?; var bestReps: Int? }
  struct StrengthMoveView { var before: Int; var after: Int; var level: String; var points: Int; var nextLevel: String
                            var lowerName: String; var lowerScore: Int; var upperName: String; var upperScore: Int
                            var fromFraction: Double; var toFraction: Double }
  struct LessonView { var kind: String; var tone: String /* good|ok|bad|accent */; var title: String; var detail: String? }
  ```
  - `typeLoad` reads `text` with `TypedNumber.decimal` in the gym's unit, then applies `SessionEntry.load`. `typeReps` uses `TypedNumber.whole` and `SessionEntry.reps`. A refusal leaves the draft as it was and sets `typedInvalid`.
  - `log` takes its numbers from the draft through `SessionDraft.logArguments`. With `reps` it logs those reps (the missed-set pick). After any change, the draft is prepared for the new set in front, and `MobilityQuestion.note` runs.
  - `restLess` and `restMore` call `extendRest(by: ∓15)`; `restSkip` calls `endRest`.

- [ ] **Step 1: Write the failing tests.** Each runs over a temporary store file with its live file beside it. They use a `LiftApp` onboarded as in M2a's `TodayScreenTests` (4 days, 60 minutes, Monday 2026-10-19, `"Europe/Oslo"`) unless they say otherwise.
  - `LiveSessionTests`:
    - `startingPlansToday`: `live.title` is the plan's, `dock.kind == "logger"`, and the file exists.
    - `startingTwiceKeepsOneSession`: the same `live.id`.
    - `shortOnTimeStartsTheShorterPlan`: `minutes: 30` gives the plan of `LiftSnapshot.plan(minutes: 30)`.
    - `aRatingLogsTheDraftAndStartsTheRest`: `dock.kind == "rest"`, and `rest.logged.number == 1`.
    - `aDoubleTapLogsOnce`: two `log` requests with the same `setID` log one set.
    - `aStepUsesTheGymsSteps`: `load` +1 on a barbell goes to the next load the gym makes.
    - `aTypedLoadReadsTheSameInEveryLocale`: "82,5", "82.5" and "٨٢٫٥" each give 82.5 kg; "185,5" in a lb gym gives 84.14 kg to a hundredth.
    - `aRefusedLoadKeepsTheDraft`: "82,5,0", "1e2" and "10000" each set `typedInvalid` and leave the load as it was.
    - `aMissedSetLogsThePickedReps`: rating `red` with `reps: 5` gives a logged set of 5 reps.
    - `undoOpensTheSetWithItsNumbers`.
    - `aRestRunsOutOnItsOwn`: `show` at `endsAt` gives `dock.kind == "logger"`.
    - `minusFifteenEndsNoEarlierThanNow`.
    - `mobilityIsAskedThenDoIt`: through `SampleLifter.advance(to: .mobility)`, `dock.kind == "mobility"` with the engine's words; `mobilityDo` gives the logger; `mobilitySkip` skips the block.
    - `everySetDoneOffersUndoAndFinish`: `dock.kind == "done"`, with `undo` present.
    - `aNewHandleRestoresTheSessionAtTheSameSet`. Log two sets, step the load once, and close. A new `LiftApp` on the same paths gives the same `live.id`, the same current `setID`, both sets logged, and the load as prescribed (P60).
    - `aSessionLeftSevenHoursIsSavedAndSummarized`: `live == nil`, `status.summary` is its id, and one session is in the store.
    - `anUnreadableLiveFileIsSetAside`.
    - `aSessionPastMidnightResumesOnItsOwnDay`. Start at 2026-10-19T23:00 Oslo and log a set. A new handle at 2026-10-20T00:30 gives the same `live.id`. Finished then, the record's `day` is `2026-10-19` and its `timeZoneID` is Oslo.
    - `aFailedWriteLeavesTheSessionAsItWas`: with the live file's folder made read-only, `log` gives `.storage`, and `show` afterwards has the set still open.
    - `finishingKeepsTheRecordAndRemovesTheFile`.
    - `finishingTwiceKeepsOneRecord`: the second finish, even with an earlier `nowMillis`, answers the same `summaryID` and saves nothing (an M1 carry).
    - `finishingWithNothingKeepsNothing`: `summaryID == nil`, no record, and no file.
    - `discardKeepsNothing`.
    - `sessionChangesMoveTheRevision`.
    - `anInMemoryStoreHasNoLiveFile`.
    - `aNonFiniteLoadIsAStorageProblem`: a live file whose logged load is `NaN` gives `.storage` from `show`, not a trap.
  - `SummaryScreenTests`:
    - `theSummaryMeasuresAgainstThePlan`: `plannedSets`, `underPlan`, and `lessons` not empty.
    - `afterANewHandleTheSummaryIsTheRecords`: `plannedSets == nil`, `strength == nil`, and the lessons from the record alone.
    - `liftedReadsInTheGymsUnit`.
  - `ContractTests`: one case per new file and the updated `app-status.json`. Across the three `live-session-*.json` files every optional is present at least once.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh android-bridge-test` → compile errors.
- [ ] **Step 3: Implement it.** Write the contract files with `UPDATE_CONTRACT=1 STRICT=1 Scripts/build.sh android-bridge-test`, and read the diff.
- [ ] **Step 4: Run them and check that they pass.** `STRICT=1 Scripts/build.sh android-bridge-test` → pass.
- [ ] **Step 5: Run the checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL. jextract makes the three new methods, and `AppStatus`'s new key is nullable on Kotlin's side, so M2a's mirror still decodes.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 6: Commit.** "Run the live session in Stadig Lift's Swift app model on Android: start, log, rest, undo, finish and the summary".

Apple: none.

---

### Task 6: LiftCore — the session's tools, Today's start and the debug session

The rest of the session's actions:
- styled sets' parts;
- correcting a logged set;
- swap;
- skip, do now and add a set;
- doing a superset separately, and straight sets instead;
- timed holds, conditioning and the sauna.

Also Today's in-progress hero and Short on time, and the debug entry Android's `-startSession`, `-sessionAt` and `-gymSauna` use.

**Files:**
- Modify: `Android/bridge/Sources/LiftCore/LiftApp+Session.swift`, `SessionContract.swift`, `LiveSessionScreen.swift`
- Create: `Android/bridge/Sources/LiftCore/SwapScreen.swift`, `HeatDraft.swift` (the reading, the timer and done: glue state, with every rule in `HeatEntry`, P79), `LiftApp+Debug.swift`
- Modify: `Android/bridge/Sources/LiftCore/TodayScreen.swift`, and `LiftApp.todayJSON`'s signature
- Create: `Android/bridge/Contract/{live-session-styled,live-session-heat,live-session-edit,swap-request,swap-screen,debug-session}.json`; update `today-screen.json`, `today-screen-empty.json`.
- Test: `Android/bridge/Tests/LiftCoreTests/LiveSessionToolsTests.swift`, `TodayScreenTests.swift`, `ContractTests.swift`
- Modify (Kotlin, so every commit builds): `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/LiftAppBridge.kt`: `today` passes `minutes = 0`. Task 7 gives it a meaning.

**Interfaces:**
- Produces (LiftCore, public):
  ```swift
  extension LiftApp {
      /// Today for the moment given, its session fitted to `minutes` (0: the block's own length). Changed from M2a's.
      public func todayJSON(minutes: Int32, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
      /// An exercise's swaps (a `SwapRequest`), as `BridgeJSON` of a `SwapScreen`: Substitutions.candidates (limit 20) with no
      /// query, else ExerciseSearch over what the gym allows and the injuries let through; each with SwapReason.line.
      public func swapJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
      /// Debug builds only (P72): a sauna for the gym, then today's session started and moved to a point (SampleLifter),
      /// `summary` finished with SampleLifter.todaysFeedback. Returns the status. Release builds never call it.
      public func debugSession(argumentsJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String
  }
  ```
- `SessionRequest.action` gains these. Each one names its `itemID` and, where it's about a set, `setID`; one that names a set not in front changes nothing.
  - `partReps` and `partLoad`: `part` and `step`.
  - `typePartReps` and `typePartLoad`: `part` and `text`.
  - `addBurst` and `removeBurst`.
  - The correction:
    - `editOpen` (`itemID`, `setID`) prepares `SessionDraft.correcting`;
    - `load`, `reps`, `typeLoad`, `typeReps` and the part actions with `draft: "edit"`;
    - `editRating`, `editSave` (`LiveSession.edit` with the draft's numbers) and `editCancel`.
  - `skipItem`, `doNow`, `addSet`, `split`, `straighten`, and `swap` (`exerciseID`).
  - `conditioningStart` and `conditioningDone`. The minutes come from the clock, else the plan's, as iOS's Done does; there's no heart rate on Android (P57).
  - `heatCooler`, `heatHotter`, `heatType` (`text`), `heatStart`, `heatDone` and `heatRate` (`rating`).
- DTOs:
  ```swift
  struct EditView { var itemID: String; var setID: String; var name: String; var load: LoadView?; var loadTitle: String?
                    var reps: Int; var rating: String?; var warmup: Bool; var parts: PartsView? }
  struct ConditioningView { var summary: String; var minutes: Int }
  struct ConditioningDoneView { var minutes: Int; var averageHeartRate: Int? }
  struct HeatView { var shown: Int; var fahrenheit: Bool; var minutes: Int; var explanation: HeatExplanationView
                    var startedMillis: Int64?; var finished: Bool }
  struct HeatExplanationView { var first: Bool; var minutes: Int; var shown: Int?; var change: String? /* more|same|less */
                               var today: String? /* hotter|cooler */ }
  struct SwapRequest { var itemID: String; var query: String }
  struct SwapScreen { var options: [SwapOption] }
  struct SwapOption { var exerciseID: String; var name: String; var reason: String? }
  struct DebugSession { var startSession: Bool; var sessionAt: String?; var gymSauna: Bool }
  // TodayScreen gains:
  //   var live: TodayLive?              // a session in progress: Today shows it, not a plan
  //   var shortOnTime: [Int]            // SessionLength.shortOnTime(budget:picked:)
  //   var minutes: Int?                 // the length picked, echoed
  struct TodayLive { var title: String; var percentDone: Int }
  ```

- [ ] **Step 1: Write the failing tests.**
  - `LiveSessionToolsTests`:
    - `aDropSetsDropsFollowItsWeight`: step the load down two steps, and the guessed drops move while a drop's reps changed by hand stay (the Task 2 rule, through the bridge).
    - `aBurstCanBeAddedUpToTheLimit`.
    - `theCorrectionKeepsItsNumbersUntilSaved`: `editOpen`, then `reps` −1 twice, then `show` keeps `edit.reps` two less; `editSave` replays the open sets.
    - `editCancelChangesNothing`.
    - `swapBeforeAnyWorkWarmsTheNewExerciseUp`.
    - `theSwapListOffersTheGymsExercises`: twenty or fewer, each with a reason.
    - `aSearchFindsByName`.
    - `doNowMovesTheExerciseAndItsPartner`.
    - `splitAndStraightenAreOfferedOnlyWhenTheyApply`.
    - `aTimedHoldLogsItsClock`.
    - `conditioningDoneLogsTheMinutes`.
    - `theSaunaLogsWhatTheThermometerShows`: hotter twice, start, done 9 min 40 s later, then `heatRate green` gives a `HeatLog` with minutes 9.5 and the reading shown.
    - `aRequestForAnotherSetChangesNothing`: `skipItem` with a stale `itemID`, and `editSave` for a set that isn't logged.
  - `TodayScreenTests`:
    - `todayOffersShorterSessions`: with a 60-minute block, `shortOnTime == [30, 45]`.
    - `aPickedLengthFitsTheSession`: `minutes: 30` gives the 30-minute plan's title and minutes, and `minutes == 30`.
    - `aSessionRunningShowsInProgress`: `live.percentDone` is `LiveSession.progress` rounded.
    - `todayAfterMidnightShowsTheSessionInProgress`: a session started at 23:00, with Today read at 00:30, gives `live`, not the new day's plan.
  - `LiftAppDebugTests` (in `LiveSessionToolsTests.swift`):
    - `everyPointIsReached`: for each `SampleLifter.Point`, `debugSession` after onboarding gives the dock kind iOS shows there;
    - `summaryFinishesIt`: `status.summary` is set;
    - `theSaunaPointNeedsTheSauna`: `-sessionAt heat` without `gymSauna` leaves the session at its first lift.
  - `ContractTests`: one case per new file and the two updated Today files.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh android-bridge-test`.
- [ ] **Step 3: Implement it.** Update the Kotlin bridge's one `today` call. Write the contract files with `UPDATE_CONTRACT=1`, and read the diff.
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Run the checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → pass.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 6: Commit.** "Give Android's session its tools: styled sets, corrections, swaps, supersets, timed work, the sauna and Today's start".

Apple: none.

---

### Task 7: Kotlin — the session's contract, bridge, model, ViewModels and words

Everything Kotlin needs below the screens.
- Mirrors of Tasks 5–6's DTOs, and the bridge's and model's new calls.
- The rest alarm's seam.
- The two ViewModels and the text objects whose JVM tests pin iOS's English.
- The phone's M1 sample and store probe go (P74).
- The M1 and M2a carries for these files.

**Files:**
- Create in `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/`: `SessionContract.kt`, `SummaryContract.kt`, `LiveSessionViewModel.kt`, `SummaryViewModel.kt`, `LiveText.kt`, `SummaryText.kt`, `RestAlarm.kt`, `Rating.kt` (`Rating` moved out of `SampleSessionViewModel.kt`; Wear keeps using it)
- Modify:
  - `LiftAppBridge.kt`, `LiftAppModel.kt`, `AppContract.kt`, `TodayContract.kt`, `TodayViewModel.kt` and `TodayText.kt` ("In progress", "N% done");
  - `LoadText.kt`: one `NumberFormat` per locale and digits in a `ThreadLocal` (an M1 carry); `numeral` takes a non-null amount, so the unreachable `checkNotNull` goes (an M1 carry);
  - `SampleSessionViewModel.kt`: the class KDoc reflowed (an M2a carry), and a line saying only Wear uses it until M4;
  - `res/values/strings.xml`.
- Modify: `Android/design/src/main/kotlin/dev/svindland/stadig/design/Strings.kt`: `strings()` is `remember(resources)` (an M2a carry).
- Delete (P74), with a Swift-and-Kotlin build in the same commit:
  - `Android/bridge/Sources/LiftCore/{LiftStore,HistoryScreen,SampleSession+Store}.swift`, `Tests/LiftCoreTests/LiftStoreTests.swift` and `Contract/history-screen.json`;
  - `Android/lift/shared/.../{StoreBridge,HistoryScreen}.kt`, `RealStoreBridgeTest.kt` and `SessionBridge.kt`'s store hook;
  - `Android/lift/app/src/androidTest/.../LiftStoreDeviceTest.kt`.

  Its two cases move onto `LiftApp`: reopening keeps what was saved, and Tokyo with the device in Los Angeles.
- Test: `Android/lift/shared/src/test/.../{ContractTest,LiftAppModelTest,LiveSessionViewModelTest,SummaryViewModelTest,LiveTextTest,SummaryTextTest,TodayViewModelTest,LoadTextTest,FakeLiftAppBridge}.kt`; `Android/lift/app/src/androidTest/.../LiftAppDeviceTest.kt`

**Interfaces:**
- Consumes: Task 5's `sessionJSON`, `finishSession` and `summaryJSON`; Task 6's `todayJSON(minutes:)`, `swapJSON` and `debugSession`; their contract files.
- Produces (`:lift:shared`):
  - `@Serializable` mirrors of every DTO in Tasks 5–6, with the same names and fields. Swift `Int` is Kotlin `Int`, and `Int64` is `Long`.
  ```kotlin
  // LiftAppBridge gains (RealLiftAppBridge through swiftCall, as M2a's):
  suspend fun session(request: SessionRequest, nowMillis: Long, zoneId: String): BridgeResult<LiveSessionScreen>
  suspend fun finishSession(request: FinishRequest, nowMillis: Long, zoneId: String): BridgeResult<FinishResult>
  suspend fun summary(sessionId: String, nowMillis: Long, zoneId: String): BridgeResult<SummaryScreen>
  suspend fun swapOptions(request: SwapRequest, nowMillis: Long, zoneId: String): BridgeResult<SwapScreen>
  suspend fun debugSession(arguments: DebugSession, nowMillis: Long, zoneId: String): BridgeResult<AppStatus>
  suspend fun today(minutes: Int?, nowMillis: Long, zoneId: String): BridgeResult<TodayScreen>   // null crosses as 0

  /** The platform's rest alarm (Task 11's AlarmManager one; `None` in tests and before it exists). */
  interface RestAlarm {
      fun set(alarm: RestAlarmRequest)
      fun cancel()
      object None : RestAlarm { override fun set(alarm: RestAlarmRequest) = Unit; override fun cancel() = Unit }
  }
  data class RestAlarmRequest(val sessionId: String, val endsAtMillis: Long, val upNext: String?)

  class LiftAppModel(bridge: LiftAppBridge, clock: () -> Long, zone: StateFlow<String>, scope: CoroutineScope, restAlarm: RestAlarm) {
      // M2a's members, and:
      /** A read that failed while Ready (P77): Ready stays, and the problem is sent here once. */
      val problems: SharedFlow<BridgeProblem>
      /** A session request; Ok sets Ready(screen.status) and makes the alarm match the screen (P70). */
      suspend fun session(request: SessionRequest): BridgeResult<LiveSessionScreen>
      /** Cancels the alarm, then finishes; a failure sets the alarm again from the last screen. */
      suspend fun finish(request: FinishRequest): BridgeResult<FinishResult>
      suspend fun summary(id: String): BridgeResult<SummaryScreen>
      suspend fun swapOptions(request: SwapRequest): BridgeResult<SwapScreen>
      suspend fun debugSession(arguments: DebugSession)        // debug only; sets Ready
      suspend fun today(minutes: Int?): BridgeResult<TodayScreen>
  }
  ```
  - "Matches the screen" means: if `screen.live?.dock?.rest` is set, `set(RestAlarmRequest(live.id, rest.endsAtMillis, rest.upNext))`; otherwise `cancel()`. A `discard` request cancels before the call and matches again on failure, as finish does.
  ```kotlin
  data class LiveSessionState(val screen: LiveSessionScreen?, val problem: BridgeProblem?, val finishing: Boolean, val ended: Ended?)
  sealed interface Ended { data class Summary(val id: String) : Ended; data object Gone : Ended }  // the page leaves
  class LiveSessionViewModel(private val model: LiftAppModel, private val clock: () -> Long) : ViewModel() {
      val state: StateFlow<LiveSessionState>     // `show` on start, and again when the revision or day moves
      fun send(request: SessionRequest)           // queued; sent one at a time, in order (P63)
      fun finish(energy: Int, soreness: Int, joints: List<String>)   // ignored while one is out
      fun retry()
      suspend fun swapOptions(itemId: String, query: String): BridgeResult<SwapScreen>
  }
  ```
  - The ViewModel asks `show` again at `rest.endsAtMillis + 50` while a rest shows, and at the next whole minute from `startedMillis` while the mobility question shows (P68). The wait is cancelled when the screen moves on.
  - A screen with `live == null` ends the page: `Ended.Summary(ended)` when `ended` is set, else `Ended.Gone`.
  ```kotlin
  data class SummaryState(val screen: SummaryScreen?, val problem: BridgeProblem?)
  class SummaryViewModel(private val model: LiftAppModel, private val id: String) : ViewModel() { val state: StateFlow<SummaryState>; fun retry() }
  // TodayViewModel(model, handle: SavedStateHandle) gains:
  //   fun pick(minutes: Int?)                 // Short on time; kept in `handle` (P81)
  //   fun start()                             // ignored while one is out; on Ok sends TodayEvent.OpenSession
  //   val events: Flow<TodayEvent>            // OpenSession
  object LiveText {
      fun setLine(line: SetLineView, unit: String, strings: Strings, locale: Locale): String   // "180 kg × 12 + 4 + 4 + 3", "8 reps", "45 s"
      fun short(view: ShortView, locale: Locale): String                                       // "40×5", "8"
      fun warmups(view: WarmupsView, locale: Locale, strings: Strings): String                 // "Warm-up · 40×5 · 60×3"
      fun header(header: HeaderView, unit: String, strings: Strings, locale: Locale): String   // "Set 2 of 3 · last time 80 kg × 5"
      fun nextSet(next: NextSetView, strings: Strings): String                                 // "Next · drop set · set 3 of 3", "Next · warm-up"
      fun justLogged(view: JustLoggedView, strings: Strings): String                           // "Set 2 logged · Just right", "Warm-up logged"
      fun plates(perSide: List<Double>, unit: String, strings: Strings, locale: Locale): String? // "25 kg a side · 20 + 5"; total only for 1 or 3+
      fun duration(seconds: Int, strings: Strings): String                                     // "45 s", "2 min", "2:30"
      fun clock(seconds: Long): String                                                         // "4:05", "1:02:03"
      fun eyebrow(focus: FocusView, strings: Strings): String                                  // "Drop set · Hamstrings", "Superset · Back"
      fun itemLine(view: NextExerciseView, unit: String, strings: Strings, locale: Locale): String   // "3 × 8 · 60 kg"
      fun otherStatus(row: OtherRow, strings: Strings): String                                 // "Skipped", "2 of 3 sets"
      fun heat(view: HeatExplanationView, fahrenheit: Boolean, strings: Strings): String
      fun temperature(shown: Int, fahrenheit: Boolean): String                                 // "190°F"
  }
  object SummaryText {
      fun eyebrow(title: String, day: String, strings: Strings, locale: Locale): String        // "Upper A · done · Wed 10 Dec"
      fun minutesLine(screen: SummaryScreen, strings: Strings): String                         // "3 under plan", "on plan", "minutes"
      fun setsLine(screen: SummaryScreen, strings: Strings): String                            // "sets · all 18 done", "sets · 14 of 18"
      fun liftedLine(change: Int?, strings: Strings): String                                   // "lifted · +4%", "lifted · same as last time"
      fun lifted(view: LiftedView, locale: Locale): String
      fun bestCaption(view: MovedView, strings: Strings, locale: Locale): String               // "Est. 1RM · 70 × 9 best set"
      fun strengthCaption(view: StrengthMoveView, strings: Strings): String                    // "Intermediate · 19 points to Advanced"
      fun next(name: String, day: String?, strings: Strings, locale: Locale): String           // "Next: Lower B on Friday"
  }
  ```
  - Dates and day names use `textLocale()` (P52). Numbers use the device's locale through `LoadText`'s cached formats: one digit for estimates, two for loads.

- [ ] **Step 1: Write the failing tests.**
  - `ContractTest`:
    - each new file decodes and encodes back;
    - `kotlinHasNoFieldTheFilesLack` takes the union of each type's keys across every file it appears in;
    - `noDtoHasADefault` (an M2a carry) walks the descriptors from the roots (`AppStatus`, `TodayScreen`, `OnboardingRequest`, `OnboardingScreen`, `LiveSessionScreen`, `SessionRequest`, `FinishRequest`, `FinishResult`, `SummaryScreen`, `SwapRequest`, `SwapScreen`, `DebugSession`, and M1's `SessionScreen` for Wear), so a new DTO can't be missed. It fails on any element where `isElementOptional` is true.
  - `LiftAppModelTest`, with a fake `RestAlarm` that records calls in order beside the fake bridge's:
    - `aRestSetsTheAlarm`, and `aScreenWithNoRestCancelsIt`;
    - `finishCancelsTheAlarmBeforeSwift`: the recorder's order is `cancel`, then `finishSession`;
    - `aFailedFinishSetsTheAlarmAgain`;
    - `discardCancelsTheAlarm`;
    - `aFailedReadWhileReadyKeepsReady` (P77): `state` stays `Ready`, and `problems` emits once;
    - `aFailedReadBeforeReadyIsFailed`, as M2a had it;
    - `aSessionAnswerMovesTheStatus`.
  - `LiveSessionViewModelTest`:
    - `requestsGoOneAtATimeInOrder`: three `send`s with the bridge held land in order;
    - `aSecondFinishWhileOneIsOutIsIgnored`;
    - `theRestsEndAsksAgain`, with a test clock: one more `show` at `endsAt + 50`;
    - `theMobilityQuestionAsksEachMinute`;
    - `noSessionEndsThePage`;
    - `anEndedSessionOpensItsSummary`;
    - `aFailureShowsTryAgain`.
  - `SummaryViewModelTest`: `pullsItsSummary` and `aFailureShowsTryAgain`.
  - `TodayViewModelTest`: `pickingALengthPullsThatPlan`, `startOpensTheSession`, `aSecondStartWhileOneIsOutIsIgnored`, and `thePickSurvivesTheHandle`.
  - `LiveTextTest` (`XmlStrings`, `Locale.UK`). These are iOS's strings for the same facts:
    - `FormatTests.styledSetsReadOnOneLine`'s lines;
    - `missedWithNoPartsReadsAsOneSet`;
    - `durations` (45 s, 2 min, 2:30, 1:00);
    - "25 kg a side · 20 + 5", "45 kg a side" (three plates);
    - each header label, and "· last time 80 kg × 5";
    - "Next · drop set · set 3 of 3", "Next · warm-up";
    - "Set 2 logged · Just right", "Set 3 logged · 9 reps";
    - "Drop set · Hamstrings", "Main lift · Chest";
    - "2 of 3 sets", "1 of 1 set";
    - the four heat explanations;
    - "190°F".
  - `SummaryTextTest`:
    - "3 under plan", "2 over plan", "on plan", "minute";
    - "sets · all 18 done", "sets · 14 of 18";
    - "lifted · +4%", "lifted · −3%", "lifted · same as last time";
    - "Est. 1RM · 70 × 9 best set", "Est. 1RM · 9 best set";
    - "Intermediate · 1 point to Advanced";
    - "Next: Lower B on Friday".
  - `LoadTextTest`: `aFormatIsMadeOncePerLocale`, by identity across two calls.
  - `LiftAppDeviceTest`. Each test uses its own store file in `noBackupFilesDir`, with its live file, both deleted after.
    - `aSessionSurvivesANewHandle`: start, log two sets, close, reopen, and the same set is in front.
    - `aSessionFinishedInTokyoStaysOnItsDayOnALosAngelesPhone` (an M1 carry). `DeviceZone.apply("America/Los_Angeles")`, then start and finish with `zoneId = "Asia/Tokyo"` at 2026-06-09T20:00Z. The record's day, read back through the summary's `day`, is `2026-06-10`.
    - `reopeningKeepsAFinishedSession`: the M1 store test's round trip, now through `LiftApp`.
    - `aCommaLoadReadsOnTheDevice`: "82,5" gives 82.5 through Foundation-free `TypedNumber` on Android.
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → compile errors.
- [ ] **Step 3: Implement it**, and delete the M1 store path. `LiftApplication` passes `RestAlarm.None` until Task 11.
- [ ] **Step 4: Run the checks.**
  - `STRICT=1 Scripts/build.sh android-bridge-test` → pass.
  - `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest :design:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected :lift:app` → pass.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Commit.** "Bring Android's session into Kotlin: its contract, the model's calls, the rest alarm's seam, the ViewModels and their words".

Apple: none.

---

### Task 8: Compose — Today's start, the session page and navigation

Today gets three things: Start session, Short on time and an in-progress Resume. The session page opens over it, and Back minimizes it (P82). The page holds:
- the top bar: minimize, the title, the clock, "exercise N of M", the menu and the strip of thin rulers;
- the focused exercise and its set list;
- the next exercise;
- the whole session.

The dock is a slot that Task 9 fills; this task shows its kind's title only. The root shows a failed read while Ready as a snackbar (P77).

**Files:**
- Modify: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/`:
  - `MainScreen.kt`:
    - `@Serializable data object SessionKey : NavKey` and `@Serializable data class SummaryKey(val id: String) : NavKey`;
    - Today's `OpenSession` pushes `SessionKey` unless it's on top;
    - a waiting `status.summary` pushes `SummaryKey` once per id (P76), and the summary entry shows Task 10's page;
    - until then, the entry pops itself.
  - `RootScreen.kt`: a `SnackbarHost` for `model.problems` ("Couldn't read your data.", with Try again calling `refresh()`).
  - `today/TodayPage.kt`:
    - the hero's Start session (`today.startSession`);
    - Short on time with its chips (`today.minutes<N>`, selected state, a fingertip's 48 dp), wrapping under the question at font scale ≥ 1.5;
    - "In progress", "N% done" and Resume session (`today.resumeSession`).
  - `LaunchArguments.kt`: `uiTesting`, `startSession`, `sessionAt` and `gymSauna`; `-sampleSession` goes (P72).
  - `MainActivity.kt`:
    - after `-skipOnboarding`, `model.debugSession(...)`;
    - the first back stack is `[TodayKey, SessionKey]` with `-startSession`, or `[TodayKey, SummaryKey]` with `-sessionAt summary`;
    - `-uiTesting` implies `-inMemoryStore`.
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/session/{SessionPage,SessionTopBar,FocusedExercise}.kt`
- Modify: `Android/design/src/main/kotlin/dev/svindland/stadig/design/Components.kt`: `InkStepper` (− value +, 72 dp tall, the value tappable to type). Create `res/drawable/{ic_chevron_down,ic_more}.xml` (P83).
- Delete: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/SampleSessionScreen.kt` and `src/androidTest/.../SampleSessionScreenTest.kt`.
- Modify: `Scripts/android.sh`. `android_shot` takes `SIZE=foldable|tablet`: it sets `wm size` and `wm density` to the Pixel 9 Pro Fold's inner screen or the Pixel Tablet, read once from `avdmanager list device -c` and the device definitions and written as constants with that source. It resets them in its trap, as it does the font scale (P80).
- Test: `Android/design/src/test/.../RulerTest.kt` (an M1 carry: ThinRuler is 6 dp with no ticks; `rulerDrawsTicks(0, THIN_RULER_HEIGHT)` is false; the strip's fractions are clamped); `Android/lift/app/src/test/.../LaunchArgumentsTest.kt`; `Android/lift/app/src/androidTest/.../{SessionPageTest,TodayPageTest,FirstRunTest}.kt`

**Interfaces:**
- Consumes: Task 7's `LiveSessionViewModel`, `TodayViewModel.start`/`pick`/`events`, `LiftAppModel.problems`, `LiveText`, and the contract types.
- Produces:
  ```kotlin
  data class LaunchArguments(val inMemoryStore: Boolean, val onboardingStep: String?, val skipOnboarding: Boolean,
                             val uiTesting: Boolean, val startSession: Boolean, val sessionAt: String?, val gymSauna: Boolean,
                             val sessionSheet: String?)   // sessionSheet: Task 10 reads it
  @Composable fun SessionPage(viewModel: LiveSessionViewModel, onMinimize: () -> Unit, onEnded: (Ended) -> Unit, modifier: Modifier = Modifier,
                              dock: @Composable (LiveView) -> Unit, sheets: @Composable (LiveView) -> Unit)
  ```
  - The page is a column centred at 560 dp at every width (P80). That's the width `RootScreen` and `TodayPage` each keep as a private `MAX_CONTENT_WIDTH`; the session files keep their own the same way. The dock sits at the bottom, inside the safe drawing insets. The content scrolls above it.
  - `BackHandler` and predictive back minimize.
  - Tags:
    - the page `session.screen`, minimize `session.minimize`, the menu `session.options`;
    - the notes `session.notes`, each logged set's row `session.loggedSet`, each other row's menu `session.itemOptions`;
    - Try again `session.retry` (an M1 carry: a screen test now reaches it).
  - The strip has Android's own tag `session.strip`, with a `ProgressBarRangeInfo` of `progress`.
  - The menu offers Add a set, Do separately (`session.splitSuperset`), Straight sets instead (`session.straightSets`) and Skip exercise, by `options`. Swap, Finish now and Discard come in Task 10. Weight steps, About this exercise and Floor mode aren't shown (P57).
  - A row's menu offers Do this now, Add a set, Do separately, Straight sets instead and Skip.

- [ ] **Step 1: Write the failing tests.**
  - `RulerTest`: `aThinRulerHasNoTicks` and `itsHeightIsSixDp`.
  - `LaunchArgumentsTest`:
    - `sessionArgumentsReadIOSNames`: `-startSession -sessionAt rest -gymSauna`;
    - `uiTestingIsInMemory`;
    - `sampleSessionIsGone`: `-sampleSession` is an unknown argument, ignored.
  - `TodayPageTest`:
    - `startOpensTheSession`;
    - `shortOnTimeChangesThePlan`: tap `today.minutes30`, and the hero's minutes read 30 or less;
    - `aSessionRunningShowsResume`.
  - `SessionPageTest` (device, ActivityScenario with `-uiTesting -skipOnboarding -startSession`):
    - `thePageShowsTheFirstLift`: `session.screen` is shown, and the title is today's;
    - `backMinimizesAndTodayResumes`: `pressBack()`, then `today.resumeSession` opens the same session;
    - `aFailedPullShowsTryAgain`: through a bridge wrapper that fails the first `session` call, as `TodayPageTest`'s does; `session.retry` recovers;
    - `skipExerciseMovesOn`;
    - `theStripCountsProgress`;
    - `atTwiceTheFontNothingIsCutOff`: `FONT_SCALE` 2.0 through the configuration, and the title, the eyebrow and the first set row are fully shown.
  - `FirstRunTest`: unchanged cases still pass. `backFromTodayLeavesTheApp` keeps P55's check.
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run the checks.**
  - `Scripts/build.sh android-gradle :design:testDebugUnitTest :lift:app:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected :lift:app` → pass.
  - Run `Scripts/build.sh android-gradle :lift:app:installDebug`. Then take `Scripts/build.sh android-shot t8-today -skipOnboarding`, `android-shot t8-session -skipOnboarding -startSession`, `SIZE=foldable` and `SIZE=tablet` of the session, and `FONT_SCALE=2.0` of both. Read them.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Commit.** "Start, minimize and resume Stadig Lift's session on Android, with its page over Today".

Apple: none.

---

### Task 9: Compose — the dock

The bottom of the session, as iOS's `BottomPanel`. It shows exactly one of these:
- the logger;
- the rest;
- the mobility question;
- every set done.

**Files:**
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/session/{Dock,SetLogger,SetPartsRow,RestPanel,HeatDock}.kt`
- Modify: `session/SessionPage.kt` (the dock slot), `res/values/strings.xml`
- Test: `Android/lift/app/src/androidTest/.../DockTest.kt`

**Interfaces:**
- Consumes: Task 5's `DockView`, `LoggerView`, `RestView` and `JustLoggedView`; Task 6's `PartsView`, `ConditioningView` and `HeatView`; Task 7's `LiveText` and `LiveSessionViewModel.send`; Task 8's `InkStepper`.
- Produces: `@Composable fun Dock(live: LiveView, typedInvalid: Boolean, send: (SessionRequest) -> Unit, onFinish: () -> Unit)`, wired into `SessionPage`'s slot. `onFinish` opens Task 10's feedback sheet; until then it calls nothing and the button isn't shown.

**The logger.**
- The header eyebrow is `LiveText.header`, with the plates on the right; it stacks at font scale ≥ 1.5.
- Strength controls:
  - the load is an `InkStepper`: `logger.load`, `logger.loadLess`, `logger.loadMore`, and on a tap `logger.loadField` and `logger.loadSet`, typed with the decimal keyboard (P47);
  - the reps: `logger.reps`, `logger.repsLess`, `logger.repsMore`, `logger.repsField` and `logger.repsSet`;
  - a refusal shows under the field, as `InkTextField`'s error semantics.
- A styled set has `SetPartsRow`: `logger.part.<n>`, `logger.part.<n>.load`, `logger.addBurst` and `logger.removeBurst`. A guessed drop reads "about 8".
- The buttons depend on the set:
  - a warm-up has Done (`logger.done`);
  - a rep-out has "Log N reps" (`logger.logRepOut`);
  - otherwise the line "How did it feel? One tap logs the set and starts your rest." (the styled set's own line when styled) is left out at font scale ≥ 1.5, and the three ratings follow: `logger.ratingGreen` Easy, `logger.ratingOrange` Just right filled with the accent, and `logger.ratingRed` Missed.
- Missed, at or above the target, opens a bottom sheet: "How many did you get?", with `missed` as "N reps" rows and "Missed reps are just data. The next set adjusts."
- Timed work has `logger.startTimer` ("Start 45 s"), then a countdown and Done (`logger.done`). Untimed holds show "8 reps" or "8 reps each side".
- Conditioning shows its summary, Start (`logger.startTimer`), a count-up and Done (`logger.done`). There's no heart rate line (P57).
- The sauna:
  - the thermometer: "Thermometer · optional", Cooler and Hotter, and a tap types the reading;
  - "Aim for N min" and the explanation;
  - Start N min (`heat.start`), a countdown, and Done (`heat.done`);
  - then "How was it?" with `heat.ratingGreen` "Easy / Could stay longer", `heat.ratingOrange` "Just right / Ready to leave" and `heat.ratingRed` "Too much / Left early or felt rough";
  - "Leave whenever you feel dizzy or unwell, and drink water afterwards."

**The rest.**
- The eyebrow: "Rest · Set 2 logged", with Undo (`rest.undo`) when the set can be undone.
- The engine's message.
- The countdown as a numeral, from `endsAtMillis` minus a one-second ticking clock (`rest.clock`, Android's own tag). It's display only, and it stops at 0:00 (P68).
- A ruler draining from `startedMillis` to `endsAtMillis`.
- −15 (`rest.less`), +15 (`rest.more`) and Skip (`rest.skip`), with TalkBack labels "Fifteen seconds less", "Fifteen seconds more" and "Skip rest".
- "Use the rest" and the drill's name (`rest.filler`), as text (P57).
- The next set: `LiveText.nextSet`, the exercise when another's, the target set large with "+" for a rep-out, "· as many as you can", and the plates.

**The mobility question.** The eyebrow "Mobility", the engine's words, then Do it (`session.mobilityDoIt`) and Skip (`session.mobilitySkip`).

**Every set done.** "Every set is done", with Undo (`session.undo`) and Finish session (`session.finish`).

- Every request names its `itemID` and `setID` from the view it was drawn from (P63).
- The rating buttons announce the engine's message, or "Logged", through a polite live region, as iOS's announcement.

- [ ] **Step 1: Write the failing tests.** `DockTest` (device, ActivityScenario with `-uiTesting -skipOnboarding -startSession` plus the point):
  - `aRatingStartsTheRest` (`-sessionAt set`): `logger.ratingOrange`, then `rest.clock` is shown with 2:xx.
  - `aDoubleTapOnARatingLogsOneSet` (`-sessionAt set`): two quick clicks, and the rest's eyebrow says "Set 1 logged".
  - `missedAsksHowMany`: Missed opens the sheet; "5 reps" logs 5.
  - `stepsMoveTheLoad`: `logger.loadMore` changes the shown load to the gym's next.
  - `aCommaLoadUnderNorwegianLogsThatLoad`. With the configuration's locale nb-NO (as `TodayPageTest` does), type "82,5" into `logger.loadField` and press `logger.loadSet`. The load shows "82,5 kg", and the set logged shows 82,5 in its row.
  - `aRefusedLoadSaysSo`: "82,5,0" shows the refusal, and the load is unchanged.
  - `undoInTheRestOpensTheSetAgain` (`-sessionAt rest`).
  - `skipEndsTheRest` (`-sessionAt rest`).
  - `aRecreateMidRestKeepsTheRest` (`-sessionAt rest`). Read `rest.clock`, call `scenario.recreate()`, and `rest.clock` reads no more than before and within 3 s of it. `rest.undo` is still shown.
  - `aFoldMidRestKeepsTheRest` (`-sessionAt rest`). Through `UiAutomation.executeShellCommand`, set `wm size` and `wm density` to Task 8's foldable values, wait for the recreate, and assert as above. Reset both in `finally`.
  - `theMobilityQuestionDoIt` (`-sessionAt mobility`).
  - `aDropSetShowsItsDrops` (`-sessionAt drop-set`): `logger.part.1` shows "about".
  - `theSaunaLogsARating` (`-gymSauna -sessionAt heat`): `heat.start`, `heat.done`, `heat.ratingOrange`, and the dock moves on.
  - `everySetDoneShowsFinish`: through skips, `session.finish` is shown.
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-connected :lift:app`.
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run the checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected :lift:app` → pass.
  - `android-shot` of `-sessionAt set`, `rest`, `mobility`, `rest-pause`, `drop-set`, and `heat` with `-gymSauna`; then `set` and `rest` at `FONT_SCALE=2.0` and with `NIGHT=yes`. Read each one.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Commit.** "Log sets, rest, and answer the mobility question in Android's session dock".

Apple: none.

---

### Task 10: Compose — sheets, finishing and the summary, with the session-loop UI test

**Files:**
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/session/{FeedbackSheet,SwapSheet,EditSetSheet,SummaryPage}.kt`
- Modify:
  - `session/SessionPage.kt`, `session/SessionTopBar.kt` and `session/FocusedExercise.kt`: Swap (`session.swap`), Finish now (`session.finishNow`) and Discard session (`session.discard`), with the confirm `session.confirmDiscard`;
  - `MainScreen.kt`: the summary entry, and `-sessionSheet`;
  - `res/values/strings.xml`.
- Test: `Android/lift/app/src/androidTest/.../{SessionSheetsTest,SummaryPageTest,SessionLoopTest}.kt`

**Interfaces:**
- Consumes: Task 7's `LiveSessionViewModel.finish`, `swapOptions`, `SummaryViewModel` and `SummaryText`; Task 5's `SummaryScreen`; Task 6's `EditView` and `SwapScreen`.
- Produces: `@Composable fun SummaryPage(viewModel: SummaryViewModel, onDone: () -> Unit, modifier: Modifier = Modifier)`.

**The feedback sheet** is a `ModalBottomSheet`, as iOS's `FeedbackSheet`. Its picks are saveable view state:
- the energy, 1 to 5: Drained, Low, OK, Good, Great (3 to start);
- the soreness, 0 to 3: None, A little, Sore, Very (1 to start);
- the joints from `live.joints` (`feedback.joint<Suffix>`, the suffix from the raw value as iOS's `identifierSuffix` makes it);
- "Back to the session" (`feedback.back`) and Save session (`feedback.save`).

Save calls `finish`. `Ended.Summary` replaces `SessionKey` with `SummaryKey`; `Ended.Gone` pops to Today.

**The swap sheet:**
- the heading;
- the search (`swap.search`), which asks `swapOptions` after 150 ms;
- the rows (`swap.option`), each a name with its reason;
- Cancel (`swap.cancel`).

A pick sends `swap` and closes the sheet.

**The correction sheet** shows while `screen.edit` is set, so a recreate keeps it, with Swift's numbers (Review Focus 3):
- the eyebrow "Correct a set" and the exercise;
- Weight (`editSet.load`, with Less, More, Field and Set as the logger has them);
- Reps (`editSet.reps`);
- the ratings for a work set;
- the parts (`editSet.part.<n>`);
- "Tap a number to type it.";
- Save (`editSet.save`) and Cancel (`editSet.cancel`).

A logged row (`session.loggedSet`) sends `editOpen`.

**Discard** asks with a bottom sheet: "Discard this session?" and "Nothing from it will be saved.", then Discard (`session.confirmDiscard`). It sends `discard`; the alarm is cancelled first (Task 7).

**The summary:**
- the eyebrow;
- "What this session taught us";
- the three numbers (minutes, sets, and what was lifted or the discipline rate), each with its line;
- What moved (`summary.moved`): each best as "before →" and the after measure with its caption, then Strength with its ruler from `fromFraction` to `toFraction` and its "+N today";
- the lessons (`summary.lessons`): a dot in the tone's colour, the title and the detail;
- "Next: …";
- Done (`summary.done`).

"Every set" isn't shown (P57).

**`-sessionSheet feedback|swap|edit`** (with `-startSession`; `edit` with `-sessionAt rest`) opens that sheet on launch, as iOS does. For `edit` the page sends `editOpen` for the set just logged.

- [ ] **Step 1: Write the failing tests.**
  - `SessionSheetsTest` (device):
    - `finishNowSavesTheSession` (`-sessionAt rest`): `session.options`, then `session.finishNow`, then `feedback.save`, and `summary.done` is shown.
    - `finishingWithNothingLoggedGoesToToday`: `today.screen` shows, and no summary.
    - `discardAsksThenDiscards`.
    - `aSwapReplacesTheExercise`: `session.swap`, then the first `swap.option`, and the focus shows its name with "Instead of".
    - `theSwapSearchFilters`.
    - `aCorrectionChangesTheLoggedSet` (`-sessionAt rest -sessionSheet edit`): `editSet.repsLess`, then `editSet.save`, and the row's reps are one less.
    - `anOpenCorrectionSurvivesARecreate`: open, `editSet.repsLess` twice, `recreate()`, and the sheet shows the reps two less.
  - `SummaryPageTest`:
    - `theSummaryShowsWhatItTaught` (`-startSession -sessionAt summary`): `summary.lessons` is shown, and the minutes numeral matches the screen.
    - `doneGoesToToday`.
  - `SessionLoopTest`: **the one UI test for the session loop**, with `-uiTesting -skipOnboarding`.
    1. `today.startSession`.
    2. Log each warm-up of the first lift with `logger.done`, skipping each rest with `rest.skip`.
    3. Rate the first work set `logger.ratingOrange`.
    4. Check that `rest.clock` shows, then undo with `rest.undo`; the same set is in front again.
    5. Rate it again, then `rest.skip`.
    6. `session.options` → `session.finishNow` → `feedback.save`.
    7. `summary.done`.
    8. `today.screen` shows, and the hero no longer says "In progress".
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run the checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected :lift:app` → pass.
  - `android-shot` of the three sheets (`-sessionSheet …`), the discard confirm, and the summary (`-sessionAt summary`), each at `FONT_SCALE=2.0` too. Read each one.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Commit.** "Finish, correct, swap and discard in Android's session, and show what it taught".

Apple: none.

---

### Task 11: The rest-end notification

When a rest ends and Stadig Lift isn't on screen, the phone says "Rest's up", with "Next: Bench Press" (Ruling P69). Notifications are asked for at the first Start (P71). The alarm follows the screen and never outlives its session (P70).

**Files:**
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/rest/RestAlarms.kt` (`AlarmManagerRestAlarm : RestAlarm`, behind a small `AlarmClock` seam for JVM tests), `RestAlarmReceiver.kt`, `AppForeground.kt` (the count of resumed activities), `NotificationAsk.kt`
- Modify:
  - `AndroidManifest.xml`:
    - `POST_NOTIFICATIONS` and `SCHEDULE_EXACT_ALARM`, and not `USE_EXACT_ALARM`;
    - the receiver, `exported="false"`.
  - `LiftApplication.kt`: the channel "Rest timer" (`rest`, importance high, sound on), made in `onCreate`; `AlarmManagerRestAlarm` passed to `LiftModels`, or `RestAlarm.None` under `-uiTesting`.
  - `MainActivity.kt`: `AppForeground` in `onResume` and `onPause`.
  - `today/TodayPage.kt`: the ask at Start.
  - `res/values/strings.xml`; create `res/drawable/ic_stat_rest.xml`.
- Test: `Android/lift/app/src/test/.../RestAlarmsTest.kt` (JVM); `Android/lift/app/src/androidTest/.../{RestAlarmReceiverTest,RestAlarmDeviceTest}.kt`

**Interfaces:**
- Consumes: Task 7's `RestAlarm` and `RestAlarmRequest`.
- Produces:
  ```kotlin
  /** AlarmManager's calls, so the decisions are testable on the JVM. */
  interface AlarmClock {
      fun canScheduleExact(): Boolean
      fun setExact(atMillis: Long, operation: PendingIntent)       // setExactAndAllowWhileIdle(RTC_WAKEUP, …)
      fun setInexact(atMillis: Long, operation: PendingIntent)     // setAndAllowWhileIdle(RTC_WAKEUP, …)
      fun cancel(operation: PendingIntent)
  }
  class AlarmManagerRestAlarm(private val context: Context, private val clock: AlarmClock, private val record: SharedPreferences) : RestAlarm
  class RestAlarmReceiver : BroadcastReceiver()
  object AppForeground { fun resumed(); fun paused(); val inFront: Boolean }
  /** Asks for POST_NOTIFICATIONS at the first Start on API 33+, once per install; never under -uiTesting. */
  @Composable fun rememberNotificationAsk(arguments: LaunchArguments): () -> Unit
  ```
  - One `PendingIntent` (request code 0, `FLAG_IMMUTABLE | FLAG_UPDATE_CURRENT`) carries `sessionId`, `endsAtMillis`, and the title and text from `strings.xml`: "Rest's up", and "Next: %1$s" when `upNext` is set.
  - `set` records `sessionId|endsAtMillis` in `record`, then schedules: exact when `canScheduleExact()`, else inexact. `cancel` clears the record, then cancels.
  - The receiver posts only when the intent's pair equals the record and `AppForeground.inFront` is false. It clears the record either way. The notification uses channel `rest`, `ic_stat_rest`, category `CATEGORY_ALARM`, auto-cancel, and a tap that opens `MainActivity`.

- [ ] **Step 1: Write the failing tests.**
  - `RestAlarmsTest` (JVM, over a fake `AlarmClock` and an in-memory `SharedPreferences` stand-in):
    - `exactWhenAllowed`;
    - `inexactWhenNot`;
    - `setRecordsWhatItSet`;
    - `cancelClearsTheRecordFirst`;
    - `aNewRestReplacesTheOld`: one operation, set twice, holds the later end.
  - `RestAlarmReceiverTest` (device; calls `onReceive` directly, with POST_NOTIFICATIONS granted through `UiAutomation`):
    - `aMatchingAlarmPostsInTheBackground`;
    - `aStaleAlarmPostsNothing`: another session id, another end, or a cleared record;
    - `nothingIsPostedWhileTheAppIsInFront`.
  - `RestAlarmDeviceTest`. Exact alarms are allowed through `appops set dev.svindland.stadig.lift SCHEDULE_EXACT_ALARM allow` in setup and reset after.
    - `aRestEndPostsTheNotificationInTheBackground`. Through `LiftAppModel` over a real bridge in memory, start and log a set with a rest shortened to end 3 s ahead (a `restLess` to the floor, then the real end). Within 10 s, `NotificationManager.activeNotifications` holds "Rest's up".
    - `nothingIsPostedAfterTheSessionEnds`: the same, then `finish` at once; after 10 s there's no notification.
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run the checks.**
  - `Scripts/build.sh android-gradle :lift:app:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL. Lint's exact-alarm and permission checks pass without suppression.
  - `Scripts/build.sh android-connected :lift:app` → pass.
  - `Scripts/build.sh android-gradle checkAllowedGroups` → pass, with no new library.
  - By hand on the emulator: start a session, log a set, and press Home. "Rest's up" arrives at the rest's end. Tapping it opens the session. Note in the report whether the alarm was exact.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Commit.** "Tell the person on Android when a rest is up, and never after the session ends".

Apple: none.

---

### Task 12: The M2b gate

**Files:**
- Modify: `agent-docs/decisions.md`: an entry, "Android M2b: the session", with Rulings P57–P83 below. Each says what was decided, why, and what it costs if wrong. P56 is the controller's and is in the run's ledger. If `decisions.md` doesn't have it yet, add it beside them, worded as the ledger has it.
- Modify: `agent-docs/verification.md`:
  - what ran, what was looked at and with which shots, and what wasn't run;
  - the iOS Watch's nil-load check (Task 2, Step 6);
  - whether the rest alarm was exact on the emulator;
  - the owner's items: the stair-machine name, a real phone (the rest notification in Doze, a real fold), Play Console, one TalkBack pass, and Android 14+'s exact-alarm setting.
- Modify:
  - `docs/lift.md`:
    - Android's launch arguments (`-uiTesting`, `-startSession`, `-sessionAt`, `-sessionSheet feedback|swap|edit`, `-gymSauna`), with `-sampleSession` gone;
    - what Android leaves out for now (P57), and where each comes.
  - `docs/android.md`:
    - the session (the handle, the draft, the live file, restore, ending), the rest alarm and its permissions;
    - Android's own test tags (`rest.clock`, `session.strip`), and `android-shot`'s `SIZE`.
  - `docs/android.md`: a device-test run fails when a module ran no tests or left no results (Task 1), with `android_connected_counts` for runs that don't go through `android-connected`, such as Wear's.
  - `docs/ci-cd.md`: the device-test step fails on a run that ran nothing, so a green device step means tests ran.
  - `docs/package-tests.md`: the new LiftEngine and LiftCore suites.
  - `docs/architecture.md`: LiftEngine's new jobs (the live session's rules, the summary's facts, the sample lifter).
  - `CLAUDE.md` and `CONTRIBUTING.md`, in Commands: `android-shot`'s `SIZE`, and on `android-connected`'s line, that it fails when a module ran no tests.
  - No CHANGELOG line: nothing someone using the Apple apps sees changed.

- [ ] **Step 1: Swift.**
  - `Scripts/build.sh lint` → clean.
  - `STRICT=1 Scripts/build.sh test` → every package passes.
  - `STRICT=1 Scripts/build.sh android-bridge-test` → pass.
- [ ] **Step 2: Android.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-packages` → builds.
  - `Scripts/build.sh android-test` → every package under both zones, LiftEngine's new suites among them.
  - `Scripts/build.sh android-connected` → pass, and it prints a count above zero for `:swift` and for `:lift:app`. Record both counts.
  - The Wear device test → pass. Wear still runs M1's sample (P74). That run doesn't go through `android-connected`, so check its count by hand:
    1. Remove `Android/lift/wear/build/outputs/androidTest-results/connected`.
    2. Run Wear's test as `docs/android.md` says.
    3. Run `zsh Scripts/android.sh android_connected_counts :lift:wear`. It must print a count above zero.
  - `Scripts/build.sh android-size` → record each ABI's download next to M2a's (arm64 28.3 MB).
- [ ] **Step 3: Apple.**
  - `Scripts/build.sh unit lift` and `unit macro` → TEST SUCCEEDED.
  - `ONLY=AppUITests Scripts/build.sh ui lift` → pass.
  - `Scripts/build.sh ios`, `watch`, `macro`, `macro-watch`, `mac lift`, `mac macro`, `vision lift` and `vision macro` → BUILD SUCCEEDED, no warnings.
- [ ] **Step 4: Look at it on the emulator.** `SHOT_DIR=.superpowers/sdd/2026-12-11-android-apps/m2b-shots`. Take each of these on the phone, then with `SIZE=foldable` and `SIZE=tablet`:
  - Today with Start and Short on time (`-skipOnboarding`);
  - Today in progress;
  - the session at `-sessionAt lift`, `set`, `rest`, `mobility`, `rest-pause`, `drop-set`, and `heat` (with `-gymSauna`);
  - the three sheets and the discard confirm;
  - the summary.

  Then take `set`, `rest` and the summary at `FONT_SCALE=2.0` and with `NIGHT=yes`.

  Read each shot: nothing clipped at 200%, insets right, the Ink look, no dynamic colour, and the column centred at wide sizes. Then check by hand:
  - **The session.** Walk one through by hand on the phone: start, warm-ups, a rating, Missed, undo, a correction, a swap, finish.
  - **Process death.** Mid-set, after one step of the load, press Home and run `adb shell am kill dev.svindland.stadig.lift`. Reopen from Recents: the session page shows the same set, with the load as prescribed. Then force-stop and reopen cold: Today says Resume.
  - **The rest notification.** Press Home mid-rest: "Rest's up" arrives. Finish a session mid-rest: nothing arrives.
  - **Predictive back.** On the session page, Back minimizes it.
  - **Timings.** Time a logged set's round trip and the session's pull from `logcat`'s bridge timings. Record them; the notes' risk is a tap above 16 ms.
- [ ] **Step 5: Look at iOS** (the `run-app` skill). Check these read and behave as on `main`:
  - the session (`-seedSampleData -startSession -sessionAt set|rest|mobility|drop-set`);
  - the summary (`-sessionAt summary`);
  - Today's Short on time;
  - a relaunch mid-session.

  Take shots into the same folder.
- [ ] **Step 6: Review.**
  - A whole-part review of the M2b commits (superpowers:requesting-code-review).
  - Have it check that no Kotlin file decodes a record payload or calculates. The countdown's subtraction (P68) and the steppers' requests are the expected glue.
  - Have it check that every moved iOS function's body is the package's.
  - Fix what it finds.
- [ ] **Step 7: Commit the docs**, with explicit paths. Message: "Record M2b's rulings and checks".
- [ ] **Step 8: Push and watch CI.**
  - `git push origin claude/android-apps`.
  - `gh run watch <id> --exit-status` for ci.yml and android.yml on the head.
  - Then `gh workflow run android.yml --ref claude/android-apps`, and watch it: both emulator legs green, `SessionLoopTest` at API 31 among them.
  - In each leg's log, the device-test step's counts must be above zero for both modules. Check that `:lift:app`'s count is M2a's 35–37 plus this part's device tests.
- [ ] **Step 9: Report.**
  - The head commit, the green run ids, the sizes and the timings.
  - What wasn't run, and why.
  - The rulings, and the owner's items.
  - Whether M2b lands on `main` alone (Ruling M2.11).

---

## Rulings

Decisions made without the owner. Task 12 copies them into `agent-docs/decisions.md`.

- Ruling P57: M2b leaves these out, and doesn't show their controls (never a dead control):
  - Floor mode, the iPad's scoreboard and the desktop outline (sensors and wide layouts: M3);
  - Weight steps (the gym's settings: M2f);
  - About this exercise and the rest filler's link (the exercise page: M2d);
  - Every set (session detail: M2e);
  - heart rate, zones and the Watch (M4);
  - the ongoing rest notification and Live Updates (M3);
  - the resume bar over the tabs (with the tab bar: M2d).

  — The master plan and the planning notes put each in a later part, and each needs something that part brings. — Cost if wrong: someone on Android meets a shorter menu than on iOS until those parts land.
- Ruling P58: the session and its draft live in LiftCore's `LiftApp`. Kotlin holds no numbers: every ±, typed value, timer start and thermometer change is a bridge call answered with the whole screen. — The gym's steps, the styled parts that follow a weight, and the timers are rules; a draft in Kotlin would copy them. M2a measured a tap at about 2 ms. — Cost if wrong: a slow phone feels a stepper's lag. Batching steps is the fix.
- Ruling P59: every session change is in the live file before the call returns. A failed write leaves the session as it was and answers `.storage`. — A set the screen shows as logged is a set the file has, which is the point of the file. — Cost if wrong: on a full disk, logging stops with a problem where iOS would carry on in memory.
- Ruling P60: the draft (a changed load, reps or parts, a timer's start, the sauna's reading) isn't written to the file. After process death the set starts again from its prescription. — That's what an iOS relaunch does, and the live file stays the same format on both platforms. — Cost if wrong: a person re-steps a weight they had changed before the system killed the app.
- Ruling P61: the live file is `live-session.json` beside the store in `noBackupFilesDir`, with an unreadable one set aside beside it. An in-memory store has no live file. — It is iOS's name and rule, and `-inMemoryStore` keeps nothing between launches. — Cost if wrong: `-uiTesting` runs can't test process death; the device tests use a file store for that.
- Ruling P62: the live file is read on the handle's first call that has a moment. A session closed then takes that call's zone. — The window needs `now`, and the record needs a zone; `init` has neither. — Cost if wrong: none on one device. A flight between leaving a session and reopening the app files it in the new zone.
- Ruling P63: requests name their item and set, and Swift ignores one whose set isn't the one in front. The ViewModel sends requests one at a time, in order. — A double tap on a rating must log one set, not two in a row. — Cost if wrong: a step queued behind a log lands on the next set's draft. That's the right set, since the step was meant for whatever's in front.
- Ruling P64: session changes move `revision` without marking the records stale, and the session screen carries the status. — Today's hero ("N% done") follows without a second call or a needless re-read. — Cost if wrong: Today re-pulls once per logged set behind the page, which is cheap.
- Ruling P65: sessions logged on Android record their device as "Android". — iOS records a family name ("iPhone", "iPad"), not a model. — Cost if wrong: History says "Android" for phones and tablets alike, and the records keep it.
- Ruling P66: LiftCore's `TypedNumber` (P47's reader, moved out of onboarding) reads the session's typed load, reps and thermometer. The ranges and rounding are LiftEngine's `SessionEntry`. iOS keeps its own reading of the text. — One reader on Android, and the Apple apps' behaviour doesn't change. — Cost if wrong: iOS refuses "٨٢٫٥", which Android reads, until iOS adopts the reader.
- Ruling P67: set lines cross as facts (`SetLine` → `SetLineView`) and are worded by Kotlin's `LiveText`, whose JVM tests pin iOS's strings. — M2.3, and M1's `LoadView`, which this reuses. — Cost if wrong: a wording change is made twice, in `Format` and in `LiveText`.
- Ruling P68: the countdown's time left is display arithmetic on Swift's `endsAtMillis`. Whether a rest runs is Swift's (`activeRest(now:)`), asked again at its end. The mobility question's clock is asked again each minute. — iOS's view does the same subtraction, and its model wakes at the rest's end. — Cost if wrong: none found. The clock's last second shows 0:00 for up to 50 ms.
- Ruling P69: the rest-end notification is an AlarmManager alarm. It is exact (`setExactAndAllowWhileIdle`) when `canScheduleExactAlarms()`, else `setAndAllowWhileIdle`. `SCHEDULE_EXACT_ALARM` is declared; `USE_EXACT_ALARM` isn't (Play keeps it for alarm and calendar apps). M2b doesn't send the person to the alarms setting. — A rest needs its end on time. A foreground service is M3's, with the ongoing notification, which makes it exact everywhere. — Cost if wrong: on Android 14+, where the permission starts off, "Rest's up" can come late while the phone is idle. The screen's countdown is always right.
- Ruling P70: the alarm follows the screen: cancel, then set when a rest runs. Finish and discard cancel before Swift's call, and set again if the call fails. The receiver posts only for the alarm it was set as, and not while an activity is resumed. — iOS's `schedule(for:)` after every change, plus a guard against a stale alarm firing after the session ended. iOS shows nothing in the foreground. — Cost if wrong: none found.
- Ruling P71: POST_NOTIFICATIONS is asked at the first Start on API 33+, never under `-uiTesting`. A no changes nothing else, and the app doesn't ask again. — iOS asks when a session starts, once. — Cost if wrong: someone who said no must turn it on in Settings.
- Ruling P72: launch arguments come with iOS's names: `-uiTesting` (in memory, no permission prompts, no rest alarm), `-startSession`, `-sessionAt lift|set|rest|mobility|heat|summary|rest-pause|drop-set`, `-sessionSheet feedback|swap|edit` and `-gymSauna`. `-sampleSession` goes. LiftCore's `debugSession` ships in release builds, but only debug builds call it. — Screenshots and device tests need these states. A Swift `#if DEBUG` would vanish from the release-built bridge the debug APK uses. — Cost if wrong: a little debug code ships, unreachable.
- Ruling P73: the sample lifter (its performer, today's good day and the session points) moves into LiftEngine, compiled in every configuration. `seedIfEmpty`'s three weeks of history stays in iOS until M2e. — The session points are logic Android's debug builds need now. The seeded history matters to History and Progress, which are M2e's. — Cost if wrong: Android's summary shots in M2b show a first session (no What moved) rather than the sample lifter's fourth week.
- Ruling P74: the phone's M1 sample and store probe go: `SampleSessionScreen`, `-sampleSession`, `LiftStore`, `HistoryScreen`, `SampleSession+Store`, `RealStoreBridge`, their tests and `history-screen.json`. The Swift `SampleSession`, its DTOs and goldens, `SessionBridge` and `SampleSessionViewModel` stay for the Wear app until M4. — M2.6 said the sample goes when M2b replaces it. Wear isn't replaced until M4. — Cost if wrong: two session paths in the bridge until M4.
- Ruling P75: after process death, the summary page shows what the stored record says. The planned minutes and sets, Strength's move and the lessons worked out at the end are the handle's memory. — That's iOS's own fallback, and keeping the baseline would mean a new stored record. — Cost if wrong: a summary reopened after the system killed the app is thinner.
- Ruling P76: a summary waiting from a session closed on open crosses as `AppStatus.summary`, and MainScreen opens it once per id. — iOS shows that summary at launch. — Cost if wrong: none found.
- Ruling P77: a read that fails while Ready keeps Ready and the screen. The problem goes out once on `LiftAppModel.problems`, as a snackbar with Try again (an M2a carry). — A blip mid-session mustn't throw the person out of their workout. — Cost if wrong: a store that really broke shows a snackbar rather than the problem page until the next launch.
- Ruling P78: a non-finite amount in what a screen shows is `.storage`, not a trap (an M1 carry). — Bad data in the store or the file is a problem to show. — Cost if wrong: none found.
- Ruling P79: the sauna's reading, timer and done state are LiftCore glue (`HeatDraft`), and its rules are LiftEngine's `HeatEntry`, which iOS's view calls. — iOS keeps them as view state. The rules are what must be shared. — Cost if wrong: none found.
- Ruling P80: the session page at wider widths is the compact column centred at 560 dp, as Today is; the wide layout is M3's. Foldable and tablet shots, and the fold test, use the phone emulator with `wm size` and `wm density` set from the device definitions, not new AVDs. — The master plan puts the wide layouts in M3, and two more AVDs cost gigabytes and boot minutes per checkout. — Cost if wrong: no hinge posture is tested until a real foldable (the owner's) or M3's AVDs.
- Ruling P81: Short on time's pick is Today's view state (`SavedStateHandle`), and a fresh launch resets it, as iOS's `@State` does. Swift offers the options (`SessionLength.shortOnTime`). — iOS parity. — Cost if wrong: none found.
- Ruling P82: Back on the session page minimizes it, as iOS's chevron does. The session runs on behind Today. — Back mustn't end a workout. Discard is in the menu, behind a confirm. — Cost if wrong: none found.
- Ruling P83: the session's few marks (minimize's chevron, the menu's ellipsis, the notification's small icon) are vector drawables in the repo. — P49: no icon library. — Cost if wrong: none found.

## Carried items

| Carried item | From | Task |
|---|---|---|
| Real screens use `LiveSession.progress`, not the sample's count | M1a | 5 (`LiveView.progress`), 8 (the strip) |
| "0 kg" after a nil-load log; Task 6's "0 kg × 6" probe line | M1a | 2 (`aPickWeightSetNeverLogsANilLoad`) |
| The iOS Watch's nil-load check | M1a | 2 (Step 6), 12 (`verification.md`) |
| Non-finite amounts as a typed error | M1a | 5 (`aNonFiniteLoadIsAStorageProblem`, P78) |
| A `NumberFormat` per locale, not per call | M1a | 7 (`LoadText`) |
| `.perHand` at 0 kg | M1a | 3 (`perHandAtZeroKilograms`) |
| `SetPosition` single-set and fallback tests | M1a | 3 |
| `WatchFormat.setPosition`'s ternary | M1a | 3 |
| `LoadText.numeral`'s unreachable check | M1a | 7 |
| No screen test reaches `session.retry` | M1a | 8 (`aFailedPullShowsTryAgain`) |
| No ThinRuler tests | M1a | 8 (`RulerTest`, the strip) |
| `finish`'s doc comment and the empty-session discard rule in LiftEngine | M1b | 1 (`SessionEnding`) |
| An earlier second finish silently ignored | M1b | 5 (`finishingTwiceKeepsOneRecord`) |
| The device Tokyo test starting in Tokyo with the device in Los Angeles | M1b | 7 (`aSessionFinishedInTokyoStaysOnItsDayOnALosAngelesPhone`) |
| `strings()` builds a new object each recomposition | M2a Task 1 | 7 (`remember(resources)`) |
| `SampleSessionViewModel`'s KDoc reflow | M2a Task 1 | 7 |
| `LiftSnapshotTests` don't pin `gymForToday` under a life mode or the max-minutes cap | M2a Task 2 | 3 |
| `assertNoDefaults` is a hand-written list | M2a Task 6 | 7 (`noDtoHasADefault` walks the roots) |
| A transient read failure while Ready swaps the whole UI for the problem screen | M2a Task 10 | 7 (model), 8 (snackbar), P77 |
| The sample session goes (M2.6) | M2 notes | 7, 8 (P74) |
| `SampleData` as a sample lifter in LiftEngine | M2 notes, section 2 | 4 (the performer and points; `seedIfEmpty` to M2e, P73) |
| A device-test run that ran nothing passes: CI's `:swift` reported 0 tests after its test APK failed to install | Ruling P56 (the run controller's) | 1, Part A (`android_connected_counts`, probed by hand and in CI at Step A6); 12 (Wear's count, and the counts in CI's legs) |
