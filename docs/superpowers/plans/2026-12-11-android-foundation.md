# Stadig on Android, Phase 0: Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prove that the Swift packages can carry Stadig on Android, and hand the owner a go or no-go report with measured numbers. To get there:
- the toolchain, scripts and CI;
- the shared packages compiling for Android, with their tests passing on an emulator;
- a Compose screen in an Android Stadig Lift that runs a real `LiveSession` through the bridge;
- a Wear OS shell;
- the Drive check;
- the design module.

**Architecture:**
- The engine packages in `Packages/` cross-compile with the official Swift SDK for Android.
- A small Swift package, `Android/bridge`, exposes `LiftCore` to Kotlin through `swift-java`'s jextract in JNI mode.
- One Gradle build in `Android/` packs the Swift libraries per ABI and holds the design module, the Lift phone shell and the Lift Wear shell.
- `Scripts/build.sh` gains `android-*` commands, implemented in `Scripts/android.sh`, which runs on macOS and Linux.

**Tech Stack:**
- Swift 6.4.3 (swift.org toolchain) and the Swift SDK for Android 6.4.3, with Android NDK r30.
- `swift-java` 0.7.0 (jextract, JNI mode).
- Kotlin, Jetpack Compose, Compose for Wear OS and the Android Gradle Plugin.
- Play services auth, for the Drive check only.
- Swift Testing and JUnit.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. Read it first. This plan is its phase 0 ("The order", item 0).

## Global Constraints

**Toolchain**
- **Host toolchain.** The swift.org 6.4.3 toolchain at `$HOME/Library/Developer/Toolchains/swift-6.4.3-RELEASE.xctoolchain`, used by explicit path (`SWIFT_ANDROID_TOOLCHAIN` overrides it).
  - **Never** change the default `swift`: no `swiftly use`, no `TOOLCHAINS` export in profiles. Apple builds keep Xcode's Swift 6.4.2.
- **The Swift SDK for Android.**
  - Install: `swift sdk install https://download.swift.org/swift-6.4.3-release/android-sdk/swift-6.4.3-RELEASE/swift-6.4.3-RELEASE_android.artifactbundle.tar.gz --checksum a78839edf4ec161e03b9f1e22a0ef94e565ece3f3ce5c03e3c79246c6b71f0a9`
  - SDK id: `swift-6.4.3-RELEASE_android`.
- **NDK:** Android NDK r30, located by `ANDROID_NDK_HOME`.
- **Triples:** `aarch64-unknown-linux-android31`, `x86_64-unknown-linux-android31`, `armv7-unknown-linux-android31`.
- **Debug builds** pack arm64-v8a only. Release builds pack all three.

