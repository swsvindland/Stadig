# Android

## Running the package tests

`Scripts/build.sh android-test [Package…]` runs SystemCore, ExerciseLibrary, LiftEngine and NutritionEngine (or the ones named) on this checkout's emulator, `Stadig_Android_<checkout>`, which it creates and boots headless the first time and leaves running (`adb -s <serial> emu kill` stops it; `Scripts/android.sh android_serial phone` prints the serial). Each suite runs twice, with `TZ=UTC` and `TZ=America/Los_Angeles`, and the run fails unless the number of tests equals what `swift test list` gives on the Mac. `ANDROID_TEST_ABI` picks the ABI (arm64-v8a by default; CI on Linux uses x86_64).

The tests run against the shared Swift runtime, not a static one: the Swift SDK for Android ships the Testing library only for the shared stdlib. The script pushes the runner, the tests' library, each `*.bundle` of resources and every `.so` they need (found by reading NEEDED entries, recursively) to `/data/local/tmp/stadig-<checkout>/<Package>/` and runs them with `LD_LIBRARY_PATH=.`.

The time zone comes from `TZ` on the adb shell command line, because a Play image has no `adb root` to change the phone's own. Both Bionic's `date` and swift-foundation (`TimeZone.current`, `Calendar.current`, `DateFormatter`) follow it; the script checks `date`, and runs `Scripts/android-probe` (Foundation's zone and the hour of a fixed instant) before every pass, on every run.

## The phone app

`Android/lift/app` is Stadig Lift on a phone and `Android/lift/shared` what it and the Wear app share: the ViewModel, the bridge, `formatLoad` and the strings both screens say. For now it is one screen: LiftCore's sample session, a set at a time, rated Easy, Just right or Missed. `SampleSessionViewModel` runs every call into the Swift session on one single-threaded dispatcher (the session isn't safe to share between threads) and ignores a rating that arrives while another is in flight; the session lives in a confined arena that the ViewModel closes on that same thread when it goes. `./gradlew :lift:app:connectedDebugAndroidTest` (with `ANDROID_SERIAL` set) runs the two screen tests, and `:lift:app:assembleRelease` builds the shrunk release APK, unsigned. The launcher icon is `docs/images/lift-icon.png` on a flat background, with a one-colour layer for themed icons.

## The Wear app

`Android/lift/wear` is Stadig Lift on a watch, with the phone app's application id so both are one app on Play. It shows the same sample session through the same `SampleSessionViewModel` and `RealSessionBridge`: the eyebrow, the exercise, the load as a numeral, then Easy, Just right and Missed in the Watch app's order (Just right in the middle, in the accent), and a ruler. The screen is Compose for Wear OS (`androidx.wear.compose` 1.7.2, the newest stable; it isn't in the Compose BOM) in a `TransformingLazyColumn` under `ScreenScaffold`, so the crown scrolls it. Colours are `Ink` through a Wear Material 3 colour scheme (`WearTheme`), with no dynamic colour. A release APK packs arm64-v8a and armeabi-v7a only (about 69 and 66 MB of Swift libraries). `Scripts/android.sh android_serial wear` boots this checkout's Wear emulator, and `ANDROID_SERIAL=<serial> ./gradlew :lift:wear:connectedDebugAndroidTest` runs its test.

## Portability notes

What didn't compile for Android in the shared packages, and what replaced it. One line per fix.

- `LiftEngine/WatchContext.swift`: `NSData.compressed` and `decompressed` (zlib) don't exist in Foundation on Android. They stay on Apple platforms under `#if canImport(Darwin)`; elsewhere `LinkZlib.swift` does the same raw deflate (what Apple's `.zlib` writes and reads, so either side unpacks the other's messages) through the platform's own zlib, a `CZlib` system-library target the NDK provides like libc and only Android and Linux link. Passing the data on uncompressed broke the test that a session message stays under 16 000 bytes (28 433 without compression).
- `ExerciseLibrary`'s `library.json`, read through `Bundle.module`: the accessor looks for `ExerciseLibrary_ExerciseLibrary.bundle` beside the app or the library, an Android app loads its libraries from inside the APK and has no such folder, so the first `ExerciseCatalog()` stops the process (`Fatal error: unable to find bundle named ExerciseLibrary_ExerciseLibrary`). The bridge (`Android/bridge`) doesn't call it: its `EmbedExerciseLibrary` plugin builds the file into LiftCore as a string and LiftCore decodes its catalog from that (a test checks it equals `ExerciseLibrary.bundled`). `.embedInCode` would do the same as an array of 340 000 bytes, which took over three minutes to compile before it was stopped. `ExerciseSearch` still reads `ExerciseLibrary.byID`, so search on Android needs the same before an app uses it.
