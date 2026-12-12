# Android

Stadig Lift and Stadig Macro are coming to Android: Compose screens over the same Swift packages the Apple apps use, through a narrow bridge. It's in progress. Phase 0 (the foundation) is built: the toolchain, the packages' tests on an emulator, the bridge, one Stadig Lift screen on a phone and on a watch, and the Drive check. What it found, and the go or no-go call it asks of the owner, is in [the foundation report](../agent-docs/android-foundation-report.md); the design is `docs/superpowers/specs/2026-12-11-android-design.md`.

## What stands in for what

The design's map. Today only the packages, a first screen and the Wear shell exist; the rest is the plan, phase by phase.

| On iOS | On Android |
|---|---|
| The logic packages | The same packages, compiled for Android |
| SwiftUI screens, one target per app | Compose screens, one app per product, adaptive across phone, foldable, tablet and Googlebook |
| Apple's model: Photo, Describe, plan requests, suggestion order | Gemini Nano through ML Kit's GenAI Prompt API, on phones that have it; elsewhere the word rules, as on an iPhone without Apple Intelligence |
| Vision: barcodes and label text, live | CameraX with ML Kit's barcode scanning and text recognition (bundled models, so they work offline), on any phone |
| HealthKit (`HealthBridge`) | Health Connect |
| Live Activities (rest timer, fast) | An ongoing notification, shown as a Live Update on Android 16 and later |
| Widgets | Home-screen widgets (Glance) |
| Watch apps and complications | Wear OS apps with tiles and complications; heart rate from Health Services |
| WatchConnectivity | The Wear Data Layer (`DataClient`, `MessageClient`) |
| The App Group container | Each app's published files, served to the other through a content provider guarded by a signature permission |
| Darwin notifications between the apps | `ContentObserver` on the provider's URIs |
| CloudKit | Optional sync through Drive's app data folder |
| iCloud keeping data on a new phone | Android's own backup (Auto Backup) |
| URL schemes (`macrotrack://scan` …) | Deep links and app shortcuts on the launcher icon |
| Control Center controls | Quick Settings tiles |
| Siri and Shortcuts | Nothing (a known gap, below) |
| iPad, Mac and Vision Pro layouts | The wide layouts on unfolded foldables, tablets and Googlebooks |

## Where it lives

```
Android/              one Gradle build (Kotlin DSL)
  bridge/             the Swift side of the bridge: a Swift package with LiftCore, over the engine packages
  swift/              :swift, which builds the bridge for each ABI and packs its .so files and the Java jextract writes
  swiftkit-core/      :swiftkit-core, the Java those generated classes call, compiled from the pinned swift-java's source
  design/             Stadig's components in Compose (Ink, the numerals, the ruler, the card), for both apps
  lift/shared         what Stadig Lift's phone and Wear apps share: the ViewModel, the bridge's Kotlin side, strings
  lift/app, lift/wear Stadig Lift on a phone, and on a watch
  build-logic/        the convention plugins and the allowed-groups check, with their tests
```

`Packages/` is where it was: a package gains `#if` for Android only where Foundation differs (the notes at the end). `docs/architecture.md` has the same list.

## Commands

```sh
Scripts/build.sh android-doctor [build|phone]   # what's installed and what isn't, with the command for each piece
Scripts/build.sh android-setup                  # after installing the NDK: link the Swift SDK for Android to it
Scripts/build.sh android-packages [Package]     # SystemCore, SystemRecords, ExerciseLibrary, LiftEngine and NutritionEngine for every ABI
Scripts/build.sh android-test [Package]         # their tests on this checkout's emulator, under two time zones
Scripts/build.sh android-bridge-test            # the bridge's Swift tests, on this Mac
Scripts/build.sh android-build                  # Gradle: allowed groups, the debug build, the JVM tests, Lint
Scripts/build.sh android-lint                   # Lint and the Kotlin formatter's check (android-gradle ktlintFormat fixes)
Scripts/build.sh android-gradle <task>...       # any Gradle task, with the SDK and JDK the commands above use
Scripts/build.sh android-size                   # the release bundles' download size per ABI, and the Swift's share
```

Run Gradle through `android-gradle` (`Scripts/build.sh android-gradle :lift:app:signingReport`) rather than `Android/gradlew` in a shell: the scripts find the SDK and the JDK and pass them on, and a shell has neither set, nor any `local.properties`. `android-doctor` prints the two as an `export` line, for running the SDK's own tools (`adb`, `apksigner`) by hand.

