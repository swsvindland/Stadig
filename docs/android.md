# Android

## Running the package tests

`Scripts/build.sh android-test [Package…]` runs SystemCore, ExerciseLibrary, LiftEngine and NutritionEngine (or the ones named) on this checkout's emulator, `Stadig_Android_<checkout>`, which it creates and boots headless the first time and leaves running (`adb -s <serial> emu kill` stops it; `Scripts/android.sh android_serial phone` prints the serial). Each suite runs twice, with `TZ=UTC` and `TZ=America/Los_Angeles`, and the run fails unless the number of tests equals what `swift test list` gives on the Mac. `ANDROID_TEST_ABI` picks the ABI (arm64-v8a by default; CI on Linux uses x86_64).

The tests run against the shared Swift runtime, not a static one: the Swift SDK for Android ships the Testing library only for the shared stdlib. The script pushes the runner, the tests' library, each `*.bundle` of resources and every `.so` they need (found by reading NEEDED entries, recursively) to `/data/local/tmp/stadig-<checkout>/<Package>/` and runs them with `LD_LIBRARY_PATH=.`.

The time zone comes from `TZ` on the adb shell command line, because a Play image has no `adb root` to change the phone's own. Both Bionic's `date` and swift-foundation (`TimeZone.current`, `Calendar.current`, `DateFormatter`) follow it; the script checks `date`, and runs `Scripts/android-probe` (Foundation's zone and the hour of a fixed instant) before every pass, on every run.

## Portability notes

What didn't compile for Android in the shared packages, and what replaced it. One line per fix.

- `LiftEngine/WatchContext.swift`: `NSData.compressed` and `decompressed` (zlib) don't exist in Foundation on Android. They stay on Apple platforms under `#if canImport(Darwin)`; elsewhere `LinkZlib.swift` does the same raw deflate (what Apple's `.zlib` writes and reads, so either side unpacks the other's messages) through the platform's own zlib, a `CZlib` system-library target the NDK provides like libc and only Android and Linux link. Passing the data on uncompressed broke the test that a session message stays under 16 000 bytes (28 433 without compression).
