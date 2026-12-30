# Building and running

You need Xcode 27 (its Swift 6.4 toolchain includes `swift-format`) and nothing else: there are no third-party dependencies, in the apps or the packages.

## Getting started

```sh
Scripts/fetch-catalogs.sh           # once: download the catalogs Stadig Macro bundles (needs gh signed in)
Scripts/build.sh test               # every package's tests
open Apps/LiftTrack/LiftTrack.xcodeproj
```

Each app's scheme builds and runs it on whichever device you pick (an iPhone or iPad, My Mac, Apple Vision Pro); `LiftTrack` and `MacroTrack` also build their widgets and the embedded Watch app, and `LiftTrackWatch` and `MacroTrackWatch` build the Watch apps alone. In Xcode, ⌘U runs the scheme's default test plan (unit and integration); pick the `…UI` plan for the UI tests.

The catalogs are optional. Without them Stadig Macro still works, with the USDA catalog that is in git, and supplements are added from a photo of the label or typed in. Building them from source instead of downloading them: [Apps/MacroTrack/Catalogs/README.md](../Apps/MacroTrack/Catalogs/README.md).

To see an app with data in it, launch a DEBUG build with `-inMemoryStore -seedSampleData`. Each app's doc lists the rest of its launch arguments ([Stadig Lift](lift.md), [Stadig Macro](macro.md)).

## Without a developer account

`Scripts/build.sh` builds for the simulators, and for this Mac signed ad hoc, so none of that needs an Apple developer account. An ad hoc Mac build has no iCloud or App Group: the app keeps its data on that Mac, and Settings says "This device only".

The Xcode projects are signed for the author's team (`TEAM` in `Scripts/generate-project.py`), and the bundle ids, iCloud containers and App Group ([architecture.md](architecture.md#identifiers)) belong to it. For a build on your own devices, set your team and your own identifiers there, in the entitlements under `Apps/<App>/Config` and where the code names them (`git grep dev.svindland`), then run the generator.

## Everyday commands

```sh
Scripts/build.sh lint               # swift-format, strict: what CI checks
Scripts/build.sh format             # fix formatting in place
Scripts/build.sh test [Package]     # package tests (all, or one)
Scripts/build.sh unit lift [ipad|vision|mac]   # an app's unit and integration tests (lift or macro)
Scripts/build.sh ui lift [ipad|vision]         # an app's UI tests
ONLY=LaunchAndOnboardingUITests Scripts/build.sh ui lift   # one class of them
Scripts/build.sh ios|watch|macro|macro-watch   # build one app for the iOS simulator (or a Watch app)
Scripts/build.sh mac|vision lift    # build an app for the Mac (it runs on this Mac) or Vision Pro
Scripts/build.sh android-doctor [build|phone]  # check the Android toolchain and print what to install (Android section below); build skips the emulator
Scripts/build.sh android-setup      # after installing the NDK: link the Swift SDK for Android to it
Scripts/build.sh android-packages|android-test [Package]  # the shared packages for every Android ABI; their tests on an emulator
Scripts/build.sh android-build|android-lint   # Gradle: allowed groups, debug build, JVM tests and Lint; Lint and ktlint
Scripts/build.sh android-connected [lift|macro|:module]  # the device tests (:sharing, :alerts, :health, :swift and :lift:app are lift's, :macro:swift and :macro:app macro's) on this checkout's phone emulator, booted if needed and left running; fails when a module ran no tests
Scripts/build.sh android-bridge-test         # the bridge's Swift tests (Android/bridge), on this Mac
Scripts/build.sh android-gradle <task>...    # any Gradle task in Android/, with the SDK and JDK the scripts find
Scripts/build.sh android-shot <name> [args…]  # a screenshot of the debug build on the phone emulator (FONT_SCALE, NIGHT, LOCALE, SCROLL, SIZE=phone|side|side-small|fold|tablet|tablet-upright|chromebook, WAIT=<seconds before the shot>; the emulator holds a size to three times its own, docs/android.md says how)
Scripts/build.sh android-catalogs [--remove]  # Stadig Macro's packaged foods and supplements' labels (645 MB, from Apps/MacroTrack/Catalogs of this checkout or the main one) for its debug build on the phone emulator, which finds them without Google Play; --remove takes them off again
Scripts/build.sh android-family     # both debug apps together on the phone emulator: who reads whose shared files (it removes both afterwards)
Scripts/build.sh android-size       # Stadig Lift's release bundles: each ABI's download size and the Swift's share
Scripts/build.sh android-start-times  # Stadig Lift's release build on the phone emulator: cold starts with and without Stadig Macro, a reading of it, memory (it removes both apps afterwards; STARTS=20 for more than ten)
Scripts/build.sh android-sqlite-check  # the committed SQLite source is the pinned version's, byte for byte, with nothing beside it (CI runs it)
Scripts/build.sh all                # lint, every package's tests, every app build
Scripts/build.sh prune              # delete the simulators, /tmp builds and Android emulators and AVDs of worktrees since removed (DRY_RUN=1 lists them)
Scripts/leaks.sh lift               # after building an app: run `leaks` on its seeded screens
Scripts/store-screenshots.sh lift   # recapture an app's App Store screenshots into Store/ (then storeassets; Store/README.md)
python3 Scripts/generate-project.py # rewrite the Xcode projects, schemes and test plans after changing the generator
swift Scripts/make-icons.swift      # redraw Stadig Lift's icons (make-macro-icons for Stadig Macro's)
python3 Scripts/build-catalogs.py update|build|validate   # Stadig Macro's catalogs: what's newer upstream, rebuild, check calories against macros
Scripts/publish-catalogs.sh         # after rebuilding a catalog: upload them all as a new release, then commit the manifest
python3 Scripts/popular-brands.py Apps/MacroTrack/Catalogs/off.db   # after rebuilding off.db: the brands search suggests, most scanned first
```

