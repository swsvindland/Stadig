# Stadig on Android, M5a: Stadig Macro's core, onboarding and Today — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stadig Macro installs and opens on an Android phone: a new person sets up and reaches Today, and a debug launch with sample data shows a real Today, with every number worked out by the Swift code the iOS app calls.

**Architecture:**
- **A second Swift core beside Stadig Lift's.** `Android/bridge` stays one Swift package and gains `MacroCore`, its own library with its own Java package. Each app builds and packs only its own core.
- **One copy of the Kotlin plumbing.** The Swift thread, the zone and the result types move out of `:swift` into `:swiftcall`, which is told which core it runs. `:swift` stays LiftCore's module and `:macro:swift` is MacroCore's.
- **Rules move first.** Macro's record kinds, reading rules, what a recompute may save, onboarding, starting a plan, Today's facts and the sample person move from the iOS app into NutritionEngine, with tests. The iOS app calls them and behaves exactly as before.
- **One handle, whole screens.** `MacroApp` owns the store, the records and the analysis, and answers with screen JSON. `MacroAppModel`, owned by the `Application`, wraps it; view models pull their screen again when its revision or day moves. This is Stadig Lift's shape (`LiftApp`, `LiftAppModel`): copy its patterns, comments and test style.
- **The USDA catalog is a file.** `usda.db` ships as an app asset, is copied to the app's files once per install, and MacroCore opens it by path.

**Tech Stack:** Swift 6.4.3 (Xcode's toolchain; the Swift SDK for Android), swift-java 0.7.0 (JNI), Kotlin 2.5.0, kotlinx.serialization 1.13.0, Compose BOM 2026.09.00, Navigation 3 1.2.2, lifecycle 2.10.0, Swift Testing, JUnit 4. No new library: everything is in `Android/gradle/libs.versions.toml` already, and `verification-metadata.xml` doesn't change.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`: "Where it lives", "The bridge", "Moving logic out of the iOS app models", "Data on one device", "Screens and layouts".

Also read, before Task 1:
- `docs/android.md`, whole: the bridge, the contract, threads, the environment, the portability notes;
- `docs/macro.md`: how Stadig Macro behaves, and its debug launch arguments;
- M2a's plan, `2026-12-12-android-m2a-app-model-first-run.md`, for how Lift's first part was built.

**This is the first of M5's parts.** M5b brings logging: the tab bar, search over the USDA catalog, the logger, weigh-ins, and Today's composer, tiles and Up next. The planner's notes for the later parts are in `.superpowers/sdd/2026-12-11-android-apps/m5-planning-notes.md`. Git ignores that folder, so a fresh worktree doesn't have it, and nothing here depends on it.

## A cold checkout

Each implementer works in a fresh worktree. The Mac already has the Swift toolchain and Android SDK for it, the NDK, Android Studio's JDK and the emulator images. The worktree starts with no build of its own.

1. Run every command from the worktree's root, through the scripts. A bare `./gradlew` has no JDK or SDK, and nothing writes `local.properties`; any Gradle task is `Scripts/build.sh android-gradle <task>`.
2. `Scripts/build.sh android-doctor` first. It says what's missing and how to get it. Run `android-setup` only if it says so.
3. The first `android-build` compiles swift-java's host tools and every package into `/tmp/system-android-<checkout>`, which is new for each worktree. It needs the network (swift-java comes from GitHub) and takes far longer than the ones after it: CI's build takes about 26 minutes with cold caches. Run it once, in the background, before writing code.
4. The first device command makes and boots this checkout's own emulator, without a window, and leaves it running. Name it by its serial in every `adb` call: `Scripts/android.sh android_serial phone` prints it.
5. The first `Scripts/build.sh unit macro` makes this checkout's own simulator. `off.db` and `supplements.db` aren't in git; tests that need them skip.
6. After the worktree is removed: `Scripts/build.sh prune`.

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

(M1's fix has landed: `DeviceZone` keeps `TZ` on the phone's zone. The rule to pass the moment and zone in stands.)

From the spec and Stadig Lift's parts:
- Kotlin never decodes a record payload and never calculates. Rounding, units, "left" or "over", a share of a ruler: Swift says each. Kotlin words and draws it.
- Every Swift call runs on `SwiftThread`. An error becomes a `BridgeProblem` a screen can show, never a crash.
- **Contract types have no default values.** An optional is nullable, and a missing key decodes as null. An enum crosses as its `rawValue`, a day as `Day.iso`, an id as `UUID.uuidString`, a moment as milliseconds since 1970. Every type has a golden file in `Android/bridge/Contract/`, named `macro-…` since Lift's are in the same folder, read by Swift's `MacroContractTests` and Kotlin's `MacroContractTest`. A Swift type and its Kotlin mirror change in the same task.
- Labels a package defines and the engine's sentences cross as strings. Words an iOS view writes go in `strings.xml`. A sentence put together from facts is built in `:macro:shared`, with a JVM test that pins iOS's English.
- What the person types crosses as text, and Swift reads it (`TypedNumber`).
- The Ink look from `:design`, never dynamic colour. Edge to edge, predictive back, readable at 200% font. No dead control, no icon library: marks are vector drawables.
- Debug launch arguments are read only when `BuildConfig.DEBUG`, from the intent's string-array extra `args`, with iOS's names.
- The application id is `dev.svindland.stadig.macro`.

From CLAUDE.md:
- Swift 6 strict concurrency, zero warnings, `Scripts/build.sh lint` clean. Android Lint's warnings are errors; ktlint clean.
- Swift Testing. Tests are deterministic: fixed dates, fixed zones, seeded randomness.
- Never edit `*.xcodeproj` by hand: change `Scripts/generate-project.py` and run it.
- A change to an Apple app's model or screens builds for every platform it runs on.
- Never `git add -A` or `git commit -a`. Commit your own files by explicit path. End every commit message with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`.

### Shared files, and Stadig Lift's work

Lift is being worked on at the same time. This plan edits these shared files, keeps each edit small, and touches no other file outside Macro's own:

| Shared file | Edit | Task |
|---|---|---|
| `Android/settings.gradle.kts` | include `:swiftcall`, `:macro:swift`; then `:macro:shared`; then `:macro:app` | 1, 4, 5 |
| `Android/bridge/Package.swift` | the `MacroCore` product and target, `BridgeSupport`, a second test target; then the FoodDatabase dependency | 1, 6 |
| `Android/bridge/Sources/LiftCore/` | `BridgeJSON.swift` and `TypedNumber.swift` move to `BridgeSupport`; the files that use them gain one import | 1 |
| `Android/swift/`, new `Android/swiftcall/` | the plumbing moves, with its Kotlin package unchanged | 1 |
| `Android/build-logic/` | the `SwiftBuild` task moves here from `Android/swift/build.gradle.kts` | 1 |
| `LiftApplication.kt`, `WearApplication.kt`, `DeviceZoneTest.kt` | one call each names its core | 1 |
| `Scripts/android.sh`, `Scripts/build.sh` | which core to build, two test runs, `APP=macro` for shots, `:macro:app`'s device tests | 1, 5 |
| `Scripts/generate-project.py` and the Macro project it writes | the `Records` folder goes | 2 |
| Lift's Sources DTO and its Kotlin mirror | move to `BridgeSupport` and `:swiftcall`, only if Lift's sheet has landed (below) | 5 or 7 |
| `docs/android.md`, `docs/architecture.md`, `docs/building.md`, `docs/ci-cd.md`, `docs/package-tests.md`, `README.md`, `CLAUDE.md`, `agent-docs/` | what's new | 8 |

It doesn't edit `Android/design`, `libs.versions.toml`, `Packages/SystemCore` or `Packages/SystemRecords`. If a task turns out to need one of them, say so in its report rather than widening the edit quietly.

Three things Lift is adding meet this part:

1. **The zone.** `DeviceZone.zone` is becoming `StateFlow<String?>`: null until Swift's first answer (M2c's plan, `2026-12-13-android-m2c-today.md`, Task 1, ruling P129). `MacroAppModel` is written against that shape. It waits for the first zone that isn't null before its first call, and reads the zone before the clock. Its parameter is `StateFlow<String?>`, which today's `StateFlow<String>` satisfies too. So a Macro worktree that starts before the change has landed codes to the non-null flow it finds, and adapts at the merge: `DeviceZone.kt` takes Lift's change in its new folder.
2. **Steppers that repeat while held** land in `:design` (M2b2's plan, `2026-12-23-android-m2b2-session-parity.md`, Task 1), with a leading mark for `ChoiceCard`. Use `:design`'s steppers and cards as they are on the day, and write none.
3. **Sources.** The same plan's Task 4 adds one bottom sheet for the studies behind the numbers. If it's on the branch when Task 5 or Task 7 runs, show it under onboarding's last step (`onboarding.sources`, topics calories and macros) and at Today's end (`today.sources`, calories, macros, quality and nutrients), and move its DTO to `BridgeSupport` and its Kotlin mirror to `:swiftcall` if they aren't there yet. If it isn't, leave the link out and list it for M5b. Don't write a second sheet.

## Rulings this part proposes

Task 8 records these in `agent-docs/decisions.md`, each with what it costs if wrong. The numbers are the notes'.

- **X1** One `Android/bridge` package with two libraries and a small `BridgeSupport`. If wrong: files move to a second package, and a cold build doubles.
- **X2** `:swift` keeps LiftCore; its plumbing becomes `:swiftcall`, told its core by `SwiftProcess.start`. If wrong: another refactor of Lift's modules.
- **X3** Macro's record kinds live in NutritionEngine, which depends on SystemRecords. If wrong: they move back, and the kind tests say if one changed.
- **X5** `usda.db` is an app asset, copied to the app's files once per install. If wrong: 4.5 MB kept twice.
- **X6** Without the big catalogs the app works, and has no packaged foods. If wrong: people who log mostly branded food wait for M5h.
- **X8** The sample person lives in NutritionEngine, compiled everywhere, reached on Android only from a debug launch. If wrong: unused code in release apps.
- **X9** Today only shows in this part: where the plan is, what's left, the macros and the week. If wrong: the first build is a look rather than a try until M5b.
- **X10** Onboarding leaves out Health (M5j) and "Set my own targets" (M5c): three steps, not four. If wrong: someone with a coach's numbers sets them later.
- **X11** MacroCore saves what iOS's recompute saves (a plan moved onto the weeks, the due check-in, a managed plan's change) as it reads. If wrong: a status read writes, and a bug there repeats on every resume.
- **X14** Task 1 reaches the shared Android branch as soon as it's reviewed. If wrong: Lift rebases once more than it needed to.
- **X16** The two cores' Swift tests run in separate processes. If wrong: a few seconds a run.