[building.md](building.md#android) has what to install, and [ci-cd.md](ci-cd.md#android) what CI runs. `Scripts/android.sh` holds the functions; its header lists them all. Every pin is in `Scripts/android-versions.env`.

`android-size` builds Stadig Lift's release bundles (`bundleRelease`, phone and Wear), has Google's bundletool make the APKs Play would make from them (signed with the debug key, since the release build has no signing of its own yet), and prints for each ABI the download's smallest and largest size and the Swift's share: the libraries `:swift` builds for that ABI (the bridge, swift-java's runtime, the Swift runtime, Foundation, ICU and libc++), as the bundle packs them, zipped at `-9`, and unpacked as they sit on the device. It fails if the bundle has an ABI with no Swift in it, or if the unpacked `.apks` has no split for an ABI the build makes (the Wear app has no `x86_64`). It works in a `mktemp` folder of its own that it removes on the way out, so two runs never share one, and it names `zip`, `unzip` or `shasum` if one is missing, before any build. bundletool comes from its GitHub release at `BUNDLETOOL_VERSION` into `Android/build/bundletool` (git-ignored), and its SHA-256 is checked before every use. Google publishes no checksum for the jar, so the pin is the one GitHub records for the release's asset. It isn't in CI: the first release build of the Swift for three ABIs takes about 17 minutes.

## What may ship

Only Google's libraries (AndroidX and Jetpack, Compose, Play services' identity and authorization, ML Kit, Health Connect, the Wear OS libraries and Play Asset Delivery), Kotlin's, and the Swift project's own (`swift-java`). SQLite compiled from its public-domain source joins them for the Swift side on Android (the spec's one exception). Test and build tools that don't ship (AndroidX Test, JUnit, the Android Gradle Plugin, ktlint) follow the platform's standard. `checkAllowedGroups` (in `android-build`, so in CI) fails the build when any module's release runtime classpath has a Maven group outside the list in `build-logic`. Two things sit beside the rule:

- **zlib** is the platform's own, like libc: the NDK ships it, every Android phone has it, and LiftEngine links it (`CZlib`) only on Android and Linux, for the Watch link's compression. It's not a dependency.
- **SQLite** is `CSQLite`, a target of `Packages/SystemRecords` that compiles SQLite's public-domain amalgamation (`sqlite3.c`, `sqlite3.h`, unedited) for Android and Linux only; Apple builds use the system's SQLite (`#if canImport(SQLite3)` picks which) and never compile it. Android's own SQLite can't be reached from native code, which is why it is compiled in. Linux builds it because CI's host lists the tests for the count check. The version is `SQLITE_VERSION` (3.55.0), compiled with `SQLITE_ENABLE_FTS5`, `SQLITE_TEMP_STORE=3`, `SQLITE_OMIT_LOAD_EXTENSION`, `SQLITE_DQS=0`, `SQLITE_DEFAULT_WAL_SYNCHRONOUS=1` and `SQLITE_OMIT_DEPRECATED`; `SQLiteTests` checks the version and each flag. `-Wno-shorten-64-to-32` and `-Wno-ambiguous-macro` silence the only two warnings clang finds in SQLite's own source, which is never edited. To update it, take the new URL, size and SHA3-256 from sqlite.org/download.html into `Scripts/android-versions.env` (and the version in `SQLiteTests`), run `Scripts/build.sh android-sqlite-update` (it checks size and SHA3-256 before unpacking, and copies out only the two files), and commit the two files by themselves so review can skip them (`.gitattributes` marks them vendored).
- **swiftkit-core** isn't on Maven Central (swift-java doesn't publish it yet), so `:swiftkit-core` compiles it from the swift-java checkout the bridge resolves, refusing anything but the pinned tag. Nothing new ships: it's the same revision as the jextract that writes the Java calling it.

Repositories are Google Maven and Maven Central only (the Gradle Plugin Portal for plugins), and AGP never downloads SDK packages (`android.builder.sdkDownload=false`).

### Dependency verification

`Android/gradle/verification-metadata.xml` holds a SHA-256 for every artifact Gradle resolves, and Gradle fails the build with "Dependency verification failed" when one differs or is missing (signatures aren't checked). After changing a dependency, a plugin or the Gradle or AGP version, regenerate it by running every task the scripts and CI run (`connectedDebugAndroidTest` needs the phone emulator up, `Scripts/android.sh android_serial phone`, because it resolves the device-test runner's own dependencies), with `--write-verification-metadata sha256`:

```sh
Scripts/build.sh android-gradle --write-verification-metadata sha256 checkAllowedGroups buildLogicTest assembleDebug \
  assembleDebugAndroidTest connectedDebugAndroidTest testDebugUnitTest lint ktlintCheck bundleRelease :lift:app:assembleDriveCheckA :lift:app:assembleDriveCheckB :lift:app:signingReport
```

Read the diff before committing it: a new checksum for a version that didn't change is a warning, not something to accept. Some artifacts differ by OS, and a Mac resolves only its own. AGP's `aapt2` has an `osx` jar in the file, and CI on Linux needs the `linux` one, which Gradle doesn't write. Add it by hand as a second `<artifact name="aapt2-<version>-linux.jar">` under the aapt2 component, with `origin="Google Maven, linux classifier"`: download it from `https://dl.google.com/dl/android/maven2/com/android/tools/build/aapt2/<version>/`, take its `shasum -a 256` (never run it), and do it again whenever AGP's version moves. Regenerating can drop that entry, so look for it in the diff. If CI reports another artifact missing that the Mac never resolves, treat it the same way: Linux reads some BOMs and parents as a `.module` or `.pom` where the Mac read the other (groovy-bom, junit-bom, bc-jdk18on-bom, guava-parent, kotlin-gradle-plugins-bom), so those entries carry the origin "Maven Central, resolved on Linux only", with the hash of the file from repo1.maven.org.

To check that verification bites, change one digit of one sha256 and run `Scripts/build.sh android-gradle assembleDebug`: it must fail with "Dependency verification failed". `help` is no check, since it resolves nothing. Put the digit back afterwards.

## The bridge

`Android/bridge` is a Swift package with one library, `LiftCore`, over LiftEngine, ExerciseLibrary and SystemCore. swift-java's jextract (0.7.0, JNI mode) writes Java classes for its public API into `dev.svindland.stadig.lift.core`, and `:swift` builds it with the Swift SDK for Android for each ABI (debug: the emulator's one, `ANDROID_TEST_ABI`; release: all three), packs `libLiftCore.so` with every library it needs (found from the NEEDED entries, as the test runner's are), and compiles the generated Java.

For now it carries one thing, `SampleSession`: a real `LiveSession` over a sample program, which the phone and Wear screens take a set at a time. What crosses, and how:

- **Handles are the classes jextract generates.** A Swift class (`SampleSession`) is a Java class holding the Swift object, with a static `init(…)` and a method per Swift method. Strings cross both ways as `String`, dates as milliseconds since 1970 and the time zone as its id, and `now` is always passed in.
- **Screen state crosses as JSON.** What a screen shows is an internal Swift `Codable` value (`SessionScreen`, `SetView`, `PositionView` and `LoadView`, in `SessionScreen.swift`), which jextract never sees: `BridgeJSON.string` encodes it with sorted keys, and the call returns the `String`. `screen()` gives the screen as it stands, and `log(rating:nowMillis:)` the screen after the set is logged. Kotlin mirrors the types in `:lift:shared`'s `SessionScreen.kt` (`@Serializable`, kotlinx.serialization 1.13.0) and decodes them with `BridgeJson` (`:swift`'s `Bridge.kt`) strictly: a key Kotlin doesn't know fails to decode rather than being dropped, and a missing key is null only where the type allows one (Swift leaves a nil out). Numbers and kinds are Swift's. A load is its kind, its amount in the gym's unit, and the unit: an exercise that takes no load (`LoadBasis.none`) is `none` whatever weight its set carries, as iOS shows nothing for it, and anything else is LiftEngine's `LoadReading`. Pick, bodyweight and none carry no amount and the rest carry one; Kotlin's `LoadView` checks the pairing as it decodes, so a load that breaks it is a contract break (`Unexpected`), not something a screen reads its own way. Kotlin prints each kind as it comes (`LoadText.kt`: iOS's `Format.load` on the phone, `WatchFormat.loadParts` on the watch), the number in the locale's way, at most two decimals, a tie to the even digit as iOS rounds.
- **Errors arrive as typed results.** A Swift enum thrown with typed throws (`LiftCoreError`) is a checked Java exception, `LiftCoreError extends SwiftError`, with a discriminator. Every app's bridge calls Swift through `bridgeCall` (`Bridge.kt`), which returns `BridgeResult.Ok` or `BridgeResult.Failed` with a `BridgeProblem` (`InvalidInput`, `Storage`, `NewerData`, `Unexpected`). `LiftCoreError.problem()` maps each case through an exhaustive `when` on the discriminator, so a case added in Swift fails Kotlin's compile until it's given one; anything else (a Swift error with no type, JSON that breaks the contract, a library that didn't load, which the JVM throws as a `LinkageError` rather than an `Exception`) is `Unexpected`. Each failure is logged, and nothing on the bridge throws into a screen. `SampleSessionViewModel` turns a failure into a `SessionProblem` the screen says in words: after a failed log it shows Swift's screen read again, never the one from before the call, and a session that couldn't be read gets a Try again (`session.retry`).
- **Memory**: every object Swift returns lives in a `SwiftArena`. `RealSessionBridge` keeps the session in a confined arena, made with the session on the Swift thread and closed (once) when the ViewModel goes. A screen crosses as a string, so no Swift object reaches Kotlin past the call. A thrown `LiftCoreError` lives in swift-java's automatic arena, which the garbage collector frees: it's a value, and its discriminator is read once, on the Swift thread.
- **Threads**: the session isn't safe to share, so every call into it, the arena's opening and its close run on `SwiftThread` (`:swift`), the process's one Swift thread, off the main thread. `DeviceZone`'s `setenv` runs there too, so it never races Foundation's `getenv`.