Builds print only errors and warnings, into a DerivedData folder of the checkout's own, and simulator work runs on simulators of the checkout's own ("Stadig Tests", "Stadig iPad" and "Stadig Vision"), created the first time. Android work leaves the same kind of thing per checkout: its emulators (`Stadig_Android_<checkout>`, `Stadig_AndroidMin_<checkout>` and `Stadig_Wear_<checkout>`, left running), their AVDs in `~/.android/avd` and `/tmp/system-android-<checkout>`. Nothing deletes them when a worktree is removed, and each checkout's come to a few gigabytes, so `Scripts/build.sh prune` deletes those of checkouts that are gone: it stops a gone checkout's emulator first, deletes its AVDs with `avdmanager` (or their files, without it), and never touches a checkout that's still there, an AVD not named `Stadig_…`, or an emulator adb can't reach. Without the Android SDK it skips the Android part quietly. The header of `Scripts/build.sh` has every command and option.

## Android

The shared packages cross-compile with the official Swift SDK for Android, and the Gradle build in `Android/` wraps them. `Scripts/build.sh android-doctor` checks the Mac and prints the exact command for each piece missing; run it first and after any pin changes. Every pinned version, URL and checksum is in `Scripts/android-versions.env`, and `Scripts/android.sh` (which `build.sh android-*` calls, and Gradle can call by function name) reads it.

What it needs:

- the swift.org Swift 6.4.3 toolchain, installed for the current user into `~/Library/Developer/Toolchains` with `installer -pkg … -target CurrentUserHomeDirectory`, once `pkgutil --check-signature` has shown the package signed by Swift Open Source (the doctor prints the commands);
- the Swift SDK for Android (`swift sdk install <url> --checksum <sum>`, with the toolchain's own `swift`);
- Android Studio, for its bundled JDK (the doctor looks in `/Applications` and `~/Applications`; any JDK 17 or newer in `JAVA_HOME`, or Homebrew's `openjdk@17`, should also work, though every run so far used JDK 25) and its SDK, which the doctor finds at `$ANDROID_HOME`, `$ANDROID_SDK_ROOT`, `~/Library/Android/sdk` (Studio's default) or Homebrew's `/opt/homebrew/share/android-commandlinetools`;
- in Android Studio, Settings > Languages & Frameworks > Android SDK > SDK Tools: "Android SDK Command-line Tools (latest)" (for `sdkmanager` and `avdmanager`), "NDK (Side by side)" 30.x, platform-tools and the emulator; under SDK Platforms, the phone and Wear OS emulator images (the ids are `AVD_IMAGE` and `WEAR_AVD_IMAGE` in the env file). With the command-line tools in place `sdkmanager` does the same by command, and without Studio `brew install --cask android-commandlinetools` plus `brew install openjdk@17` gives a setup that never opens a wizard.

Once NDK r30 is installed, `Scripts/build.sh android-setup` runs the Swift SDK's own `setup-android-sdk.sh` against it, which links the NDK's sysroot and clang resources into the SDK; without that, Android builds can't find the sysroot. It is the one command that changes the SDK, it is safe to rerun (rerun it after the NDK changes), and the doctor only reports whether the link points into the NDK it found.

On Linux (what CI runs, [ci-cd.md](ci-cd.md#android)) the same commands work with the toolchain on `PATH`, the SDK in `~/.config/swiftpm/swift-sdks`, and `ANDROID_HOME`, `ANDROID_NDK_HOME` and `JAVA_HOME` from the environment. Gradle runs on JDK 17 or newer: 17 is the floor the doctor accepts and the bytecode targets, but every run so far, on this Mac (Android Studio's JDK 25) and in CI (Temurin 25), used JDK 25. From JDK 23 the scripts add the flag that silences the `sun.misc.Unsafe` warnings (a direct `./gradlew` on JDK 23+ prints them). Run Gradle tasks the commands don't name with `Scripts/build.sh android-gradle <task>…`: a bare `./gradlew` in a shell has no `JAVA_HOME` or `ANDROID_HOME`. `android-doctor` prints both as an `export` line, for running the SDK's own tools (`adb`, `apksigner`) by hand. Without an NDK, Gradle's release packaging fails rather than pack the Swift libraries unstripped, and its debug packaging goes on (the Swift builds themselves need the NDK either way). `ANDROID_TEST_ABI=x86_64` runs the emulator tests on an x86_64 image; `ANDROID_AVD_LEVEL=min` runs them on the phone at the app's minimum API level instead (`AVD_IMAGE_MIN`, API 31): its own emulator, `Stadig_AndroidMin_<checkout>`, on the phone's port plus 4, and the image is the owner's to install (the doctor says how); `ANDROID_BOOT_TIMEOUT` (seconds, 600) bounds the emulator's boot and `ANDROID_AVD_RAM` (megabytes) sets a new AVD's memory.

`Scripts/build.sh android-size` builds the release bundles and measures them with Google's bundletool, which it downloads once from its GitHub release at the pinned version into `Android/build/bundletool` and checks against the pinned SHA-256 before every use ([android.md](android.md#commands) has what it prints). The first release build compiles swift-syntax and swift-java's tools in release and takes about 17 minutes; after that it's seconds unless the Swift changed.

The toolchain is used by its path, and the default `swift` stays Xcode's 6.4.2: making 6.4.3 the default (`swiftly use`, or `TOOLCHAINS` in a profile) would change what every Apple build compiles with, and the Swift SDK for Android only works with the matching 6.4.3. `SWIFT_ANDROID_TOOLCHAIN` points the scripts at another toolchain; the doctor names the mismatch when its version isn't 6.4.3. On Linux (CI) the toolchain is the `swift` on `PATH`.

## The Xcode projects are generated

`Scripts/generate-project.py` writes each app's `.xcodeproj`, schemes and test plans, and CI fails if they differ from what it writes. Don't edit them by hand.

New Swift files in an app's folders need no project change: the targets use synchronized folders. Only new targets, packages, build settings or Info.plist keys go through the generator.

## Quality bar

- **Formatting and lint:** `swift-format` with the repo's `.swift-format` (4 spaces, 150 columns); CI fails on any finding.
- **Zero warnings:** CI builds packages and apps with warnings as errors (`STRICT=1`).
- **Swift 6 language mode** with strict concurrency everywhere; the app targets default to the main actor.
- **Tests at every layer:** [testing.md](testing.md), and what the package tests cover in [package-tests.md](package-tests.md).
- **CI/CD:** every push is checked; `main` ships to TestFlight; release branches ship to the App Store. [ci-cd.md](ci-cd.md).