## Review Focus

1. **Lift is unchanged by the split.** The same tests, by count, before and after; `libMacroCore.so` in no Lift APK and `libLiftCore.so` in no Macro one. Task 1's checks.
2. **Two devices stay in step.** A read that applies the week's check-in writes once, and the same records however often it's read. Task 4's `readingTwiceSavesTheCheckInOnce`; Task 2's `theManagedChangeIsStampedFromItsCopy`.
3. **Finishing setup twice, or after a failure part-way.** One profile, one settings record, one weigh-in, and the first day of the assessment stays. Task 4's `finishingTwiceSavesOnce` and `aFinishThatFailedCarriesOn`.
4. **Another zone, and midnight.** Today, the assessment's day and the week follow the zone in the call. No call before Swift has named its zone. Task 4's `theFirstCallWaitsForTheZone`, Task 7's `justPastMidnightIsTheNewDay`.
5. **A store or a catalog that won't open.** A newer store says so, and never shows onboarding over it. A failed catalog copy leaves an app that opens. Task 5's `aNewerStoreShowsTheProblem`, Task 6's `aCopyThatFailsLeavesNoFile`.

## Files this part makes

| Area | Files |
|---|---|
| NutritionEngine | `Sources/NutritionEngine/{StoredRecords,MacroReading,MacroUpkeep,CheckInSaves,PlanStart,MacroOnboarding,TodayFacts,SampleEater}.swift`, with a test file each |
| Bridge | `Sources/BridgeSupport/`; `Sources/MacroCore/{swift-java.config,SystemZone,MacroCoreError,MacroApp,MacroApp+Debug,MacroContract,OnboardingScreen,TodayScreen,SampleFoods}.swift`; `Tests/MacroCoreTests/`; `Contract/macro-*.json` |
| Gradle modules | `Android/swiftcall`, `Android/macro/swift`, `Android/macro/shared`, `Android/macro/app` |
| iOS | `AppModel.swift`, `OnboardingView.swift`, `TodayModel.swift`, `TodayHero.swift`, `ThisWeekCard.swift`, `SampleData.swift`; `Records/MacroRecords.swift` goes |

**Order.** Tasks 1 and 2 share no file and can run side by side in two worktrees. From Task 3 on, each needs the one before it.

---

### Task 1: The second core: `MacroCore` and `BridgeSupport`, `:swiftcall` and `:macro:swift`

Nothing a person sees changes, and Stadig Lift behaves as before. At the end, an empty Macro core loads on the emulator and answers with its zone.

**Files:**
- Create: `Android/bridge/Sources/BridgeSupport/{BridgeJSON,TypedNumber}.swift` (`git mv` from `LiftCore`), `Android/bridge/Sources/MacroCore/{swift-java.config,SystemZone.swift,MacroCoreError.swift}`, `Android/bridge/Tests/MacroCoreTests/{MacroCoreSuites,MacroSystemZoneTests}.swift`
- Create: `Android/swiftcall/build.gradle.kts`; `git mv` from `Android/swift/src/main/kotlin/…/swift/`: `Bridge.kt`, `DeviceZone.kt`, `SwiftHandle.kt`, `SwiftProcess.kt`, `SwiftThread.kt`; and their JVM tests `BridgeCallTest`, `SwiftHandleTest`, `SwiftThreadTest`
- Create: `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/LiftSwift.kt`; `Android/macro/swift/{build.gradle.kts,consumer-rules.pro}`, `…/main/kotlin/dev/svindland/stadig/macro/swift/MacroSwift.kt`, `…/androidTest/kotlin/dev/svindland/stadig/macro/swift/MacroZoneTest.kt`
- Create: `Android/build-logic/src/main/kotlin/dev/svindland/stadig/buildlogic/SwiftBridge.kt` and `stadig.swift-bridge.gradle.kts`
- Modify: `Android/bridge/Package.swift`, the LiftCore sources and tests that use the two moved types, `Android/swift/build.gradle.kts`, `Android/settings.gradle.kts`, `LiftApplication.kt`, `WearApplication.kt`, `DeviceZoneTest.kt`, `Scripts/android.sh`, `Scripts/build.sh` (its help)

**Interfaces:**
- `Package.swift`: products `LiftCore` and `MacroCore`, both `.dynamic`; a plain target `BridgeSupport` (no jextract plugin; its types are `package`, so jextract writes no Java for them); `MacroCore` depends on NutritionEngine, SystemCore, SystemRecords, SQLiteStore, SwiftJava and `BridgeSupport`, with the `JExtractSwiftPlugin`. `swift-java.config`: `{"javaPackage": "dev.svindland.stadig.macro.core", "mode": "jni"}`.
- ```swift
  public func systemZoneChanged() -> String          // MacroCore's own, as LiftCore's
  public enum MacroCoreError: Error, Equatable {
      case unknownTimeZone(String), storage(String), newerData, invalidRequest(String)
  }
  ```
- ```kotlin
  package dev.svindland.stadig.swift                 // in :swiftcall; the package name stays, so Lift's imports do too

  /** The Swift core this process runs: one an app, given to [SwiftProcess.start] before any Swift loads. */
  interface SwiftCore {
      /** Has Foundation read the zone again; its own id for it. On SwiftThread. */
      fun systemZoneChanged(): String
      /** The problem a screen shows for this core's own error, or null when [failure] isn't one. On SwiftThread. */
      fun problem(failure: Exception): BridgeProblem?
  }
  object SwiftProcess { fun start(context: Context, core: SwiftCore) }
  object DeviceZone { fun start(context: Context, core: SwiftCore) /* the rest as it is on the branch */ }

  object LiftSwift : SwiftCore                       // :swift, with liftStorePath
  object MacroSwift : SwiftCore                      // :macro:swift, package dev.svindland.stadig.macro.swift
  fun macroStorePath(context: Context): String       // noBackupFilesDir/macro.sqlite
  ```
  `bridgeCall` catches `Exception`, asks the started core for its problem, and falls back to `Unexpected`; `LinkageError` stays as it is. `LiftCoreError.problem()` stays in `:swift`, exhaustive over its cases, and `MacroCoreError.problem()` is written the same way. `:swift` and `:macro:swift` each expose `:swiftcall` as `api`.
