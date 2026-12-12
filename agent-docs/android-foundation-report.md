# Stadig on Android: the foundation report

December 11, 2026, for the owner. Phase 0 of the Android design (`docs/superpowers/specs/2026-12-11-android-design.md`, "The order") asks one question: can the Swift packages the Apple apps use run on Android, under Compose screens, through a swift-java bridge? This is the answer, check by check, with the evidence. Everything is on the branch `claude/android-foundation` (from `main` at `7170b220`); the calls made along the way, numbered R1 to R32, are in [decisions.md](decisions.md), and how it all works is in [docs/android.md](../docs/android.md).

## Recommendation: go

Go on approach 1, shared Swift engines with Kotlin screens, and start phase 1 (Stadig Lift for Android phones).

1. **The engines' tests pass on Android, all of them.** SystemCore, ExerciseLibrary, LiftEngine and NutritionEngine run their 1,011 tests on an Android emulator under two time zones, and every run counts exactly as many tests as the host lists: on this Mac with an arm64 emulator, and in CI on Linux with an x86_64 one. Foundation differed from Apple's in three places. Compression is fixed for good, in LiftEngine, with tests of its own; resources inside an APK have a stopgap in the bridge and need a lasting fix in ExerciseLibrary and FoodDatabase; and in an app, where nothing sets `TZ`, Foundation doesn't follow the phone's time zone and loses daylight saving, which phase 1 fixes first (all below).
2. **The bridge carries a session.** A real `LiveSession` crossed into Kotlin with nothing simplified: a class handle, a struct with an Optional, an enum with payloads thrown as typed throws (Kotlin catches a checked `LiftCoreError`), and strings. The phone and Wear screens run a whole 27-set session through it, a call per tap.
3. **The size is well inside the line.** The Swift adds about 26 MB to what one phone downloads, against the starting no-go line of about 50 MB. Every ABI is within a megabyte of that, and the whole phone download is 27 to 28 MB.
4. **It runs on Wear OS, so far on an emulator.** The Wear build of the same screen used 41 MB of memory after 20 sets and started in 163 ms on an arm64 Wear emulator. A real watch is still to be checked, and that gates the Wear phases (2 and 4), not phase 1.
5. **It costs nothing to keep checked.** CI builds the four packages for every ABI and the bridge and both apps' debug builds for arm64-v8a, runs the bridge's and the Gradle tests, Lint and the allowed-groups check on free Linux runners in 11 to 18 minutes with warm caches, and the emulator tests in 9 to 11.

**The time zone finding doesn't change the call.** Foundation on Android gets the zone right whenever `TZ` names it (both zones, every run), so what's missing is only Android handing its zone over, and that is the Kotlin side's to do: set `TZ` from the phone's zone before Swift loads, or pass the zone in, as the bridge already does. No package's logic changes, approach 1 doesn't depend on it, and phase 0's screens are unaffected, since the bridge takes the zone from Kotlin. It has to be done before any screen shows a day, so it is phase 1's first item.

What's left before you can lean on it fully: the real-watch check and the Drive check (both yours, below); the time zone fix; the lasting fix for resources in ExerciseLibrary and FoodDatabase before any screen reaches search or the catalogs; and the size check again once Stadig Macro's larger packages come along. Phase 1's list, in order, is below.

## The phase 0 checks

### The toolchain in `Scripts/build.sh` and CI: done