### The contract

`Android/bridge/Contract` holds a golden file for each shape a screen can take, `session-screen.json` mid-session and `session-screen-complete.json` once every set is logged (no `prompt` key at all), and `load-views.json`, one load of each kind and one in pounds, so every name a kind or a unit crosses as is pinned, not only the ones the screens happen to hold. Three tests hold both sides to them:

- Swift's `ContractTests` (`android-bridge-test`) encode their fixtures with `BridgeJSON.pretty` and compare the bytes with the files, then decode the files back to the fixtures. The load fixture must hold every `LoadView.Kind` and every `WeightUnit`.
- Kotlin's `ContractTest` (`:lift:shared`'s JVM tests, so `android-build`) reads the same files as test resources, decodes them into the same fixtures, encodes the fixtures back to the same JSON, and fails a file with a key it doesn't know or a load whose amount doesn't match its kind. Its load fixture must hold every `LoadKind` and `WeightUnit` too, so a kind one side has and the other doesn't fails. A field Kotlin adds that may be missing (with a default, or nullable) isn't caught: the files decode without it.
- Whole numbers: Swift writes a whole `Double` without a point (`12`), and Kotlin writes it with one (`12.0`). Both decode either, so the encode-back check compares numbers by value, not text. A fixture in Kotlin writes a whole amount as `12.0`; the file keeps Swift's `12`.
- `BridgeContractDeviceTest` (`:lift:app`, `android-connected`) runs a whole session through `RealSessionBridge` in the app's own process, so every screen Swift on Android writes must decode.