- The convention plugin `stadig.swift-bridge` takes `swiftBridge { library = "MacroCore"; packages = listOf(…) }` and registers what `:swift` registers today: one ABI for debug, all for release, the generated Java once. `MacroCore`'s packages are SystemCore, SystemRecords and NutritionEngine. The bridge's inputs for each library leave out the other core's `Sources` folder, so an edit to one app's core doesn't rebuild the other's.
- `Scripts/android.sh`: `android_bridge_build <LiftCore|MacroCore> <abi> <config> <jni> [<java>]` builds `--product <library>`, and copies that library and its generated Java. `android_bridge_test` runs `--filter LiftCoreTests`, then `--filter MacroCoreTests`, as two processes (X16): the zone tests change `TZ` for the whole process. Arguments passed to it still go through to one run.
- `MacroCoreSuites` is a serialized parent suite that sets `TZ` to `America/New_York` and calls `systemZoneChanged()` before any test. A few engine properties read the process's zone (`WeighIn.day`, the day a plan was made), so every MacroCore test uses that zone unless it says otherwise and puts it back.

**Behaviours to test:**
- `BridgeCallTest` (JVM, over a fake core): a value comes back as `Ok`; the core's error as the problem it names; an exception the core doesn't know, as `Unexpected`; an `UnsatisfiedLinkError`, as `Unexpected`; a failure before `start`, as `Unexpected`.
- `MacroSystemZoneTests`: `TZ` set to `Asia/Tokyo`, then `systemZoneChanged()` → `"Asia/Tokyo"`; back to `America/New_York` after.
- `MacroZoneTest` (device): after `SwiftProcess.start(context, MacroSwift)`, `DeviceZone.apply("Asia/Tokyo")` returns `"Asia/Tokyo"`, and MacroCore agrees.
- `BridgeSupport` with `UPDATE_CONTRACT` unset: every Lift golden file is byte for byte as it was.

**Steps:**
- [ ] Before any edit, on a clean checkout: run `STRICT=1 Scripts/build.sh android-bridge-test`, `Scripts/build.sh android-build` and `Scripts/build.sh android-connected`. Write the test counts down, for `:swift` and `:lift:app` each.
- [ ] Move the Swift files, add the targets, and get the bridge tests green.
- [ ] Move the Kotlin files and add the modules. Update Lift's three call sites.
- [ ] Move the build task into build-logic, and change the scripts.
- [ ] Run the checks below, and compare the counts. Lift's are the same in total, some of them now counted under `:swiftcall`.

**Run:**
- `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh android-bridge-test` → two runs, both pass
- `Scripts/build.sh android-build` and `android-lint` → BUILD SUCCESSFUL
- `Scripts/build.sh android-connected` and `Scripts/build.sh android-connected :macro:swift` → pass, counts above zero
- `unzip -l Android/lift/app/build/outputs/apk/debug/*.apk | grep Core.so` → `libLiftCore.so` only
- With `/tmp/system-android-<checkout>/bridge` removed, `Scripts/android.sh android_bridge_build LiftCore arm64-v8a debug <scratchpad>/jni` → builds, and the build folder has no `MacroCore.build`

Apple: none.

**Commit:** "Give the Android bridge a second core for Stadig Macro, and one copy of its Kotlin plumbing"

This commit goes to the shared Android branch as soon as it's reviewed (X14).

---

### Task 2: NutritionEngine holds the records and what a recompute may save; iOS uses them

**Files:**
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/{StoredRecords,MacroReading,MacroUpkeep,CheckInSaves,PlanStart}.swift`; tests `{MacroRecordKindsTests,MacroReadingTests,MacroUpkeepTests,CheckInSavesTests,PlanStartTests}.swift`
- Modify: `Packages/NutritionEngine/Package.swift` (depends on `../SystemRecords`; the doc comment), `Apps/MacroTrack/iOS/App/AppModel.swift`, `Scripts/generate-project.py` (`Records` leaves both targets' folders and `groups`, and the comment over `macro_watch`), then regenerate
- Delete: `Apps/MacroTrack/Records/MacroRecords.swift`

**Interfaces:**
- `StoredRecords.swift`: the eleven conformances of `MacroRecords.swift`, with their kinds and versions unchanged, and `MacroSettings.singletonID` made public. `@retroactive` and `nonisolated` go.
- ```swift
  /// How Stadig Macro reads its stored records, on every platform.
  public enum MacroReading {
      public static func profile(_ records: [ProfileRecord]) -> SharedProfile?
      public static func settings(_ all: [MacroSettings]) -> MacroSettings       // inForce, else new ones under singletonID
      public static func plan(_ all: [PhasePlan]) -> PhasePlan?
      public static func entries(_ all: [FoodEntry]) -> [FoodEntry]              // by date; so are the next four
      public static func weighIns(_ all: [WeighIn]) -> [WeighIn]
      public static func supplementLogs(_ all: [SupplementLog]) -> [SupplementLog]
      public static func water(_ all: [WaterLog]) -> [WaterLog]
      public static func fasts(_ all: [Fast]) -> [Fast]                          // by start
      public static func supplements(_ all: [Supplement]) -> [Supplement]        // by name, as a person sorts them
      public static func checkIns(_ all: [CheckIn]) -> [CheckIn]                 // by day, then updatedAt
      public static func onboarded(profile: SharedProfile?, settings: MacroSettings) -> Bool
  }

  /// What reading the store may save: each nil when there's nothing to.
  public enum MacroUpkeep {
      public static func planOnWeeks(_ plan: PhasePlan?, stored: PhasePlan?, onboarded: Bool, today: Day, lifeModes: [LifeModePeriod]) -> PhasePlan?
      public static func dueCheckIn(_ analysis: MacroAnalysis, plan: PhasePlan?, onboarded: Bool) -> CheckIn?
      public static func managedUpdate(_ analysis: MacroAnalysis, analysed: PhasePlan?, stored: PhasePlan?, onboarded: Bool) -> PhasePlan?
  }

  /// Check-ins to save and to delete, and the day whose check-in the person has now seen to.
  public struct CheckInSaves: Hashable, Sendable {
      public var saves: [CheckIn]
      public var deletes: [UUID]
      public var putAway: Day?
      /// One check-in in its day's place, keeping the day's answers and tape (`saveForItsDay`).
      public static func forItsDay(_ checkIn: CheckIn, stored: [CheckIn]) -> CheckInSaves
      /// The person's own targets, or going back to the plan's: today's, and next week's when it's made (`saveOwn`).
      public static func own(_ checkIn: CheckIn, stored: [CheckIn], today: Day) -> CheckInSaves
  }

  /// What starting a plan saves (`AppModel.start`).
  public struct PlanStart: Sendable {
      public var plan: PhasePlan
      public var replacedPlans: [UUID]
      public var checkIns: CheckInSaves
      public var settings: MacroSettings
      public static func make(
          _ plan: PhasePlan, fromPlanCheck: Bool, analysis: MacroAnalysis, latestWeighIn: WeighIn?, storedPlans: [PhasePlan],
          current: PhasePlan?, checkIns: [CheckIn], settings: MacroSettings, today: Day, now: Date) -> PlanStart
  }
  extension MacroAnalysis {
      /// The plan for the person's goals from today: one Stadig Macro runs with Leaner among them, else the usual one.
      public func recommendedPlan() -> PhasePlan
  }
  ```
- iOS's `AppModel` keeps every signature its tests and views use (`ordered`, `start(_:fromPlanCheck:)`, `setOwnTargets`, `recommendation`), its observation, its revisions, its background analysis, its toasts, and the order it saves in. `saveMade`'s second save over a tombstone, stamped now, stays a store matter; MacroCore repeats it in Task 4.
- Move the bodies and their comments; don't rewrite them.

**Behaviours to test:**
- `MacroRecordKindsTests`: the kinds are `settings, entry, weigh-in, day-status, plan, check-in, supplement, supplement-log, water, fast, saved-meal`, each at version 1; `singletonID.uuidString == "00000000-0000-5000-8000-000000005E77"`.
- `MacroReadingTests`:
  - two settings records → `inForce`'s choice; none → new settings under `singletonID`;
  - check-ins for one day at 09:00 and 10:00 and one for the day before → day before, 09:00, 10:00;
  - supplements "Vitamin 10" and "Vitamin 9" → 9, then 10;
  - a profile with `onboardedAt` nil isn't set up, and neither are settings without a profile.
- `MacroUpkeepTests`:
  - `theDueCheckInNeedsAPlan`: a due check-in with no plan → nil; with a plan but not set up → nil; with both → that check-in, its stamp untouched;
  - `theManagedChangeIsStampedFromItsCopy`: an update to a plan stamped T → the same change stamped T + 0.001 s; nil when the stored copy differs from the analysed one, or has another id;
  - `aPlanAlreadyOnTheWeeksIsLeft` → nil.
- `CheckInSavesTests`:
  - `todaysIsReplacedAndKeepsItsAnswers`: a check-in with answers and tape on the day, under another id → that id deleted, one saved with the answers and tape, stamped no earlier than 0.001 s after the old one;
  - `onASundayNextWeeksFollows`: own targets on Sunday 2026-12-13 with Monday's check-in made → both saved, `putAway == 2026-12-14`;
  - with no other check-in, `putAway` is the check-in's own day.
- `PlanStartTests`:
  - a first plan → its check-in is dated today, the settings' `phaseOverride` is nil, and `checkInPutAway` is today;
  - a second plan → the first's id in `replacedPlans`;
  - from the plan check, with today's phase unchanged → no check-in saved.

**Steps:**
- [ ] Write the package tests, and see them fail to compile.
- [ ] Move the code, and see them pass.
- [ ] Point `AppModel` at it, drop `Records/`, regenerate the projects, and run the checks.

**Run:**
- `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh test NutritionEngine`
- `Scripts/build.sh unit macro` → TEST SUCCEEDED, with the count it had before
- `Scripts/build.sh macro`, `macro-watch`, `mac macro`, `vision macro` → no warnings
- `python3 Scripts/generate-project.py` twice → the second changes nothing
- `Scripts/build.sh android-packages NutritionEngine`; `Scripts/build.sh android-test NutritionEngine`

**Commit:** "Move Stadig Macro's records, reading rules and what a recompute saves into NutritionEngine"

---

### Task 3: Onboarding's rules into NutritionEngine; iOS uses them

**Files:**
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/MacroOnboarding.swift`; test `MacroOnboardingTests.swift`
- Modify: `Apps/MacroTrack/iOS/Onboarding/OnboardingView.swift`, `Apps/MacroTrack/iOS/App/AppModel.swift` (`completeOnboarding`)