- **Result.** `Scripts/build.sh android-doctor` says "Android toolchain ready" on this Mac: the swift.org Swift 6.4.3 toolchain (used by its path; the default `swift` stays Xcode's 6.4.2), the Swift SDK for Android (`swift-6.4.3-RELEASE_android`, checksum pinned), NDK r30 (30.0.16248370), Android Studio's JDK 25 and SDK, platform 37.0, and the phone and Wear emulator images. Nine `android-*` commands in `Scripts/build.sh` (`android-gradle` runs any Gradle task with the same SDK and JDK), and every pin in `Scripts/android-versions.env`. CI runs the same scripts on Linux (below).
- **Evidence.** Commits `b0be467b`, `badbfbe3`, `74429ef6`, `d43702fc`, `b0125c3b` (the doctor and setup), `802ea4aa` to `90c11521` (CI); `Scripts/android.sh`, `Scripts/android-versions.env`, `.github/workflows/android.yml`, `.github/actions/android-toolchain/action.yml`; `docs/building.md#android`.

### SystemCore and LiftEngine compile for Android, with their tests passing on an emulator: done

- **Result.** SystemCore, ExerciseLibrary, LiftEngine and NutritionEngine (two more than the check asked for) build for all three ABIs with warnings as errors, and their tests pass on Android under `TZ=UTC` and `TZ=America/Los_Angeles`, with every count equal to the host's (the counts, below).
- **Evidence.** Commits `1b1ff0ee` (building for Android), `a5ee194f` (the emulator runs and the zlib fix), `71161d46` (Foundation's zone checked on every run, and `LinkDataTests`). CI: [run 48853042519](https://github.com/swsvindland/Stadig/actions/runs/48853042519), job `emulator-tests`.

### The bridge, with one real call from a Compose screen: done

- **Result.** `Android/bridge`'s `LiftCore` wraps a real LiftEngine `LiveSession`, and the phone screen (`SampleSessionScreen`) and the Wear screen (`WearSetScreen`) take it a set at a time: each rating is one call into Swift, which returns the next set. Every Swift shape the session needed mapped without simplifying (the bridge, below). Tests: the bridge's 5 Swift tests on the host, 3 instrumented tests on the emulator (a whole session, a checked `LiftCoreError` in Kotlin, an `OptionalDouble` load), 7 ViewModel tests on the JVM, 2 phone screen tests and 1 Wear screen test on emulators. A release build (R8) of the phone app took two ratings on the emulator with nothing in logcat from the runtime (before its Swift libraries were stripped), and the stripped Wear release ran a whole session.
- **Evidence.** Commits `e050963a` (the bridge), `8ba5c3b7` and `6235ec62` (the phone app, and stripping its Swift libraries), `ccc22d46`, `96c0275b`, `546b1d64` (the Wear app). Screenshots in the git-ignored `.superpowers/sdd/2026-12-11-android-foundation/t6-shots/` and `t7-shots/`; `agent-docs/verification.md` has what was looked at.

### The app's size measured: done

- **Result.** About 26 MB of Swift in one phone's download, on every ABI; 27 to 28 MB for the whole app. The same on Wear. Against the line, below.
- **Evidence.** `Scripts/build.sh android-size` (this report's commit), bundletool 1.18.3.

### The Swift runtime on a real Wear OS watch: pending with you

- **Result so far.** Only an emulator has run it: Android 17's arm64 Wear image with a round 454 × 454 profile, on this Mac. The numbers below come from there, not from a watch. armeabi-v7a, which a watch with 32-bit userspace would run, was built and never run anywhere.
- **What's needed.** The steps are in [verification.md](verification.md), under "Not verified yet", "On hardware": "Stadig Lift's Wear app on a real watch". It passes if the session runs to its end and memory and start time are within twice the emulator's (82,590 KB, 326 ms).
- **Evidence.** Commits `ccc22d46`, `96c0275b`, `546b1d64`; the measurements in the Wear section below.

### The shared Drive folder across two clients: pending with you

- **Result so far.** Two debug-only build types (`driveCheckA` and `driveCheckB`, different package ids) carry a screen that writes and lists a marker in Drive's app data folder. On the emulator, without an account, the screen opened Google's sign-in flow and showed Google's own refusal after Back, with no crash. Nothing has reached Drive: that needs your Google account and a Cloud project, and so the REST calls are untested against the real API. `play-services-auth` is in those two build types' classpaths only (0 lines in the release and debug runtime classpaths).
- **What's needed.** The steps are in [verification.md](verification.md), "On hardware": "the shared Drive folder". It passes if each build lists both markers. If not, the sync design (phase 5) needs another route before it's built; phase 1 doesn't depend on it.
- **Evidence.** Commit `97003da6`; screenshots in `.superpowers/sdd/2026-12-11-android-foundation/t8-shots/`.

### `design/` with `Ink`, the numerals, the ruler and the card: done

- **Result.** `Android/design` has every colour of iOS's `Ink` (light, dark and the stronger set when high-contrast text is on), the numeral sizes with iOS's scaling rule, the eyebrow, the ruler and the card. Its tests: the word greys at 4.5:1 or better on the ground and the card in light, dark and increased contrast (3), the numeral size rule (6), the ruler's ticks and fraction (5), and the Wear app's always-dark rule (3). Both screens are built from it. The phone screen was checked in light, dark, at font scale 2.0 and in a wide window, and the Wear screen, always dark, on a round watch profile.
- **Evidence.** Commits `65f09cc3`, `2feebc55`, `546b1d64`; `docs/android.md`.

## Sizes, against the line

Play delivers one ABI to a device, so the number that matters is per ABI. `Scripts/build.sh android-size` builds the release app bundles (`bundleRelease`), has bundletool 1.18.3 make the APKs Play would make from them, signed with the debug key, and asks it for each ABI's download size. The Swift's share is that ABI's set of the libraries `:swift` builds (the bridge, swift-java's runtime, the Swift runtime, Foundation, ICU and libc++), taken from the bundle as they ship, stripped, and zipped at `-9`. "Installed" is the same set unpacked, as it sits on the device. MB is 1,000,000 bytes.

```
app    ABI           download (min)  download (max)  Swift .so (zip -9)  Swift installed
phone  x86_64               27.7 MB         27.7 MB             26.8 MB          73.5 MB
phone  arm64-v8a            27.0 MB         27.0 MB             26.2 MB          72.2 MB
phone  armeabi-v7a          27.2 MB         27.2 MB             26.3 MB          68.6 MB
Wear   arm64-v8a            27.2 MB         27.2 MB             26.2 MB          72.2 MB
Wear   armeabi-v7a          27.3 MB         27.3 MB             26.3 MB          68.6 MB
```

- **Against the starting no-go line** (more than about 50 MB added to a phone app's download): the Swift adds about 26 MB, roughly half the line, on every ABI. Phone and Wear are alike because the Swift is the same and everything else in either app is about a megabyte or less (1.0 MB in the arm64 Wear download). Not a no-go.
- **What a person sees.** The Play listing would show about 27 MB. On the phone the app takes about 74 MB (on arm64, its ABI split is 72.4 MB and the rest of the app 1.5 MB), because Android keeps native libraries uncompressed inside the APK so it can map them straight from it.
- **What's in it** (arm64, each set zipped at `-9` the same way): `lib_FoundationICU.so`, nearly all of it ICU's data, is 15.6 MB of the download and 40.0 MB installed; with `libFoundation.so` and `libFoundationInternationalization.so` it's 18.1 MB and 47.9 MB. The bridge with the engines in it (`libLiftCore.so`) is 1.5 MB and 4.2 MB, and swift-java's runtime (`libSwiftJava.so`) adds 0.6 MB of download. So all but 1.5 MB of the 26 is a fixed cost (the Swift runtime, Foundation, ICU and swift-java's runtime) that an app pays once, whatever it does. Stadig Macro, with more packages, should land near the same figure plus a few megabytes of its own code (an estimate; it gets measured when it's built).
- **Found by measuring.** The first run showed an x86 split for the phone holding only Compose's 9 KB `libandroidx.graphics.path.so`, so 32-bit x86 devices would have been offered an app with no Swift in it, which couldn't start (inferred from the splits bundletool made from the bundle, as Play would; not seen on Play). The phone app now packs only the ABIs the Swift is built for (`abiFilters`, written out so Lint can see x86_64 for ChromeOS, and checked against `ANDROID_ABIS` both ways whenever Gradle configures the build), as the Wear app already did, and `android-size` fails if a split has no Swift in it.
- **The earlier numbers, for comparison.** The universal phone APK, with all three ABIs, is 216 MB, and the Wear one, with two, 143 MB; nobody downloads those from Play.

If it ever has to shrink (it doesn't today), three ways, each with what it would save. All are estimates; none was built.

- **Leave armeabi-v7a out.** Saves nothing on any 64-bit phone, since Play already sends each device only its own ABI. It shrinks the bundle and cuts a third of the release Swift build, and drops 32-bit phones, which are few and old. Not on Wear until the real watch says which ABI it runs: many watches have 32-bit userspace.
- **Trim ICU's data** to the locales and data the apps use. ICU is 15.6 MB of the download and 40 MB installed (measured); a build with English and the time zones might keep a fifth of it, saving something like 12 MB of download and 30 MB installed (an estimate). It means building swift-foundation's ICU ourselves instead of using the SDK's, and every locale a person might format in would have to be in the list. Localization is a non-goal for now, but the screens already follow the phone's locale.
- **Import FoundationEssentials only**, which drops `libFoundation.so`, Foundation's internationalization layer and ICU: at most 18.1 MB of the download and 47.9 MB installed (measured, as the most it could save). It's the biggest saving and the biggest change. FoundationEssentials looks up ICU's time zone, calendar and locale classes at run time (its `_timeZoneICUClass()` returns an optional), so without ICU named zones such as America/Los_Angeles, which the engines' day boundaries and DST handling need, wouldn't be there; that's read from the library's symbols, not tried. The four packages also call `.formatted(…)` 46 times. Not worth it at today's size.

## The test counts

Each package's tests ran on Android twice, under `TZ=UTC` and `TZ=America/Los_Angeles`, and `android-test` fails unless each run's count equals what the host's `swift test list` gives. Before each pass, `Scripts/android-probe` checks that Foundation (not only Bionic's `date`) took the zone: `zone=GMT hour=10` under UTC and `zone=America/Los_Angeles hour=3` under Los Angeles, for 2026-06-09 10:13 UTC.

| Package | The Mac | Android arm64 emulator, this Mac (UTC, LA) | Linux host in CI | Android x86_64 emulator in CI (UTC, LA) |
|---|---|---|---|---|
| SystemCore | 171 | 171, 171 | 171 | 171, 171 |
| ExerciseLibrary | 39 | 39, 39 | 39 | 39, 39 |
| LiftEngine | 310 | 310, 310 | 310 | 310, 310 |
| NutritionEngine | 491 | 491, 491 | 491 | 491, 491 |

LiftEngine was 305 before this phase; the 5 are `LinkDataTests`, added for the compression fix. All pass everywhere. The CI column is [run 48853042519](https://github.com/swsvindland/Stadig/actions/runs/48853042519)'s `emulator-tests` job. The tests ran in the emulator shell's default locale; no other locale was tried.

## Where Foundation differs on Android

- **Compression.** `NSData.compressed` and `decompressed` don't exist in Foundation on Android, and LiftEngine's Watch link uses them for messages over 1,024 bytes. Sending them uncompressed failed the test that a session's message stays under 16,000 bytes (28,433 without compression). Fix: on Apple platforms nothing changed; elsewhere `LinkZlib.swift` does the same raw deflate through the platform's zlib (`CZlib`, a system-library target the NDK provides, linked on Android and Linux only). Apple's `.zlib` output is raw deflate, so either side reads the other's; `LinkDataTests` proves it with a fixture written once by Apple's `NSData.compressed(.zlib)`, plus round trip, truncation, garbage and empty input. Commits `a5ee194f`, `71161d46`. Stadig Lift still builds for the iPhone, the Watch, the Mac and Vision Pro with no warnings after LiftEngine's manifest gained the zlib target.
- **Resources inside an APK (`Bundle.module`).** ExerciseLibrary reads `library.json` through `Bundle.module`, which looks for `ExerciseLibrary_ExerciseLibrary.bundle` beside the app or the library. An Android app loads its libraries from inside the APK, where there's no such folder, so the first `ExerciseCatalog()` stopped the process (`Fatal error: unable to find bundle named ExerciseLibrary_ExerciseLibrary`). The stopgap (R14): the bridge's `EmbedExerciseLibrary` build plugin builds `library.json` into LiftCore as a string, and the bridge decodes its catalog from that; a test checks it equals `ExerciseLibrary.bundled`. **The lasting fix it needs:** ExerciseLibrary has to load its catalog in a way that works on Android (for instance, a catalog the app hands the bytes to, or one built into the package's own code), and everything that reaches `ExerciseLibrary.byID` must use it: `ExerciseSearch` does, so search would crash on Android today. FoodDatabase has the same problem with `usda.db` (`API.swift` opens it through `Bundle.module`) and its other databases, which on Android must be files on disk that SQLite opens by path: it needs to be handed their paths. Both before phase 1 reaches search, and phase 3 reaches the catalogs.
- **Time zones: Foundation doesn't follow the phone's zone.** With `TZ` set, swift-foundation follows it (`Scripts/android-probe` checks the zone and the hour on every run), and every date test passes under both zones. With `TZ` unset, the probe in task 3 read `TimeZone.current` on the emulator as a fixed "EST" (UTC−5) for an instant in June, while Bionic's `date` in the same shell said EDT: Foundation didn't take the phone's own zone, and lost daylight saving with it. Why it read EST wasn't looked into. An Android app's process never has `TZ` set; only the test harness sets it, which is why no test saw this. The packages default to `.current` in many places: `SystemCore`'s `Day` (`Day(_:dayStartsAt:timeZone:)`, `at(hour:…)`), `StatsBoard`, `LiveSession.record(… timeZone: = .current)`, `WeekReview`, and `Records`, which stores `TimeZone.current.identifier`. Called from an app as they are, they'd put days in the wrong zone and an hour out across DST. Nothing this phase ships is affected: the bridge takes the zone from Kotlin (`ZoneId.systemDefault()`) and passes it in, and the session's path (`SampleSession`, `ProgramGenerator`, `SessionPlanner`, `LiveSession.log`) asks Foundation for no zone of its own. The fix is phase 1's first item (below).
- **Not a Foundation difference, but close:** the Swift SDK for Android ships the Testing library only for the shared Swift runtime, so the tests run against the shared runtime (the script pushes every `.so` they need), and the SDK builds them as a `…-test-runner` with a `.so`, not an `.xctest`.

## The bridge

What jextract (swift-java 0.7.0, JNI mode) made of `LiftCore`, unchanged by hand:

- **The class handle.** `SampleSession` became a Java class holding the Swift object: `static SampleSession init(long startMillis, String timeZoneID, SwiftArena) throws LiftCoreError`, then `getTitle()`, `isComplete()`, `getSetsDone()`, `getSetsTotal()`, `current(SwiftArena)` and `log(String rating, long nowMillis, SwiftArena)`.
- **A struct with an Optional.** `SetPrompt` became a Java class with a getter per field (and a setter for each `var`): `getExerciseName()`, `getSetNumber()`, `getSetCount()`, `getTargetReps()`, `OptionalDouble getLoadKg()`, `isWarmup()`. A returned `SetPrompt?` is `Optional<SetPrompt>`.
- **An enum with payloads, as typed throws.** `LiftCoreError` became `LiftCoreError extends SwiftError`, a checked exception, with a discriminator (`UNKNOWNRATING`, `UNKNOWNTIMEZONE`) and a sealed `Case` of records holding each payload. Kotlin catches it as `LiftCoreError`; the device test checks the discriminator and that the payload is `"purple"`.
- **Strings** cross both ways as `String`.
- **Nothing failed to map.** The plan allowed simplifying a member that didn't; none needed it.

What it costs:

- **Every getter is a JNI call** into Swift's memory, so reading a six-field `SetPrompt` is six calls. Not measured; at a set per tap it's unlikely to matter, but a screen of a hundred rows would be hundreds of calls.
- **Every object Swift returns needs a `SwiftArena`**, and someone has to close it. The phone and Wear apps keep the session in a confined arena closed when the ViewModel goes, and read each prompt in a short-lived arena of its own, copied into Kotlin before it closes.
- **A JVM unit test can't make a `SetPrompt`** without the native library, which the JVM tests don't have. So the ViewModel speaks a Kotlin mirror, `Prompt`, with the same six fields, and `RealSessionBridge` copies field by field (R15).
- **swiftkit-core**, the Java the generated code calls, isn't on Maven Central yet, so it's compiled from the pinned swift-java's source (R12).
- **Builds.** jextract and its host tools (swift-syntax among them) compile in release the first time: the first release build took 17 minutes, later ones seconds.

**Generated types or JSON, for phase 1: both, by role.** Keep generated classes for the handles (the session now, the record store next) and the calls on them: that's where jextract earned its place, with a lifetime the arena manages and typed throws Kotlin has to catch. For the data a screen shows (today's plan, a session's state, a history list), return JSON from those calls and decode it into Kotlin data classes. The reasons come from what this phase found: Kotlin needed its own data class anyway (R15), so a generated struct only adds a mapping step; one string per call replaces a JNI call per field and an arena per value; the Swift side already has `Codable` for every record; and the spec's contract test on each side keeps the JSON in step, as it would the generated types. What it gives up: a renamed field is caught by the contract test rather than the compiler. Neither JSON's cost nor the JNI calls' was measured.

## Wear

Measured on an emulator, not a watch: Android 17's arm64 Wear image, round 454 × 454 profile (`wearos_large_round`), on this Mac. The release build (R8, stripped, signed with the debug key for the check only), after 20 sets logged by tapping Just right:

- **Memory:** 41,295 KB total PSS; native heap 9,709 KB, Java heap 3,968 KB, code 16,168 KB.
- **Cold start:** 172, 163 and 161 ms (median 163) to the first frame (`am start -W`). That excludes building the Swift session, which happens after the first frame, so the time until the first set shows is longer and wasn't measured; the real-watch steps ask for it.
- **Size:** 27.2 MB to download on an arm64 watch, 27.3 MB on armeabi-v7a (the table above). The release bundle has only those two ABIs.

**minSdk 31 leaves Wear OS 3 out.** The Swift is built for API 31 (Android 12), the floor swift-java's generated code is reported to need, and Wear OS 3 is API 30, so a watch still on Wear OS 3 can't install the Wear app. Which watches that leaves out, from news reports checked on 2026-12-11 (sources in the notes after this list):

- **Every Pixel Watch can.** The first Pixel Watch got its October 2025 update, its last guaranteed one, on Wear OS 5.1 [1]; the later ones are newer.
- **Samsung's from the Galaxy Watch4 on can.** One UI 6 Watch, which is Wear OS 5, went to the Galaxy Watch4 and Watch4 Classic, Watch5 and Watch5 Pro, Watch6 and Watch6 Classic and the Watch FE from November 2024 [2], reaching the Watch4 worldwide in December [3]. Later Galaxy Watches weren't checked.
- **Fossil's Gen 6 can't.** It got Wear OS 3.5 from November 2023 [4], and a further Wear OS 3.5 update with the April 2024 security patch in late 2024 [5]; no Wear OS 4 was announced, and Fossil left the smartwatch business in January 2024 [6]. Skagen's Falster Gen 6 got the same Wear OS 3.5 update [4]. Michael Kors's Gen 6 watches: unconfirmed.
- **Mobvoi's TicWatch Pro 5 and Pro 5 Enduro can:** they got Wear OS 4 from September 2024 [7]. Older TicWatches, such as the Pro 3 series: unconfirmed. That report said there was no word on whether they'd get Wear OS 4 [7], and nothing later was checked.

Sources (page title, site): [1] "Original Pixel Watch gets October 2025 update, no Wear OS 6", 9to5Google. [2] "Samsung's One UI 6 Watch (Wear OS 5) starts rolling out to Galaxy Watch users", Android Central. [3] "Galaxy Watch 4 gets Wear OS 5 update in more regions – how many more will it get?", 9to5Google. [4] "Fossil's Wear OS 3.5 update is rolling out, but with some issues", 9to5Google. [5] "Fossil rolls out a Wear OS update for Gen 6 watches after bowing out", Android Central. [6] "Fossil is done making smartwatches but will keep releasing updates for a few years", Engadget. [7] "TicWatch Pro 5 gets Wear OS 4 upgrade ahead of Wear OS 5 rollout on Pixel & Galaxy", 9to5Google.

## CI

The `Android` workflow runs on `ubuntu-24.04`, free for a public repository:

- **`build`**, on a push that touches Android, the packages or the scripts, by hand, and on Mondays: the doctor, the four packages for every ABI with warnings as errors, the bridge's host tests, `android-build` (allowed groups, debug build, JVM tests, Lint with warnings as errors) and `android-lint`. 25 min 57 s with cold caches ([run 48840689217](https://github.com/swsvindland/Stadig/actions/runs/48840689217)), then 11 min 25 s, 17 min 30 s and 15 min 15 s warm ([48845544595](https://github.com/swsvindland/Stadig/actions/runs/48845544595), [48849670366](https://github.com/swsvindland/Stadig/actions/runs/48849670366), [48853042519](https://github.com/swsvindland/Stadig/actions/runs/48853042519)).
- **`emulator-tests`**, on Mondays, by hand, and on a push that changes its setup: the four packages' tests on an x86_64 emulator on KVM, both zones, counts checked. 8 min 43 s and 11 min 3 s in the two green runs.
- **Not in CI:** release builds and `android-size` (the first release build takes 17 minutes), and the instrumented tests.

Problems found and fixed on the way to green: on Linux SwiftPM keeps SDKs in `~/.config/swiftpm/swift-sdks`, not where the Mac does; the job that decides whether to run the emulator read GitHub's 404 page as a file list; avdmanager and the emulator disagreed on the AVD folder (now named outright); the emulator's init was killed for memory and the emulator rebooted 34 times, until the AVD got 4 GB; and `yes` printed SIGPIPE noise while accepting licences. On the commit that first added this report, `CI` went green ([run 48860150183](https://github.com/swsvindland/Stadig/actions/runs/48860150183)), and so did `Android` ([run 48860150280](https://github.com/swsvindland/Stadig/actions/runs/48860150280)) after one rerun: its first build failed on Maven Central's 429 (Too Many Requests), not on the change. After the final review's fixes (`d8f27045`), both went green on the first try: `CI` [run 48872662408](https://github.com/swsvindland/Stadig/actions/runs/48872662408) and `Android` [run 48872662296](https://github.com/swsvindland/Stadig/actions/runs/48872662296), its emulator job included (11 minutes).

## For you

The items that need your word:

1. **The size result.** About 26 MB of Swift per phone download, 27 to 28 MB for the app, against the 50 MB line; about 74 MB on the phone once installed. Accept it as the go it reads as, or set a different line.
2. **zlib counted as a platform library.** LiftEngine links the platform's zlib on Android and Linux for the Watch link's compression, read as no different from libc, and CLAUDE.md and CONTRIBUTING.md already say so. Merging the pull request counts as your sign-off. If you'd rather not, say so before merging: a pure-Swift deflate replaces it.
3. **swiftkit-core built from source**, from the pinned swift-java checkout, because it isn't on Maven Central yet. It moves to a Maven coordinate when swift-java publishes one.
4. **Compose BOM held at 2026.09.00** until Android platform 37.1 is installed (newer BOMs need it). Installing 37.1 is your call; then it's a one-line bump.
5. **The phone's extra "Bodyweight" line.** On a set with no load, Android shows "Bodyweight" under the reps; iOS shows the reps alone. A product call for phase 1, when Lift's real session screen is ported: match iOS, or add the line to both.
6. **The "Android CLI" that sdkmanager downloaded by itself.** The first `sdkmanager --list_installed` on this Mac printed that sdkmanager is deprecated and downloaded Google's "Android CLI" into `cmdline-tools/latest/bin`, unasked. Nothing here uses it; keep or delete it as you like.
7. **The two hand checks**, both in [verification.md](verification.md) under "On hardware": Stadig Lift's Wear app on a real watch (gates the Wear phases), and the shared Drive folder (gates sync).

## Phase 1, in order

What this phase leaves for the next, first item first. Each is small; the first must land before any screen shows a day.

M1a did items 1 to 11 below: see its entry in [decisions.md](decisions.md) for the calls and [verification.md](verification.md) for what was run.

1. **Time zones.** Set `TZ` from `ZoneId.systemDefault()` with `android.system.Os.setenv` before Swift loads, and again on `ACTION_TIMEZONE_CHANGED`; or take `.current` out of every bridged path. Add a probe pass with `TZ` unset that compares Foundation's zone with `getprop persist.sys.timezone`, so the fix is checked as the `TZ` passes are.
2. **Resources.** ExerciseLibrary's catalog in a form an Android app can load (the bridge's embedded copy is the stopgap), before a screen reaches `ExerciseSearch`; FoodDatabase's databases by path for phase 3.
3. **Loads and set numbers into LiftEngine.** `Format.load` and the set numbering move into the package, and the load's basis and unit cross the bridge. Today Android's `formatLoad` allows 1 decimal and has no basis; iOS's allows 2 and says "each", "assist" and "+10 kg".
4. **A contract test** between Swift's `SetPrompt` and Kotlin's `Prompt`, so a field added on one side fails a test.
5. **An emulator run at API 31,** the minimum: everything so far ran on API 37 images. It also proves R13 (no desugaring needed).
6. **Pin swift.org's signing key** by fingerprint in CI's toolchain check.
7. **Gradle's dependency verification metadata.**
8. **`android-size`:** a work folder of its own instead of a fixed `/tmp` path, a check that every ABI the Swift is built for has a split, and a clear message when `zip`, `unzip` or `shasum` is missing.
9. **The no-NDK guard's `doFirst`** reads the Project at execution time: fix it before the configuration cache is turned on.
10. **The ViewModel:** a failed log rebuilds its state from the snapshot taken before the call, and a session that couldn't start has no retry.
11. **`:design`:** the ruler's height and marker variants, the card as a `Modifier.Node`, and contrast read once rather than per composition.

For phase 6, with the store listing: open-source notices for ICU, the Swift runtime and swift-java's Apache `NOTICE`.

## Not verified

- A real watch, and armeabi-v7a running anywhere.
- Drive: nothing has reached the API.
- A physical phone: everything ran on emulators. The x86_64 release libraries have never been loaded (CI's emulator runs the package tests, not the app).
- TalkBack, the system contrast setting on the emulator, landscape, a foldable, a Chromebook, other locales.
- The cost of a JNI call or of JSON across the bridge; the time to the first set on a cold start.
- Any API level but 37: every run, phone, Wear and the packages' tests, used API 37 images, and `minSdk` is 31. Lint's `NewApi` check covers the Android modules, but `:swiftkit-core` is a plain Java library compiled at release 17, so Lint never checks it against API 31. An API 31 run is on phase 1's list, and is also what proves R13.
- JDK 17. It is the floor the doctor accepts and the bytecode the build targets, but every run so far, here and in CI, used JDK 25.
- Foundation's time zone in an app process, with `TZ` unset (above): seen once, in task 3's probe, and not checked against the phone's setting.
- Items 1 to 11 of "Phase 1, in order" were done by M1a, so what this list says about them (time zones, API 31) is answered in [decisions.md](decisions.md)'s M1a entry.
- Stadig Macro's packages on Android (SystemStore, FoodDatabase, FoodIntelligence, MealPlanner, HealthBridge): none was built for Android in this phase.