To change a screen's shape, change the Swift types and the fixtures in `ContractTests.swift`, then run `UPDATE_CONTRACT=1 Scripts/build.sh android-bridge-test`: with it set, the file tests write the files instead of comparing them, and nothing else writes them. Read the diff, change `SessionScreen.kt` and `ContractTest`'s fixtures to match, and run `android-build`. A new screen gets its own types, golden file and fixture on each side the same way, and M2's screens follow this one.

## Running the package tests

`Scripts/build.sh android-test [Package…]` runs SystemCore, SystemRecords, ExerciseLibrary, LiftEngine and NutritionEngine (or the ones named) on this checkout's emulator, `Stadig_Android_<checkout>`, which it creates and boots headless the first time and leaves running (`adb -s <serial> emu kill` stops it; `Scripts/android.sh android_serial phone` prints the serial). `Scripts/build.sh android-connected [:module…]` runs the device tests (`:swift` and `:lift:app` by default) on that same emulator, through Gradle's `connectedDebugAndroidTest` with `ANDROID_SERIAL` set to it. Each suite runs twice, with `TZ=UTC` and `TZ=America/Los_Angeles`, and the run fails unless the number of tests equals what `swift test list` gives on the host (the Mac here, Linux in CI). `ANDROID_TEST_ABI` picks the ABI (arm64-v8a by default; CI on Linux uses x86_64). `ANDROID_AVD_LEVEL=min` boots the phone at API 31 (`AVD_IMAGE_MIN`) as `Stadig_AndroidMin_<checkout>` instead, to show nothing needs a newer level (no desugaring: R13); after the boot the script prints `== <name>: API <n>`. CI runs both levels, in two `emulator-tests` legs, each with the packages' tests and `android-connected`; the minimum image's x86_64 twin is installed there, and locally the image is the owner's to install.