**Interfaces:**
```swift
public enum MacroOnboardingStep: String, CaseIterable, Sendable { case welcome, about, weight, health, start }

public enum MacroOnboarding {
    /// The answers setup starts from: no goals, 1–3 years of training, made by Stadig Macro.
    public static func fresh(units: UnitPreference, now: Date) -> SharedProfile
    /// The steps the ruler counts, without the welcome. `health` false leaves Health's out.
    public static func counted(health: Bool) -> [MacroOnboardingStep]
    /// The step after, or nil when setup finishes there: no weight means no starting point to show.
    public static func next(after step: MacroOnboardingStep, health: Bool, reused: Bool, hasStart: Bool) -> MacroOnboardingStep?
    /// The step before, or nil at the welcome. A profile from another app skipped About you.
    public static func before(_ step: MacroOnboardingStep, health: Bool, reused: Bool) -> MacroOnboardingStep?
    /// About you needs a goal; the weight may be empty, but not implausible.
    public static func canContinue(_ step: MacroOnboardingStep, goals: [OutcomeGoal], weightTyped: Bool, weightKg: Double?) -> Bool
    /// The profile's year when someone could be born in it, else 1990.
    public static func birthYear(of profile: SharedProfile, today: Day) -> Int
    /// The number typed as kilograms, when a person could weigh it.
    public static func weightKg(_ typed: Double?, unit: WeightUnit) -> Double?
    public static func startingPoint(profile: SharedProfile, weightKg: Double?, today: Day) -> StartingPoint?
    /// The profile finishing saves: the year the picker showed, unless a reused profile has its own.
    public static func answered(_ profile: SharedProfile, reused: Bool, today: Day) -> SharedProfile
}

/// What finishing saves. Each nil when the store already has it: setup synced in from another device is kept as it is.
public struct MacroSetup: Sendable {
    public var profile: SharedProfile?
    public var settings: MacroSettings?
    public var weighIn: WeighIn?
    public static func finishing(
        _ profile: SharedProfile, weightKg: Double?, hasProfile: Bool, settings: [MacroSettings], weighIns: [WeighIn], today: Day,
        now: Date) -> MacroSetup
}
```
`completeOnboarding(profile:weightKg:own:)` keeps its signature and its order: the profile, sharing it, the settings, the weigh-in, `reload`, then the person's own targets through Task 2's `CheckInSaves.own`. The view keeps its layout, its words and its Health code.

**Behaviours to test** (today is Monday 2026-12-14 unless said):
- Counted with Health: about, weight, health, start (4). Without: about, weight, start (3).
- Next: welcome → about, or weight when reused. Weight → health with Health. Weight → start without it, and → nil without a starting point. Before start → health, or weight without it. Before weight → about, or welcome when reused.
- `canContinue`: about with no goal is false, with one true; weight empty is true; typed with nil kilograms is false.
- `birthYear`: nil → 1990; 1985 → 1985; 1899 and 2020 → 1990. The years someone can be born in are 1926 to 2016.
- `weightKg`: 82 kg → 82; 180 lb → 81.6466266 within 0.000001; 8.2 kg, 20 kg, 400 kg and nil → nil.
- The starting point of a man of 82 kg and 180 cm, born 1990, training 4 days, with nothing else → **2,670 kcal, 150 g protein, 340 g carbs, 80 g fat**, shares 0.2239, 0.5075 and 0.2687 within 0.0001, 21 days. No weight → nil.
- Finishing on an empty store: the settings are under `singletonID`, `onboardedAt == now`, `assessmentStart == today`; the weigh-in is at `now`.
- Finishing over settings that were set up, with a profile stored → profile and settings nil; the weigh-in is still saved. With one already today → no weigh-in.
- Finishing over settings that were set up with no profile stored → both saved, as iOS does.

**Run:** `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh test NutritionEngine`; `Scripts/build.sh unit macro`; `ONLY=AppUITests Scripts/build.sh ui macro`; `Scripts/build.sh macro`, `mac macro`, `vision macro`; `Scripts/build.sh android-test NutritionEngine`. Then look at iOS's onboarding from the welcome to Today with the `run-app` skill (`-inMemoryStore`), once with a weight and once without.

**Commit:** "Move Stadig Macro's onboarding rules into NutritionEngine"

---

### Task 4: `MacroApp`: the store, the status and onboarding, and its Kotlin model

