# Stadig on Android, M2a: the app model and first run — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stadig Lift on an Android phone opens its own store, walks a new person through onboarding to their assessment block, and shows Today's first cut, with every decision made by the same Swift code the iOS app now calls.

**Architecture:**
- **The first app-model moves.** The iOS `AppModel`'s reading rules, block generation, today's plan, onboarding's rules and Today's facts move into LiftEngine (and `OutcomeGoal.cardOrder` into SystemCore), as static rules and one value, `LiftSnapshot`. The iOS app calls them and behaves exactly as before.
- **One Swift handle.** LiftCore's `LiftApp` owns the store, the records and the analysis, and answers with screen JSON. Kotlin's `LiftAppModel`, owned by the `Application`, wraps it; screen ViewModels pull their JSON when its revision or day moves.
- **Kotlin proposes, Swift normalizes.** Onboarding's ViewModel sends the answers as they stand; Swift returns them normalized, with everything the step shows.
- **A shell on Navigation 3.** The root switches between onboarding and the main screen by the model's state. The main screen is a Navigation 3 back stack, which holds Today alone in this part.

**Tech Stack:** Swift 6.4.3 (Xcode's toolchain; the Swift SDK for Android), swift-java 0.7.0 (JNI), Kotlin 2.5.0, kotlinx.serialization 1.13.0, Compose BOM 2026.09.00, Navigation 3 1.2.2, lifecycle 2.10.0, Swift Testing, JUnit 4.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. These sections bind this part:
- "The app model in Kotlin" and "Threading";
- "Data on one device";
- "Screens" (the Ink look, edge-to-edge, predictive back, bottom sheets, 200% font, test tags);
- "Text".

Also read:
- the master plan, `docs/superpowers/plans/2026-12-11-android-apps.md` (M2);
- `docs/android.md` (the bridge, the contract, threads, the environment);
- M1b's plan, `2026-12-11-android-m1b-groundwork-store.md`, for the contract-file pattern.

**M2 is seven parts.** This is the first; `.superpowers/sdd/2026-12-11-android-apps/m2-planning-notes.md` has the split and the rulings behind it. M2b (the session) plans after this lands. Until then, the M1 sample session stays reachable in debug builds through `-sampleSession`.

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
- Errors become a small set of typed results the screens can show (`BridgeProblem`), never a crash.
- The Ink look from `:design`, never dynamic colour; edge-to-edge; predictive back; readable at 200% font.
- Each move out of an iOS app is a refactor with no change in behaviour.

For M2a (the planning notes' rulings):
- **Text (Ruling M2.3).**
  - Labels and details a package defines (`OutcomeGoal.label`, `EquipmentAccess.detail`, `Apparatus.label`), engine sentences (`SessionLength.summary`, plan notes) and exercise names cross from Swift as strings.
  - Copy the iOS views write lives in `strings.xml`. That includes `focusDetail`, `shortDetail` and the sentences iOS assembles from facts.
  - Kotlin fills those sentences from facts Swift decides: numbers, enum names and chosen names.
  - Sentences assembled from facts are built in `:lift:shared` (`OnboardingText`, `TodayText`). Their JVM tests pin iOS's English for the same facts.
- **Typed numbers.** What the person types crosses as text, and Swift parses it in the locale Kotlin names (`Locale.getDefault().toLanguageTag()`). Kotlin converts no units.
- **Contract DTOs have no default values.** An optional is nullable, and a missing key decodes as null (`BridgeJson`). Every DTO has a golden file in `Android/bridge/Contract/`. Swift's `ContractTests` and Kotlin's `ContractTest` both read it, and Kotlin's also checks that its field names are the file's keys.
- **Debug launch arguments are read only when `BuildConfig.DEBUG`.** They come from the intent's string-array extra `args`, with iOS's names: `-inMemoryStore`, `-onboardingStep <step>`. Android adds `-skipOnboarding` and `-sampleSession`.
- **The iOS `AppModel`'s internal API keeps its signatures.** Its tests call `completeOnboarding`, `generate`, `generatorInput`, `plan(minutes:)` and `weekStrip`, and `HeroLine` stays.

From CLAUDE.md:
- Swift 6 strict concurrency. Zero warnings. `Scripts/build.sh lint` clean. Lint `warningsAsErrors` and ktlint clean.
- Swift Testing; deterministic tests (fixed dates, fixed zones).
- No `*.xcodeproj` edits by hand.
- A change to an app's screens builds for every platform it runs on, and gets looked at in the running app.
- Commits go through this worktree's own index, with explicit paths only. End every commit message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Rulings this part proposes

Task 11 writes these into `agent-docs/decisions.md`, each with what it costs if wrong (the notes have the options weighed):
- **M2.1** One process-wide Swift `LiftApp` handle. Kotlin pulls screen JSON when its revision or day moves.
- **M2.2** App-model logic moves as static rules and `LiftSnapshot`. iOS's `AppModel` keeps its storage and its saving.
- **M2.3** The text rule above.
- **M2.4** Onboarding: Kotlin proposes and Swift normalizes. Measurements cross in centimetres and kilograms, with Swift's display values. Health's step is left out on Android until M3.
- **M2.5** Navigation 3 1.2.2 and lifecycle-viewmodel-navigation3 2.10.0. The navigation suite comes with the second tab (M2d).
- **M2.6** The sample session stays behind `-sampleSession` until M2b.
- **M2.7** Process death mid-onboarding starts again at the welcome, as on iOS.
- **M2.8** The status is read again on resume and on a zone change. A clock that moves Today at midnight comes with M2c.
- **M2.12** The emulator legs stay weekly, and are dispatched at each gate.

## Review Focus

1. **Quick taps in onboarding.** Two taps land before Swift answers the first: both picks stay. Test: Task 7's `OnboardingViewModelTest.quickTapsAreBothKept`.
2. **Finishing twice.** A double tap on "Start the assessment", or a retry after a failed answer, makes one assessment block, not two. Tests: Task 5's `finishingTwiceMakesOneBlock`, Task 8's `finishWhileBusyIsIgnored`.
3. **Numbers typed the person's way.**
   - A decimal comma reads in its locale.
   - Pounds and inches convert.
   - Units switched after typing keep the body weight.
   - A two-digit year is refused with the range.
   - A US phone starts in pounds.
   Tests: Task 5's `aDecimalCommaReadsInItsLocale`, `unitsChangedAfterTypingKeepTheWeight`, `aTwoDigitYearIsRefused` and `aUSLocaleStartsInPounds`; Task 6's device test `theLocaleSetsTheUnitsOnTheDevice`.
4. **The day at the edges.** Today read just after midnight in another zone than onboarding's puts today and its Monday-to-Sunday week in the zone passed in, and a Sunday ends its week. Tests: Task 9's `theWeekFollowsTheZonePassedIn`, Task 4's `aSundayEndsItsWeek`.
5. **A store that won't open at launch** (a newer file, an unwritable folder). The app says so and offers Try again; it never shows onboarding over it. Tests: Task 6's `LiftAppModelTest.aStoreThatWontOpenIsAProblemNotOnboarding`, Task 5's `aNewerFileIsNewerData`, and Task 10's `FirstRunTest.aNewerStoreShowsTheProblem`.

## Files this part touches

| Area | Files |
|---|---|
| SystemCore | `Sources/SystemCore/Profile/Profile.swift` (`cardOrder`), `Tests/SystemCoreTests/` |
| LiftEngine | new `Sources/LiftEngine/{LiftReading,LiftSnapshot,Onboarding,TodayFacts}.swift`; tests `{LiftReadingTests,LiftSnapshotTests,OnboardingTests,TodayFactsTests}.swift` |
| ExerciseLibrary | `Sources/ExerciseLibrary/ExerciseLibrary.swift:4` (a long doc line) |
| Lift iOS app | `App/AppModel.swift`, `Onboarding/OnboardingView.swift`, `Activities/ActivityViews.swift`, `Today/TodayView.swift` |
| Bridge | new `Sources/LiftCore/{LiftApp,AppContract,Onboarding+Answers,TodayScreen}.swift`; `SampleSession.swift` (`LiftCoreError`); tests `{LiftAppTests,OnboardingScreenTests,TodayScreenTests}.swift`, `ContractTests.swift`; `Contract/{app-status,onboarding-request,onboarding-screen,today-screen,today-screen-empty}.json` |
| `:swift` | `Bridge.kt`, `SwiftThread.kt`, new `SwiftHandle.kt`, `DeviceZone.kt`, `build.gradle.kts` (a comment); tests |
| `:design` | new `Strings.kt`, `Components.kt` (StepBar, ChoiceCard, InkSegmented, InkButton, StepHeading, WeekdayChips, InkTextField); `Theme.kt`, `Card.kt` |
| `:lift:shared` | new `AppContract.kt`, `LiftAppBridge.kt`, `LiftAppModel.kt`, `OnboardingViewModel.kt`, `OnboardingText.kt`, `TodayContract.kt`, `TodayViewModel.kt`, `TodayText.kt`; `SessionBridge.kt`, `StoreBridge.kt`, `SampleSessionViewModel.kt`, `SessionText.kt`; `res/values/strings.xml`; tests |
| `:lift:app` | `LiftApplication.kt`, `MainActivity.kt`, new `LaunchArguments.kt`, `RootScreen.kt`, `MainScreen.kt`, `onboarding/*.kt`, `today/TodayScreen.kt`; `res/values/strings.xml`; `build.gradle.kts`; device tests |
| Gradle | `gradle/libs.versions.toml`, `gradle/verification-metadata.xml` |
| Scripts | `Scripts/android.sh`, `Scripts/build.sh` (`android-shot`) |
| Docs | `docs/android.md`, `docs/lift.md` (Android's launch arguments), `docs/package-tests.md`, `docs/ci-cd.md`, `agent-docs/decisions.md`, `agent-docs/verification.md`, `CLAUDE.md` (`android-shot`) |

---

### Task 1: Kotlin bridge plumbing, and the M1 carries for it

The bridge API every M2 ViewModel uses. After this task, Swift calls are suspend functions that hop to `SwiftThread` inside the bridge, and Swift objects live in a `SwiftHandle` that checks its thread. The M1 sample session and history probe run on the new API, and nothing a person sees changes.

**Files:**
- Modify: `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/{Bridge,SwiftThread,DeviceZone}.kt`, `Android/swift/build.gradle.kts` (a comment above `isReturnDefaultValues`: why Log calls in JVM tests return defaults)
- Create: `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/SwiftHandle.kt`
- Create: `Android/design/src/main/kotlin/dev/svindland/stadig/design/Strings.kt`
- Modify: `Android/lift/shared/build.gradle.kts` (`api(project(":design"))`), `SessionText.kt` (its `Strings` goes), `SessionBridge.kt`, `StoreBridge.kt`, `SampleSessionViewModel.kt`
- Modify: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/SampleSessionScreen.kt`, `Android/lift/wear/src/main/kotlin/.../WearSetScreen.kt` (their private `strings()` go)
- Test: `Android/swift/src/test/kotlin/dev/svindland/stadig/swift/{SwiftHandleTest,SwiftThreadTest,BridgeCallTest}.kt`; `Android/lift/shared/src/test/kotlin/dev/svindland/stadig/lift/shared/XmlStrings.kt` (lifted out of `LoadTextTest`), and the existing shared tests refit
- Modify: `Scripts/android.sh`
  - `android_bridge_build`: remove `$scratch/plugins/outputs/bridge/LiftCore/destination/JExtractSwiftPlugin` before `swift build` when a Java folder is asked for, so a class Swift no longer has (M1's `SetPrompt.java`) can't survive.
  - `android_probe_zone`: the pass without TZ fails on empty output, and its comment says what the two passes prove.
  - `size_check_splits` with no ABIs is a usage error (return 2).
- Modify: `docs/android.md`, "Threads": the hop is inside each bridge, and `SwiftHandle` checks the thread.

**Interfaces:**
- Produces (`:swift`, package `dev.svindland.stadig.swift`):
  ```kotlin
  object SwiftThread {
      val dispatcher: CoroutineDispatcher; val scope: CoroutineScope; const val NAME = "stadig-swift"
      /** By name, so a worker the executor made after an Error ended the last one still counts. */
      fun isCurrent(): Boolean
      /** Where a failed job on [scope] is reported. Tests swap in a spy. */
      @VisibleForTesting internal var failureLog: (Throwable) -> Unit
  }
  /** [call] on SwiftThread, through bridgeCall. */
  suspend fun <T> swiftCall(tag: String, call: () -> T): BridgeResult<T>
  /** Strict decoding with BridgeJson. */
  inline fun <reified T> bridgeJson(json: String): T
  /** A Swift object made on first use in its own confined arena, used and closed only on SwiftThread. */
  class SwiftHandle<T : Any>(
      private val open: (SwiftArena) -> T,
      private val newArena: () -> ClosableSwiftArena = { SwiftArena.ofConfined() },
  ) {
      fun <R> use(call: (T) -> R): R   // IllegalStateException off SwiftThread or after close
      fun close()                      // on SwiftThread; closes the arena once; a second close does nothing
  }
  ```
  - `use` opens on first use. If `open` throws, it keeps the arena for the next try, so a retry doesn't leave an arena behind (M1's rule in `RealStoreBridge`).
- Produces (`:design`, package `dev.svindland.stadig.design`):
  ```kotlin
  interface Strings {
      fun get(@StringRes id: Int, vararg args: Any): String
      fun plural(@PluralsRes id: Int, count: Int, vararg args: Any): String
  }
  @Composable fun strings(): Strings   // over LocalResources.current
  ```
- Produces (`:lift:shared`):
  - `SessionBridge` and `StoreBridge` keep their methods, now `suspend` (`close()` stays plain and runs on SwiftThread).
  - `RealSessionBridge` and `RealStoreBridge` each hold a `SwiftHandle`.
  - `SampleSessionViewModel(bridge: SessionBridge, clock: () -> Long)`: its `bridgeDispatcher` parameter goes, and `onCleared` closes through `SwiftThread.scope`.
- Produces (`:lift:shared` tests): `class XmlStrings(path: String = "src/main/res/values/strings.xml") : Strings`. It reads `<string>` and `<plurals>` (English `one`/`other`) and maps them by `R.string` and `R.plurals` field names.

- [ ] **Step 1: Write the failing tests.**
  - `SwiftHandleTest`. A counting fake `ClosableSwiftArena` comes through `newArena`. Every call runs inside `runBlocking(SwiftThread.dispatcher)` unless the test says otherwise.
    - `opensOnFirstUseOnly`: two `use` calls, so `open` ran once.
    - `aFailedOpenKeepsTheArenaForTheRetry`:
      1. `open` throws once.
      2. A second `use` opens, with the same arena instance (`assertSame`).
      3. `newArena` ran once.
    - `closeClosesTheArenaOnce`: `close()` twice, so the fake counts one close.
    - `useAfterCloseFails`: `assertFailsWith<IllegalStateException>`.
    - `useOffTheSwiftThreadFails`: on the test thread, `IllegalStateException` whose message contains "off the Swift thread".
    - `closeBeforeUseClosesNothing`: the fake counts 0 closes.
  - `SwiftThreadTest`:
    - `aJobThatThrowsDoesNotEndTheThread` now sets `failureLog` to a spy, and asserts that the spy received the thrown `IllegalStateException`. A later job still runs.
    - `isCurrentOnlyOnTheSwiftThread`: false on the test thread, true inside `withContext(SwiftThread.dispatcher)`.
  - `BridgeCallTest`:
    - `swiftCallRunsOnTheSwiftThread`: `swiftCall("t") { Thread.currentThread().name }` is `Ok("stadig-swift")`.
    - `bridgeJsonIsStrict`: a test `@Serializable data class Probe(val a: Int)` decodes `{"a":1}`, and `{"a":1,"b":2}` throws `SerializationException`.
    - The contract case's bare `require` becomes `assertEquals`.
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-gradle :swift:testDebugUnitTest` → compile errors (`SwiftHandle`, `swiftCall`, `bridgeJson`, `isCurrent`, `failureLog`).
- [ ] **Step 3: Implement the `:swift` side.**
  - `SwiftHandle`, `swiftCall`, `bridgeJson`, `isCurrent` and `failureLog` (the scope's handler calls it).
  - `DeviceZone.start` sets `started = true` only after `Os.setenv` and `registerReceiver` have returned.
  - `zone`'s KDoc says it starts as the JVM's zone and then holds the zone Swift last answered with.
- [ ] **Step 4: Move `Strings` to `:design`.**
  - It gets `plural`, and `strings()` implements both methods over `LocalResources.current` (`getQuantityString` for `plural`).
  - Delete the two private `strings()` and the old `Strings`, and point `SessionText` and its callers at the new one.
  - Lift `LoadTextTest`'s private `English` into `XmlStrings`, adding `<plurals>`.
- [ ] **Step 5: Refit the M1 bridges and ViewModel** onto `swiftCall` and `SwiftHandle`.
  - `SampleSessionViewModelTest`'s fake bridge becomes suspend.
  - The existing tests pass unchanged in what they assert.
- [ ] **Step 6: Fix the scripts.**
  - Check the jextract clean by hand: `touch` a `Stale.java` into the plugin's `src/generated/java/...` folder, run `Scripts/build.sh android-build`, and check that `Android/swift/build/generated/...` has no `Stale.java`.
  - `Scripts/android.sh size_check_splits /tmp` with no ABIs → exit 2.
- [ ] **Step 7: Run the checks.**
  - `Scripts/build.sh android-gradle :swift:testDebugUnitTest :lift:shared:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected` → pass: the sample-session and store device tests, on the new API.
  - The Wear device test, `ANDROID_SERIAL=$(Scripts/android.sh android_serial wear) Scripts/build.sh android-gradle :lift:wear:connectedDebugAndroidTest` → pass.
- [ ] **Step 8: Commit.** "Give Android's bridges suspend calls, a Swift handle that checks its thread, and one Strings".

Apple: none.

---

### Task 2: LiftEngine — the reading rules and `LiftSnapshot`; iOS uses them

A move with no change in behaviour. The rules in `AppModel.reload()` and the decisions in `generate`, `generatorInput`, `gymForToday`, `plan(minutes:)` and `followingPlan` move into LiftEngine. iOS calls them.

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/LiftReading.swift`, `LiftSnapshot.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/LiftReadingTests.swift`, `LiftSnapshotTests.swift`
- Modify: `Apps/LiftTrack/iOS/App/AppModel.swift`. `reload()` calls `LiftReading`. A new `var snapshot: LiftSnapshot?` (nil without a profile) backs `generate`, `generatorInput`, `gymForToday`, `plan(minutes:)`, `followingPlan` and the private `plan(_:of:minutes:sessionIndexInWeek:)`; each keeps its signature. `onboarded` calls `LiftReading.onboarded`.
- Modify: `Packages/ExerciseLibrary/Sources/ExerciseLibrary/ExerciseLibrary.swift:4`: wrap the doc line at 150 columns.

**Interfaces:**
- Produces (LiftEngine, public):
  ```swift
  /// How Stadig Lift reads its stored records, on every platform.
  public enum LiftReading {
      public static func profile(_ records: [ProfileRecord]) -> SharedProfile?            // the first, as the store orders them
      public static func settings(_ all: [LiftSettings]) -> LiftSettings                  // singletonID's, else the first, else LiftSettings(id: .singletonID)
      public static func gym(_ gyms: [Gym], settings: LiftSettings, profile: SharedProfile?, units: UnitPreference) -> (gym: Gym, isSaved: Bool)
      public static func sessions(_ records: [SessionRecord]) -> [SessionRecord]          // by start
      public static func activities(_ records: [ActivityRecord]) -> [ActivityLog]         // by start
      public static func measurements(_ records: [MeasurementRecord]) -> [BodyMeasurements] // by day
      public static func photos(_ records: [ProgressPhoto]) -> [ProgressPhoto]            // by day
      public static func mobility(_ records: [MobilityRecord]) -> [MobilityResult]        // by day
      public static func benchmarks(_ records: [BenchmarkRecord]) -> [BenchmarkResult]    // by day
      public static func weeks(_ records: [WeekAnswers]) -> [WeekAnswers]                 // by week
      public static func mesocycles(_ records: [Mesocycle]) -> [Mesocycle]                // by block.start
      public static func lifeModesInForce(_ merged: [LifeModePeriod]) -> [LifeModePeriod] // merged.live, normalized
      public static func onboarded(profile: SharedProfile?, settings: LiftSettings) -> Bool
  }

  /// What Stadig Lift knows at one moment, and the decisions every platform makes from it.
  public struct LiftSnapshot {
      public var profile: SharedProfile
      public var settings: LiftSettings
      public var gym: Gym
      public var catalog: ExerciseCatalog
      public var mesocycles: [Mesocycle]
      public var nutrition: NutritionSummary?
      public var analysis: LiftAnalysis?
      public var bodyweightKg: Double?       // LiftState.effectiveBodyweight
      public var today: Day
      public init(profile: SharedProfile, settings: LiftSettings, gym: Gym, catalog: ExerciseCatalog, mesocycles: [Mesocycle],
                  nutrition: NutritionSummary?, analysis: LiftAnalysis?, bodyweightKg: Double?, today: Day)
      public func generatorInput(profile: SharedProfile, gym: Gym, kind: BlockKind, start: Day, loadingWeeks: Int, phase: NutritionPhase) -> GeneratorInput
      public func generate(kind: BlockKind, start: Day, phase: NutritionPhase? = nil, replanning target: ReplanTarget? = nil) -> Mesocycle
      public var gymForToday: Gym
      public func plan(minutes: Int? = nil) -> SessionPlan?
      public func followingPlan() -> SessionPlan?
  }
  ```
  - The bodies are `AppModel`'s, word for word, with `analysis`, `mesocycles`, `nutrition` and `today` read from the snapshot.
  - The iOS `AppModel` builds the snapshot from its stored properties, `catalog`, `state?.effectiveBodyweight` and `today`.
  - Mark it `Sendable` only if all its members already are.

- [ ] **Step 1: Write the failing tests.**
  - `LiftReadingTests`:
    - `settingsUnderTheFixedIDWin`: `[other, fixed]` gives `fixed`.
    - `withoutTheFixedIDTheFirstCounts`: `[a, b]` gives `a`.
    - `noSettingsAreDefaultsUnderTheFixedID`: `[]` gives an id equal to `LiftSettings.singletonID`.
    - `theSettingsGymWins`: two gyms, with `settings.gymID` the second's, gives the second and `isSaved == true`.
    - `noGymIsThePresetForTheEquipment`: `[]` with a `.homeGym` profile and `.lb` units equals `Gym.preset(.homeGym, unit: .lb)` in everything but `id`, and `isSaved == false`.
    - `eachKindReadsInItsOrder`: shuffled sessions, measurements and mesocycles come back ascending by start, day and block start.
    - `onboardedNeedsAProfileAndADate`.
  - `LiftSnapshotTests`. Use `Fixture.profile()`, `Fixture.catalog`, and today `Fixture.start` (Monday 2026-10-19).
    - `anAssessmentRunsTheExperiencesWeeks`: `generate(kind: .assessment, start: today).block.loadingWeeks == profile.experience.assessmentWeeks`.
    - `withoutAnAnalysisTrustIsTheExperiences`: `generatorInput(...).trust == TrustState(experience: profile.experience)`.
    - `todaysPlanIsTheBlocksNextDay`:
      1. Generate an assessment block and `Analyst.analyse` a `LiftState` holding it, with `today` and `now` fixed.
      2. Build the snapshot with that analysis.
      3. `plan()?.title == analysis.next?.day.title`.
    - `fewerMinutesRefitTheDay`: `plan(minutes: 30)!.estimatedMinutes < plan()!.estimatedMinutes`.
    - `theFollowingPlanIsTheNextDayAfter`: its title is `analysis.next?.followingDay.title`.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh test LiftEngine` → compile errors.
- [ ] **Step 3: Implement both types**, moving the bodies from `AppModel`.
- [ ] **Step 4: Run them and check that they pass.** `STRICT=1 Scripts/build.sh test LiftEngine` → pass.
- [ ] **Step 5: Point iOS at them.** In `AppModel.swift`:
  - `reload()` calls `LiftReading` for each kind, keeping its `needsReading` checks.
  - `syncLifeModes` ends with `LiftReading.lifeModesInForce(merged)`.
  - The five decisions delegate to `snapshot`. `generate` keeps its `fatalError("generate before onboarding")` when `snapshot` is nil.
- [ ] **Step 6: Run the checks.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED, all 148. `PlanningTests`, `AppModelTests` and `DesktopTests` pin what moved.
  - `Scripts/build.sh ios`, `watch`, `mac lift` and `vision lift` → BUILD SUCCEEDED, no warnings.
  - `Scripts/build.sh android-packages LiftEngine` → builds for the three ABIs.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 7: Commit.** "Move Stadig Lift's reading rules, block generation and today's plan into LiftEngine".

---

### Task 3: Onboarding's rules into the packages; iOS uses them

A move with no change in behaviour. The step list, moves, position, can-continue, the focus limit, the options offered, and the records `finish()` and `completeOnboarding` build all move into the packages.

**Files:**
- Modify: `Packages/SystemCore/Sources/SystemCore/Profile/Profile.swift`: `extension OutcomeGoal { public static let cardOrder: [OutcomeGoal] }`, moved from `OnboardingView.swift:669`.
- Test: `Packages/SystemCore/Tests/SystemCoreTests/` (in the file that tests `Profile`)
- Create: `Packages/LiftEngine/Sources/LiftEngine/Onboarding.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/OnboardingTests.swift`
- Modify: `Apps/LiftTrack/iOS/Onboarding/OnboardingView.swift`:
  - its `Step` becomes `OnboardingStep`, and the steps, `topBar`, `move`, `canContinue`, the focus tap, the two segmented controls' options and `finish()` call the packages;
  - `-onboardingStep` matches `OnboardingStep(rawValue:)`;
  - its `cardOrder` extension goes.
- Modify: `Apps/LiftTrack/iOS/Activities/ActivityViews.swift`: the new activity and the steppers' bounds come from LiftEngine.
- Modify: `Apps/LiftTrack/iOS/App/AppModel.swift`: `completeOnboarding` calls `OnboardingCompletion.settings`.

**Interfaces:**
- Produces (SystemCore): `OutcomeGoal.cardOrder == [.stronger, .fitter, .leaner, .biggerAndStronger, .healthier, .moreMobile]`.
- Produces (LiftEngine, public):
  ```swift
  public enum OnboardingStep: String, CaseIterable, Codable, Sendable, Comparable {   // ordered as declared
      case welcome, goals, focus, schedule, equipment, experience, outside, body, phase, health, ready
  }
  public struct OnboardingGuide: Hashable, Sendable {
      public init(reusedProfile: Bool, nutritionPlanned: Bool, healthAvailable: Bool)
      public var steps: [OnboardingStep]
      public func position(of step: OnboardingStep) -> Int     // steps.lastIndex { $0 <= step } ?? 0
      public var count: Int                                     // steps.count - 1: the welcome isn't counted
      public func step(after step: OnboardingStep) -> OnboardingStep?    // by order, not position
      public func step(before step: OnboardingStep) -> OnboardingStep?
      public static func canContinue(_ step: OnboardingStep, goals: some Collection<OutcomeGoal>) -> Bool
      public static func toggling(_ region: PhysiqueRegion, in focus: Set<PhysiqueRegion>) -> Set<PhysiqueRegion>
      /// The first LiftSettings.focusLimit distinct regions, in the order picked: Android's proposals, normalized.
      public static func limitedFocus(_ picked: [PhysiqueRegion]) -> [PhysiqueRegion]
      public static let dayOptions: [Int]        // 1...6
      public static let minuteOptions: [Int]     // [30, 45, 60, 75, 90]
  }
  public enum OnboardingCompletion {
      /// The preset for the equipment, answering the recovery rooms, named for the equipment.
      public static func gym(equipment: EquipmentAccess, unit: WeightUnit, rooms: Set<Apparatus>) -> Gym
      /// nil when nothing was given.
      public static func measurements(weightKg: Double?, waistCm: Double?, shouldersCm: Double?, on day: Day) -> BodyMeasurements?
      /// The settings to save once onboarding is done, or nil when another device already finished it (stored has an onboardedAt).
      public static func settings(_ answers: LiftSettings, gym: Gym, stored: [LiftSettings], mesocycles: [Mesocycle], today: Day, now: Date) -> LiftSettings?
  }
  extension RecurringActivity {
      public static var starter: RecurringActivity { get }   // .bjj, [.tuesday, .thursday], 60 minutes: a new id each time
      public static let editorMinutes: ClosedRange<Int>      // 15...240
      public static let editorMinuteStep: Int                // 15
      public static let editorIntensity: ClosedRange<Int>    // 1...10
  }
  ```
  - `steps` follows iOS's filter. `.phase` only when `!nutritionPlanned`. `.health` only when `healthAvailable`. A reused profile keeps `[.welcome, .focus, .equipment, .phase, .health, .ready]` less those two filters.
  - `settings` sets:
    - `id = LiftSettings.singletonID` and `gymID = gym.id`;
    - `onboardedAt = now` and `updatedAt = now`;
    - `assessmentStart = mesocycles.map(\.block.start).min() ?? today`;
    - `selfReportedPhaseSince = today` when a phase was given.
  - iOS passes `healthAvailable: true` everywhere: Apple behaviour stays as it is.

- [ ] **Step 1: Write the failing tests.**
  - SystemCore `cardOrderHasEveryGoalOnce`: the exact order above, and `Set(cardOrder) == Set(OutcomeGoal.allCases)`.
  - `OnboardingTests`:
    - `aFirstSetupAsksEverything`: `steps == OnboardingStep.allCases`, and `count == 10`.
    - `macrosPlanDropsThePhase`.
    - `aReusedProfileAsksOnlyLiftsOwn`.
    - `withoutHealthItsStepIsLeftOut`: `count == 9`.
    - `positionIsByOrder`: with the phase dropped, `position(of: .phase) == position(of: .body)`.
    - `movesGoByOrder`: with the phase dropped, `step(after: .body) == .health`. `step(before: .welcome) == nil`, and `step(after: .ready) == nil`.
    - `goalsNeedOne`: `.goals` with none is false; with `[.leaner]` it's true; `.body` with none is true.
    - `theFocusHoldsTwo`: a third region leaves the set as it was, and tapping a picked one removes it.
    - `aThirdPickIsDropped`: `limitedFocus([.glutes, .arms, .glutes, .calves]) == [.glutes, .arms]`.
    - `theGymIsThePresetWithTheRooms`: equals `Gym.preset(.homeGym, unit: .lb).answeringRecovery([.sauna])` apart from `id` and `name`, and `name == EquipmentAccess.homeGym.label`.
    - `noMeasurementsNoRecord`. `aWeightAloneIsARecord`: `weightKg == 80`, waist nil, day as given.
    - `settingsAreUnderTheFixedID`: the fields above, with `now = Date(timeIntervalSince1970: 1_792_400_000)`.
    - `aBlockSyncedInSetsTheStart`: a mesocycle starting 2026-10-09 gives `assessmentStart == Day(year: 2026, month: 10, day: 9)`.
    - `aPhaseGivenIsDatedToday`.
    - `onboardedElsewhereSavesNoSettings`: stored settings with an `onboardedAt` give nil.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh test LiftEngine` and `STRICT=1 Scripts/build.sh test SystemCore` → compile errors.
- [ ] **Step 3: Implement them**, moving the code from the iOS views and `completeOnboarding`.
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Point iOS at them.** `OnboardingView` and `ActivityViews` as listed. `completeOnboarding` keeps its saves and reloads in the same order, and takes its settings from `OnboardingCompletion.settings(…, today: .today, now: Date())`.
- [ ] **Step 6: Run the checks.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED. These tests pin the move: `onboarding`, `reusesSharedProfile`, `onboardingKeepsSyncedRecords`, `onboardingAfterABlockSyncedIn` and `RecoveryQuestionTests`.
  - `ONLY=AppUITests Scripts/build.sh ui lift` → pass: it covers the first run, and this changes onboarding.
  - `Scripts/build.sh ios`, `watch`, `mac lift` and `vision lift` → BUILD SUCCEEDED.
  - `Scripts/build.sh android-packages LiftEngine SystemCore` → builds.
  - `Scripts/build.sh lint` → clean.
  - Look at onboarding in the iOS simulator (the `run-app` skill, `-onboardingStep goals`), as before.
- [ ] **Step 7: Commit.** "Move onboarding's rules into LiftEngine and SystemCore".

---

### Task 4: Today's facts into LiftEngine; iOS uses them

A move with no change in behaviour. LiftEngine now decides what goes into the hero's eyebrow, its contents line and its extras, the week strip and the day note. iOS keeps its words, built from those facts.

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/TodayFacts.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/TodayFactsTests.swift`
- Modify: `Apps/LiftTrack/iOS/Today/TodayView.swift`:
  - `HeroLine`'s four functions keep their signatures and build their strings from `HeroFacts`;
  - `AppModel.weekStrip` maps `WeekStrip.days` into iOS's `WeekStripDay`, adding `number`;
  - `dayNote` becomes `DayNote.note` worded.

**Interfaces:**
- Produces (LiftEngine, public):
  ```swift
  public enum HeroFacts {
      public enum Stage: Hashable, Sendable { case assessment, deload, week(Int) }   // week: 1-based (plan.week + 1)
      public struct Eyebrow: Hashable, Sendable {
          public var sessionIndex: Int?     // nil: not scheduled today ("Next session"); else min(done + 1, max(1, planned))
          public var sessionCount: Int      // next.plannedThisWeek
          public var stage: Stage?
          public var checkIn: Bool
      }
      public struct Contents: Hashable, Sendable {
          public var liftNames: [String]    // up to `names`, lowercased, by HeroLine's rule (a repeated short name gives the exercise's own)
          public var moreLifts: Int         // main and accessory lifts past `names`
          public var exerciseCount: Int     // plan.items.count, said when there are no lifts
          public var sets: Int              // lifting sets, as the summary counts them (volumeSets)
      }
      public struct Heat: Hashable, Sendable { public var name: String; public var minutes: Int? }   // name lowercased
      public static func eyebrow(plan: SessionPlan, next: NextSession) -> Eyebrow
      public static func contents(plan: SessionPlan, catalog: ExerciseCatalog, names: Int = 3) -> Contents
      public static func heat(plan: SessionPlan, catalog: ExerciseCatalog) -> Heat?
  }
  public struct WeekStripEntry: Hashable, Sendable, Identifiable {
      public var day: Day; public var trained: Bool; public var planned: Bool; public var isToday: Bool
      public var id: Day { day }
  }
  public enum WeekStrip {
      /// Monday to Sunday of today's week: the days trained, and the training days from today on.
      public static func days(sessions: [SessionRecord], trainingDays: [Weekday], today: Day) -> [WeekStripEntry]
  }
  public enum DayNote: Hashable, Sendable {
      case restDay(next: Day)     // not scheduled today, a next day, training expected
      case nothingExpected        // the life mode expects no training
      case plan(String)           // the plan's first note after the assessment's own
      public static func note(plan: SessionPlan, next: NextSession, life: LifeModeEffects) -> DayNote?
  }
  ```
  - `note` skips the plan's first note when `plan.assessment`. That note goes on the assessment's page, as iOS's `skipping` does.

- [ ] **Step 1: Write the failing tests.** Fixtures:
  - a 4-day `Fixture.profile()`, training Monday, Tuesday, Thursday and Friday;
  - an assessment block starting `Fixture.start` (Monday 2026-10-19), analysed with `today` and `now` fixed;
  - the plan from `LiftSnapshot.plan()` (Task 2).

  Tests:
  - `theEyebrowCountsTodaysSession`. On Monday: `sessionIndex == 1`, `sessionCount == next.plannedThisWeek` (and greater than 0), `stage == .assessment` and `checkIn == false`.
  - `aRestDayLooksToTheNext`. On Wednesday 2026-10-21: `sessionIndex == nil`, and `DayNote.note(...) == .restDay(next: Day(year: 2026, month: 10, day: 22))`.
  - `theContentsCountLiftingSets`:
    - `sets == plan.items.filter(\.isStrength).flatMap(\.workSets).reduce(0) { $0 + $1.volumeSets }`;
    - `liftNames.count == min(3, lifts)`;
    - `moreLifts == lifts - liftNames.count`;
    - every name is lowercased.
  - `heatNamesTheRoom`: a plan with a `.recovery` item for the catalog's sauna, 600 seconds, gives `Heat(name: "sauna", minutes: 10)`.
  - `theStripRunsMondayToSunday`. Sessions on 2026-10-19 and 2026-10-20, today 2026-10-21:
    - seven entries from 2026-10-19;
    - `trained == [T, T, F, F, F, F, F]`;
    - `planned == [F, F, F, T, T, F, F]`;
    - `isToday` on the 21st only.
  - `aSundayEndsItsWeek`: today 2026-10-25 (a Sunday) gives a first entry of 2026-10-19.
  - `theAssessmentsOwnNoteIsSkipped`: an assessment plan with `notes = ["a", "b"]` gives `.plan("b")`; a standard one gives `.plan("a")`.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh test LiftEngine`.
- [ ] **Step 3: Implement them**, moving the rules out of `TodayView.swift`.
- [ ] **Step 4: Run them and check that they pass.**
- [ ] **Step 5: Point iOS at them.** `HeroLine`'s strings must come out byte for byte the same.
- [ ] **Step 6: Run the checks.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED. These tests pin the move: `TodayAndShapeTests.weekStrip`, `todaysSetsAreLiftingSets` and `RecoveryQuestionTests` (`HeroLine.heat`).
  - `Scripts/build.sh ios`, `mac lift` and `vision lift` → BUILD SUCCEEDED.
  - `Scripts/build.sh android-packages LiftEngine` → builds.
  - `Scripts/build.sh lint` → clean.
  - Look at Today in the iOS simulator with `-seedSampleData` (the `run-app` skill): the same hero, strip and note as on `main`.
- [ ] **Step 7: Commit.** "Move Today's hero, week strip and day note decisions into LiftEngine".

---

### Task 5: LiftCore's `LiftApp` — open, status, onboarding and finishing it

The Swift side of the app model. It opens the store (or one in memory), and answers with the status and onboarding's screen. Finishing onboarding builds the records with Task 3's calls, in `completeOnboarding`'s order. The analysis is redone after every write, and when the day in the zone passed differs from the one analysed.

**Files:**
- Create: `Android/bridge/Sources/LiftCore/LiftApp.swift`, `AppContract.swift` (the DTOs), `Onboarding+Answers.swift` (the answers ↔ records mapping, parsing and normalizing)
- Modify: `Android/bridge/Sources/LiftCore/SampleSession.swift`: `LiftCoreError` gains `case invalidRequest(String)`.
- Modify: `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/Bridge.kt`: `INVALIDREQUEST -> BridgeProblem.InvalidInput`. Without it the exhaustive `when` fails to compile.
- Create: `Android/bridge/Contract/{app-status,onboarding-request,onboarding-screen}.json`
- Test: `Android/bridge/Tests/LiftCoreTests/{LiftAppTests,OnboardingScreenTests}.swift`, and three cases in `ContractTests.swift`

**Interfaces:**
- Produces (LiftCore, public, so jextract generates them):
  ```swift
  /// Stadig Lift's app model on Android: the store, the records read by LiftEngine's rules and their analysis.
  /// One per process, used on the bridge's Swift thread.
  public final class LiftApp {
      public init(path: String, inMemory: Bool) throws(LiftCoreError)       // inMemory: RecordDatabase.inMemory(), path unused
      public func statusJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String                         // AppStatus
      public func onboardingJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String // OnboardingScreen
      public func completeOnboarding(answersJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String // AppStatus
  }
  ```
  - A zone Foundation doesn't know is `.unknownTimeZone`. JSON that doesn't decode, or an unknown step or enum value, is `.invalidRequest` (with the decoder's words).
  - `revision` counts this handle's writes from 0.
- Internal DTOs (`Codable, Equatable`). Each enum crosses as its Swift `rawValue`; `Weekday` as its Int, 1 = Monday; days as `Day.iso`; ids as UUID strings.
  ```swift
  struct AppStatus { var onboarded: Bool; var revision: Int; var today: String }
  struct OnboardingRequest { var step: String; var move: Int; var answers: OnboardingAnswers?; var typed: TypedText?;
                             var healthAvailable: Bool; var localeID: String }
  struct TypedText { var field: String; var text: String }   // field: height | bodyweight | waist | shoulders | birthYear
  struct OnboardingAnswers {
      var goals: [String]; var focus: [String]            // focus in tap order
      var daysPerWeek: Int; var minutesPerSession: Int; var preferredDays: [Int]
      var equipment: String; var weightUnit: String; var lengthUnit: String; var rooms: [String]
      var experience: String; var recurring: [RecurringAnswer]
      var sex: String; var birthYear: Int?; var heightCm: Double?; var bodyweightKg: Double?; var waistCm: Double?; var shouldersCm: Double?
      var phase: String?
  }
  struct RecurringAnswer { var id: String; var activity: String; var weekdays: [Int]; var minutes: Int; var intensity: Int; var timeOfDay: String }
  struct ChoiceOption { var id: String; var label: String; var detail: String? }
  struct Bounds { var lower: Int; var upper: Int; var step: Int }
  struct ShownMeasures { var height: Double?; var bodyweight: Double?; var waist: Double?; var shoulders: Double? }  // in the chosen units, one decimal
  struct OnboardingScreen {
      var step: String; var position: Int; var count: Int; var canContinue: Bool; var isLast: Bool; var reusedProfile: Bool
      var answers: OnboardingAnswers                          // normalized
      var goals: [ChoiceOption]                               // card order, OutcomeGoal.label and .detail
      var pickedGoalLabels: [String]                          // the summary sentence's names, card order
      var focus: [ChoiceOption]; var focusFull: Bool          // PhysiqueRegion.allCases, label only
      var dayOptions: [Int]; var minuteOptions: [Int]; var sessionLength: String    // SessionLength.summary
      var equipment: [ChoiceOption]; var rooms: [ChoiceOption] // EquipmentAccess label+detail; Apparatus.allCases.filter(\.isRecovery)
      var experience: [ChoiceOption]; var phases: [ChoiceOption]; var sexes: [ChoiceOption]
      var activities: [ChoiceOption]; var timesOfDay: [ChoiceOption]
      var newActivity: RecurringAnswer; var activityMinutes: Bounds; var intensity: Bounds   // Task 3's starter and bounds
      var birthYears: Bounds                                  // SharedProfile.plausibleBirthYears(on: today), step 1
      var typedInvalid: Bool                                  // the typed text was refused
      var shown: ShownMeasures
      var assessmentWeeks: Int
  }
  ```
- The onboarding call, in order:
  1. Decode the request.
  2. Take the answers given, or fresh ones. Fresh answers are `SharedProfile(createdBy: .liftTrack)` with `units = .regional(for: Locale(identifier: localeID))`, and `LiftSettings()`.
  3. Apply `typed`:
     - Parse the text with `localeID`'s number format (Foundation's `Double(_:format:)` / `Int(_:format:)`).
     - Convert a measurement from the chosen unit into cm or kg.
     - A birth year outside `plausibleBirthYears` leaves `birthYear` nil.
     - Empty text clears the field. Unparsable or refused text sets `typedInvalid`.
  4. Normalize: the focus goes through `OnboardingGuide.limitedFocus`, and the rest goes through the records' own initializers and back (`TrainingSchedule` and `RecurringActivity` clamp and sort).
  5. Move. `OnboardingGuide(reusedProfile: false, nutritionPlanned: false, healthAvailable:)` moves by `move`. A forward move when `!canContinue` stays put, and a move past either end stays put.
  6. Build the screen.
- `completeOnboarding`, in iOS's order:
  1. Save `ProfileRecord(profile)` with `updatedAt = now`.
  2. Save the measurements if any, then reload.
  3. Build the gym with `OnboardingCompletion.gym`.
  4. Get `OnboardingCompletion.settings(...)`. If it's nil, stop.
  5. Otherwise save the gym and the settings, then reload.
  6. If there are no mesocycles, save `LiftSnapshot.generate(kind: .assessment, start: today)` and reload.
  7. Return the status.
  - `now` is `Date(nowMillis)`, and `today` is `Day(now, timeZone: zone)`.

- [ ] **Step 1: Write the failing tests.** Each runs over `inMemory: true` unless it names a file.
  - `LiftAppTests`:
    - `aNewStoreIsNotOnboarded`: `{"onboarded":false,"revision":0,"today":"2026-12-12"}` at 1_797_076_800_000 in `"Europe/Oslo"`.
    - `finishingOnboardingStartsTheAssessment`:
      - onboarded, with revision > 0;
      - one `Mesocycle` whose `block.kind == .assessment` and `block.start` is today;
      - settings under `singletonID` with `onboardedAt` equal to now.
    - `finishingTwiceMakesOneBlock`: two `completeOnboarding` calls with the same answers leave one mesocycle.
    - `aNewerFileIsNewerData`: a `user_version` 2 file gives `.newerData`, and the file is unchanged.
    - `anUnopenablePathIsStorage`: `/nonexistent/dir/lift.sqlite` gives `.storage`.
    - `badJSONIsAnInvalidRequest`: `"{"` gives `.invalidRequest`.
    - `anUnknownZoneIsRefused`: `"Mars/Base"` gives `.unknownTimeZone`.
    - `theDayFollowsTheZone`: at 2026-12-12T23:30Z, Oslo's `today` is `"2026-12-13"` and Los Angeles's is `"2026-12-12"`.
  - `OnboardingScreenTests`:
    - `aFirstRequestStartsAtTheWelcome`: no answers and `move` 0 give step `"welcome"`, `position` 0 and `count` 9 (health unavailable).
    - `aUSLocaleStartsInPounds`: `"en-US"` gives `weightUnit "lb"` and `lengthUnit "inch"`; `"en-GB"` and `"nb-NO"` give kg and cm.
    - `goalsHoldTheWayOnUntilOneIsPicked`: from `"goals"` with none, `move` 1 stays on goals with `canContinue == false`; with `["leaner"]` it goes to `"focus"`.
    - `aThirdFocusIsDropped`: `["glutes","arms","calves"]` gives `["glutes","arms"]` with `focusFull == true`.
    - `aDecimalCommaReadsInItsLocale`: `typed bodyweight "80,5"` with `"nb-NO"` and kg gives `bodyweightKg == 80.5` and `shown.bodyweight == 80.5`.
    - `poundsAreStoredInKilograms`: `"176.4"` with `"en-US"` and lb gives `bodyweightKg` within 0.05 of 80.0.
    - `unitsChangedAfterTypingKeepTheWeight`: answers with `bodyweightKg` 80 and `weightUnit` switched to `"lb"` give `bodyweightKg == 80` and `shown.bodyweight == 176.4`.
    - `aTwoDigitYearIsRefused`: `typed birthYear "92"` gives `birthYear == nil` and `typedInvalid == true`, and `birthYears` is `1926...2016` on 2026-12-12.
    - `theSessionLengthIsTheEnginesWords`: `sessionLength == SessionLength.summary(minutes: 60, goals: [.stronger], settings: LiftSettings())`.
    - `goalLabelsComeInCardOrder`: picked `["leaner","stronger"]` gives `pickedGoalLabels == ["Stronger", "Leaner"]`.
  - `ContractTests`: `appStatusMatchesTheContract`, `onboardingRequestMatchesTheContract` and `onboardingScreenMatchesTheContract`.
    - Their fixtures have every optional present: a typed field, a phase, a birth year, every measurement and one recurring activity.
    - The screen fixture is the `"body"` step of a 3-day, 45-minute, kg/cm person.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh android-bridge-test` → compile errors.
- [ ] **Step 3: Implement `LiftApp`**, the DTOs and the mapping. Write the contract files with `UPDATE_CONTRACT=1 STRICT=1 Scripts/build.sh android-bridge-test`, and read the diff.
- [ ] **Step 4: Run them and check that they pass.** `STRICT=1 Scripts/build.sh android-bridge-test` → pass.
- [ ] **Step 5: Add the Kotlin mapping** for `INVALIDREQUEST`, and extend `BridgeCallTest`'s exhaustive case to it.
- [ ] **Step 6: Run the checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-gradle :swift:testDebugUnitTest` → pass.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 7: Commit.** "Give Stadig Lift on Android its app model in Swift: the store, the status and onboarding".

Apple: none.

---

### Task 6: Kotlin's `LiftAppBridge`, the contract and `LiftAppModel`

**Files:**
- Create: `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/AppContract.kt`, `LiftAppBridge.kt`, `LiftAppModel.kt`
- Modify: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/LiftApplication.kt`
- Test: `Android/lift/shared/src/test/.../{ContractTest,LiftAppModelTest,FakeLiftAppBridge}.kt`; `Android/lift/app/src/androidTest/kotlin/dev/svindland/stadig/lift/LiftAppDeviceTest.kt`

**Interfaces:**
- Consumes: Task 1's `swiftCall`, `bridgeJson` and `SwiftHandle`; Task 5's `LiftApp` and the three contract files.
- Produces (`:lift:shared`, package `dev.svindland.stadig.lift.shared`):
  - `@Serializable` mirrors with the same names and fields as Task 5's DTOs: `AppStatus`, `OnboardingRequest`, `TypedText`, `OnboardingAnswers`, `RecurringAnswer`, `ChoiceOption`, `Bounds`, `ShownMeasures`, `OnboardingScreen`.
  - Swift `Int` is Kotlin `Int`, except `AppStatus.revision: Long`. `Double` is `Double`, and an optional is nullable with no default.
  ```kotlin
  interface LiftAppBridge {
      suspend fun status(nowMillis: Long, zoneId: String): BridgeResult<AppStatus>
      suspend fun onboarding(request: OnboardingRequest, nowMillis: Long, zoneId: String): BridgeResult<OnboardingScreen>
      suspend fun completeOnboarding(answers: OnboardingAnswers, nowMillis: Long, zoneId: String): BridgeResult<AppStatus>
      fun close()
  }
  class RealLiftAppBridge(path: String, inMemory: Boolean) : LiftAppBridge   // SwiftHandle { LiftApp.init(path, inMemory, it) }
  sealed interface AppState {
      data object Opening : AppState
      data class Ready(val status: AppStatus) : AppState
      data class Failed(val problem: BridgeProblem) : AppState
  }
  class LiftAppModel(
      private val bridge: LiftAppBridge,
      private val clock: () -> Long,
      private val zone: StateFlow<String>,     // DeviceZone.zone in the app
      private val scope: CoroutineScope,
  ) {
      val state: StateFlow<AppState>
      fun refresh()                                       // reads the status; Failed goes back to Opening first; one at a time
      suspend fun onboarding(request: OnboardingRequest): BridgeResult<OnboardingScreen>
      suspend fun completeOnboarding(answers: OnboardingAnswers): BridgeResult<AppStatus>   // Ok also sets state to Ready
      suspend fun skipOnboarding()                        // debug: the welcome's fresh answers, goals ["stronger"], completed
  }
  ```
  - `LiftAppModel` calls `refresh()` once it's made, and again on every zone change after the first value.
  - `LiftApplication` holds the one model: `fun model(inMemory: Boolean): LiftAppModel`. The first call builds `RealLiftAppBridge(liftStorePath(this), inMemory)` with `System::currentTimeMillis`, `DeviceZone.zone` and an application-wide `MainScope()`, and later calls return it.
- `FakeLiftAppBridge` (test): answers from queues the test fills, counts calls, and can hold a call until the test releases it (a `CompletableDeferred`).

- [ ] **Step 1: Write the failing tests.**
  - `ContractTest`:
    - `appStatusDecodes` and `encodingGivesTheAppStatusBack`;
    - the same pair for `onboarding-request.json` and `onboarding-screen.json`;
    - `kotlinHasNoFieldTheFilesLack`. For each DTO, `serializer<T>().descriptor.elementNames.toSet()` equals the keys of its object in the files (nested ones too: `answers`, `typed`, `recurring[0]`, `shown`, an option, `birthYears`). This closes M1a's gap about a defaulted field Kotlin adds; add the same check for M1's `SessionScreen` and `HistoryScreen`.
  - `LiftAppModelTest`, with `StandardTestDispatcher` and the fake:
    - `startsOpeningThenReady`;
    - `aStoreThatWontOpenIsAProblemNotOnboarding`: `status` gives `Failed(NewerData)`, and `state` is `Failed(NewerData)`, never `Ready`;
    - `refreshAfterAFailureTriesAgain`;
    - `aZoneChangeReadsTheStatusAgain`: one more `status` call, with the new zone id;
    - `completingSetsReady`: `state` is `Ready` with `onboarded == true`;
    - `everyCallCarriesTheClockAndZone`.
  - `LiftAppDeviceTest`. Each test opens `RealLiftAppBridge` over its own file in `noBackupFilesDir`, deleted after.
    - `onboardingEndToEnd`: a first request, then answers with goals `["stronger"]`, then complete. The status is onboarded, and reopening the file gives the same.
    - `theLocaleSetsTheUnitsOnTheDevice`: `localeID` `"en-US"` gives lb, and `"nb-NO"` gives kg. This shows Foundation's locale data works on Android.
    - `aNewerFileIsReportedNotOpened`, as M1b's store test does it.
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → compile errors.
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run the checks.**
  - `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected :lift:app` → pass.
- [ ] **Step 5: Commit.** "Wrap Stadig Lift's Swift app model in Kotlin's LiftAppModel".

Apple: none.

---

### Task 7: Onboarding I — the ViewModel, the Ink pieces, and the welcome through experience

**Files:**
- Create: `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/OnboardingViewModel.kt`, `OnboardingText.kt`; strings in `Android/lift/shared/src/main/res/values/strings.xml`
- Create: `Android/design/src/main/kotlin/dev/svindland/stadig/design/Components.kt`
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/onboarding/{OnboardingFlow,WelcomeStep,GoalsStep,FocusStep,ScheduleStep,EquipmentStep,ExperienceStep}.kt`; copy in `Android/lift/app/src/main/res/values/strings.xml`
- Test: `Android/lift/shared/src/test/.../{OnboardingViewModelTest,OnboardingTextTest}.kt`; `Android/lift/app/src/androidTest/.../OnboardingStepsTest.kt`

**Interfaces:**
- Consumes: Task 6's `LiftAppModel`, `OnboardingRequest`, `OnboardingScreen` and `OnboardingAnswers`; Task 1's `Strings`.
- Produces (`:lift:shared`):
  ```kotlin
  data class OnboardingState(val screen: OnboardingScreen?, val busy: Boolean, val problem: BridgeProblem?)
  class OnboardingViewModel(
      private val model: LiftAppModel,
      firstStep: String?,                  // -onboardingStep, else "welcome"
      private val localeId: () -> String,  // Locale.getDefault().toLanguageTag() in the app
      private val healthAvailable: Boolean = false,
  ) : ViewModel() {
      val state: StateFlow<OnboardingState>
      fun change(edit: (OnboardingAnswers) -> OnboardingAnswers)   // move 0
      fun typed(field: String, text: String)                        // move 0, with typed
      fun next()                                                    // move 1; on the last step, finish (Task 8)
      fun back(): Boolean                                           // move -1; false on the welcome, so system back leaves
      fun retry()
  }
  object OnboardingText {
      /** "Stronger and leaner." and " Your plan will balance both.", as iOS's goalsSummary; null with none picked. */
      fun goalsSummary(labels: List<String>, strings: Strings, locale: Locale): Pair<String, String>?
  }
  ```
  - Every edit is applied at once to a draft: Kotlin's latest proposal, which the next edit builds on.
  - Each request carries a sequence number. An answer older than the newest request is dropped. The newest answer's `answers` become the draft and its screen is shown.
  - `busy` is true while a call is in flight.
- Produces (`:design`, Ink look, every one taking a `testTag`):
  - `StepBar(position: Int, count: Int, onBack: () -> Unit)`: the back button is `onboarding.back`, and it reads "Step 2 of 9" to TalkBack.
  - `StepHeading(title: String, detail: String?)`.
  - `ChoiceCard(title: String, detail: String?, selected: Boolean, enabled: Boolean, testTag: String, onClick: () -> Unit)`.
  - `<T> InkSegmented(options: List<Pair<T, String>>, selected: T, testTagPrefix: String, onSelect: (T) -> Unit)`.
  - `InkButton(text: String, enabled: Boolean, testTag: String, onClick: () -> Unit)`: primary, full width.
  - `WeekdayChips(labels: List<String>, selected: Set<Int>, testTagPrefix: String, onToggle: (Int) -> Unit)`: Monday first, 1 to 7.
- Test tags are iOS's: `onboarding.next`, `onboarding.back`, `onboarding.goalsSummary`, `onboarding.goal<Suffix>`, `onboarding.focus<Suffix>`, `onboarding.equipment<Suffix>`, `onboarding.experience<Suffix>`.
  - `<Suffix>` is the raw value with its first letter capitalised (`identifierSuffix`).
  - Android's own: `onboarding.days<N>`, `onboarding.minutes<N>`, `onboarding.weekday<N>`, `onboarding.weightUnit<Kg|Lb>`, `onboarding.lengthUnit<Cm|Inch>`, `onboarding.room<Suffix>`, `onboarding.retry`.
- Copy: iOS's words for each step's title, detail, captions and buttons ("Get started", "Continue"), and the `focusDetail` and `shortDetail` texts, from `OnboardingView.swift`, `SettingsView.swift:524` and `Theme.swift`.

- [ ] **Step 1: Write the failing tests.**
  - `OnboardingViewModelTest`, over the fake:
    - `theFirstRequestIsTheStepAskedFor`: `firstStep = "goals"` sends step `"goals"`, move 0, no answers, and the locale.
    - `quickTapsAreBothKept`:
      1. The fake holds the first call.
      2. Tap goal `"leaner"`, then `"stronger"`.
      3. Release the first call.
      4. The second request's answers hold both goals, and the first answer is dropped.
    - `backOnTheWelcomeLeaves`: false and no call. Back elsewhere sends move -1 and returns true.
    - `aFailedCallKeepsTheScreenAndSaysSo`: `problem == Unexpected`, the previous screen is kept, and `retry` sends the same request again.
    - `typedSendsTheText`.
  - `OnboardingTextTest`, with `XmlStrings` and `Locale.UK`. iOS's words:
    - `["Stronger"]` gives `"Stronger."` and `" Your plan is built around it."`;
    - two labels give `"Stronger and leaner."` and `" Your plan will balance both."`;
    - three give `"Stronger, leaner and fitter."` and `" Your plan will balance them."`.
  - `OnboardingStepsTest` (device). Host `OnboardingFlow` with `createComposeRule()`, over a `LiftAppModel` on an in-memory `RealLiftAppBridge`.
    - `continueWaitsForAGoal`: `onboarding.next` is disabled on the goals step until `onboarding.goalStronger` is clicked.
    - `aThirdFocusCantBePicked`: after `Glutes` and `Arms`, `onboarding.focusCalves` is disabled.
    - `systemBackGoesBackAStep`: `Espresso.pressBack()` on focus shows goals.
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → compile errors.
- [ ] **Step 3: Implement the ViewModel and the text.**
- [ ] **Step 4: Implement the components and steps.**
  - `OnboardingFlow(viewModel)` shows `StepBar` (hidden on the welcome), the step, and the footer: the goals summary on the goals step, and `InkButton`.
  - It gets `PredictiveBackHandler` or `BackHandler`, enabled when `back()` would move.
  - Its column is scrollable, with insets for edge-to-edge.
- [ ] **Step 5: Run the checks.**
  - `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected :lift:app` → pass.
- [ ] **Step 6: Commit.** "Ask Stadig Lift's first questions on Android: goals, focus, schedule, equipment and experience".

Apple: none.

---

### Task 8: Onboarding II — outside training, the basics, the phase, ready, and finishing

**Files:**
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/onboarding/{OutsideStep,RecurringSheet,BodyStep,PhaseStep,ReadyStep}.kt`
- Modify: `OnboardingViewModel.kt` (finish), `OnboardingFlow.kt`, both `strings.xml`
- Create: `Android/design/src/main/kotlin/dev/svindland/stadig/design/InkTextField.kt`
- Test: `OnboardingViewModelTest` (more cases); `Android/lift/app/src/androidTest/.../OnboardingFinishTest.kt`

**Interfaces:**
- Consumes: Task 7's `OnboardingViewModel`, and the screen's `activities`, `timesOfDay`, `newActivity`, `activityMinutes`, `intensity`, `sexes`, `birthYears`, `typedInvalid`, `shown`, `phases` and `assessmentWeeks`.
- Produces:
  - `OnboardingViewModel.next()` on `isLast` calls `model.completeOnboarding(draft)`. Its `Ok` moves the root on through `LiftAppModel.state` (Task 10). `next()` is ignored while `busy`.
  - `OnboardingState` gains `typedProblem: String?`: the field Swift refused last, so its text shows the range under it.
  - `InkTextField(value: String, onValueChange: (String) -> Unit, label: String, invalid: Boolean, keyboard: KeyboardType, testTag: String)`.
- The fields keep what the person types while focused. They send it to `typed` on every change, and show Swift's `shown` value (formatted by `NumberFormat` for the locale, at most one decimal) when not focused.
- The outside step lists each recurring activity as a row (`outside.activity`), with Add (`outside.add`) below.
  - A row or Add opens `RecurringSheet`, a Material3 `ModalBottomSheet` editing one `RecurringAnswer`. It has the activity, the weekdays, the time of day, minutes (stepper within `activityMinutes`) and effort (stepper within `intensity`).
  - Its buttons carry iOS's identifiers: `recurring.save`, `recurring.remove` and `recurring.cancel`.
  - A row's caption is iOS's: weekdays short, minutes, time of day lowercased, joined by " · ".
- The body step's tags: `onboarding.sex`, `onboarding.birthYear`, `onboarding.height`, `onboarding.bodyweight`, `onboarding.waist` and `onboarding.shoulders`.
- The phase step's tags are `onboarding.phase<Suffix>`.
- Ready shows `assessmentWeeks` and the four stages in iOS's words. Its button reads "Start the assessment" (`onboarding.next`).

- [ ] **Step 1: Write the failing tests.**
  - `OnboardingViewModelTest`:
    - `finishSendsTheAnswersOnce`;
    - `finishWhileBusyIsIgnored`: the fake holds the completion, and a second `next()` makes no second call;
    - `aFailedFinishStaysOnReadyAndSaysSo`: `problem` is set, `retry` finishes, and `completeOnboarding` is called twice in all. Swift's guard keeps that to one block (Task 5).
  - `OnboardingFinishTest` (device, in-memory):
    - `aRecurringActivityIsAddedFromTheSheet`: `outside.add`, then `recurring.save`, gives one `outside.activity` row.
    - `aTwoDigitYearShowsTheRange`: typing "92" into `onboarding.birthYear` shows "Enter the full year, 1926 to 2016." on 2026-12-12. Pass the clock in for the test.
    - `recreateKeepsTheStepAndAnswers`: on the body step with a body weight typed, `activityRule.scenario.recreate()` shows the same step and value.
    - `finishingOpensToday`: Continue through to ready, then `onboarding.next`. The model's state becomes `Ready(onboarded = true)` within 10 s.
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Implement it.**
- [ ] **Step 4: Run the checks.**
  - `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected :lift:app` → pass.
- [ ] **Step 5: Commit.** "Finish Stadig Lift's onboarding on Android: outside training, the basics, the phase and the assessment".

Apple: none.

---

### Task 9: Today's first cut, end to end

Swift's Today screen, its contract and Kotlin's screen: the date, the week strip, today's session (eyebrow, title, minutes, contents and extras) and the day note. Starting the session comes in M2b, so there's no Start button yet: never a dead control. Without a block, the card says "No block yet"; the Plan tab its iOS detail points to comes in M2d.

**Files:**
- Create: `Android/bridge/Sources/LiftCore/TodayScreen.swift`; `LiftApp.todayJSON` in `LiftApp.swift`
- Create: `Android/bridge/Contract/{today-screen,today-screen-empty}.json`
- Test: `Android/bridge/Tests/LiftCoreTests/TodayScreenTests.swift`, `ContractTests.swift`
- Create: `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/{TodayContract,TodayViewModel,TodayText}.kt`; modify `LiftAppBridge.kt`, `LiftAppModel.kt`, `FakeLiftAppBridge.kt`
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/today/TodayScreen.kt`
- Test: `ContractTest`, `TodayViewModelTest`, `TodayTextTest`; `Android/lift/app/src/androidTest/.../TodayScreenTest.kt`

**Interfaces:**
- Produces (LiftCore): `public func todayJSON(nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String`. It gives a `TodayScreen`, and an empty one before onboarding.
- Internal DTOs, mirrored in Kotlin with the same names:
  ```swift
  struct TodayScreen { var today: String; var week: [WeekDayView]; var session: TodaySession?; var note: TodayNote?; var hasBlock: Bool }
  struct WeekDayView { var day: String; var trained: Bool; var planned: Bool; var isToday: Bool }
  struct TodaySession {
      var title: String; var minutes: Int                       // plan.estimatedMinutes
      var sessionIndex: Int?; var sessionCount: Int
      var stage: String?; var blockWeek: Int?; var checkIn: Bool // stage: assessment | deload | week
      var liftNames: [String]; var moreLifts: Int; var exerciseCount: Int; var sets: Int
      var mobilityMinutes: Int; var heatName: String?; var heatMinutes: Int?
  }
  struct TodayNote { var kind: String; var nextDay: String?; var text: String? }   // kind: restDay | nothingExpected | plan
  ```
  - They come from Task 4's `HeroFacts`, `WeekStrip` and `DayNote`, over `LiftSnapshot.plan()`.
  - `trainingDays` is the profile's `schedule.trainingDays`.
- Produces (Kotlin):
  ```kotlin
  // LiftAppBridge and LiftAppModel gain:
  suspend fun today(nowMillis: Long, zoneId: String): BridgeResult<TodayScreen>   // bridge
  suspend fun today(): BridgeResult<TodayScreen>                                    // model
  data class TodayState(val screen: TodayScreen?, val problem: BridgeProblem?)
  class TodayViewModel(private val model: LiftAppModel) : ViewModel() {
      val state: StateFlow<TodayState>   // pulls on init, and when Ready's revision or today changes
      fun retry()
  }
  object TodayText {
      fun eyebrow(session: TodaySession, strings: Strings): String      // "Session 2 of 4 · Block week 2"; "Next session · Assessment"
      fun contents(session: TodaySession, strings: Strings, locale: Locale): String
      // "Squat, bench press, row and 3 more · 19 sets · +9 min mobility · 10 min sauna"
      fun note(note: TodayNote, strings: Strings, locale: Locale): String
      // restDay: "Rest day. Next planned: Thursday. Train today if you like; the plan just moves along."
  }
  ```
  - `contents` capitalises the first letter, as iOS does. Set and exercise counts are plurals.
  - The weekday in `note` comes from `LocalDate.parse(nextDay).dayOfWeek.getDisplayName(TextStyle.FULL, locale)`.
- The screen:
  - The header is the date as an eyebrow, from `DateFormat.getBestDateTimePattern(locale, "EEEEMMMMd")` over `today`, then "Today".
  - The week strip shows day numbers from `today`'s dates.
  - The hero card has the eyebrow, "~55 min" on the right, the title, then the contents.
  - The note goes under it.
  - Tags: the page is `today.screen`, the note `today.heroNotes`, and Try again `today.retry`.

- [ ] **Step 1: Write the failing tests.**
  - `TodayScreenTests` (Swift), over an in-memory `LiftApp` onboarded with a 4-day schedule on Monday 2026-10-19 in `"Europe/Oslo"`:
    - `afterOnboardingTodayIsTheAssessment`: `session.stage == "assessment"`, `sessionIndex == 1`, `sessionCount` greater than 0 and `hasBlock`.
    - `theWeekFollowsTheZonePassedIn`. At 2026-10-25T23:30Z, Oslo's `today` is `"2026-10-26"` and its week starts `"2026-10-26"`. Los Angeles's `today` is `"2026-10-25"` and its week starts `"2026-10-19"`.
    - `aRestDayNotesTheNext`: on Wednesday, `note == TodayNote(kind: "restDay", nextDay: "2026-10-22", text: nil)` and `sessionIndex == nil`.
    - `beforeOnboardingThereIsNoSession`: `session == nil` and `hasBlock == false`.
    - `ContractTests`: `todayScreenMatchesTheContract` (every optional present), and `emptyTodayMatchesTheContract`.
  - `ContractTest`: the two pairs, and `kotlinHasNoFieldTheFilesLack` for the Today types.
  - `TodayTextTest` (`XmlStrings`, `Locale.UK`), iOS's words for the same facts:
    - eyebrow (2 of 4, week 2, no check-in) gives `"Session 2 of 4 · Block week 2"`;
    - (nil, assessment, check-in) gives `"Next session · Assessment · Check-in"`;
    - contents (`["squat","bench press","row"]`, 3 more, 19 sets, mobility 9, sauna 10) give the line above;
    - no lifts and 4 exercises give `"4 exercises"`;
    - the rest-day note on 2026-10-22 gives `"Thursday"` in the sentence.
  - `TodayViewModelTest`:
    - `pullsOnStart`;
    - `pullsAgainWhenTheRevisionMoves`;
    - `pullsAgainWhenTheDayMoves`;
    - `doesNotPullWhenNothingMoved` (a status with the same revision and day);
    - `aFailureShowsTryAgain`.
  - `TodayScreenTest` (device): onboard through `LiftAppModel.completeOnboarding` with the welcome's answers and goals `["stronger"]`, then host `TodayScreen`. `today.screen` is shown, and the eyebrow text contains "Assessment".
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh android-bridge-test` and `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → compile errors.
- [ ] **Step 3: Implement the Swift side.** Write the files with `UPDATE_CONTRACT=1`, read the diff, and run the bridge tests → pass.
- [ ] **Step 4: Implement the Kotlin side and the screen.**
- [ ] **Step 5: Run the checks.**
  - `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected :lift:app` → pass.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 6: Commit.** "Show Today on Android: the date, the week, today's session and its note".

Apple: none.

---

### Task 10: The shell — Navigation 3, launch arguments, the root, and screenshots

**Files:**
- Modify: `Android/gradle/libs.versions.toml`:
  - version `navigation3 = "1.2.2"`, with a comment: the newest stable, Google Maven, 2026-12-12; built on Compose 1.11 and lifecycle 2.10.0;
  - libraries `androidx-navigation3-runtime` (`androidx.navigation3:navigation3-runtime`), `androidx-navigation3-ui` (`androidx.navigation3:navigation3-ui`), and `androidx-lifecycle-viewmodel-navigation3` (`androidx.lifecycle:lifecycle-viewmodel-navigation3`, `version.ref = "lifecycle"`).
- Modify: `Android/lift/app/build.gradle.kts`: the three libraries, `kotlin-serialization` for the keys, and `buildFeatures { buildConfig = true }`.
- Modify: `Android/gradle/verification-metadata.xml`, regenerated as `docs/android.md` says.
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/{LaunchArguments,RootScreen,MainScreen}.kt`
- Modify: `MainActivity.kt`. It shows `RootScreen`, or `SampleSessionScreen` with `-sampleSession`, and calls `model.refresh()` in `onResume` beside `DeviceZone.check()`.
- Modify: `Android/design/src/main/kotlin/dev/svindland/stadig/design/Theme.kt:266` (the contrast state starts from `UiModeManager`'s contrast, not false) and `Card.kt:79` (a fill that's `Unspecified` falls back to the card colour).
- Modify: `Android/lift/app/src/main/res/values/strings.xml`: `error_could_not_start` no longer says to close the app above Try again.
- Modify: `Scripts/android.sh` (`android_shot`, added to the dispatch list) and `Scripts/build.sh` (`android-shot`, with its line in the header).
- Test: `Android/lift/app/src/test/kotlin/dev/svindland/stadig/lift/LaunchArgumentsTest.kt` (`:lift:app`'s first JVM test: add `testImplementation(libs.junit)`); `Android/lift/app/src/androidTest/.../FirstRunTest.kt`; refit `SampleSessionScreenTest.kt`

**Interfaces:**
- Consumes: Task 6's `LiftAppModel` and `AppState`; Task 8's `OnboardingFlow`; Task 9's `TodayScreen` and `TodayViewModel`.
- Produces:
  ```kotlin
  data class LaunchArguments(val inMemoryStore: Boolean, val onboardingStep: String?, val skipOnboarding: Boolean, val sampleSession: Boolean) {
      companion object {
          val NONE: LaunchArguments
          /** iOS's names. Read only in debug builds: release builds get NONE whatever the intent says. */
          fun parse(args: List<String>, debug: Boolean): LaunchArguments
      }
  }
  @Serializable data object TodayKey : NavKey
  @Composable fun RootScreen(model: LiftAppModel, arguments: LaunchArguments)
  @Composable fun MainScreen(model: LiftAppModel)   // NavDisplay over rememberNavBackStack(TodayKey)
  ```
  - `RootScreen` shows, by `model.state`:
    - `Opening`: the plain Ink page.
    - `Failed`: the problem in words, with Try again (`root.retry`) calling `refresh()`. `NewerData` says the data is from a newer Stadig Lift, and to update the app.
    - `Ready(onboarded = false)`: `OnboardingFlow`.
    - `Ready(onboarded = true)`: `MainScreen`.
    - The root sets `Modifier.semantics { testTagsAsResourceId = true }`.
  - With `skipOnboarding`, `MainActivity` calls `model.skipOnboarding()` once, before showing the root.
  - `MainScreen`'s `NavDisplay` takes the saveable-state and ViewModel-store entry decorators. Take their names from the 1.2.2 and 2.10.0 jars: `rememberSaveableStateHolderNavEntryDecorator`, `rememberViewModelStoreNavEntryDecorator`. `TodayKey`'s entry makes `TodayViewModel` with `viewModel { … }`, so the entry scopes it.
- `Scripts/android.sh android_shot <name> [launch args…]`:
  - It runs on the phone emulator (`android_serial phone`), with `SHOT_DIR` (default `.superpowers/sdd/2026-12-11-android-apps/shots`), `FONT_SCALE` (default 1.0) and `NIGHT` (`no`/`yes`).
  - Steps:
    1. Set `settings put system font_scale` and `cmd uimode night`.
    2. `am force-stop dev.svindland.stadig.lift`.
    3. `am start -W -n dev.svindland.stadig.lift/.MainActivity --esa args -inMemoryStore,<args joined by commas>`.
    4. Wait 3 s, then `exec-out screencap -p > $SHOT_DIR/<name>.png`.
    5. Put the font scale and night mode back.
  - It installs nothing: run `android-gradle :lift:app:installDebug` first.

- [ ] **Step 1: Write the failing tests.**
  - `LaunchArgumentsTest`:
    - `debugReadsIOSNames`: `["-inMemoryStore", "-onboardingStep", "goals"]` gives in memory and `"goals"`.
    - `releaseReadsNothing`: any args with `debug = false` give `NONE`.
    - `aStepWithNoValueIsIgnored`.
  - `FirstRunTest` (device). It launches `MainActivity` through `ActivityScenario.launch` with an `args` extra, and uses `createEmptyComposeRule()`.
    - `aNewPersonOnboardsIntoToday`, with `-inMemoryStore`:
      1. `onboarding.next` (welcome), `onboarding.goalStronger`, then `onboarding.next` until the button reads "Start the assessment", then once more.
      2. `today.screen` is shown within 10 s.
    - `theStepArgumentOpensThatStep`: `-onboardingStep focus` shows `onboarding.focusGlutes`.
    - `backFromTodayLeavesTheApp`: after `-skipOnboarding`, `pressBackUnconditionally()` finishes the activity.
    - `aNewerStoreShowsTheProblem`:
      1. Write a `user_version` 2 file at `liftStorePath` before launch, without `-inMemoryStore`.
      2. `root.retry` is shown, and `onboarding.next` isn't.
      3. Delete the file after.
  - `SampleSessionScreenTest` launches with `-sampleSession`. `recreateKeepsTheSet` uses the scenario's `recreate()`. Before its first assertion, `theAppSetsTZBeforeSwift` waits until `DeviceZone.zone` equals `ZoneId.systemDefault().id` (the API 37 boot-time broadcast, the M1a flake).
- [ ] **Step 2: Run them and check that they fail.**
- [ ] **Step 3: Add the libraries and regenerate the verification metadata.**
  - With the phone emulator up, run the documented command (`docs/android.md`, "Dependency verification").
  - Read the diff: only `androidx.navigation3`, `androidx.navigationevent`, `androidx.lifecycle:lifecycle-viewmodel-navigation3` and their own dependencies' entries are new.
  - Keep the aapt2 Linux entry.
  - Then `Scripts/build.sh android-gradle checkAllowedGroups` → pass.
- [ ] **Step 4: Implement it.** `LaunchArguments`, the root, `MainScreen`, `MainActivity`, the two design fixes, the copy fix and `android_shot`.
- [ ] **Step 5: Run the checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected` → pass.
  - `Scripts/build.sh android-gradle :lift:app:installDebug && Scripts/build.sh android-shot welcome` → a PNG of the welcome.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 6: Commit.** "Open Stadig Lift on Android at onboarding or Today, on Navigation 3".

Apple: none.

---

### Task 11: The M2a gate

**Files:**
- Modify: `agent-docs/decisions.md`: an entry, "Android M2a: the app model and first run", with M2.1–M2.8 and M2.12. Each says what was decided, why, and what it costs if wrong.
- Modify: `agent-docs/verification.md`:
  - what ran, what was looked at and with which shots, and what wasn't run;
  - the owner's items still pending: the stair-machine name in the catalog, a real phone, Play Console.
- Modify:
  - `docs/lift.md`: Android's launch arguments and what Android leaves out for now (Health's step).
  - `docs/android.md`: the app model, the bridge's suspend API and `SwiftHandle`, the screens so far, `android-shot`, and Android's own test tags.
  - `docs/package-tests.md`: the new LiftEngine and LiftCore suites.
  - `docs/ci-cd.md`: the emulator legs' minutes, and Ruling M2.12.
  - `CLAUDE.md` and `CONTRIBUTING.md`: `android-shot` in Commands.
  - `docs/architecture.md`: LiftEngine's new job (the app model's rules).
  - No CHANGELOG line: nothing someone using the Apple apps sees changed.

- [ ] **Step 1: Swift.**
  - `Scripts/build.sh lint` → clean.
  - `STRICT=1 Scripts/build.sh test` → every package passes.
  - `STRICT=1 Scripts/build.sh android-bridge-test` → pass.
- [ ] **Step 2: Android.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-packages` → builds.
  - `Scripts/build.sh android-test` → every package, under both zones, LiftEngine's new suites among them.
  - `Scripts/build.sh android-connected` and the Wear device test → pass.
  - `Scripts/build.sh android-size` → record each ABI's download next to M1b's.
- [ ] **Step 3: Apple.**
  - `Scripts/build.sh unit lift` and `unit macro` → TEST SUCCEEDED.
  - `ONLY=AppUITests Scripts/build.sh ui lift` → pass.
  - `Scripts/build.sh ios`, `watch`, `macro`, `macro-watch`, `mac lift`, `mac macro`, `vision lift` and `vision macro` → BUILD SUCCEEDED, no warnings.
- [ ] **Step 4: Look at it on the phone emulator.** `SHOT_DIR=.superpowers/sdd/2026-12-11-android-apps/m2a-shots`. Take:
  - every onboarding step (`-onboardingStep <step>`);
  - Today (`-skipOnboarding`);
  - the welcome, goals, body and Today again at `FONT_SCALE=2.0`;
  - goals and Today with `NIGHT=yes`.

  Read each shot: nothing clipped at 200%, edge-to-edge insets right, the Ink look, no dynamic colour. Then:
  - Walk onboarding by hand once.
  - Check predictive back on a step: hold back, see the preview, release.
  - Time a Today pull after onboarding from `logcat`'s bridge timings, and the onboarding round trip per tap. Record both in `verification.md`; the notes' risk is a tap above 16 ms.
- [ ] **Step 5: Look at iOS** (the `run-app` skill): onboarding (`-onboardingStep goals`, then a walk to the assessment) and Today (`-seedSampleData`) read as on `main`. Take shots into the same folder.
- [ ] **Step 6: Review.**
  - A whole-part review of the M2a commits (superpowers:requesting-code-review).
  - Have it check that no Kotlin file decodes a record payload or calculates, and that every moved iOS function's body is the package's.
  - Fix what it finds.
- [ ] **Step 7: Commit the docs**, with explicit paths. Message: "Record M2a's rulings and checks".
- [ ] **Step 8: Push and watch CI.**
  - `git push origin claude/android-apps`.
  - `gh run watch <id> --exit-status` for ci.yml and android.yml on the head.
  - Then `gh workflow run android.yml --ref claude/android-apps`, and watch it: both emulator legs green, `FirstRunTest` at API 31 among them.
- [ ] **Step 9: Report.**
  - The head commit, the green run ids, the sizes and the timings.
  - What wasn't run, and why.
  - The rulings.
  - The owner's items.
  - Whether M2a lands on `main` alone (Ruling M2.11).
