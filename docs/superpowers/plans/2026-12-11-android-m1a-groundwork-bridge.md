# Stadig on Android, M1a: groundwork for the bridge — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Swift on Android can show a day and a set correctly. The phone's time zone reaches Foundation. The exercise catalog loads inside an APK. Loads and set numbers come from LiftEngine. Screen state crosses the bridge as JSON that a contract test keeps in step. The API 31 floor runs in CI. Phase 0's remaining items are fixed.

**Architecture:**
- **Time zones.** Kotlin sets `TZ` before Swift loads and again whenever the zone changes. Swift then drops Foundation's cached zone and calendar.
- **Two kinds of type across the bridge.**
  - Handles are swift-java's generated classes. Each one's typed Swift errors become a `BridgeResult` in Kotlin.
  - What a screen shows crosses as one JSON string of an internal Swift `Codable` value, decoded strictly into a Kotlin `@Serializable` data class.
- **One thread.** Every call into Swift runs on one process-wide thread.
- **Logic stays in Swift.** LiftEngine gains the load and set-position logic that iOS's `Format`/`WatchFormat` held. iOS keeps its words, and Android has its own in `strings.xml`.

**Tech Stack:** Swift 6.4.3 with the Swift SDK for Android, swift-java 0.7.0 (JNI), AGP 9.5.3, Kotlin 2.5.0, Compose (BOM 2026.09.00), kotlinx.serialization (new; Kotlin's own library), GitHub Actions on ubuntu-24.04.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. Also read:
- the master plan, `docs/superpowers/plans/2026-12-11-android-apps.md` (M1 and the gate);
- `agent-docs/android-foundation-report.md` ("Phase 1, in order", items 1–11);
- `docs/android.md`.

**M1 is two parts.** M1a is this plan. M1b, `2026-12-11-android-m1b-groundwork-store.md`, covers the record store, the SystemStore split, SQLite and FoodDatabase on Android. M1a doesn't depend on M1b, and it reaches `main` on its own (R36).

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
- `minSdk` 31 (Android 12). Application ids are `dev.svindland.stadig.lift` and `dev.svindland.stadig.macro`, and they never change.
- Kotlin never decodes a record payload and never calculates anything. The bridge's APIs are coarse: a call per user action or screen load, with plain data in and plain data out.
- Errors arrive in Kotlin as exceptions. The bridge turns them into a small set of typed results the screens can show, never a crash.
- Types are mirrored and rules aren't. A contract test on each side holds them in step.
- Calls run off the main thread. This plan uses one dedicated thread instead of `Dispatchers.Default`: ruling M1.3 below.
- Each move out of an iOS app model is a refactor with no change in behaviour. The iOS app's unit tests pass, and it's checked in the running app.

From CLAUDE.md:
- Swift 6 strict concurrency. Zero warnings. `Scripts/build.sh lint` clean.
- Swift Testing for package tests. Deterministic tests: fixed dates, seeded randomness.
- Never edit `*.xcodeproj`, schemes or test plans by hand.
- Commits go through this worktree's own index, with explicit paths only. Never `git add -A` or `git commit -a`. End every commit message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Rulings this part proposes

These are product and technical calls made without the owner. Task 11 writes them into `agent-docs/decisions.md`, each with what it costs if wrong.

- **M1.1 Time zones.**
  - Each app's `Application.onCreate` sets `TZ` from `ZoneId.systemDefault()`, before any Swift loads.
  - It sets `TZ` again on `ACTION_TIMEZONE_CHANGED` (zone from `Intent.EXTRA_TIMEZONE`) and on any `onResume` that finds `TZ` stale.
  - Each change is followed, on the Swift thread, by `systemZoneChanged()`, which calls `NSTimeZone.resetSystemTimeZone()`.
- **M1.2 Types across the bridge.**
  - Handles are jextract classes.
  - Screen state is JSON of internal Swift `Codable` values. Kotlin decodes it strictly with kotlinx.serialization.
  - Golden files in `Android/bridge/Contract/` are checked from both sides, plus once on the device.
  - Each module's typed Swift error maps to `BridgeProblem` through an exhaustive `when` on its `discriminator`.
- **M1.3 One Swift thread.** All Swift calls, arena opens and closes, and `setenv` run on `SwiftThread`, one named thread per process.
- **M1.4 The catalog as code.** ExerciseLibrary's catalog lives in a Swift source that `build_library.py` writes. It is no longer a resource, so no bundle is needed anywhere.
- **M1.5 The probe.**
  - A pass with `TZ` set from the phone's own zone is asserted.
  - A pass without `TZ` is reported, and becomes an assertion from Swift 6.5.
  - CI pins the emulator's zone to America/New_York.
- **M1.6 CI at API 31.** The emulator job gains an API 31 x86_64 Play-image leg. Both legs run the app's device tests too.
- **M1.7 Gradle verification.** Dependency verification is by SHA-256 only, with no signature checks. Per-OS artifacts (aapt2) are added by hand.

## Review Focus

1. **The zone changes mid-day** (a flight, a drive over a border, the owner changing it in Settings). The next Swift call must compute "today" in the new zone, without the app restarting. Tests: Task 2's `DeviceZoneTest.aChangedZoneReachesSwift` and `SystemZoneTests.systemZoneChangedRereadsTZ`.
2. **A phone set to a locale with a decimal comma.** "82,5 kg", not "82.5 kg"; at most two decimals, rounded as iOS rounds them. Test: Task 6's `LoadTextTest`.
3. **The first launch inside an APK.** The catalog must be there with no resource bundle. Tests: Task 5 removes `Bundle.module` from ExerciseLibrary; Task 6's `BridgeContractDeviceTest` runs a whole session in the app's own process.
4. **A Swift error reaches a screen** (an unknown rating, a JSON field one side lacks, a throw while starting). The screen gets a message and, where it applies, a retry. It never crashes and never shows stale state. Tests: Task 6's ViewModel tests and `ContractTest.anUnknownKeyFailsToDecode`.
5. **The oldest phone the app supports (API 31).** Swift, swiftkit-core and the screens must run there with no desugaring. Test: Task 9's API 31 CI leg, which runs the packages' tests and the device tests.

## Files this part touches

| Area | Files |
|---|---|
| Docs (hashes) | `agent-docs/android-foundation-report.md`, `agent-docs/verification.md` |
| Bridge Swift | `Android/bridge/Package.swift`, `Sources/LiftCore/{SystemZone,BridgeJSON,SessionScreen,SampleSession,SampleData}.swift`, `Tests/LiftCoreTests/*`, `Contract/*.json`; the `Plugins/EmbedExerciseLibrary/` folder is deleted |
| `:swift` | `SwiftThread.kt`, `DeviceZone.kt`, `Bridge.kt`, `build.gradle.kts`, tests |
| `:lift:shared` | `SessionScreen.kt`, `LoadText.kt`, `SessionBridge.kt`, `SampleSessionViewModel.kt`, `SessionText.kt`, `strings.xml`, tests |
| Apps | `LiftApplication.kt`, `WearApplication.kt`, manifests, `MainActivity.kt`, `WearActivity.kt`, `SampleSessionScreen.kt`, `WearSetScreen.kt`, device tests |
| `:design` | `Ruler.kt`, `Card.kt`, `Theme.kt`, tests |
| Packages | `LiftEngine/{LoadReading,SetPosition}.swift` and their tests; ExerciseLibrary's `LibraryJSON.swift`, `ExerciseLibrary.swift`, `Package.swift`, `Scripts/build_library.py` |
| iOS | `Apps/LiftTrack/iOS/Components/Format.swift`, `Apps/LiftTrack/Watch/Views/WatchFormat.swift` |
| Scripts, CI | `Scripts/android.sh`, `Scripts/build.sh` (header), `Scripts/android-versions.env`, `.github/actions/android-toolchain/action.yml`, `.github/workflows/android.yml` |
| Gradle | `Android/build-logic/.../AndroidModule.kt`, `Android/gradle/libs.versions.toml`, `Android/gradle/verification-metadata.xml` |

---

### Task 1: Phase 0's commit hashes, remapped

History was rewritten, so the hashes in the phase 0 docs no longer exist on `origin/main`. Each one maps to exactly one subject there. `agent-docs/decisions.md` quotes no hashes.

**Files:**
- Modify: `agent-docs/android-foundation-report.md` (hashes on lines 3, 24, 29, 34, 45, 51, 56, 98, 148)
- Modify: `agent-docs/verification.md` (lines 7, 21, 23, 27, 31, 60, 80)

**Interfaces:** none.

The mapping (old → new, as `git log --oneline origin/main` prints it):

| old | new | subject |
|---|---|---|
| 3556dde | 7170b220 | Merge pull request #35 from …/claude/regenerate-projects |
| d335c4f | b0be467b | Add the Android toolchain doctor |
| 8a9991e | badbfbe3 | Teach the Android doctor Android Studio's locations |
| 2133ffc | 74429ef6 | Check and make the Swift SDK's link to the NDK |
| d821ade | d43702fc | Finish the Android toolchain doctor: … |
| 76edf06 | b0125c3b | Declare java_home's major once, … |
| 4aec453 | 802ea4aa | Run the Android build and tests in CI |
| 09e9c99 | 90c11521 | Document the Android CI and say 'host' … |
| 570645e | 1b1ff0ee | Build the engine packages for Android |
| 0d9644a | 71161d46 | Check Foundation's time zone on the emulator, … |
| 9d27eb9 | e050963a | Bridge LiftEngine's live session to Kotlin |
| 4ac0dd9 | 8ba5c3b7 | Add Stadig Lift's Android shell over the bridge |
| badc66e | 6235ec62 | Strip the release build's Swift libraries: … |
| b89bb7e | ccc22d46 | Add Stadig Lift's Wear OS shell |
| b0486aa | 96c0275b | Correct the Wear check's start-time bar to twice 163 ms |
| 22c9b0c | 546b1d64 | Make the Wear app always dark, … |
| 6ed3b37 | 97003da6 | Add the debug-only Drive shared-folder check |
| a9c9a78 | 65f09cc3 | Add the Android build and Stadig's design in Compose |
| db7d1a9 | 2feebc55 | Fix the Android build's review findings: … |
| cfea54c | d8f27045 | Correct the time zone finding, … |
| cfa60e2 | 3e9f578e | Merge pull request #17 from …/worktree-sauna-visible |
| 8a0c776 | efd3576e | Import LiftEngine for the mobility ask, … |
| 554da7e | ca412552 | Split the nested #require in the mobility app tests |
| 11737cf | 1d2546ff | Keep "+N min mobility" whole in narrow day headers |
| 0457e33 | 9c4e3fe2 | Merge pull request #27 from …/claude/beautiful-carson-x4mrh1 |
| d08b729 | a6c96c57 | bump builds |
| 1570cf8 | 906014bf | Keep the Watch's drops under the weight, … |

- [ ] **Step 1: Replace each old hash with its new one** in both files, in backticks as before. Keep the range "`4aec453`…`09e9c99`" as a range of the new hashes.
- [ ] **Step 2: Check that every hash in the three docs is on `origin/main`.**
  Run:
  ```sh
  for f in agent-docs/android-foundation-report.md agent-docs/verification.md agent-docs/decisions.md; do
    grep -oE '`[0-9a-f]{7,12}`' $f | tr -d '`' | sort -u | while read h; do
      git merge-base --is-ancestor $h origin/main 2>/dev/null || echo "$f: $h not on origin/main"; done; done
  ```
  Expected: no output.
- [ ] **Step 3: Commit** `git add agent-docs/android-foundation-report.md agent-docs/verification.md` with the message "Point phase 0's docs at the rewritten history's commits", ending with the Co-Authored-By line.

Apple: none. Android: none.

---

### Task 2: The phone's time zone reaches Swift

Report item 1. This task makes Foundation follow the phone in an app process.

**Files:**
- Create: `Android/bridge/Sources/LiftCore/SystemZone.swift`
- Test: `Android/bridge/Tests/LiftCoreTests/SystemZoneTests.swift`
- Create: `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/SwiftThread.kt`, `DeviceZone.kt`
- Test: `Android/swift/src/test/kotlin/dev/svindland/stadig/swift/SwiftThreadTest.kt`, `Android/swift/src/androidTest/kotlin/dev/svindland/stadig/swift/DeviceZoneTest.kt`
- Modify: `Android/swift/build.gradle.kts`: `api(libs.kotlinx.coroutines.android)`, plus `testImplementation` of junit, kotlin test and coroutines test.
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/LiftApplication.kt`, `Android/lift/wear/src/main/kotlin/dev/svindland/stadig/lift/wear/WearApplication.kt`
- Modify: both `AndroidManifest.xml` (`android:name` on `<application>`), `MainActivity.kt`, `WearActivity.kt` (`onResume`)
- Modify: `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/SampleSessionViewModel.kt`: the default dispatcher becomes `SwiftThread.dispatcher`.
- Modify: `Android/lift/app/src/androidTest/kotlin/dev/svindland/stadig/lift/SampleSessionScreenTest.kt`
- Modify: `Scripts/android.sh` (new `android_connected`), `Scripts/build.sh` (its header's command list), `CLAUDE.md` and `docs/building.md` (command lists), `docs/android.md` (the Portability note on the time zone; how to run device tests)

**Interfaces:**
- Produces, Swift (LiftCore; jextract makes it `LiftCore.systemZoneChanged()` in Java): `public func systemZoneChanged() -> String`.
  - It calls `NSTimeZone.resetSystemTimeZone()`, so Foundation re-reads `TZ` and drops its current zone and current calendar.
  - It returns `TimeZone.current.identifier`.
- Produces, Kotlin, `dev.svindland.stadig.swift`:
  - `object SwiftThread { val dispatcher: CoroutineDispatcher; val scope: CoroutineScope }`. It is one daemon thread named `stadig-swift`. `scope` is `CoroutineScope(SupervisorJob() + dispatcher)`, for work nobody awaits. A process-lifetime singleton (say so in a comment).
  - `object DeviceZone { fun start(context: Context); fun check(); val zone: StateFlow<String>; suspend fun apply(zoneId: String): String }`
    - `start` is idempotent. It calls `Os.setenv("TZ", ZoneId.systemDefault().id, true)` synchronously, then registers a receiver for `Intent.ACTION_TIMEZONE_CHANGED` on the application context, with `RECEIVER_NOT_EXPORTED` on API 33 and later. System broadcasts still arrive.
    - The receiver reads `intent.getStringExtra(Intent.EXTRA_TIMEZONE) ?: ZoneId.systemDefault().id` and launches `apply` on `SwiftThread.scope`. ActivityThread's own `TimeZone.setDefault(null)` races the broadcast, so the extra comes first.
    - `check` launches `apply(ZoneId.systemDefault().id)` when `Os.getenv("TZ")` differs from it. It covers a change the process slept through.
    - `apply` is public because device tests in other modules set a zone through it (M1b). It runs on `SwiftThread`. It does `Os.setenv("TZ", zoneId, true)`, then `LiftCore.systemZoneChanged()`, then sets `zone` to Swift's answer, and returns it. If the answer differs from `zoneId` it logs a warning, because Foundation didn't know that id.
  - `zone` is what M2's ViewModels watch to recompute "today".
- Produces, script: `android_connected [module…]` (`Scripts/build.sh android-connected`). It boots this checkout's phone emulator (`android_serial phone`). Then it runs `<module>:connectedDebugAndroidTest` for each module (default `:swift :lift:app`) with `ANDROID_SERIAL` set to that emulator.

- [ ] **Step 1: Write the Swift test** `SystemZoneTests`. Mark it `@Suite(.serialized)`. Each test saves `TZ` and restores it in a `defer` (`unsetenv` if it was unset), then calls `systemZoneChanged()`.
  - `systemZoneChangedRereadsTZ`:
    1. `setenv("TZ", "Asia/Tokyo", 1)`.
    2. Expect `systemZoneChanged() == "Asia/Tokyo"` and `TimeZone.current.identifier == "Asia/Tokyo"`.
    3. With `let instant = Date(timeIntervalSince1970: 1_781_035_200)` (2026-06-09 20:00 UTC), expect `Day(instant) == Day(year: 2026, month: 6, day: 10)` (Calendar.current) and `Day(instant, dayStartsAt: 0) == Day(year: 2026, month: 6, day: 10)` (TimeZone.current).
    4. `setenv("TZ", "America/Los_Angeles", 1)`, and expect `systemZoneChanged() == "America/Los_Angeles"` and both `Day`s to be 2026-06-09.
  - `anUnknownZoneDoesNotCrash`: `setenv("TZ", "Not/AZone", 1)` and expect `systemZoneChanged() != "Not/AZone"`. Foundation falls back, differently on each platform, so assert no value.
- [ ] **Step 2: Run it and check that it fails.** `STRICT=1 Scripts/build.sh android-bridge-test`. Expected: a compile error, because `systemZoneChanged` isn't defined.
- [ ] **Step 3: Implement `systemZoneChanged()`** in `SystemZone.swift`. Use `import Foundation`; `NSTimeZone.resetSystemTimeZone()` is corelibs' public way to its internal `TimeZone.resetSystemTimeZone()`. Add a doc comment that says why: Foundation caches the zone until told, and an app process has no `TZ` unless Kotlin sets it.
- [ ] **Step 4: Run it and check that it passes.** `STRICT=1 Scripts/build.sh android-bridge-test`. Expected: 7 tests pass (5 + 2).
  - If `systemZoneChangedRereadsTZ` fails on the Mac only, Darwin's `resetSystemTimeZone` doesn't reach swift-foundation's cache. Then change it to assert only that the returned identifier equals `TimeZone.current.identifier`, and leave the change itself to `DeviceZoneTest` on the emulator. Say so in docs/android.md.
- [ ] **Step 5: Write the Kotlin tests.**
  - `SwiftThreadTest.everyBlockRunsOnTheOneThread` (JVM): 50 `withContext(SwiftThread.dispatcher)` blocks from `Dispatchers.Default` all see `Thread.currentThread().name == "stadig-swift"` and the same thread id.
  - `DeviceZoneTest`, instrumented in `:swift`. It runs in the test app's process, so `@Before` calls `DeviceZone.start(context)` itself, and `@After` applies `ZoneId.systemDefault().id` again.
    - `startSetsTZFromThePhonesZone`: `Os.getenv("TZ") == ZoneId.systemDefault().id`. Also `runBlocking { withContext(SwiftThread.dispatcher) { LiftCore.systemZoneChanged() } } == ZoneId.systemDefault().id`.
    - `aChangedZoneReachesSwift`: `runBlocking { DeviceZone.apply("Asia/Tokyo") } == "Asia/Tokyo"`, and `DeviceZone.zone.value == "Asia/Tokyo"`.
  - `SampleSessionScreenTest.theAppSetsTZBeforeSwift`: `Os.getenv("TZ") == ZoneId.systemDefault().id`. This proves `LiftApplication` ran `start`.
- [ ] **Step 6: Implement** `SwiftThread`, `DeviceZone`, `LiftApplication` and `WearApplication` (each `onCreate` calls `DeviceZone.start(this)` before anything else), the manifests, and `onResume` calling `DeviceZone.check()` in both activities.
  - Change `SampleSessionViewModel`'s default `bridgeDispatcher` to `SwiftThread.dispatcher`, so no Swift call runs off that thread.
  - Add `android_connected` to `Scripts/android.sh` and to the command lists (the `Scripts/build.sh` header, CLAUDE.md's Commands, docs/building.md).
- [ ] **Step 7: Check that Swift holds no other zone state.**
  Run `grep -rn "DateFormatter()\|ISO8601DateFormatter()" Packages/{SystemCore,ExerciseLibrary,LiftEngine,NutritionEngine}/Sources`. Expected: no output (true at planning). The `.current` defaults (`Day`, `StatsBoard`, `LiveSession.record`, NutritionEngine's calendars) read the caches the reset clears. Record the result in docs/android.md's time zone note.
- [ ] **Step 8: Run the Android checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected` → `:swift` runs 5 device tests and `:lift:app` 3, all pass.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 9: Commit** the files above with explicit paths. Message: "Set TZ from the phone's zone before Swift loads, and again when it changes".

Apple: none. No package or Apple code changes, and the bridge isn't in an Apple app.

---

### Task 3: Probe passes for the phone's own zone

Report item 1, second half. Two passes check Foundation against `persist.sys.timezone`: one with `TZ` set from it, as the apps now do, and one with `TZ` unset.

**Files:**
- Modify: `Scripts/android.sh` (`android_serial`, `android_probe_zone`, `android_test`)
- Modify: `.github/workflows/android.yml` (emulator job env)
- Modify: `docs/android.md` (the time zone paragraph under the emulator tests)

**Interfaces:**
- Produces: `ANDROID_EMULATOR_TIMEZONE`. When it is set, `android_serial` boots a new emulator with `-timezone $ANDROID_EMULATOR_TIMEZONE`. A running emulator keeps its zone. CI sets it to `America/New_York`, a daylight-saving zone whose winter abbreviation, "EST", is the one phase 0 saw misread.
- Produces: `android_probe_zone <serial> phone|unset`, alongside the existing zone names.
  - `phone`:
    - Reads `prop=$(adb shell getprop persist.sys.timezone)`. It fails if that is empty.
    - Runs the probe with `TZ=$prop`, and wants `zone=$prop hour=<H>`. H is `adb shell "TZ=$prop date -d @1781000000 +%H"` with any leading zero stripped.
    - A mismatch fails.
  - `unset`:
    - Runs the probe with no `TZ`. It compares `zone=` with `$prop`, and the hour with `adb shell date -d @1781000000 +%H` (Bionic reads the property itself).
    - It prints `matches`, or `differs: Foundation says <zone> <hour>, the phone <prop> <H>`.
    - A difference fails only when `is-at-least 6.5 $SWIFT_ANDROID_VERSION` (zsh `autoload -Uz is-at-least`). Before 6.5 it adds "(expected before Swift 6.5, which reads the phone's zone itself: the apps set TZ, DeviceZone)".
- `android_test` runs `phone` then `unset` once per run, after `android_probe_push` and before the packages.

- [ ] **Step 1: Implement** the three changes. Add `ANDROID_EMULATOR_TIMEZONE: America/New_York` to the `emulator-tests` job's env.
- [ ] **Step 2: Run it on the local emulator.** `Scripts/build.sh android-test SystemCore`. The probe lines print before SystemCore's passes. For example, on an emulator in New York in December:
  ```
     probe under the phone's zone (TZ=America/New_York): zone=America/New_York hour=6
     probe without TZ: differs: Foundation says EST 5, the phone America/New_York 6 (expected before Swift 6.5, …)
  ```
  Expected: SystemCore's two passes still pass.
- [ ] **Step 3: Check that the guard bites.** Run `SWIFT_ANDROID_VERSION=6.5.0 Scripts/android.sh android_probe_zone $(Scripts/android.sh android_serial phone) unset`. Expected: exit 1 with the "differs" line. Skip this check if the emulator's zone has no daylight saving, and say so in the report.
- [ ] **Step 4: Commit** with the message "Check Foundation against the phone's own zone on the emulator, with TZ and without".

Apple: none.

---

### Task 4: How a load reads and which set it is, from LiftEngine

Report item 3, Swift half. `Format.load`, `WatchFormat.load`, `WatchFormat.loadParts` and `WatchFormat.setPosition` keep their exact strings but get their logic from LiftEngine.

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/LoadReading.swift`, `SetPosition.swift`
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/LoadReadingTests.swift`, `SetPositionTests.swift`
- Modify: `Apps/LiftTrack/iOS/Components/Format.swift:13-23`, `Apps/LiftTrack/Watch/Views/WatchFormat.swift:13-36,103-108`
- Modify: `docs/package-tests.md` (the two suites)

**Interfaces:**
- Produces (LiftEngine):
  ```swift
  /// A load as it reads before any words: what kind it is and its number in the gym's unit.
  public enum LoadReading: Equatable, Sendable {
      case pickWeight            // no load yet
      case bodyweight            // bodyweight-plus or assisted at 0 kg or less
      case unloaded              // LoadBasis.none: nothing to show
      case external(Double)
      case perHand(Double)
      case added(Double)         // bodyweight plus this
      case assisted(Double)
      public init(kg: Double?, unit: WeightUnit, basis: LoadBasis = .external)
      /// The number shown, in the unit, unrounded (each platform prints at most two decimals); nil for words alone.
      public var amount: Double? { get }
  }
  /// Which set this is, counted apart for warm-ups and for the rest, as the Watch numbers them.
  public struct SetPosition: Equatable, Sendable {
      public var isWarmup: Bool
      public var number: Int   // 1-based within its group
      public var count: Int
      public init(isWarmup: Bool, number: Int, count: Int)
      public init(_ index: Int, in sets: [LiveSet])
  }
  ```
  - `init(kg:unit:basis:)` checks a nil `kg` first, as `Format.load` does, so `(nil, any basis)` is `.pickWeight`. The number is `unit.fromKilograms(kg)`.
- Consumed by: Task 6 (the bridge's `LoadView` and `PositionView`). iOS keeps the words "Pick a weight", "Bodyweight", "each", "assist" and "+".

- [ ] **Step 1: Write the failing tests.**
  - `LoadReadingTests`:
    - `readsByBasis`:
      - `LoadReading(kg: 82.5, unit: .kg) == .external(82.5)`
      - `(nil, .kg) == .pickWeight`
      - `(nil, .kg, .none) == .pickWeight`
      - `(0, .kg, .bodyweightPlus) == .bodyweight`
      - `(10, .kg, .bodyweightPlus) == .added(10)`
      - `(20, .kg, .assisted) == .assisted(20)`
      - `(0, .kg, .assisted) == .bodyweight`
      - `(-5, .kg, .assisted) == .bodyweight`
      - `(12, .kg, .perHand) == .perHand(12)`
      - `(40, .kg, .none) == .unloaded`
    - `amountIsInTheUnit`: `abs((LoadReading(kg: 100, unit: .lb).amount ?? 0) - 220.46226) < 0.0001`.
    - `wordsHaveNoAmount`: `.pickWeight`, `.bodyweight` and `.unloaded` have a nil `amount`.
  - `SetPositionTests`:
    - `warmUpsCountApart`: over sets [warm-up, warm-up, working, working, working], index 0 → (true, 1, 2), 1 → (true, 2, 2), 2 → (false, 1, 3), 4 → (false, 3, 3).
    - `everyOtherKindCountsAsWork`: over [warm-up, findingWeight, working], index 2 → (false, 2, 2).
    - `noWarmUps`: over three working sets, index 1 → (false, 2, 3).
    - Build the `LiveSet`s from `SetPrescription` kinds the way LiftEngineTests' fixtures already do.
- [ ] **Step 2: Run them and check that they fail.** `cd Packages/LiftEngine && swift test --filter "LoadReadingTests|SetPositionTests"`. Expected: a compile error.
- [ ] **Step 3: Implement** both types, then make `Format.load`, `WatchFormat.load`, `loadParts` and `setPosition` switch over them. Each format function keeps its own `number(_:digits:)` call on `amount` and its own words, so no string changes.
- [ ] **Step 4: Run the checks.**
  - `STRICT=1 Scripts/build.sh test LiftEngine` → all pass (310 plus the new ones).
  - `Scripts/build.sh unit lift` → `** TEST SUCCEEDED **`. `FormatTests.loads` is unchanged and passes.
  - `Scripts/build.sh ios`, `watch`, `mac lift` and `vision lift` → `** BUILD SUCCEEDED **` with no warnings.
  - `Scripts/build.sh android-packages LiftEngine` → builds for the three ABIs.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Look at it in the running app** (the `run-app` skill). Run Stadig Lift on this checkout's iPhone simulator with `-uiTesting -inMemoryStore -seedSampleData -startSession`, and on the Watch simulator's set face. Loads read as before: one screenshot each, kept in `.superpowers/sdd/2026-12-11-android-apps/m1a-shots/`.
- [ ] **Step 6: Commit** with the message "Move how a load reads and which set it is into LiftEngine".

Apple:
- `unit lift`.
- Builds: `ios`, `watch`, `mac lift`, `vision lift`.
- Not needed: Macro's apps (they don't link LiftEngine).

---

### Task 5: ExerciseLibrary's catalog built into its code

Report item 2, first half (ruling M1.4).
- `build_library.py` already writes the catalog. It now writes a Swift file with the JSON inside a raw string, and that file is the only copy.
- `Bundle.module` leaves ExerciseLibrary, so an APK needs nothing.
- The bridge's `EmbedExerciseLibrary` plugin and `SampleData.library` go.

**Files:**
- Modify: `Packages/ExerciseLibrary/Scripts/build_library.py` (`OUT` and the write at line 853)
- Create (written by the script): `Packages/ExerciseLibrary/Sources/ExerciseLibrary/LibraryJSON.swift`
- Delete: `Packages/ExerciseLibrary/Sources/ExerciseLibrary/Resources/library.json` (and the then-empty `Resources/`)
- Modify: `Packages/ExerciseLibrary/Package.swift` (drop `resources:`), `Sources/ExerciseLibrary/ExerciseLibrary.swift:15-25` (`load()`)
- Test: `Packages/ExerciseLibrary/Tests/ExerciseLibraryTests/BuiltInCatalogTests.swift`
- Delete: `Android/bridge/Plugins/EmbedExerciseLibrary/`
- Modify: `Android/bridge/Package.swift` (no plugin), `Sources/LiftCore/SampleData.swift` (no `library`), `Sources/LiftCore/SampleSession.swift` (`ExerciseCatalog()`), `Tests/LiftCoreTests/SampleSessionTests.swift` (drop `builtInLibraryIsTheBundledOne`)
- Modify: `docs/lift.md:92` (where the catalog lives and how it's rebuilt), `docs/android.md` (the Portability note on `library.json` becomes "resolved"), `docs/package-tests.md`

**Interfaces:**
- Produces: `let libraryJSON: String` (internal, ExerciseLibrary). The file the script writes is:
  - a header comment saying it's written by `Scripts/build_library.py` and not to edit it;
  - `// swift-format-ignore-file`;
  - `let libraryJSON = #"""`, then the same `json.dumps(entries, indent=1, ensure_ascii=False)` text as before, then `"""#`.
- `ExerciseLibrary.bundled`, `byID`, `ExerciseCatalog()` and `SearchTokens.bundled` stay the same to their callers.

- [ ] **Step 1: Write the failing test.** `BuiltInCatalogTests.theCatalogNeedsNoBundle`:
  - `ExerciseLibrary.bundled.count == N`, where N is the count today (read it from the current build before changing anything);
  - `Set(ExerciseLibrary.bundled.map(\.id)).count == N`;
  - `ExerciseLibrary.byID.count == N`.

  It passes today. It pins the count through the move.
- [ ] **Step 2: Change the script and run it.** `python3 Packages/ExerciseLibrary/Scripts/build_library.py`. It writes `LibraryJSON.swift`. Then delete `library.json`, change `Package.swift` and `load()` to decode `Data(libraryJSON.utf8)`, and keep `load()`'s `assertionFailure`-and-empty path for a decode failure.
- [ ] **Step 3: Check the script is deterministic.** Rerun the script; then `git diff --exit-code -- Packages/ExerciseLibrary/Sources` → no diff once the file is committed or staged.
- [ ] **Step 4: Check the bundle is gone.** `grep -rn "Bundle.module" Packages/ExerciseLibrary/Sources` → no output.
- [ ] **Step 5: Change the bridge.** Remove the plugin and `SampleData.library`; `SampleSession` builds its catalog with `ExerciseCatalog()`. The device tests now prove the catalog loads in an app process.
- [ ] **Step 6: Run the checks.**
  - `STRICT=1 Scripts/build.sh test ExerciseLibrary` → all pass (39 + 1).
  - `STRICT=1 Scripts/build.sh test LiftEngine` → all pass.
  - `STRICT=1 Scripts/build.sh android-bridge-test` → 6 pass.
  - `Scripts/build.sh android-test ExerciseLibrary` → "ExerciseLibrary: 40 tests under TZ=…, as the host lists", twice.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected` → passes.
  - `Scripts/build.sh lint` → clean.
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED.
  - `Scripts/build.sh ios`, `watch`, `mac lift`, `vision lift` → BUILD SUCCEEDED, no warnings.
- [ ] **Step 7: Commit**, staging the deletions with `git rm` (`git rm Packages/ExerciseLibrary/Sources/ExerciseLibrary/Resources/library.json`, `git rm -r Android/bridge/Plugins/EmbedExerciseLibrary`) and the rest by explicit path. Message: "Build the exercise catalog into ExerciseLibrary's code, so an Android app can load it".

Apple:
- `unit lift`.
- Builds: `ios`, `watch`, `mac lift`, `vision lift`.
- Not needed: Macro (it doesn't link ExerciseLibrary).

---

### Task 6: Screen state as JSON, errors as typed results

Rulings M1.2 and M1.3. This task covers:
- report item 4, the contract test;
- report item 3, Android half: loads read with the basis and unit Swift sends, and up to two decimals;
- report item 10, the ViewModel.

It sets the pattern M2 copies for every screen.

**Files:**
- Swift:
  - Create `Android/bridge/Sources/LiftCore/BridgeJSON.swift` and `SessionScreen.swift`.
  - Modify `SampleSession.swift`. `SetPrompt`, `current()`, `setsDone`, `setsTotal`, `isComplete` and `title` go, and `screen()` replaces them.
  - Create `Android/bridge/Contract/session-screen.json` and `session-screen-complete.json`.
  - Test: create `Android/bridge/Tests/LiftCoreTests/ContractTests.swift` and modify `SampleSessionTests.swift`.
- Gradle:
  - `Android/gradle/libs.versions.toml`: `kotlinxSerialization`, set to the newest stable from Maven Central's metadata and commented like the others; library `kotlinx-serialization-json`; plugin `kotlin-serialization`, id `org.jetbrains.kotlin.plugin.serialization`, `version.ref = "kotlin"`.
  - Wherever the build declares plugins `apply false`, add that plugin too.
- `:swift`:
  - Create `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/Bridge.kt`.
  - `build.gradle.kts`: `api(libs.kotlinx.serialization.json)`.
- `:lift:shared`:
  - Create `SessionScreen.kt` and `LoadText.kt`.
  - Modify `SessionBridge.kt`, `SampleSessionViewModel.kt`, `SessionText.kt` (`formatLoad` goes), `src/main/res/values/strings.xml`, and `build.gradle.kts` (the serialization plugin, and `Android/bridge/Contract` as the unit tests' resource folder).
  - Test: create `src/test/.../ContractTest.kt` and `LoadTextTest.kt`; modify `SampleSessionViewModelTest.kt`.
- Screens: modify `Android/lift/app/.../SampleSessionScreen.kt` and `Android/lift/wear/.../WearSetScreen.kt`.
- Device tests:
  - modify `Android/swift/src/androidTest/.../SampleSessionBridgeTest.kt`;
  - create `Android/lift/app/src/androidTest/kotlin/dev/svindland/stadig/lift/BridgeContractDeviceTest.kt`;
  - modify `SampleSessionScreenTest.kt` and `Android/lift/wear/src/androidTest/.../WearSetScreenTest.kt`.
- Docs: `docs/android.md` ("The bridge": types, errors, threading, the contract files and how to change a screen's shape), `docs/package-tests.md` (the contract tests).

**Interfaces:**
- Produces, Swift (LiftCore). These types are internal, so jextract doesn't generate them; the tests use `@testable import LiftCore`:
  ```swift
  struct SessionScreen: Codable, Equatable { var title: String; var prompt: SetView?; var done: Int; var total: Int; var isComplete: Bool }
  struct SetView: Codable, Equatable { var exerciseName: String; var position: PositionView; var targetReps: Int; var load: LoadView }
  struct PositionView: Codable, Equatable { var warmup: Bool; var number: Int; var count: Int }          // from SetPosition
  struct LoadView: Codable, Equatable {                                                                 // from LoadReading
      enum Kind: String, Codable { case pick, bodyweight, none, external, perHand, added, assisted }
      var kind: Kind; var amount: Double?; var unit: String                                             // "kg" | "lb"
  }
  enum BridgeJSON { static func string(_ value: some Encodable) -> String; static func pretty(_ value: some Encodable) -> String }
  ```
  - `string` uses `.sortedKeys`. `pretty` uses `.sortedKeys` and `.prettyPrinted`, for the golden files.
  - Neither can fail for these types: an encoding failure is `preconditionFailure`, a programmer error.
  - Public: `public func screen() -> String` and `public func log(rating: String, nowMillis: Int64) throws(LiftCoreError) -> String` on `SampleSession`. Both return the screen after the call. `LiftCoreError` keeps `unknownRating` and `unknownTimeZone`.
  - The unit is the sample profile's, `.kg`.
- Produces, Kotlin (`:swift`, `dev.svindland.stadig.swift`):
  ```kotlin
  sealed interface BridgeResult<out T> { data class Ok<out T>(val value: T) : BridgeResult<T>; data class Failed(val problem: BridgeProblem) : BridgeResult<Nothing> }
  enum class BridgeProblem { InvalidInput, Storage, NewerData, Unexpected }   // Storage and NewerData: M1b's store
  val BridgeJson: Json   // Json { ignoreUnknownKeys = false; explicitNulls = false }
  ```
- Produces, Kotlin (`:lift:shared`):
  ```kotlin
  @Serializable data class SessionScreen(val title: String, val prompt: SetView? = null, val done: Int, val total: Int, val isComplete: Boolean)
  @Serializable data class SetView(val exerciseName: String, val position: SetPositionView, val targetReps: Int, val load: LoadView)
  @Serializable data class SetPositionView(val warmup: Boolean, val number: Int, val count: Int)
  @Serializable data class LoadView(val kind: LoadKind, val amount: Double? = null, val unit: WeightUnit)
  @Serializable enum class LoadKind { @SerialName("pick") Pick, @SerialName("bodyweight") Bodyweight, @SerialName("none") None,
      @SerialName("external") External, @SerialName("perHand") PerHand, @SerialName("added") Added, @SerialName("assisted") Assisted }
  @Serializable enum class WeightUnit { @SerialName("kg") Kg, @SerialName("lb") Lb }
  interface SessionBridge { fun screen(): BridgeResult<SessionScreen>; fun log(rating: Rating, nowMillis: Long): BridgeResult<SessionScreen>; fun close() }
  fun LiftCoreError.problem(): BridgeProblem   // exhaustive `when (discriminator)`: a new Swift case fails Kotlin's compile
  fun formatLoadNumber(amount: Double, locale: Locale): String   // NumberFormat, 0–2 fraction digits, RoundingMode.HALF_EVEN (ICU's default on iOS)
  data class SampleSessionState(val screen: SessionScreen? = null, val busy: Boolean = true, val error: SessionProblem? = null)
  class SampleSessionViewModel(bridge: SessionBridge, clock: () -> Long, bridgeDispatcher: CoroutineDispatcher = SwiftThread.dispatcher) { fun rate(rating: Rating); fun retry() }
  ```
- `RealSessionBridge`:
  - owns the session's confined arena, as now;
  - decodes each JSON string with `BridgeJson`;
  - maps `LiftCoreError` through `problem()`;
  - maps any other exception (a `SwiftErrorException`, a `SerializationException`) to `Failed(Unexpected)` after `Log.w`.
  - It never throws.
- Strings (`:lift:shared` `strings.xml`):
  - `pick_weight` "Pick a weight"
  - `load_external` "%1$s %2$s"
  - `load_each` "%1$s %2$s each"
  - `load_added` "+%1$s %2$s"
  - `load_assist` "%1$s %2$s assist"
  - `unit_lb` "lb"
  - the watch's parts: `load_word_each` "%1$s each", `load_word_added` "%1$s added", `load_word_assist` "%1$s assist", `load_bodyweight_short` "BW", `bodyweight_word` "bodyweight", `pick_weight_word` "pick a weight", `no_load_numeral` "–"
  - `try_again` "Try again"
  - `bodyweight` exists already.

  Each has a comment saying where it shows. They are iOS's words, from `Format.load` and `WatchFormat.loadParts`.

- [ ] **Step 1: Write the Swift tests.**
  - `ContractTests`:
    - `midSessionScreenMatchesTheContract`: `BridgeJSON.pretty(.contractMidSession) + "\n"` equals the bytes of `Contract/session-screen.json` (read through `#filePath`), and decoding the file gives `.contractMidSession`.
      - The fixture: title "Upper A"; prompt `SetView(exerciseName: "Barbell bench press", position: PositionView(warmup: false, number: 2, count: 3), targetReps: 8, load: LoadView(kind: .external, amount: 82.5, unit: "kg"))`; done 5; total 27; isComplete false.
    - `completeScreenMatchesTheContract`: prompt nil, done 27, total 27, isComplete true. The file has no `prompt` key.
    - `everyReadingMapsToAKind`: `LoadView(.pickWeight, unit: .kg)` gives `(pick, nil)`. Likewise `.bodyweight` gives `(bodyweight, nil)`, `.unloaded` gives `(none, nil)`, `.external(82.5)` gives `(external, 82.5)`, `.perHand(12)` gives `(perHand, 12)`, `.added(10)` gives `(added, 10)` and `.assisted(20)` gives `(assisted, 20)`. `.lb` gives unit "lb".
    - When `UPDATE_CONTRACT=1` is set, the two file tests write the files instead of comparing them. That is the one way to change a contract on purpose. Say so in a comment.
  - `SampleSessionTests`, rewritten over `screen()`:
    - `runsToCompletion`: decode each screen; it ends with `isComplete`, `done == total`, and fewer than 200 sets.
    - `aLogReturnsTheNextScreen`.
    - `unknownRatingThrowsAndLogsNothing`: `.unknownRating("purple")`, and `done` is unchanged.
    - `loadsCrossAsKinds`: over the whole session, 15 prompts have no `amount` and 12 have one, as phase 0 counted. Recount if Task 4 changed which sets have one, and say why.
    - `anUnknownZoneThrows`.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh android-bridge-test`. Expected: a compile error.
- [ ] **Step 3: Implement the Swift side.** Write the golden files with `UPDATE_CONTRACT=1`, read them, then commit them as the contract. Run `STRICT=1 Scripts/build.sh android-bridge-test` → all pass.
- [ ] **Step 4: Write the Kotlin tests.**
  - `ContractTest` (JVM; resources come from `Android/bridge/Contract`):
    - `midSessionScreenDecodes`: `BridgeJson.decodeFromString<SessionScreen>(resource("session-screen.json"))` equals the same fixture as Swift's.
    - `encodingGivesTheContractBack`: `BridgeJson.encodeToJsonElement(fixture) == BridgeJson.parseToJsonElement(resource(...))`.
    - The same two for `session-screen-complete.json`.
    - `anUnknownKeyFailsToDecode`: the mid-session file with `"extra":1` added at the top level throws `SerializationException`.
  - `LoadTextTest`:
    - `formatLoadNumber(82.5, Locale.US) == "82.5"`
    - `formatLoadNumber(220.46226, Locale.US) == "220.46"`
    - `formatLoadNumber(20.0, Locale.US) == "20"`
    - `formatLoadNumber(0.125, Locale.US) == "0.12"` (half to even)
    - `formatLoadNumber(82.5, Locale.GERMANY) == "82,5"`
    - each `LoadKind` picks its string resource: External → `R.string.load_external`, PerHand → `load_each`, Added → `load_added`, Assisted → `load_assist`, Bodyweight → `bodyweight`, Pick → `pick_weight`, None → no text.
  - `SampleSessionViewModelTest`:
    - Keep: `ratingAdvancesToTheNextScreen`, `theLastRatingLeavesNoPromptAndASessionThatIsComplete`, `secondRatingWhileBusyIsIgnored`, `theBridgeIsClosedWhenTheViewModelGoes`, `everyBridgeCallRunsOnTheOneThread`.
    - Add `aFailedLogShowsSwiftsStateAgain`: the fake's `log` returns `Failed(InvalidInput)`, and its next `screen()` returns a screen with `done = 6`. The state then holds that screen and `error == CouldNotLog`. This replaces the copy of the state taken before the call.
    - Add `aSessionThatCouldNotStartCanRetry`: the first `screen()` returns `Failed(Unexpected)`, so `error == CouldNotStart`. After `retry()`, the second `screen()` returns Ok, so `screen` is set and `error == null`.
    - Add `retryDoesNothingWhileBusyOrStarted`.
- [ ] **Step 5: Run them and check that they fail.** `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → compile errors.
- [ ] **Step 6: Implement the Kotlin side and the screens.**
  - The phone and the watch read `SetView`: the eyebrow is `set_position` or `warmup_position` from `position`, and the load comes from `LoadView`.
  - The watch's numeral and word follow `WatchFormat.loadParts`.
  - Both screens show `try_again` under a CouldNotStart message, tagged `session.retry`.
  - A set with no amount now reads iOS's "Pick a weight" or "Bodyweight" from its kind; before, every such set read "Bodyweight". The owner's open question on the phone's "Bodyweight" line (layout) stays open for M2.
- [ ] **Step 7: Write the device test.** `BridgeContractDeviceTest.theSessionScreenDecodesStrictlyOnDevice`:
  - `RealSessionBridge` over a real `SampleSession`;
  - rate `JustRight` until `isComplete`;
  - every result is `Ok`, which means Swift-on-Android's JSON decoded strictly: numbers, keys, nulls;
  - the last screen has `done == total`.

  Update `SampleSessionBridgeTest` to read `screen()` (parse with `org.json.JSONObject`; `:swift` has no Lift types) and the screen tests to the new words.
- [ ] **Step 8: Run everything.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL. `checkAllowedGroups` passes, because kotlinx.serialization is `org.jetbrains.kotlinx`.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected` → passes.
  - `ANDROID_SERIAL=$(Scripts/android.sh android_serial wear) Scripts/build.sh android-gradle :lift:wear:connectedDebugAndroidTest` → passes.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 9: Look at both screens.**
  - Take phone and Wear screenshots of a working set, a warm-up and the finished session into `.superpowers/sdd/2026-12-11-android-apps/m1a-shots/`, and look at each.
  - Set the phone to German (`adb shell cmd locale set-app-locales dev.svindland.stadig.lift --locales de-DE`, or the emulator's settings) and see "82,5 kg"-style loads. Then set it back.
- [ ] **Step 10: Commit** with the message "Send screen state across the bridge as JSON with a contract on each side, and errors as typed results".

Apple: none. The bridge isn't in an Apple app, and LiftEngine doesn't change here.

---

### Task 7: `:design` — the ruler's height and marker, the card as a node, contrast read once

Report item 11.

**Files:**
- Modify: `Android/design/src/main/kotlin/dev/svindland/stadig/design/Ruler.kt`, `Card.kt`, `Theme.kt`
- Test: `Android/design/src/test/kotlin/dev/svindland/stadig/design/RulerTest.kt` (extend), `CardTest.kt` (new), `InkContrastTest.kt` (extend)

**Interfaces:**
- Produces:
  ```kotlin
  @Composable fun Ruler(fraction: Float, color: Color, modifier: Modifier = Modifier, height: Dp = 14.dp, divisions: Int = 10, marker: Float? = null)
  @Composable fun ThinRuler(fraction: Float, color: Color, modifier: Modifier = Modifier)  // iOS's Ruler.thin: 6.dp, no ticks
  fun rulerDrawsTicks(divisions: Int, height: Dp): Boolean            // divisions > 1 && height >= 8.dp, as iOS
  fun rulerMarkerLeft(width: Float, marker: Float, markerWidth: Float): Float  // width * clamp(marker) - markerWidth / 2; NaN reads as 0, as Swift's min/max do
  fun Modifier.inkCard(): Modifier                                    // now a ModifierNodeElement (InkCardElement → InkCardNode)
  internal fun inkCardFill(dark: Boolean, increased: Boolean): Color  // Ink.surface.at(dark, increased)
  internal fun isIncreasedContrast(contrast: Float): Boolean          // contrast >= 0.5f
  ```
  - The marker is drawn as iOS draws it: 2.dp wide, `height + 6.dp` tall, centred on the track, in `Ink.text`.
  - `InkCardNode` is a `DrawModifierNode` and a `CompositionLocalConsumerModifierNode`. It reads `LocalInkDark`, `LocalIncreasedContrast` and `LocalConfiguration`'s night mode through `currentValueOf`, and draws a 22.dp rounded rect.
  - `StadigTheme` keeps the contrast in `remember { mutableStateOf(...) }`, updated by `UiModeManager.addContrastChangeListener` on API 34 and later, and removed in `DisposableEffect`'s `onDispose`. Below 34 it is false.
- [ ] **Step 1: Write the failing tests.**
  - `rulerMarkerLeft(200f, 0.5f, 2f) == 99f`
  - clamping: `rulerMarkerLeft(200f, 1.5f, 2f) == 199f` and `rulerMarkerLeft(200f, -0.2f, 2f) == -1f`
  - `rulerMarkerLeft(200f, Float.NaN, 2f) == -1f`
  - `rulerDrawsTicks(10, 14.dp)` and `!rulerDrawsTicks(10, 6.dp)` (thin) and `!rulerDrawsTicks(1, 14.dp)`
  - `inkCardFill(false, false) == Ink.surface.at(false, false)`, and the same for the three other pairs
  - `isIncreasedContrast(0.5f)` and `!isIncreasedContrast(0.49f)`
- [ ] **Step 2: Run them and check that they fail.** `Scripts/build.sh android-gradle :design:testDebugUnitTest` → compile errors.
- [ ] **Step 3: Implement.** `composed {}` leaves `Card.kt`.
- [ ] **Step 4: Run the checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-connected` → passes.
  - Take a phone screenshot next to Task 6's: the card and the ruler look the same.
- [ ] **Step 5: Commit** with the message "Give the Compose ruler iOS's height and marker, make the card a modifier node, and read contrast once".

Apple: none.

---

### Task 8: `android-size` — its own work folder, every ABI's split, missing tools named

Report item 8.

**Files:**
- Modify: `Scripts/android.sh` (`android_size`, and a new `size_check_splits`)
- Modify: `docs/android.md` (the android-size paragraph)

**Interfaces:**
- `android_size`:
  - Works in `work=$(mktemp -d "${TMPDIR:-/tmp}/stadig-size.XXXXXX")`, removed by a `trap … EXIT` (zsh `TRAPEXIT` in the function). Two runs never share a folder.
  - First checks `zip`, `unzip` and `shasum` with `command -v`. A missing tool prints `android-size needs <tool> (macOS ships it; on Linux: apt-get install zip unzip perl)` and returns 1 before any build.
- `size_check_splits <apks-folder> <abi>…`:
  - fails, naming each ABI that has no split APK in the folder bundletool unpacked;
  - is called for the phone with `$ANDROID_ABIS` and for the watch with `$ANDROID_ABIS` minus `x86_64` (R19).
- [ ] **Step 1: Implement.**
- [ ] **Step 2: Check the guards by hand.**
  - `env PATH=/nonexistent /bin/zsh Scripts/android.sh android_size` → the `zip` message, exit 1.
  - `mkdir -p $TMPDIR/fake && touch $TMPDIR/fake/base-arm64_v8a.apk && Scripts/android.sh size_check_splits $TMPDIR/fake arm64-v8a x86_64 armeabi-v7a` → names `x86_64` and `armeabi-v7a`, exit 1. Use the file names bundletool really writes; read them from the current function.
- [ ] **Step 3: Run it for real.** `Scripts/build.sh android-size` prints the size table as before; the first release build takes about 17 minutes. Then `ls ${TMPDIR:-/tmp}/stadig-size.*` → no such folder.
- [ ] **Step 4: Commit** with the message "Give android-size a work folder of its own, and make it name a missing split or tool".

Apple: none.

---

### Task 9: CI — an API 31 leg, the device tests, and swift.org's key pinned

Report items 5 and 6; rulings R38 and M1.6.

**Files:**
- Modify: `Scripts/android-versions.env`
  - `AVD_IMAGE_MIN="system-images;android-31;google_apis_playstore;arm64-v8a"`. Its x86_64 twin is in Google's repository; checked 2026-12-11.
  - `SWIFT_SIGNING_KEY_FINGERPRINT=<40 hex digits>`.
- Modify: `Scripts/android.sh`
  - `avd_image` uses `AVD_IMAGE_MIN` when `ANDROID_AVD_LEVEL=min`.
  - `android_serial` names that AVD `Stadig_AndroidMin_<checkout>` on the phone port + 4, and prints `== <name>: API <ro.build.version.sdk>` after the boot.
  - The doctor checks the image for the level.
- Modify: `.github/actions/android-toolchain/action.yml`
  - New input `avd-level` (`current`|`min`) picks the image to install.
  - The signature check imports `all-keys.asc` into a fresh `GNUPGHOME`, runs `gpg --status-fd 1 --verify`, and requires a `[GNUPG:] VALIDSIG` line whose last field (the primary key's fingerprint) equals `SWIFT_SIGNING_KEY_FINGERPRINT`. Otherwise it fails, naming both.
  - The toolchain cache key gains the fingerprint, so the first run after this change verifies.
- Modify: `.github/workflows/android.yml`. In the `emulator-tests` job:
  - `strategy.matrix.level: [current, min]` with `fail-fast: false`;
  - the job's name shows the level;
  - env `ANDROID_AVD_LEVEL: ${{ matrix.level }}`;
  - the bridge's package cache as in `build`;
  - `gradle-cache: "true"`;
  - a step `Scripts/build.sh android-connected` after the packages' tests;
  - `timeout-minutes: 120`;
  - the log artifact named `emulator-log-${{ matrix.level }}`.
- Modify: `docs/ci-cd.md`, `docs/android.md` (the toolchain and emulator sections), `docs/building.md` (`ANDROID_AVD_LEVEL`)

- [ ] **Step 1: Find the signing key.** `curl -fsSL "$SWIFT_TOOLCHAIN_LINUX_URL.sig" | gpg --list-packets | grep -i "issuer fpr"`, with the URL from the env file. That gives a 40-digit fingerprint. It must be one of the three swift.org lists on its Linux tarball page:
  - `A62AE125BBBFBB96A6E042EC925CC1CCED3D1561`
  - `E813C892820A6FA13755B268F167DF1ACF9CE069`
  - `52BB7E3DE28A71BE22EC05FFEF80A866B47A981F`

  If it is none of them, stop and report it. If it's a subkey, pin the primary key that `gpg --verify` names.
- [ ] **Step 2: Implement** the script, action and workflow changes.
- [ ] **Step 3: Check locally what can be checked.**
  - `zsh -n Scripts/android.sh` → no output.
  - `ANDROID_AVD_LEVEL=min Scripts/build.sh android-doctor phone` → says the API 31 image isn't installed and prints its `sdkmanager` line. That is expected: local images are the owner's to install (R38).
  - `Scripts/build.sh android-test SystemCore` → unchanged at the default level.
- [ ] **Step 4: Commit** with the message "Run the emulator tests at API 31 too, with the app's device tests, and pin swift.org's signing key". Then `git push origin claude/android-apps`.
- [ ] **Step 5: Watch CI.**
  - `gh run list --branch claude/android-apps --workflow android.yml --limit 1`, then `gh run watch <id> --exit-status`.
  - Expected:
    - `build` is green;
    - its toolchain step logs the VALIDSIG check (a cache miss, from the new key);
    - both `emulator-tests` legs are green;
    - the `min` leg logs `API 31` and runs the packages' tests, the probe passes and `android-connected`.
  - The `min` leg's device tests passing is R13's proof: no desugaring needed.
  - If a leg fails, fix and push again until both are green.

Apple: none.

---

### Task 10: Gradle — the guard's message at configuration time, and dependency verification

Report items 7 and 9; ruling M1.7. This comes last among the code tasks, so the verification file covers Task 6's new dependency.

**Files:**
- Modify: `Android/build-logic/src/main/kotlin/dev/svindland/stadig/buildlogic/AndroidModule.kt` (the `strip.*ReleaseDebugSymbols` guard)
- Create: `Android/gradle/verification-metadata.xml`
- Modify: `docs/android.md`: how to refresh the file when a dependency changes, including the hand-added Linux aapt2 entry.

**Interfaces:**
- The guard computes `val message = "… r${androidVersions().pinned("ANDROID_NDK_MAJOR")} …"` while configuring and captures only that `String` in `doFirst { throw GradleException(message) }`. No `Project` is reached at execution. The task's own `path`, if the message uses it, is read in the action from the task.
- `verification-metadata.xml`:
  - `<verify-metadata>true</verify-metadata>`, `<verify-signatures>false</verify-signatures>`, sha256 for every artifact any script or CI task resolves;
  - plus the `linux` classifier of `com.android.tools.build:aapt2` (the Mac resolves only `osx`).

- [ ] **Step 1: Fix the guard.** Check it: `Scripts/build.sh android-gradle --configuration-cache --dry-run :lift:app:assembleRelease`. Gradle's configuration cache report names no problem in `configureAndroidModule`. The cache stays off (no `gradle.properties` change). If other problems show, list them under docs/android.md's known gaps for whoever turns it on.
- [ ] **Step 2: Write the metadata.**
  Run:
  ```sh
  Scripts/build.sh android-gradle --write-verification-metadata sha256 checkAllowedGroups buildLogicTest assembleDebug \
    assembleDebugAndroidTest testDebugUnitTest lint ktlintCheck bundleRelease :lift:app:assembleDriveCheckA :lift:app:assembleDriveCheckB :lift:app:signingReport
  ```
  Expected: `Android/gradle/verification-metadata.xml` is written. Every Gradle path the scripts and CI take resolves its dependencies here; `bundleRelease` is android-size's.
- [ ] **Step 3: Add Linux's aapt2.** Download `aapt2-<version>-linux.jar` from Google Maven (`https://dl.google.com/dl/android/maven2/com/android/tools/build/aapt2/<version>/`, where `<version>` is the osx entry's), take `shasum -a 256` of it, and add it as a second `<artifact>` under the aapt2 component, with `origin="Google Maven, linux classifier"`.
- [ ] **Step 4: Check that verification bites.**
  - Change one digit of one sha256 → `Scripts/build.sh android-gradle help` fails with "Dependency verification failed". Revert the digit.
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
- [ ] **Step 5: Commit, push and watch.** Commit with the message "Verify Gradle's dependencies by checksum, and compute the no-NDK guard's message at configuration time". Push and watch android.yml's `build` job. Any other per-OS artifact it reports gets the same treatment as aapt2, then push again until it's green.

Apple: none.

---

### Task 11: The M1a gate

Every check in the master plan's gate, the docs and rulings, the whole-part review, and CI green on the pushed head. Reaching `main` is the run's call after this (R36), not this task's.

**Files:**
- Modify: `agent-docs/decisions.md`: one entry, "Android M1a: groundwork for the bridge", with rulings M1.1–M1.7. Each gives what was decided, why when it isn't obvious, and what it costs if wrong, in that file's voice.
- Modify: `agent-docs/verification.md`: what ran, what was looked at, and what wasn't run.
- Check, and fix anything missed: `docs/android.md`, `docs/lift.md`, `docs/ci-cd.md`, `docs/building.md`, `docs/package-tests.md`, `CLAUDE.md` and `CONTRIBUTING.md` (the command lists in step).
  - No CHANGELOG line: nothing someone using the Apple apps sees changed (as R27).

- [ ] **Step 1: Swift.**
  - `Scripts/build.sh lint` → clean.
  - `STRICT=1 Scripts/build.sh test LiftEngine ExerciseLibrary` → all pass.
  - `STRICT=1 Scripts/build.sh android-bridge-test` → all pass.
- [ ] **Step 2: Android.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-test` (the arm64 emulator: SystemCore, ExerciseLibrary, LiftEngine, NutritionEngine, with both probe passes) → every package "as the host lists" under both zones.
  - `Scripts/build.sh android-connected` → passes.
  - The Wear device test, as in Task 6 → passes.
- [ ] **Step 3: Apple.**
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED.
  - `Scripts/build.sh ios`, `watch`, `mac lift`, `vision lift` → BUILD SUCCEEDED, no warnings.
  - Not run, and say so: `unit macro` and Macro's builds. No package Macro links changed.
- [ ] **Step 4: Emulators.**
  - Screenshots of the phone screen (a set, a warm-up, a German locale, done, the retry state if it can be reached) and the Wear screen go in `.superpowers/sdd/2026-12-11-android-apps/m1a-shots/`, each looked at.
  - Write the dated entry in `agent-docs/verification.md`.
- [ ] **Step 5: Review.** A whole-part review of `origin/main..HEAD` (superpowers:requesting-code-review). Fix what it finds and rerun the checks it touches.
- [ ] **Step 6: Commit the docs**, with explicit paths. Message: "Record M1a's rulings and checks".
- [ ] **Step 7: Push and watch CI.**
  - `git push origin claude/android-apps`.
  - Watch the head's runs: `gh run list --branch claude/android-apps --limit 6`, then `gh run watch <id> --exit-status` for CI (ci.yml) and Android (android.yml).
  - If the head's push didn't start the emulator legs, run `gh workflow run android.yml --ref claude/android-apps` and watch that run.
  - Expected: every job green on the head commit, including both emulator legs.
- [ ] **Step 8: Report.** Give the head commit, the green run ids, what wasn't run and why, and the rulings.