The tests run against the shared Swift runtime, not a static one: the Swift SDK for Android ships the Testing library only for the shared stdlib. The script pushes the runner, the tests' library, each `*.bundle` of resources and every `.so` they need (found by reading NEEDED entries, recursively) to `/data/local/tmp/stadig-<checkout>/<Package>/` and runs them with `LD_LIBRARY_PATH=.`.

The time zone comes from `TZ` on the adb shell command line, because a Play image has no `adb root` to change the phone's own. Both Bionic's `date` and swift-foundation (`TimeZone.current`, `Calendar.current`, `DateFormatter`) follow it; the script checks `date`, and runs `Scripts/android-probe` (Foundation's zone and the hour of a fixed instant) before every pass, on every run. Once per run, before the packages, two more probe passes use the phone's own zone (`persist.sys.timezone`): one with `TZ` set from it, as the apps do (`DeviceZone`), which must agree with the device's `date`, and one with `TZ` unset, as an app would be without `DeviceZone`. The unset pass differs on Swift 6.4 (the Portability notes) and only reports; Swift 6.5 is expected to read the phone's zone itself (unverified: nothing has run on it), and from 6.5 a difference fails the run. `ANDROID_EMULATOR_TIMEZONE` sets the zone a new emulator boots in (CI uses `America/New_York`, whose winter abbreviation EST is the one phase 0 saw misread); a running emulator keeps its own.

## The phone app

`Android/lift/app` is Stadig Lift on a phone and `Android/lift/shared` what it and the Wear app share: the ViewModel, the bridge, the screen's types, a load's words (`LoadText.kt`) and the strings both screens say. For now it is one screen: LiftCore's sample session, a set at a time, rated Easy, Just right or Missed. `SampleSessionViewModel` runs every call into the Swift session on `SwiftThread`, the process's one Swift thread (the session isn't safe to share between threads) and ignores a rating that arrives while another is in flight; the session lives in a confined arena that the ViewModel closes on that same thread when it goes. Whether the session is complete is Swift's answer (`isComplete`), not worked out in Kotlin. A load with a number is the big figure, split as iOS's scoreboard splits `Format.load` ("12" over "kg each"); a set whose weight is still to be found reads "Pick a weight" under the reps, bodyweight work "Bodyweight", and an exercise that takes no load (the cardio and mobility) shows its reps alone. `ANDROID_SERIAL=<serial> Scripts/build.sh android-gradle :lift:app:connectedDebugAndroidTest` runs the screen tests, and `android-gradle :lift:app:assembleRelease` builds the shrunk release APK, unsigned. It packs only the ABIs the Swift is built for (`ANDROID_ABIS`, written out in its `abiFilters` for Lint, and checked against `ANDROID_ABIS` both ways whenever Gradle configures the build): Compose's graphics-path library also comes for x86, and without the filter an x86 device would be offered an app with no Swift in it. The launcher icon is `docs/images/lift-icon.png` on a flat background, with a one-colour layer for themed icons.

Two more build types, `driveCheckA` and `driveCheckB` (`src/drivecheck`), are a debug-signed screen for checking that two apps under one Google Cloud project share Drive's app data folder, which the sync design rests on. Only they have `play-services-auth` and the `INTERNET` permission; the release and debug builds have neither. The steps are in `agent-docs/verification.md`, waiting on the owner's Google account.

## The Wear app

`Android/lift/wear` is Stadig Lift on a watch, with the phone app's application id so both are one app on Play. It shows the same sample session through the same `SampleSessionViewModel` and `RealSessionBridge`: the eyebrow, the exercise, the load as a numeral and the word beside it as the Watch app's set face shows them ("70 kg", "BW bodyweight", "– pick a weight"; the reps alone for an exercise that takes no load, said as shown), then Easy, Just right and Missed in the Watch app's order (Just right in the middle, in the accent), and a ruler. The screen is Compose for Wear OS (`androidx.wear.compose` 1.7.2, the newest stable; it isn't in the Compose BOM) in a `TransformingLazyColumn` under `ScreenScaffold`, so the crown scrolls it. Colours are `Ink` through a Wear Material 3 colour scheme (`WearTheme`), with no dynamic colour, and always dark on true black, as the Watch app paints (`:design`'s `LocalInkDark`; the phone follows the system). Its ratings carry the Watch app's identifiers, `rating.green`, `rating.orange` and `rating.red`. A release packs arm64-v8a and armeabi-v7a only: about 27 MB to download on either, of which the Swift is 26 MB (72 and 69 MB installed). `Scripts/android.sh android_serial wear` boots this checkout's Wear emulator, and `ANDROID_SERIAL=<serial> Scripts/build.sh android-gradle :lift:wear:connectedDebugAndroidTest` runs its test.

## Portability notes

What didn't compile or didn't work on Android in the shared packages, and what replaced it or will. One line each.

- `LiftEngine/WatchContext.swift`: `NSData.compressed` and `decompressed` (zlib) don't exist in Foundation on Android. They stay on Apple platforms under `#if canImport(Darwin)`; elsewhere `LinkZlib.swift` does the same raw deflate (what Apple's `.zlib` writes and reads, so either side unpacks the other's messages) through the platform's own zlib, a `CZlib` system-library target the NDK provides like libc and only Android and Linux link. Passing the data on uncompressed broke the test that a session message stays under 16 000 bytes (28 433 without compression).
- `ExerciseLibrary`'s `library.json`, read through `Bundle.module` (resolved): the accessor looks for `ExerciseLibrary_ExerciseLibrary.bundle` beside the app or the library, and an Android app loads its libraries from inside the APK and has no such folder, so the first `ExerciseCatalog()` stopped the process (`Fatal error: unable to find bundle named ExerciseLibrary_ExerciseLibrary`). The catalog is now Swift source in the package, `LibraryJSON.swift`, which `Scripts/build_library.py` writes: the JSON inside a `#"""` raw string, decoded once by `ExerciseLibrary.bundled`, with no resource bundle left. (SwiftPM's `.embedInCode` would give an array of 340 000 bytes, which took over three minutes to compile before it was stopped; the raw string compiles at once.) A raw string reads a backslash before a `#` as an escape, so the script refuses a catalog with one in it, and one with `"""#`, rather than write a file that would not compile or would compile into other text. `ExerciseSearch` reads `ExerciseLibrary.byID` and needs nothing more.
- The time zone: `TimeZone.current` (and so `Calendar.current` and every `.current` default in the packages, such as `Day`'s, `StatsBoard`'s and `LiveSession.record`'s) follows `TZ` on Android, and an app's process has none. With `TZ` unset, Foundation on the emulator read a fixed EST in June where the phone said EDT: it doesn't follow the phone's zone, and loses daylight saving. Nothing compiled differently, so no package changed. Each app's `Application.onCreate` calls `DeviceZone.start`, which sets `TZ` from `ZoneId.systemDefault()` before any Swift loads and listens for `ACTION_TIMEZONE_CHANGED` (the zone comes from the broadcast's extra, because the JVM's own default can still be the old one when it arrives); `onResume` calls `DeviceZone.check`, for a change the process slept through. Every later change runs on `SwiftThread`: `setenv`, then LiftCore's `systemZoneChanged()`, which calls `NSTimeZone.resetSystemTimeZone()` so Foundation drops its cached zone and calendar. So `setenv` never races Foundation's `getenv`. `DeviceZone.zone` is Swift's answer, for ViewModels that recompute "today". `SystemZoneTests` (on the Mac) and `DeviceZoneTest` (on the emulator) check it. Swift holds no other zone state: no package makes a `DateFormatter` or `ISO8601DateFormatter` (checked with grep over SystemCore, ExerciseLibrary, LiftEngine and NutritionEngine), so the reset clears every cache they read.

## Known gaps

- **Wear OS 3 watches can't install it.** `minSdk` is 31 (Android 12): the Swift is built for API 31, the floor swift-java's generated code is reported to need, and Wear OS 3 is API 30. Wear OS 4 (API 33) and later can, which is every Pixel Watch (the first one's last update left it on Wear OS 5.1) and Samsung's from the Galaxy Watch4 on (Wear OS 5 since late 2024). Fossil's Gen 6 and Skagen's Falster Gen 6 stayed on Wear OS 3.5; Michael Kors's Gen 6 and Mobvoi's TicWatches before the Pro 5 are unconfirmed. The foundation report names its sources (news reports, checked 2026-12-11).
- **Siri and Shortcuts have no counterpart.** Android's route for voice into apps is limited and in flux, and Gemini Nano won't run in the background, so "log this description" from a voice assistant can't carry over. The widgets, launcher shortcuts and Quick Settings tiles will cover the quick ways in.