**Files:**
- Create: `Android/bridge/Sources/MacroCore/{MacroApp,MacroContract,OnboardingScreen}.swift`; tests `MacroCoreTests/{MacroAppTests,MacroOnboardingScreenTests,MacroContractTests}.swift`; `Contract/{macro-app-status,macro-onboarding-request,macro-onboarding-screen,macro-onboarding-start}.json`
- Create: `Android/macro/shared/build.gradle.kts` (as `:lift:shared`'s, over `:macro:swift`; namespace `dev.svindland.stadig.macro.shared`), `MacroContract.kt`, `MacroAppBridge.kt`, `MacroAppModel.kt`, `MacroOnboardingViewModel.kt`, `MacroOnboardingText.kt`, `res/values/strings.xml`; tests `MacroContractTest`, `FakeMacroAppBridge`, `MacroAppModelTest`, `MacroOnboardingViewModelTest`, `MacroOnboardingTextTest`
- Modify: `Android/settings.gradle.kts`

**Interfaces:**
```swift
public final class MacroApp {
    public init(path: String, inMemory: Bool) throws(MacroCoreError)
    public func statusJSON(nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String
    public func onboardingJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String
    public func completeOnboarding(answersJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String
}

struct MacroAppStatus: Codable, Equatable { var onboarded: Bool; var revision: Int; var today: String }
struct MacroOnboardingRequest: Codable, Equatable {
    var step: String                       // a MacroOnboardingStep
    var move: Int                          // -1, 0 or 1
    var answers: MacroOnboardingAnswers?   // nil on the first request
    var localeID: String                   // its region picks the first units
}
struct MacroOnboardingAnswers: Codable, Equatable {
    var goals: [String]                    // OutcomeGoal, in the order picked
    var weightUnit: String                 // "kg" or "lb"; lengths follow it, as on iOS
    var sex: String
    var birthYear: Int?
    var heightText: String                 // as typed; unchanged when the units change
    var daysPerWeek: Int                   // 0...7
    var experience: String
    var weightText: String
}
struct MacroChoice: Codable, Equatable { var id: String; var label: String }
struct MacroOnboardingScreen: Codable, Equatable {
    var step: String
    var position: Int; var count: Int      // 0 of 3 on the welcome
    var answers: MacroOnboardingAnswers
    var goals: [MacroChoice]; var sexes: [MacroChoice]; var experiences: [MacroChoice]
    var birthYear: Int; var firstYear: Int; var lastYear: Int
    var weightSymbol: String; var lengthSymbol: String
    var weightRefused: Bool
    var canContinue: Bool
    var finishes: Bool                     // the button here ends setup
    var start: MacroStart?
}
struct MacroStart: Codable, Equatable {
    var kcal: Int
    var protein: MacroShare; var carbs: MacroShare; var fat: MacroShare
    var assessmentDays: Int
}
struct MacroShare: Codable, Equatable { var grams: Int; var percent: Int; var share: Double }
```
```kotlin
interface MacroAppBridge {
    suspend fun status(nowMillis: Long, zoneId: String): BridgeResult<MacroAppStatus>
    suspend fun onboarding(request: MacroOnboardingRequest, nowMillis: Long, zoneId: String): BridgeResult<MacroOnboardingScreen>
    suspend fun completeOnboarding(answers: MacroOnboardingAnswers, nowMillis: Long, zoneId: String): BridgeResult<MacroAppStatus>
    fun close()
}
class RealMacroAppBridge(path: String, inMemory: Boolean) : MacroAppBridge

class MacroAppModel(bridge: MacroAppBridge, clock: () -> Long, zone: StateFlow<String?>, scope: CoroutineScope) {
    val state: StateFlow<MacroAppState>        // Opening, Ready(status), Failed(problem), as LiftAppModel's AppState
    val problems: SharedFlow<BridgeProblem>
    fun refresh()
    suspend fun followTheClock(): Nothing      // the status on each whole minute, as M2c's P128
    // onboarding, completeOnboarding, skipOnboarding and close, as LiftAppModel's
}
class MacroModels                              // one model a process, by MacroStoreChoice, as LiftModels
```

**How `MacroApp` reads:**
- `refresh` reads every kind on the first call and after its own writes, through `MacroReading`. It analyses again when the day has moved or food logged for later has come due (`FoodLog.isStale(at:)`), as iOS's `refreshDay` does.
- Each reading then does what iOS's `recompute` and `show` do, in that order: `planOnWeeks`; the analysis; the due check-in, saved again stamped `now` if a newer deletion kept it out; `managedUpdate`; and, if it saved anything, the analysis once more. A pass that saves moves the revision by one. The next pass finds nothing to save.
- The analysis is `MacroAnalyst.analyse(state, calendar:)` with the call's calendar. Pass the call's `today`, `now` and calendar wherever the engine takes one: `MacroState`, `FoodLog`, `WeekDesk.board`, `Day.at`, `Day.date`. Nothing here calls `Date()`, `Day.today` or `.current`, and no shared-container file is read (M5l).
- It writes with `RecordDatabase.save` and `delete`, never `insert`, whose answer for a skipped copy M5b has to settle.
- `completeOnboarding` keeps `LiftApp`'s flags, so a retry after a failure carries on where it stopped.
- `LiftApp`'s `Moment`, `decode` and error mapping are the pattern. Copy what's small. If a third file wants the same helper, it goes to `BridgeSupport`.

**Behaviours to test:**
- `MacroAppTests` (in memory; now is 2026-12-14 09:00 in New York):
  - a new store → `{"onboarded":false,"revision":0,"today":"2026-12-14"}`; the same moment in `Pacific/Kiritimati` → `"2026-12-15"`;
  - zone `"Mars/Olympus"` → `unknownTimeZone`; a file with a newer schema → `newerData`, its bytes unchanged; a path that can't be made → `storage`;
  - `finishingSavesTheThree`: 82 kg typed → one profile, one settings record with `assessmentStart` 2026-12-14, one weigh-in of 82 kg, and the status says onboarded;
  - `finishingTwiceSavesOnce`: again two days later → the same three records, `assessmentStart` still 2026-12-14;
  - `aFinishThatFailedCarriesOn`: the settings' save fails once → an error, and the status isn't onboarded; the retry → one of each;
  - `readingTwiceSavesTheCheckInOnce`: a store with a plan whose last check-in was 8 days ago → the first status saves one check-in and moves the revision by 1, the second saves nothing. The records equal what `AppModel` saves from the same store (use the fixture of `WeekCheckInAppTests`).
- `MacroOnboardingScreenTests`:
  - the first request, for the welcome with `en-US` → no goals, `lb` and `in`, birth year 1990, 1926 to 2016, 3 days, experience `intermediate`; `nb-NO` → `kg` and `cm`;
  - about without a goal, move 1 → stays on about, `canContinue` false; with `leaner` → weight, 2 of 3;
  - weight `"8"` in kg → refused, can't continue; `"82,5"` → fine; empty → can continue, and `finishes` true; `"82"` → `finishes` false, and move 1 → start, 3 of 3;
  - switching to `lb` with `"82"` typed → the text is still `"82"`, and it reads as 82 lb;
  - start for the person of Task 3 → kcal 2670; 150 g at 22%, 340 g at 51%, 80 g at 27%; 21 days;
  - goals come in `OutcomeGoal.allCases`' order: Leaner, Bigger and stronger, Stronger, Fitter, More mobile, Healthier overall;
  - a move of 2, or step `"health"` → `invalidRequest`.
- `MacroAppModelTest` (virtual time, fake bridge):
  - `theFirstCallWaitsForTheZone`: zone null → no call after `advanceUntilIdle()`; then `"Europe/Oslo"` → one status, with `"Europe/Oslo"`;
  - `theClockIsReadAfterTheZone`: a clock that moves while the zone is awaited → the call carries the later moment;
  - `theDayMovesAtMidnightWithTheAppOpen`: from 23:59:30 in Oslo, `followTheClock()`, 30 s on → the new day;
  - a store that won't open is `Failed`, never onboarding; a read that fails while `Ready` stays `Ready` and says one problem.
- `MacroOnboardingViewModelTest`: quick taps are both kept; typing isn't overwritten by an older answer; a second finish while one runs is ignored; a finish that fails says so and can be tried again.
- `MacroOnboardingTextTest` pins iOS's English from `OnboardingView.swift`: "4 days a week"; "That doesn't look like a weight in kg. Check the number, or leave it empty."; "Calories split: 22% protein, 51% carbs, 27% fat"; "An early estimate. It sharpens as you log and weigh in over 21 days."; "2,670".
- `MacroContractTest`: each golden file decodes strictly and encodes back to the same value, and Kotlin has no field the files lack.

**Steps:**
- [ ] Write the Swift tests, then `MacroApp`. Write the golden files with `UPDATE_CONTRACT=1 Scripts/build.sh android-bridge-test`, and read the diff: only `macro-` files changed.
- [ ] Write the Kotlin mirror and its tests, then the bridge, the model, the view model and the words.

**Run:** `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh android-bridge-test`; `Scripts/build.sh android-gradle :macro:shared:testDebugUnitTest`; `Scripts/build.sh android-build`, `android-lint`.

**Commit:** "Give Stadig Macro on Android its app model: the store, the status and onboarding"

---

### Task 5: The app on the emulator: the shell and onboarding

From here Stadig Macro installs and opens. After setup it shows Today's date and title, and Task 7 fills it.

**Files:**
- Create: `Android/macro/app/{build.gradle.kts,proguard-rules.pro}`, `src/main/AndroidManifest.xml`, `src/main/res/**`, and in `src/main/kotlin/dev/svindland/stadig/macro/`: `MacroApplication.kt`, `MainActivity.kt`, `LaunchArguments.kt`, `RootScreen.kt`, `MainScreen.kt`, `onboarding/{OnboardingFlow,WelcomeStep,AboutStep,WeightStep,StartStep}.kt`, `today/TodayPage.kt`
- Create: `src/test/…/LaunchArgumentsTest.kt`; `src/androidTest/…/{FirstRunTest,OnboardingStepsTest}.kt`
- Modify: `Android/settings.gradle.kts`, `Scripts/android.sh` (`android_shot`, `android_connected`), `Scripts/build.sh` (its help)

**What to build:**
- **Gradle and the manifest** as `:lift:app`'s, without the Drive check's build types: application id and namespace `dev.svindland.stadig.macro`, version `0.1` (1), target 36, the three ABIs with the same check against `ANDROID_ABIS`, English only. `allowBackup` false, with Lift's data extraction rules. No permissions.
- **The icon** from `docs/images/macro-icon.png`, built as Lift's is from its own (`ic_launcher_foreground.xml` says how): foreground and one-colour PNGs in five densities, a background colour sampled at the artwork's edge, and the adaptive icon. It's Stadig's own art; draw nothing new.
- **The theme** `StadigTheme(accent = Ink.macro, onAccent = InkColor(light = 0xFFFFFF, dark = 0x04291A))`, in `InkColor`'s own notation, the window in `Ink.ground`.
- **`LaunchArguments`**: `-inMemoryStore`, `-uiTesting` (implies it), `-onboardingStep about|weight|start` (start fills in 82 kg, as iOS), `-skipOnboarding` and `-locale <tag>` (both Android's own, as in Lift). A release build reads none.
- **The shell** as Lift's: `SwiftProcess.start(this, MacroSwift)` first in `onCreate`; `RootScreen` switches by the model's state (`root.retry`, `root.snackbar`); `MainScreen` is a Navigation 3 stack holding Today; `refresh()` and `DeviceZone.check()` on resume, and `followTheClock()` while resumed.
- **Onboarding**, from iOS's `OnboardingView.swift` at compact width, with its words and identifiers:
  - Welcome: the app's name, the three points with a mark each, `onboarding.getStarted`.
  - About you: goals (`onboarding.goal.<raw>`, more than one), Units (`onboarding.units`, "kg, cm" or "lb, in"), Sex (`onboarding.sex`), Born (`onboarding.birthYear`, a bottom sheet of years, newest first, opened at the one shown), Height (`onboarding.height`), days a week from 0 to 7 (`onboarding.trainingDays`), Lifting for (`onboarding.experience`), `onboarding.continue`.
  - Your weight: `onboarding.weight` with its unit, the footer or the refusal, `onboarding.continue`. The footer drops iOS's last sentence, "Health fills this in if your scale syncs to it.", until M5j.
  - Here's your starting point: the kilocalories (`onboarding.kcal`), the split bar and grams in the macros' colours, "An early estimate…", `onboarding.start`. No "Set my own targets" (X10).
  - Back, on screen and by gesture, goes a step back, as Lift's `OnboardingFlow` does it. A ruler says how far through, out of 3.
- **`android_shot`** takes `APP=lift` (the default) or `macro`, for the package it opens. **`android_connected`** without arguments also runs `:macro:app`.

**Behaviours to test:**
- `LaunchArgumentsTest`: each argument parses; `-onboardingStep` with another flag after it is null; a release build gives `NONE`.
- `FirstRunTest` (device):
  - `aNewPersonOnboardsIntoToday`: get started, Leaner, continue, "82", continue, `onboarding.kcal` shows, start → `today.screen`;
  - `withoutAWeightSetupEndsAtTheWeight`: empty, and the button → `today.screen`;
  - `theStepArgumentOpensThatStep`: `start` shows a number;
  - `backFromTodayLeavesTheApp`;
  - `aNewerStoreShowsTheProblem`: Try again shows, and no `onboarding.getStarted`.
- `OnboardingStepsTest` (device): answers survive a recreate of the activity; "8" on the weight step disables continue and shows the refusal; at 200% font nothing is cut (Lift's `isCut` check); a right-to-left locale mirrors the step.

**Run:**
- `Scripts/build.sh android-build`, `android-lint`
- `Scripts/build.sh android-connected :macro:app` → pass, count above zero
- `Scripts/build.sh android-gradle :macro:app:installDebug`, then with `SHOT_DIR=<scratchpad>/m5a-shots APP=macro SIZE=phone`: `Scripts/build.sh android-shot welcome`, `… about -onboardingStep about`, `… weight -onboardingStep weight`, `… start -onboardingStep start`; the last two again with `NIGHT=yes`, and with `FONT_SCALE=2.0`. Look at each beside iOS's.
- `unzip -l Android/macro/app/build/outputs/apk/debug/*.apk | grep Core.so` → `libMacroCore.so` only

**Commit:** "Open Stadig Macro on Android: its shell and onboarding"

---

### Task 6: The USDA catalog on disk, and the sample person

**Files:**
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/SampleEater.swift`; test `SampleEaterTests.swift`
- Modify: `Apps/MacroTrack/iOS/App/SampleData.swift` (`seedIfEmpty` and `seedToday` use it), `Apps/MacroTrack/Tests/AppModelTests.swift` (the pins below)
- Create: `Android/bridge/Sources/MacroCore/{MacroApp+Debug,SampleFoods}.swift`; test `MacroCoreTests/MacroSampleTests.swift`; `Contract/macro-debug-seed.json`
- Modify: `Android/bridge/Package.swift` (MacroCore gains FoodDatabase), `MacroApp.swift`, `Android/macro/swift/build.gradle.kts` (its package list), `MacroContract.kt`, `MacroAppBridge.kt`, `MacroAppModel.kt`
- Create: `Android/macro/app/src/main/kotlin/…/catalog/CatalogFile.kt`; tests `CatalogFileTest.kt` (JVM), `CatalogDeviceTest.kt`
- Modify: `Android/macro/app/build.gradle.kts` (the asset), `LaunchArguments.kt`, `MacroApplication.kt`

**Interfaces:**
```swift
/// The sample eater: three and a half weeks of a believable person, the same one each time.
public enum SampleEater {
    public struct Options: Hashable, Sendable {
        public var units: UnitPreference
        public var processed: Bool          // -sampleProcessed
        public var skipsYesterday: Bool     // -sampleEmptyYesterday
        public var savesMeals: Bool         // false: -sampleNoMeals
    }
    public struct Sample: Sendable {
        public var profile: SharedProfile
        public var settings: MacroSettings
        public var entries: [FoodEntry]
        public var weighIns: [WeighIn]
        public var statuses: [DayStatus]
        public var savedMeals: [SavedMeal]
    }
    /// `food` gives the entry for an amount of what a query finds in the catalog; nil uses the sample's own round numbers.
    public static func sample(
        profile: SharedProfile?, today: Day, now: Date, calendar: Calendar, options: Options,
        food: (_ query: String, _ grams: Double, _ date: Date) -> FoodEntry?) -> Sample
    /// Yesterday's food from before 17:00, at the same times today, where they've passed (-seedToday).
    public static func today(like yesterday: [FoodEntry], today: Day, now: Date, calendar: Calendar) -> [FoodEntry]
}

public init(path: String, catalogPath: String, inMemory: Bool) throws(MacroCoreError)   // MacroApp's; "" is no catalog
public func debugSeed(argumentsJSON: String, nowMillis: Int64, zoneID: String) throws(MacroCoreError) -> String   // the status after
struct MacroDebugSeed: Codable, Equatable {
    var sample: Bool; var plan: Bool; var today: Bool; var ownTargets: Bool
    var imperial: Bool; var processed: Bool; var emptyYesterday: Bool; var noMeals: Bool
}
```
```kotlin
/** The catalog as a file SQLite can open: copied from the app's assets once for each install or update. */
class CatalogFile(private val folder: File, private val key: String, private val open: () -> InputStream) {
    /** The file's path, copying it first if it isn't there; null when it couldn't be. Off the main thread. */
    fun path(): String?
}
class RealMacroAppBridge(path: String, catalogPath: () -> String?, inMemory: Boolean) : MacroAppBridge
```

**How:**
- **The asset.** `:macro:app` registers a task that copies `Packages/FoodDatabase/Sources/FoodDatabase/Resources/usda.db` alone into a generated assets folder (`addGeneratedSourceDirectory`), so git keeps one copy.
- **The copy** goes to `noBackupFilesDir/catalogs/usda-<key>.db`, where `key` is the package's `lastUpdateTime`: first to a `.tmp`, then renamed. Older ones are deleted after. It runs on `SwiftThread` as the handle opens.
- **MacroCore** opens `FoodCatalog(usda: url, off: nil, region: "us")` once. The region only orders packaged foods, and there are none. It never names `FoodCatalog.standard()` or `bundledUSDA`: `Bundle.module` ends an Android app's process.
- **The sample.** Move `seedIfEmpty`'s draws in their order, `SampleRandom(seed: 2_600)` included. The order of the draws is what makes the person the same each time. Building an entry from a catalog food (`FoodUnits`, `extras(for:)`) stays with each caller, until M5b gives that code a home.
- `debugSeed` does nothing to a store that has a profile or entries. `plan` starts `recommendedPlan()` through `PlanStart`; `ownTargets` is iOS's 180, 210 and 60 g. No score days are written (X12), and no shared container is read. Kotlin calls it only when `BuildConfig.DEBUG`, before the first screen, from `-seedSampleData`, `-seedPlan`, `-seedToday`, `-seedOwnTargets`, `-imperial`, `-sampleProcessed`, `-sampleEmptyYesterday` and `-sampleNoMeals`.

**Behaviours to test:**
- **Pin the sample before moving it.** Add an iOS app test over `SampleData.seedIfEmpty` that writes down what it makes today: how many entries, weigh-ins, statuses and saved meals; the first and last weigh-in to 0.01 kg; the entries' summed kilocalories to 1 kcal. Those numbers aren't in this plan because they come out of the seeded draws. Run it, fix the values in the test, then move the code. The test passes unchanged after, and `MacroSampleTests` expects the same values.
- `SampleEaterTests` (`food` always nil): 24 days, the first weigh-in at 07:00, none today; the same twice; `skipsYesterday` leaves yesterday empty and every other day as it was; `savesMeals` false → none.
- `MacroSampleTests`, over the real `usda.db`: every entry has a `foodID`, so all eleven queries find a food; the saved meals are "Oats and yogurt" and "Chicken and rice"; with an empty `catalogPath` the seed still fills 24 days. `-seedPlan` leaves one plan and one check-in for today; with Leaner among the goals the plan is one Stadig Macro runs. Seeding twice adds nothing. No file under `Sources/MacroCore` contains `standard()` or `bundledUSDA`.
- `CatalogFileTest`: the first call copies and the second opens nothing; `aCopyThatFailsLeavesNoFile` (a stream that throws half-way → null, no `.db`, and the next call copies whole); a new key replaces the old file; a left-over `.tmp` is overwritten.
- `CatalogDeviceTest`: the copied file is 4,493,312 bytes, the asset's size. Read the asset's length rather than writing the number down, so a rebuilt catalog doesn't break it. `-inMemoryStore -seedSampleData` reaches `today.screen`.

**Run:** `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh test NutritionEngine`; `Scripts/build.sh unit macro`; `Scripts/build.sh macro`, `mac macro`, `vision macro`; `STRICT=1 Scripts/build.sh android-bridge-test`; `Scripts/build.sh android-build`, `android-lint`; `Scripts/build.sh android-connected :macro:app`; `Scripts/build.sh android-test NutritionEngine`.

**Commit:** "Ship Stadig Macro's USDA catalog on Android, and open it with the sample person"

---

### Task 7: Today, with the engine's numbers

**Files:**
- Create: `Packages/NutritionEngine/Sources/NutritionEngine/TodayFacts.swift`; test `TodayFactsTests.swift`
- Modify: `Apps/MacroTrack/iOS/App/AppModel.swift` (`DayIntake` goes, `targets(on:)`), `Today/{TodayModel,TodayHero,ThisWeekCard}.swift`
- Create: `Android/bridge/Sources/MacroCore/TodayScreen.swift`; test `MacroCoreTests/MacroTodayTests.swift`; `Contract/{macro-today-screen,macro-today-first-day}.json`
- Create in `:macro:shared`: `MacroTodayViewModel.kt`, `MacroTodayText.kt`, their tests; modify `MacroContract.kt`, `MacroAppBridge.kt`, `strings.xml`
- Modify `:macro:app`'s `today/TodayPage.kt`; create `today/{Hero,WeekCard}.kt`; test `androidTest/…/TodayPageTest.kt`

**Interfaces:**
```swift
public struct DayIntake: Equatable, Sendable { public var eaten: Nutrients; public var later: Nutrients; public var counted: Nutrients { get } }

/// Where the day is in the plan, or whose targets it has: what the eyebrow says after the date.
public enum TodayPlace: Hashable, Sendable {
    case none, ownTargets, assessment(day: Int, of: Int), assessing, phase(String, week: Int, of: Int)
    case miniCutMaintenance, dietBreak, deloadWeek, crunch, ill, vacation
    public init(_ analysis: MacroAnalysis?, today: Day)
}

public struct TodayHeroFacts: Hashable, Sendable {
    public enum Reading: String, Sendable { case left, over, eaten, logged }
    public struct MacroGrams: Hashable, Sendable {
        public enum Kind: String, Sendable { case protein, carbs, fat }
        public var kind: Kind
        public var grams: Int           // left or over; the day's own without a target
        public var reading: Reading
        public var leftToSay: Int?      // never below 0, as VoiceOver says it
        public var target: Int?
        public var fraction: Double     // 0...1 of the ruler
    }
    public var calories: Int
    public var reading: Reading
    public var eaten: Int
    public var planned: Int?            // food for later, from half a kilocalorie
    public var target: Int?
    public var fraction: Double?
    public var note: String?            // nil in the plan's own phase
    public var macros: [MacroGrams]     // protein alone while carbs and fat are off
    public init(targets: DailyTargets?, intake: DayIntake, showAllMacros: Bool)
}

public struct WeekCardFacts: Hashable, Sendable {
    public enum Line: Hashable, Sendable { case none, one(Int), eachDay }
    public struct DayRuler: Hashable, Sendable {
        public var day: Day; public var timing: WeekDay.Timing
        public var eaten: Int; public var planned: Int?; public var target: Int?
        public var eatenShare: Double; public var totalShare: Double; public var targetShare: Double?
    }
    public struct Average: Hashable, Sendable {
        public var kcal: Int; public var logged: Int; public var planned: Int; public var protein: Int; public var proteinTarget: Int?
    }
    public var line: Line; public var days: [DayRuler]; public var average: Average?
    public init(_ board: WeekBoard)
}
extension MacroAnalyst {
    /// A day's targets as they stood: today's, a day the analysis kept, else worked out again.
    public static func standing(on day: Day, _ state: MacroState, _ analysis: MacroAnalysis) -> DailyTargets
}
```
iOS's `todayEyebrow`, `TodayHero` and `ThisWeekCard` take their numbers and choices from these, and keep their layout, words and identifiers. `AppModel.targets(on:)` keeps its cache.

`MacroApp.todayJSON(nowMillis:zoneID:)` answers a `MacroTodayScreen`: `day` (iso), `place` (`kind`, `label`, `number`, `of`), `hero` and `week`, field for field the facts above, with enums as raw values. `MacroAppBridge` gains `suspend fun today(nowMillis: Long, zoneId: String): BridgeResult<MacroTodayScreen>`. The week's log has no planned dishes until M5f.

**The page**, from iOS's one-column Today: the eyebrow and "Today"; the hero (numeral 64, ruler 28 high, "1,240 eaten · 624 planned" across from "2,200 target", the note, three macros over thin rulers); then This week (rulers 92 high, radius 7, at least 4 high once anything's eaten, today outlined, food for later at 35%, each day's target as a line, then the average). Macros and averages stand one over the other at the accessibility sizes. Tags: `today.screen`, `today.calories`, `today.eatenOfTarget`, `today.targetsNote`, `today.thisWeek`, `today.thisWeek.day.<i>`, `today.thisWeek.kcal`, `today.thisWeek.protein`. A day isn't a button until the Log tab is there, and there's no settings button (X9). Wider than a phone, the column is 560 dp and centred, as Lift's.

**Behaviours to test:**
- `TodayFactsTests`, the hero, for targets of 2,200 kcal, 180, 220 and 60 g:
  - eaten 1,240 kcal, 95 P, 130 C, 38 F; later 624 kcal, 45 P, 60 C, 22 F → 336 left; eaten 1240, planned 624, target 2200, fraction 0.8473 within 0.0001; protein 40 left, carbs 30 left, fat 0 left;
  - the same with 27 g of fat later → fat 5 over, 0 left to say;
  - counted 2,250 kcal → 50 over; no calorie target → 1864 logged, or 1240 eaten with nothing later;
  - later of 0.4 kcal → no `planned`; `showAllMacros` false → protein alone; mode `.phase` → no note; mode `.own` → `Targets.ownNote`.
- The place, by mode: the assessment's third day of 21; a cut's first week of 4 → `phase("Cut", week: 1, of: 4)`; a managed mini-cut's last week → `miniCutMaintenance`, where any other break is `dietBreak`.
- The week: one target all week → `one(2200)`; two → `eachDay`; none → `none`. Shares stay within 0 and 1.
- `MacroTodayTests`:
  - `theFirstDay`, just after setup by the person of Task 3 at 2026-12-14 09:00 in New York: assessment, day 1 of 21; 0 eaten; the note "Eat as you normally do and log everything. No deficit or surplus yet."; protein 150 left of 150; carbs and fat 0 with no target; the week from 2026-12-14, today first, `line` none, no average;
  - `justPastMidnightIsTheNewDay`: 2026-12-15 00:01 → day 2 of 21; the same moment in Los Angeles → 2026-12-14, day 1;
  - `aSundayEndsItsWeek`: 2026-12-20 is the seventh day, not the first of the next week;
  - `theSampleWithAPlan`, at 18:00 with sample, plan and today seeded: the hero's target is the check-in's kilocalories, `reading` is left or over, and the numbers equal the facts made from the same records in the test.
- `MacroTodayTextTest` pins iOS's English: "Wed, Nov 11 · Cut, week 1 of 4"; "Mon, Dec 14 · Assessment, day 1 of 21"; "· Your targets", "· Mini-cut, maintenance week", "· Diet break", "· Deload week", "· Crunch", "· Ill", "· Vacation"; "1,601 kcal left"; "1,240 eaten · 624 planned"; "2,200 target"; "Protein", "40 g left of 180 g"; "Line is 2,200 target", "Lines are each day's target"; "Monday, 2,180 kcal, target 2,200", "Today, 599 kcal so far, 640 planned", "Friday, nothing yet", "Tuesday, nothing logged"; "a day · 2 logged, 5 planned"; "a day, of 150 g".
- `MacroTodayViewModelTest`: a new revision pulls once; a new day at the same revision pulls once; neither pulls nothing.
- `TodayPageTest` (device): seeded with a plan, `today.calories` says "left" or "over" and `today.thisWeek` has seven days; first day, "0 kcal eaten"; at 200% font nothing is cut.

**Run:** `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh test NutritionEngine`; `Scripts/build.sh unit macro`; `Scripts/build.sh macro`, `mac macro`, `vision macro`; `STRICT=1 Scripts/build.sh android-bridge-test`; `Scripts/build.sh android-build`, `android-lint`; `Scripts/build.sh android-connected :macro:app`; `Scripts/build.sh android-test NutritionEngine`. Then `android-shot` with `APP=macro SIZE=phone`: `today-first -skipOnboarding`, `today -seedSampleData -seedPlan -seedToday`, `today-own` with `-seedOwnTargets` too; the second again with `NIGHT=yes`, `FONT_SCALE=2.0`, and `SCROLL=1`. Compare with iOS launched with the same arguments (`run-app`), and look at iOS's own Today for any change.

**Commit:** "Show Stadig Macro's Today on Android, with the engine's numbers"

---

### Task 8: The M5a gate, and an app to click through

The whole-branch review comes before this task. This one is the docs, every check, and the app left ready on the emulator.

**Files:**
- `docs/android.md`: the two cores and their modules; adding a call to MacroCore; `macro.sqlite`; the catalog as an asset, closing the `Bundle.module` portability note; the engine properties that read the process's zone; Macro's screens and tags so far; Android's launch arguments for Macro; what Macro's Today leaves out and which part brings it; the known gap of packaged foods.
- `docs/macro.md`: the records and rules now in NutritionEngine (its Records and Watch paragraphs name the old folder), and the launch arguments Android takes.
- `docs/architecture.md`: NutritionEngine's new job and its line to SystemRecords in the diagram, the `Records/` row, the bridge's two cores. `README.md`: the same diagram.
- `docs/package-tests.md`: the new suites. `docs/building.md` and `docs/ci-cd.md`: what the android commands now cover.
- `CLAUDE.md`: `android-shot`'s `APP=macro`, `android-connected`'s default.
- `agent-docs/decisions.md`: the rulings above. `agent-docs/verification.md`: what ran, what was looked at, what wasn't.
- No `CHANGELOG.md` line: nobody using the Apple apps would notice a change.

**Steps:**
- [ ] **Swift:** `Scripts/build.sh lint`; `STRICT=1 Scripts/build.sh test`; `STRICT=1 Scripts/build.sh android-bridge-test`.
- [ ] **Android:** `Scripts/build.sh android-build`, `android-lint`, `android-packages`, `android-test`; `Scripts/build.sh android-connected` (Lift's modules and `:macro:app`) and `android-connected :macro:swift`. Record each module's count.
- [ ] **Apple:** `Scripts/build.sh unit macro`, `unit lift`; `macro`, `macro-watch`, `mac macro`, `vision macro`, `ios`, `watch`; `ONLY=AppUITests Scripts/build.sh ui macro`.
- [ ] **Parity:** `git log <this plan's commit>..origin/main -- Apps/MacroTrack/iOS/Onboarding Apps/MacroTrack/iOS/Today`. List what iOS changed since, and either bring it over or carry it.
- [ ] **Time and size:** from logcat on the emulator, seeded: opening to the first screen, `status`, `today` and an onboarding answer. The release bundle's arm64 download (`Scripts/build.sh android-gradle :macro:app:bundleRelease`), if there's time for its slow first build; otherwise say it wasn't measured.
- [ ] **By hand, on this checkout's emulator:** onboarding from the welcome to Today with a weight; again without one; back through every step; a rotation in the middle; the zone changed in Settings with the app open, then put back.
- [ ] **Leave it ready to click.** Install the debug build, export `ANDROID_HOME` as `android-doctor` prints it, then:

  ```sh
  S=$(Scripts/android.sh android_serial phone); ADB=$ANDROID_HOME/platform-tools/adb
  $ADB -s $S shell pm clear dev.svindland.stadig.macro
  $ADB -s $S shell am start -n dev.svindland.stadig.macro/.MainActivity --esa args -seedSampleData,-seedPlan,-seedToday
  ```

  Without `-inMemoryStore` the sample stays in the app's own file, so opening Stadig Macro from the launcher shows it again. `pm clear` alone goes back to a first run. `-seedToday` copies only food whose time has passed, so before 8 in the morning there's nothing eaten yet. The scripts boot the emulator without a window: say in the report which serial and AVD it is, so whoever shows it to the owner can start it with one.
- [ ] **Commit the docs** by explicit path: "Record Stadig Macro's first part on Android". Push the branch, watch `ci.yml` and `android.yml` to green, then run `android.yml` by hand on it for both emulator legs.
- [ ] **Report:** the head commit, the runs, the counts, what wasn't run and why, the rulings, and what M5b starts with: Sources if it was left out, `RecordDatabase.insert`'s answer for a skipped copy, and `Int(row.int(3))`.