**The Android apps**
- **SDK levels:** `minSdk` 31 (Android 12). The target SDK is the level Play requires of new apps (check Play's target API page; 36 as of late 2026).
- **Application id:** `dev.svindland.stadig.lift`, shared by the phone app and the Wear app. The Drive check's second build is `dev.svindland.stadig.lift.drivecheck`, debug only.
- **`swift-java`:** `https://github.com/swiftlang/swift-java`, pinned `exact: "0.7.0"`. Its Java runtime is `org.swift.swiftjava:swiftkit-core`, at the version Maven Central publishes for that tag.

**Rules from the spec and the repo**
- **What may ship:** only Google's libraries (AndroidX and Jetpack, Compose, Play services identity and authorization, ML Kit, Health Connect, Wear OS, Play Asset Delivery), Kotlin's (`org.jetbrains.kotlin*`) and the Swift project's (`org.swift.swiftjava`). Test and build tools that don't ship follow the platform's standard. CI fails on any other group.
- **No reporting:** no Firebase, crash reporters, ads or analytics, in any form.
- **Logic lives in Swift.** Kotlin never decodes a record payload and never calculates anything.
- **Text and names:**
  - Every user-visible Android string goes in `res/values/strings.xml`.
  - People read "Stadig Lift". No other fitness brand's name appears anywhere (CLAUDE.md).
- **Quality bar:** zero warnings (Swift with `-warnings-as-errors`, Android Lint with `warningsAsErrors`), `Scripts/build.sh lint` clean, and the macOS package tests green (`Scripts/build.sh test`). iOS behaviour doesn't change.
- **Test tags:** interactive Compose elements get `Modifier.testTag("screen.element")`, with the iOS identifier where one exists.
- **The look:** Stadig's `Ink` values come from `Apps/LiftTrack/iOS/Components/Stadig.swift`'s non-visionOS branches, verbatim, with no dynamic colour. Stadig Lift's accent is `0x3355E0` light and `0x6D8BFF` dark.
- **How to work:**
  - In a worktree (`.claude/worktrees/android-foundation`, branch `claude/android-foundation`).
  - Commit with the `commit` skill, from a private index, and only your own files.
  - Emulators are driven by serial (`-s emulator-<port>`), never "the only device".

## Review Focus

These are the five failure modes most likely to bite that no task's ordinary tests would catch. Each has a test in its owning task.

1. **Android test runs that pass because fewer tests ran.** A missing resource bundle, an unlinked suite or a crash before the summary must fail the run. Task 3 compares Android's test count to the Mac's.
2. **Time-zone-dependent answers on Android Foundation.** The same suite run under `TZ=UTC` and `TZ=America/Los_Angeles` must pass both times (Task 3).
3. **A double tap on a rating logging two sets,** or two bridge calls racing. The ratings are disabled while a call is in flight, and calls run on one thread (Task 6).
4. **Rotation, folding or a window resize losing the session's place.** The screen shows the same set after the activity is recreated (Task 6).
5. **A toolchain mismatch.** If `SWIFT_ANDROID_TOOLCHAIN` points at Xcode's 6.4.2, or the SDK and toolchain versions differ, the doctor names the mismatch rather than letting a build fail obscurely (Task 1).

---

## File Structure

```
Scripts/android-versions.env         every pinned version, URL and checksum, read by the scripts and by Gradle
Scripts/android.sh                   the android-* commands (zsh, macOS and Linux)
Scripts/build.sh                     dispatches android-* to Scripts/android.sh; usage text
Android/
  settings.gradle.kts, build.gradle.kts, gradle.properties, gradle/libs.versions.toml, gradlew, gradle/wrapper/*
  .gitignore                         build/, .gradle/, local.properties
  build-logic/                       the allowed-groups check, as a convention plugin applied to every module
  design/                            Compose: Ink, type (numeral, eyebrow), Ruler, inkCard; JVM tests
  bridge/                            Swift package: LiftCore (sample session API) + swift-java.config; Swift tests
  swift/                             Android library: builds bridge/ per ABI, packs .so + generated Java; androidTest
  lift/shared/                       SessionBridge + SampleSessionViewModel, used by phone and Wear; JVM tests
  lift/app/                          Stadig Lift phone shell: MainActivity, SampleSessionScreen; instrumented tests
  lift/wear/                         Stadig Lift Wear shell
.github/workflows/android.yml        Android CI (Linux)
docs/android.md                      new: how Android maps to iOS, commands, portability notes
agent-docs/android-foundation-report.md   the go/no-go report
```

---

### Task 1: Set up the Mac, and `android-doctor`

**Files:**
- Create: `Scripts/android-versions.env`, `Scripts/android.sh`
- Modify: `Scripts/build.sh` (usage header lines 2–28; add a case that hands `android-*` to `Scripts/android.sh`)
- Modify: `docs/building.md` (new "Android" section)

**Interfaces:**
- Produces: `Scripts/android-versions.env`, as `KEY=value` lines and nothing else:
  - `SWIFT_ANDROID_VERSION=6.4.3`
  - `SWIFT_ANDROID_SDK_ID=swift-6.4.3-RELEASE_android`
  - `SWIFT_ANDROID_SDK_URL=…`, `SWIFT_ANDROID_SDK_CHECKSUM=…` (from Global Constraints)
  - `SWIFT_TOOLCHAIN_PKG_URL=https://download.swift.org/swift-6.4.3-release/xcode/swift-6.4.3-RELEASE/swift-6.4.3-RELEASE-osx.pkg`
  - `ANDROID_NDK_MAJOR=30`
  - `ANDROID_MIN_API=31`
  - `ANDROID_ABIS="arm64-v8a x86_64 armeabi-v7a"`
  - `SWIFT_JAVA_VERSION=0.7.0`
  - `AVD_IMAGE="system-images;android-36;google_apis_playstore;arm64-v8a"`
  - `WEAR_AVD_IMAGE=` the newest Wear OS arm64 image `sdkmanager --list` offers
- Produces: `Scripts/android.sh <function> [args]`, which runs one function so Gradle and shells can call it, plus these functions every later task uses:
  - `android_swift` prints the toolchain's `swift` path.
  - `android_serial phone|wear` prints this checkout's emulator serial, booting it if needed (Task 3 fills it in).
  - `android_triple <abi>` prints the triple for an ABI.

- [ ] **Step 1: Ask the owner before installing.** Downloads are about 8 GB in total:
  - Android Studio through Homebrew (`brew install --cask android-studio`, about 1.3 GB, for the JDK and the SDK manager);
  - the Swift 6.4.3 toolchain `.pkg` (about 1 GB), installed with `installer -pkg … -target CurrentUserHomeDirectory`;
  - the Swift SDK for Android;
  - from `sdkmanager`: NDK r30, platform-tools, the emulator, platform 36, and the phone and Wear images.
- [ ] **Step 2: Write `android_doctor` in `Scripts/android.sh`.** It checks each piece and, for each one missing, prints the exact command that fixes it:
  - the toolchain exists and `swift --version` says `6.4.3`;
  - `swift sdk list` shows the SDK id;
  - `$ANDROID_NDK_HOME/source.properties` has `Pkg.Revision = 30.*`;
  - `adb`, `emulator`, `sdkmanager` and `avdmanager` are on `$ANDROID_HOME`;
  - a JDK 17 or newer is found (`JAVA_HOME`, or Android Studio's `Contents/jbr/Contents/Home`).

  It ends with `Android toolchain ready` (exit 0), or the list of what's missing (exit 1). On Linux, the toolchain is the `swift` on `PATH`.
- [ ] **Step 3: Check the mismatch case (Review Focus 5).**
  - Run: `SWIFT_ANDROID_TOOLCHAIN=$(xcrun -f swift) Scripts/build.sh android-doctor`
  - Expected: exit 1, with a line naming 6.4.2 against 6.4.3.
- [ ] **Step 4: Install what the doctor lists, then rerun it.**
  - Run: `Scripts/build.sh android-doctor`
  - Expected: `Android toolchain ready`. `swift --version` in a new shell still says 6.4.2 (Xcode's).
- [ ] **Step 5: Document it.** Write `docs/building.md` → Android: what to install, the doctor, and why the default `swift` stays Xcode's.
- [ ] **Step 6: Commit** (the `commit` skill): `Scripts/android-versions.env Scripts/android.sh Scripts/build.sh docs/building.md`, message "Add the Android toolchain doctor".

### Task 2: Cross-compile the shared packages

**Files:**
- Modify: `Scripts/android.sh` (`android_packages`)
- Modify: whatever in `Packages/{SystemCore,ExerciseLibrary,LiftEngine,NutritionEngine}/Sources` doesn't compile for Android
- Create: `docs/android.md` (a "Portability notes" section, with one line per fix)

**Interfaces:**
- Produces: `Scripts/build.sh android-packages [Package…]`.
  - It builds each package and its tests for every triple: `--swift-sdk $SWIFT_ANDROID_SDK_ID --triple <t> --static-swift-stdlib --build-tests`, with `-Xswiftc -warnings-as-errors`.
  - Scratch path: `/tmp/system-android-$CHECKOUT/<Package>/<triple>`, so it never touches the Mac's `.build`.
  - Default package list: `SystemCore ExerciseLibrary LiftEngine NutritionEngine`.

- [ ] **Step 1: Write `android_packages`.** Then run `Scripts/build.sh android-packages SystemCore`. Expected: either success, or compiler errors to fix in step 2.
- [ ] **Step 2: Fix each error portably.**
  - Prefer a Foundation API that exists on both platforms.
  - Use `#if canImport(Darwin)` only where none exists.
  - Behaviour must not change.
  - After each package: run `Scripts/build.sh test <Package>` on the Mac (all pass), and `Scripts/build.sh lint` (clean).
  - Add a line per fix to `docs/android.md` → Portability notes.
- [ ] **Step 3: Repeat for ExerciseLibrary, LiftEngine and NutritionEngine.**
- [ ] **Step 4: Build everything.**
  - Run: `Scripts/build.sh android-packages`
  - Expected: exit 0 for all four packages on all three triples, with no `warning:` lines.
- [ ] **Step 5: Commit**: "Build the engine packages for Android".

### Task 3: The package tests on an Android emulator

**Files:**
- Modify: `Scripts/android.sh` (`android_serial`, `android_test`)
- Modify: `docs/testing.md` (Android section), `docs/android.md`

**Interfaces:**
- Consumes: `android_packages` (Task 2).
- Produces: `android_serial phone|wear`.
  - The AVD is `Stadig Android <checkout>` (or `Stadig Wear <checkout>`), created from `AVD_IMAGE` / `WEAR_AVD_IMAGE`.
  - The port is fixed per checkout: an even number from 5560 to 5680, picked by `CHECKOUT`, with wear one port above phone's pair.
  - It boots headless (`-no-window -no-audio -no-snapshot-save`), waits for `sys.boot_completed`, and prints `emulator-<port>`.
- Produces: `Scripts/build.sh android-test [Package…]`. `ANDROID_TEST_ABI` defaults to arm64-v8a; CI uses x86_64.

- [ ] **Step 1: Write the test-count check first (Review Focus 1).**
  - `android_test` reads the Mac's count for the package from `swift test list` (the number of tests), and the Android run's `Test run with N tests` line.
  - It fails with `<Package>: Android ran N tests, the Mac lists M` unless they're equal.
- [ ] **Step 2: Write `android_test`.**
  - Build the tests for the ABI.
  - `adb -s <serial> push` to `/data/local/tmp/stadig-$CHECKOUT/<Package>/`:
    - `<Package>PackageTests.xctest`;
    - every `*.resources` bundle beside it (LiftEngineTests has `Fixtures`);
    - `libc++_shared.so` from the NDK sysroot for the ABI.
  - Run `cd <dir> && LD_LIBRARY_PATH=. ./<Package>PackageTests.xctest --testing-library swift-testing`.
  - Exit non-zero on any failure.
  - If Swift Testing isn't in the SDK, stop and write it down for the report: it's a no-go item, per the spec.
- [ ] **Step 3: Run SystemCore.**
  - Run: `Scripts/build.sh android-test SystemCore`
  - Expected: `Test run with N tests … passed`, and N equals the Mac's.
- [ ] **Step 4: Run all four packages under two time zones (Review Focus 2).**
  - `android_test` runs each suite twice, with `TZ=UTC` and with `TZ=America/Los_Angeles`.
  - Run: `Scripts/build.sh android-test`
  - Expected: all four packages pass both times.
- [ ] **Step 5: Fix failures in the packages, never in the tests' assertions.**
  - A failure that shows Android Foundation giving a different answer (a date, a format, a rounding) is fixed in the package, so both platforms give the same answer. Rerun the Mac tests.
  - Record each in `docs/android.md` → Portability notes, and keep a list for the report.
- [ ] **Step 6: Commit**: "Run the engine packages' tests on an Android emulator".

### Task 4: The Gradle build, the design module and the allowed-groups check

**Files:**
- Create: `Android/settings.gradle.kts`, `Android/build.gradle.kts`, `Android/gradle.properties`, `Android/gradle/libs.versions.toml`, the Gradle wrapper, and `Android/.gitignore`
- Create: `Android/build-logic/src/main/kotlin/stadig.allowed-groups.gradle.kts`
- Create: `Android/design/build.gradle.kts`, and `Android/design/src/main/kotlin/dev/svindland/stadig/design/{Ink.kt,Type.kt,Ruler.kt,Card.kt,Theme.kt}`
- Test: `Android/design/src/test/kotlin/dev/svindland/stadig/design/{InkContrastTest.kt,NumeralSizeTest.kt,RulerTest.kt}`
- Modify: `Scripts/android.sh` (`android_build`, `android_lint`)

**Interfaces:**
- Produces, in `dev.svindland.stadig.design`:
  - `data class InkColor(val light: Long, val dark: Long, val increasedLight: Long? = null, val increasedDark: Long? = null, val lightAlpha: Float = 1f, val darkAlpha: Float = 1f, val increasedLightAlpha: Float? = null, val increasedDarkAlpha: Float? = null)`. The alphas carry iOS's `lightAlpha`/`darkAlpha`/`increasedAlpha` (`tick`, `hairline`). Also `@Composable fun InkColor.resolve(): Color` (dark from `isSystemInDarkTheme()`, increased from `LocalIncreasedContrast`).
  - `object Ink`, with every member of the iOS `Ink`: ground, surface, raised, track, tick, hairline, text, text2, text3, good, ok, bad, protein, carbs, fat, and the rest in that file.
  - `val LocalAccent: ProvidableCompositionLocal<InkColor>`.
  - `val LocalIncreasedContrast: ProvidableCompositionLocal<Boolean>`. `StadigTheme` sets it from `UiModeManager.contrast >= 0.5f` on API 34+, and false below that.
  - `@Composable fun StadigTheme(accent: InkColor, content: @Composable () -> Unit)`: Material 3, restyled from `Ink`, with no dynamic colour.
  - `fun numeralSize(base: Float, scaled: Float, bodySize: Float): Float`, the iOS rule `min(scaled, max(base * 1.5, bodySize))`.
  - `@Composable fun numeralStyle(base: TextUnit, weight: FontWeight = FontWeight.Bold): TextStyle`: tabular figures (`fontFeatureSettings = "tnum"`), letter spacing `-0.035em`, one line, shrinking to 50%.
  - `@Composable fun eyebrowStyle(): TextStyle`: the caption's size, semibold, uppercase, letter spacing 0.9sp.
  - `@Composable fun Ruler(fraction: Float, color: Color, modifier: Modifier = Modifier, divisions: Int = 10)`, ported from `Stadig.swift:243-300`. Its accessibility value is `"<n> percent"`.
  - `fun rulerTickPositions(width: Float, divisions: Int): List<Float>`: indices 1 up to `divisions − 1`, each `(width * index / divisions)` rounded, as iOS draws them.
  - `fun Modifier.inkCard(): Modifier`: `Ink.surface`, 22.dp corners.
  - `fun contrastRatio(foreground: Long, background: Long): Double`: WCAG relative luminance, opaque colours.
- Produces: `Scripts/build.sh android-build` runs `./gradlew checkAllowedGroups assembleDebug testDebugUnitTest lint`. `android-lint` runs Android Lint and the Kotlin formatter check.

- [ ] **Step 1: Write the failing design tests.**

```kotlin
class InkContrastTest {
    @Test fun wordGreysPassOnGroundAndCard() {
        for (grey in listOf(Ink.text, Ink.text2, Ink.text3))
            for (bg in listOf(Ink.ground, Ink.surface)) {
                assertTrue(contrastRatio(grey.light, bg.light) >= 4.5)
                assertTrue(contrastRatio(grey.dark, bg.dark) >= 4.5)
                grey.increasedLight?.let { assertTrue(contrastRatio(it, bg.increasedLight ?: bg.light) >= 4.5) }
                grey.increasedDark?.let { assertTrue(contrastRatio(it, bg.increasedDark ?: bg.dark) >= 4.5) }
            }
    }
    @Test fun valuesMatchIOS() {
        assertEquals(InkColor(0xF4F2EDL, 0x0D0E10L), Ink.ground)
        assertEquals(InkColor(0x55575AL, 0xB1B2ADL, 0x3F4144L, 0xD0D1CCL), Ink.text2)
        assertEquals(InkColor(0x12804FL, 0x3ECF8EL, 0x0D6B42L, 0x5BDDA0L), Ink.good)
        assertEquals(0.28f, Ink.hairline.increasedLightAlpha)
    }
}
class NumeralSizeTest {
    @Test fun defaultSizeIsTheBase() = assertEquals(48f, numeralSize(48f, 48f, 17f))
    @Test fun heroStopsAtHalfAgain() = assertEquals(72f, numeralSize(48f, 110f, 40f))
    @Test fun smallNumeralFollowsBodyText() = assertEquals(34f, numeralSize(17f, 40f, 34f))
}
class RulerTest {
    @Test fun tenDivisionsOnAHundred() =
        assertEquals(listOf(10f, 20f, 30f, 40f, 50f, 60f, 70f, 80f, 90f), rulerTickPositions(100f, 10))
}
```

- [ ] **Step 2: Create the Gradle root, the `design` module and the version catalog.**
  - Use the latest stable AGP, Kotlin and Compose BOM. `compileSdk`/`targetSdk` per Global Constraints. JDK 17 toolchain.
  - Run: `cd Android && ./gradlew :design:testDebugUnitTest`
  - Expected: FAIL (the design members don't exist yet).
- [ ] **Step 3: Implement `Ink`, the type styles, `Ruler`, `inkCard` and `StadigTheme`** to the interfaces above, porting `Stadig.swift`.
- [ ] **Step 4: Run the design tests.**
  - Run: `./gradlew :design:testDebugUnitTest`
  - Expected: PASS.
  - If a word grey fails contrast, the iOS value is the truth: report it, and don't change it.
- [ ] **Step 5: Write the allowed-groups check.**
  - `checkAllowedGroups` resolves every module's `releaseRuntimeClasspath`, and fails listing each component whose group isn't allowed.
  - Allowed: `androidx.*`, `com.google.android.*`, `com.google.mlkit`, `org.jetbrains.kotlin*`, `org.swift.swiftjava`.
  - Transitive groups that only those bring in (for example `org.jspecify`, `com.google.guava`, `org.jetbrains`) go in a second list, each with a comment naming the library that brings it.
  - Prove it fails: temporarily add `implementation("com.squareup.okio:okio:3.9.0")` to `design`, run, expect a failure naming `com.squareup.okio`, then remove it.
- [ ] **Step 6: Pick the Kotlin formatter and wire it into `android-lint`.**
  - It must never ship. Record the pick in `agent-docs/decisions.md` with what it costs if wrong.
  - Wire `android_build` and `android_lint` into `Scripts/android.sh`.
  - Run: `Scripts/build.sh android-build && Scripts/build.sh android-lint`
  - Expected: both pass, with zero warnings.
- [ ] **Step 7: Commit**: "Add the Android build and Stadig's design in Compose".

### Task 5: The bridge, `LiftCore`, and the `swift` module

**Files:**
- Create: `Android/bridge/Package.swift`, `Android/bridge/Sources/LiftCore/{SampleSession.swift,SampleData.swift,swift-java.config}`
- Test: `Android/bridge/Tests/LiftCoreTests/SampleSessionTests.swift`
- Create: `Android/swift/build.gradle.kts`, and `Android/swift/src/androidTest/kotlin/dev/svindland/stadig/swift/SampleSessionBridgeTest.kt`
- Modify: `Scripts/build.sh` (`SWIFT_SOURCES` gains `Android/bridge`, so lint covers it)

**Interfaces:**
- Consumes:
  - `LiftEngine`'s `ProgramGenerator.generate`, `SessionPlanner.plan`, `LiveSession(plan:device:now:)`, `LiveSession.log(item:set:reps:loadKg:rating:…environment:now:)`, `SessionEnvironment`;
  - `SystemCore`'s `SetRating` (`green` "Easy", `orange` "Just right", `red` "Missed").
- Produces, in Swift (`LiftCore`, a dynamic library; Java package `dev.svindland.stadig.lift.core`):

```swift
public final class SampleSession {
    /// A novice's first assessment day, built as LiftEngineTests' `liveSessionAdaptsAndRecords` builds one.
    public init(startMillis: Int64, timeZoneID: String) throws(LiftCoreError)
    public var title: String { get }
    public var isComplete: Bool { get }
    public var setsDone: Int32 { get }
    public var setsTotal: Int32 { get }
    /// The next open set, warm-ups included; nil once complete.
    public func current() -> SetPrompt?
    /// Logs the current set at its prescribed reps and load. Returns the next prompt.
    public func log(rating: String, nowMillis: Int64) throws(LiftCoreError) -> SetPrompt?
}
public struct SetPrompt: Equatable, Sendable {
    public var exerciseName: String
    public var setNumber: Int32      // 1-based, within the exercise
    public var setCount: Int32
    public var targetReps: Int32
    public var loadKg: Double?       // nil for bodyweight
    public var isWarmup: Bool
}
public enum LiftCoreError: Error { case unknownRating(String), unknownTimeZone(String) }
```

- Produces, in Kotlin: the generated `dev.svindland.stadig.lift.core.SampleSession` and `SetPrompt`, in the `:swift` AAR, with its `.so` files under `jni/<abi>`.

- [ ] **Step 1: Write the failing Swift tests** in `SampleSessionTests.swift`:
  - `runsToCompletion`: log `"green"` until `isComplete`, within 200 calls. Every prompt has a non-empty `exerciseName` and `targetReps > 0`. `setsDone == setsTotal` at the end.
  - `sameInputsGiveTheSamePrompts`: two sessions from `startMillis: 1_765_400_000_000, timeZoneID: "Europe/Oslo"` give equal first prompts, and equal prompts after one `"orange"`.
  - `unknownRatingThrows`: `log(rating: "purple", …)` throws `.unknownRating("purple")`, and `current()` is unchanged.
  - `unknownTimeZoneThrows`: `"Mars/Base"` throws `.unknownTimeZone`.
  - Run: `cd Android/bridge && swift test`. Expected: FAIL (no `LiftCore` yet).
- [ ] **Step 2: Write `Package.swift`.**
  - swift-tools 6.2.
  - Dependencies: `swift-java` at `exact: "0.7.0"`; LiftEngine, SystemCore and ExerciseLibrary by path (`../../Packages/…`).
  - `.library(name: "LiftCore", type: .dynamic, targets: ["LiftCore"])`.
  - Apply `.plugin(name: "JExtractSwiftPlugin", package: "swift-java")` to the target.
  - `swift-java.config`: `javaPackage` `dev.svindland.stadig.lift.core`, mode JNI. Take the key names from swift-java 0.7.0's own docs or samples.
  - Swift 6 language mode. If jextract's generated code won't build under it, put `LiftCore` alone in `.v5`, and record it.
- [ ] **Step 3: Implement `SampleData.swift` and `SampleSession.swift`.**
  - Port the values of `Fixture.profile(experience: .novice)`, `Fixture.input(_, kind: .assessment)` (`Packages/LiftEngine/Tests/LiftEngineTests/GeneratorTests.swift`) and `context(...)` (`SessionTests.swift:62`) into `SampleData`. This is sample-data glue, like DEBUG seeding, and holds no rules.
  - Pass `now` explicitly everywhere, never `Date()`.
  - Run `swift test` (expected: PASS) and `Scripts/build.sh lint` (expected: clean).
- [ ] **Step 4: Write the `:swift` module.**
  - Gradle `Exec` tasks run `$(android_swift) build --package-path ../bridge --swift-sdk … --triple … -c debug|release`.
  - Copy into `build/generated/jniLibs/<abi>`:
    - `libLiftCore.so`, and every other `.so` in the bin path;
    - the Swift runtime libraries the swift-android-examples `swiftRuntimeLibs` list names. Add `swiftObservation` only if `dlopen` asks for it. `swiftSwiftOnoneSupport` is for debug only;
    - `libc++_shared.so`.
  - Add jextract's generated Java to the source set.
  - Depend on `org.swift.swiftjava:swiftkit-core`.
  - Turn on core library desugaring as swift-java's Android guide says.
  - The pinned versions come from `Scripts/android-versions.env`, which Gradle parses.
- [ ] **Step 5: Write the instrumented test** `SampleSessionBridgeTest`:
  - `runsToCompletionOnDevice`: the same loop as `runsToCompletion`, through Kotlin.
  - `unknownRatingThrowsInKotlin`: `assertThrows` on `log("purple", …)`. Record the exception type Kotlin sees, for the report.
  - `optionalLoadCrossesTheBridge`: some prompt in the session has a null `loadKg`, or every one is non-null, and that agrees with the Swift test's count of each.
  - Run: `ANDROID_SERIAL=$(Scripts/android.sh android_serial phone) ./gradlew :swift:connectedDebugAndroidTest`
  - Expected: PASS.
  - If jextract can't map something (the Optional, the struct, the typed throw), simplify that one member to what maps, and record what didn't, for the report's "generated types or JSON" finding.
- [ ] **Step 6: Commit**: "Bridge LiftEngine's live session to Kotlin".

### Task 6: Stadig Lift's phone shell, one screen

**Files:**
- Create: `Android/lift/app/build.gradle.kts`, `src/main/AndroidManifest.xml`, `res/values/strings.xml`, and an adaptive launcher icon drawn from `docs/images/lift-icon.png`
- Create: `Android/lift/app/src/main/kotlin/dev/svindland/stadig/lift/{MainActivity.kt,SampleSessionScreen.kt}`
- Create: `Android/lift/shared/` (an Android library both the phone and Wear apps use), with `build.gradle.kts` and `src/main/kotlin/dev/svindland/stadig/lift/shared/{SampleSessionViewModel.kt,SessionBridge.kt}`
- Test: `Android/lift/shared/src/test/kotlin/…/SampleSessionViewModelTest.kt`, `Android/lift/app/src/androidTest/kotlin/…/SampleSessionScreenTest.kt`

**Interfaces:**
- Consumes: `SampleSession` and `SetPrompt` (Task 5), and the design module (Task 4).
- Produces:
  - `interface SessionBridge { fun current(): SetPrompt?; fun log(rating: String, nowMillis: Long): SetPrompt?; val progress: Pair<Int, Int>; val isComplete: Boolean }`, with `RealSessionBridge(SampleSession)`;
  - `data class SampleSessionState(val prompt: SetPrompt?, val done: Int, val total: Int, val busy: Boolean, val error: String?)`;
  - `SampleSessionViewModel(bridge: SessionBridge, clock: () -> Long)`, holding `StateFlow<SampleSessionState>`. Every bridge call runs on `Dispatchers.Default.limitedParallelism(1)`.

- [ ] **Step 1: Write the failing ViewModel tests** over a fake `SessionBridge`:
  - `ratingAdvancesToTheNextPrompt`;
  - `secondRatingWhileBusyIsIgnored` (Review Focus 3): two `rate()` calls before the first returns log once;
  - `bridgeErrorBecomesAMessage`: a throwing fake leaves `error` set and the prompt unchanged, with no crash.

  Run `./gradlew :lift:shared:testDebugUnitTest`. Expected: FAIL.
- [ ] **Step 2: Implement the ViewModel and `RealSessionBridge`.** Rerun the tests. Expected: PASS.
- [ ] **Step 3: Write the screen.**
  - The layout, top to bottom:
    - the eyebrow, "SET 2 OF 3" (or "WARM-UP"), from string resources;
    - the exercise name;
    - the load as a numeral with "kg" in `Ink.text3`, and the reps;
    - three rating buttons, Easy, Just right and Missed (`SetRating`'s labels), in Easy/Just right/Missed's meaning colours, tagged `scoreboard.rating<Suffix>` as iOS's `identifierSuffix` makes them, and disabled while `busy`;
    - a `Ruler` for `done/total`;
    - "Session complete" when finished.
  - Edge-to-edge and predictive back. On widths of 600dp and up, the content is centred at no more than 560dp wide.
  - `StadigTheme(accent = Lift ultramarine)`.
- [ ] **Step 4: Write the instrumented screen tests.**
  - `tappingJustRightMovesOn`: the eyebrow or the exercise changes after a tap on `scoreboard.ratingOrange` (or whatever iOS's suffix gives).
  - `recreateKeepsTheSet` (Review Focus 4): `ActivityScenario.recreate()` shows the same eyebrow and exercise.
  - Run: `ANDROID_SERIAL=… ./gradlew :lift:app:connectedDebugAndroidTest`. Expected: PASS.
- [ ] **Step 5: Look at it running.**
  - Install on this checkout's emulator and launch it.
  - Take screenshots with `adb exec-out screencap -p` in dark and light (`adb shell cmd uimode night yes|no`), at font scale 2.0 (`adb shell settings put system font_scale 2.0`, reset after), and in a 1280×800 resizable window.
  - Check that the numeral holds its line, nothing clips, and the ruler fills.
  - Record it in `agent-docs/verification.md`.
- [ ] **Step 6: Commit**: "Add Stadig Lift's Android shell over the bridge".

### Task 7: Stadig Lift's Wear shell, and the watch check

**Files:**
- Create: `Android/lift/wear/build.gradle.kts`, `src/main/AndroidManifest.xml` (with `android.hardware.type.watch`, and `com.google.android.wearable.standalone` set to true), `res/values/strings.xml`, and `src/main/kotlin/dev/svindland/stadig/lift/wear/{WearActivity.kt,WearSetScreen.kt}`
- Test: `Android/lift/wear/src/androidTest/kotlin/…/WearSetScreenTest.kt`
- Modify: `agent-docs/verification.md` (a pending "real watch" entry, with the owner's steps)

**Interfaces:**
- Consumes: the `:swift` module (built for arm64-v8a and armeabi-v7a), the design module, and `:lift:shared`'s `SampleSessionViewModel` and `RealSessionBridge` (Task 6). No copy of either.
- Produces: an APK with application id `dev.svindland.stadig.lift`, Wear form factor.

- [ ] **Step 1: Write the failing instrumented test** `firstSetShowsAndRatingMovesOn`: on the Wear emulator, the first prompt's exercise is shown, and a tap on Just right changes it. Run it on the Wear AVD. Expected: FAIL (no app yet).
- [ ] **Step 2: Implement the screen** with Compose for Wear OS: the eyebrow, the load numeral, and three ratings in a scrolling column. Run the test. Expected: PASS.
- [ ] **Step 3: Measure on the emulator.**
  - Record: `adb -s <wear> shell dumpsys meminfo dev.svindland.stadig.lift` after 20 logged sets, and the cold start time (`am start -W`).
  - Note that the emulator runs arm64, not a watch's ABI.
- [ ] **Step 4: Write the owner's real-watch steps** into `agent-docs/verification.md` as "pending":
  - turn on ADB over Wi-Fi on the watch, then `adb connect`;
  - `getprop ro.product.cpu.abilist`;
  - install the release build's split for that ABI;
  - the same meminfo and cold start measurements;
  - pass if it runs, and memory and start time are within twice the emulator's.

  If an agent session can reach a watch over `adb`, it runs these steps itself.
- [ ] **Step 5: Commit**: "Add Stadig Lift's Wear OS shell".

### Task 8: The shared Drive folder check

**Files:**
- Create: `Android/lift/app/src/drivecheck/kotlin/…/DriveCheckActivity.kt`, `Android/lift/app/src/drivecheck/AndroidManifest.xml`
- Modify: `Android/lift/app/build.gradle.kts`:
  - a `driveCheckA` build type (no id suffix) and a `driveCheckB` build type (`applicationIdSuffix = ".drivecheck"`), both `initWith(debug)`;
  - both use the `src/drivecheck` source set;
  - `play-services-auth` is a dependency of those build types only.
- Modify: `agent-docs/verification.md`

**Interfaces:**
- Produces: a debug-only screen with "Write marker" and "List markers" buttons.
  - Authorization comes from `Identity.getAuthorizationClient(this).authorize(...)` for `https://www.googleapis.com/auth/drive.appdata`.
  - Drive is reached over REST with `HttpURLConnection`. Write is a multipart upload of `marker-<packageName>.txt` with `parents: ["appDataFolder"]`. List is `GET /drive/v3/files?spaces=appDataFolder&fields=files(name)`.

- [ ] **Step 1: Implement the screen.** Build both build types (`./gradlew :lift:app:assembleDriveCheckA :lift:app:assembleDriveCheckB`). Expected: both build. Release builds contain neither the screen nor play-services-auth: check `./gradlew :lift:app:dependencies --configuration releaseRuntimeClasspath`.
- [ ] **Step 2: Write the owner's steps** in `agent-docs/verification.md` (pending). Agents can't do these: they need the owner's Google account.
  1. Create the Google Cloud project "Stadig", with **no billing account**.
  2. Enable the Drive API.
  3. Set up an OAuth consent screen: External, in testing, with the owner as a test user and the `drive.appdata` scope.
  4. Create two Android OAuth clients, for `dev.svindland.stadig.lift` and `dev.svindland.stadig.lift.drivecheck`, with the debug keystore's SHA-1 from `./gradlew :lift:app:signingReport`.
  5. Sign in to Google on the emulator (it's a Play image).
  6. Write a marker from each build, then list from each.
  7. Pass if each lists both markers.
- [ ] **Step 3: Commit**: "Add the debug-only Drive shared-folder check".

### Task 9: Android CI

**Files:**
- Create: `.github/workflows/android.yml`
- Modify: `Scripts/android.sh` (the Linux paths: the toolchain from `PATH`, and NDK and JDK from the runner)
- Modify: `docs/ci-cd.md`

**Interfaces:**
- Consumes: `android-doctor`, `android-packages`, `android-build`, `android-lint` and `android-test` (Tasks 1–6).

- [ ] **Step 1: Write the workflow.**
  - It runs on pushes touching `Android/**`, `Packages/**`, `Scripts/android*`, `Scripts/build.sh` or the workflow itself, and by hand. It also runs on a weekly schedule.
  - Job `build` (ubuntu-latest):
    - install zsh;
    - install the swift.org 6.4.3 Linux toolchain, and the SDK with the URL and checksum from `Scripts/android-versions.env`;
    - install NDK r30 through the runner's `sdkmanager`, and JDK 17 through `actions/setup-java`;
    - then run `android-doctor`, `android-packages`, `android-build` and `android-lint`, with `STRICT=1`.
  - Job `emulator-tests` (schedule and manual only): KVM, the x86_64 image, and `ANDROID_TEST_ABI=x86_64 Scripts/build.sh android-test`.
- [ ] **Step 2: Push the branch and watch both jobs.** Expected: `build` green. Start `emulator-tests` with `gh workflow run android.yml`; expected: green. Fix what fails in the scripts, not by skipping steps.
- [ ] **Step 3: Commit**: "Run the Android build and tests in CI".

### Task 10: Sizes, docs and the go/no-go report

**Files:**
- Modify: `Scripts/android.sh` (`android_size`)
- Create: `agent-docs/android-foundation-report.md`
- Modify:
  - `docs/android.md`: the iOS-to-Android map from the spec, the bridge, the commands and what's verified;
  - `docs/architecture.md`: an "Android (in progress)" section, and `Android/bridge` in the table;
  - `docs/README.md`;
  - `CLAUDE.md` and `CONTRIBUTING.md`: the android-* commands and the Android dependency rule, kept in step;
  - `docs/testing.md`;
  - `agent-docs/decisions.md`: every ruling made in this phase, each with what it costs if wrong;
  - `agent-docs/verification.md`.

- [ ] **Step 1: Write `android_size`.**
  - Build release AABs for `:lift:app` and `:lift:wear`, debug-signed.
  - Get `bundletool` (Google's, from its GitHub release; pin its version in `android-versions.env`). Run `build-apks` and `get-size total --dimensions=ABI`.
  - Report the Swift's share per ABI as the `zip -9` size of that ABI's Swift `.so` set.
  - Run: `Scripts/build.sh android-size`
  - Expected: a table with app download size and Swift share per ABI, phone and Wear.
- [ ] **Step 2: Write the report.** One section per check, in the spec's phase 0 list:
  - results with numbers;
  - Android test counts against the Mac's, under both time zones;
  - Foundation differences found and how each was fixed;
  - which bridge features mapped (class handle, struct, Optional, typed throws, strings) and the "generated types or JSON" recommendation;
  - sizes against the starting no-go line (more than about 50 MB added to a phone download);
  - the watch and Drive checks, done or pending with the owner;
  - a recommendation, go or no-go, with its reasons.
- [ ] **Step 3: Update the docs listed above.** Check that `README.md` and the site are untouched (the spec puts them in phase 6). Run `Scripts/build.sh lint`, `Scripts/build.sh test` and `Scripts/build.sh android-build`; all must pass.
- [ ] **Step 4: Commit**: "Report on the Android foundation". Open the pull request, with the report's recommendation at the top of the description.
