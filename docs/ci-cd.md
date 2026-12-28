# CI/CD

Two systems share the work. **GitHub Actions** checks every push cheaply: formatting, the generated projects, and every package's tests. **Xcode Cloud** builds, tests and ships the apps: it runs each app's test plans and its packages' tests, archives, and sends builds to TestFlight. GitHub's macOS minutes bill at ten times Linux ones on a private repo, so the app builds live in Xcode Cloud's monthly hours instead.

## What runs when

| Push to | GitHub Actions (`CI`) | Xcode Cloud |
|---|---|---|
| any branch (worktrees, `claude/…`, `feature/…`) | lint, the generator check, every package's tests with warnings as errors; `Android` too when Android files changed (below) | nothing |
| `main` | the same | each app's `Default` workflow: archives for iOS, macOS and visionOS, then the iOS build to TestFlight (internal testers) |
| `release/<app>-<version>` | the same | nothing on its own: start a build by hand (below) |

Xcode Cloud builds `main` and nothing else, on purpose (since 2026-11-30): pushes from worktrees and work branches archived three platforms of Stadig Lift each time and used up the month's Xcode Cloud hours. There are two products, LiftTrack and MacroTrack, with one workflow each, `Default`. It starts on a push to `main`, whatever files changed, and a newer push cancels a running build. It archives for iOS, macOS and visionOS, each prepared for App Store Connect, then gives the iOS build to the `default` TestFlight group. Either can also be started by hand from App Store Connect (the product → **Builds** → **Start Build**): Stadig Lift's on `main` only, Stadig Macro's on any branch. No Test action runs, so the unit and UI plans don't run there; the app tests run from `Scripts/build.sh unit` and `ui`, and the UI tests only before a release.

Also: on Mondays GitHub runs every package's tests under the thread and address sanitizers, and `CI` can be started by hand with **apps** ticked to build every app for every platform and run their unit (iPhone and Mac) and UI tests on GitHub (useful when Xcode Cloud's hours run low; about 25 macOS minutes per app, which a private repo on the free plan bills at ten times). `Site` tests the support form's function (`pnpm test`) and builds the marketing site on pushes that touch `Site/`.

So nothing compiles the apps for a work branch: GitHub only lints and runs the package tests. Build the apps locally (`Scripts/build.sh ios|mac|vision`) before merging to `main`.

`CI` starts on a push that touches `Apps/`, `Packages/`, `Android/bridge/` (its Swift is linted with the rest), `Scripts/` other than Android's own `android.sh` and `android-versions.env`, `.swift-format` or its workflow.

## Android

The `Android` workflow (`.github/workflows/android.yml`) runs on Linux, which is free for a public repository, and never on a Mac. Both jobs run on `ubuntu-24.04` (not `ubuntu-latest`: the Swift toolchain is a tarball made for one Ubuntu release) and set themselves up with one composite action, `.github/actions/android-toolchain`, so they can't drift apart. Every version it installs is read from `Scripts/android-versions.env`, the same file the scripts and Gradle read.

| Job | When | What it runs |
|---|---|---|
| `build` | a push that touches `Android/`, `Packages/`, the exercise drawings (`Guides` in Stadig Lift's iOS assets, which the Android app is built from), `Scripts/android*`, `Scripts/build.sh` or the workflow; by hand; Mondays | `android-doctor build`, `android-sqlite-check` (the committed SQLite source is the pinned version's, with no other file beside it, before anything compiles it), `android-packages` (SystemCore, SystemRecords, ExerciseLibrary, LiftEngine, NutritionEngine, FoodDatabase and FoodLogging for every ABI, warnings as errors), `android-bridge-test`, `android-build` (allowed groups, a debug build, the Gradle unit tests, Lint with warnings as errors) and the Kotlin formatter's check (`Scripts/android.sh gradle_run ktlintCheck`, not `android-lint`, which would run Lint a second time), all with `STRICT=1`. The packages build for every ABI; the bridge and the apps' debug builds for arm64-v8a only |
| `emulator-tests` (`current`, `min`) | Mondays; by hand; a push that changes the workflow, its action, `Scripts/android.sh` or the env file; never for a run that was cancelled | Two legs, one per `ANDROID_AVD_LEVEL` (`fail-fast` off): `android-test` on an x86_64 emulator on KVM, each package's tests under two time zones compared with the host's count, then `android-connected`, the app's device tests, which fails when a module ran no tests, left no results or crashed, so a green device step means tests ran (the log prints `:swift: N device tests` and `:lift:app: N device tests`; a test APK that failed to install once left `:swift` at 0 and the run green). It ends with a line for each test that failed: the module, the class, the test and the first line of why, and for a crash the test the process was in. Then, on `min` alone and whatever the device tests said, `android-family`: the two apps together on one phone. `current` is API 36, the app's targetSdk (the newest, 37, is on the Mac: see below), `min` is API 31, the app's minimum, so the `min` leg passing shows nothing needs a newer one. The `min` leg logs `== Stadig_AndroidMin_<checkout>: API 31, navigation mode 0` after the boot. Up to 120 minutes |

`build` takes about 26 minutes with cold caches and 11 to 25 with warm ones (18 min 16 s on M2a's gate run, `49068548018`, 2026-12-13); `emulator-tests` 15 to 16 minutes each leg, in parallel, with M2a's device tests (15 min 48 s for `current` at API 36 and 14 min 55 s for `min` on that run; the emulator boots in under two minutes on KVM). The emulator legs stay weekly, with a dispatch at each gate (`gh workflow run android.yml --ref <branch>`) and a push that changes the workflow, its action, `Scripts/android.sh` or the env file: not every push that touches `Android/**` (Ruling M2.12), because a leg is a runner for 15 to 20 minutes. A device-only break therefore waits for Monday or the next gate. The second runs on a push only when what it proves changed, so a change to the script or the workflow proves itself on its own branch, and `workflow_dispatch` (`gh workflow run android.yml --ref <branch>`) starts it by hand from any branch, now that the file is on main. When a device test fails, the log names it at the end of its step, with the first line of why, and a module's failures don't keep the next from running. The whole of it, with the stack trace, is in Gradle's reports, which the leg keeps as the `device-test-reports-<level>` artifact (failure only, 7 days). There is no release build here (the first one took 17 minutes: the Swift libraries for three ABIs), so `android-size` runs only by hand. Zero warnings comes from the compilers (`-warnings-as-errors`, Lint's `warningsAsErrors`); nothing greps the log, because jextract prints `[warning]` progress lines on a good build.

What gets set up, and what is cached (all with `actions/cache`, keyed on the pins):

- **Swift 6.4.3** from swift.org's Ubuntu 24.04 tarball, verified with the signature beside it: `gpg` imports swift.org's published keys into a fresh `GNUPGHOME` (the list is kept in the repo, `.github/actions/android-toolchain/swift-all-keys.asc`, because fetching it from CI runners failed often; when swift.org rotates its key, refresh the file together with the fingerprint) and its `VALIDSIG` line must name `SWIFT_SIGNING_KEY_FINGERPRINT` (the env file's pin of the signing key) as the primary key, or the job fails naming both. It is cached by version, that fingerprint and a hash of the key list, so changing the pin or the list verifies again; on a hit nothing is downloaded. On Linux the scripts take the `swift` on `PATH`.
- **The Swift SDK for Android**, `swift sdk install <url> --checksum <sum>` with both from the env file, cached by the checksum. It is linked to the NDK on every run (`android-setup`).
- **NDK r30**, by the runner's `sdkmanager` at `ANDROID_NDK_VERSION`; licences are accepted for the runner's own SDK. The runner has older NDKs; `ANDROID_NDK_HOME` names this one, since the Swift libraries and Gradle's stripping must use the same.
- **JDK 25** (Temurin, `actions/setup-java`), the major version of the JDK Android Studio bundles. Gradle's downloaded dependencies and wrapper (`~/.gradle/caches/modules-2`, `~/.gradle/wrapper/dists`) are cached by `actions/cache`, keyed on the build files and restored by prefix, so a changed `*.gradle.kts` or version catalog fetches only what changed instead of everything (setup-java's own cache restores on an exact key only, and Maven Central's 429s failed four runs). Dependency verification still checks every artifact against `verification-metadata.xml`, cached or not. `gradle/actions/wrapper-validation` checks the wrapper's jar.
- **The bridge's Swift packages** (`Android/bridge`'s checkouts and the host tools built from swift-java and swift-syntax), keyed on `Android/bridge/Package.resolved`; both jobs restore it, since the device tests build the bridge.
- **For the emulator**: KVM (the udev rule GitHub documents), then the emulator and the x86_64 phone image: `AVD_IMAGE_X86_CURRENT`, API 36, for `current`, and `AVD_IMAGE_MIN` with `x86_64` in place of `arm64-v8a` for the action's `avd-level: min`. API 37's x86_64 image (revision 8) crash-loops SurfaceFlinger from boot under every software renderer a runner has (`swiftshader_indirect`, `swangle_indirect`, `guest`: tried on 2026-12-13, dozens of crashes a run, each restarting the system and failing whatever was installing or running), so CI tests at the targetSdk until a fixed image ships; the Mac's arm64 API 37 image (`AVD_IMAGE`) runs the device tests at every gate. The emulator starts with `-no-window -no-audio -no-snapshot-save -no-boot-anim -gpu swiftshader_indirect -show-kernel` (`-show-kernel` puts the guest kernel's log in the emulator's, which is what showed the out-of-memory boot loop), and the AVD gets 4 GB (`ANDROID_AVD_RAM`: with the image's default the guest's init was killed for memory and the emulator rebooted in a loop). A boot that takes longer than `ANDROID_BOOT_TIMEOUT` (420 seconds here) fails with what adb and the emulator's log say, and the log is kept as an artifact.

A cache hit skips the toolchain's signature check and the SDK's checksum: each is cached only after a verified install, and GitHub scopes a cache to the branch that saved it (or the default branch), so a hit restores what a verified run on this branch, or on `main`, put there.

## Branches

- **Work on a branch** named `feature/<topic>` or `fix/<topic>` (Claude Code sessions make `claude/<name>` or a worktree branch). Push as often as you like: GitHub's `CI` says whether it's good, and Xcode Cloud ignores it.
- **`main` is always shippable.** Merge a branch once its checks pass. Every push to `main` puts a fresh internal TestFlight build of both apps on your devices (turn on Automatic Updates in TestFlight).
- **Release from a release branch.** When an app is ready for the App Store:
  1. Branch `release/lift-1.1` (or `macro-…`) from `main`.
  2. On the release branch, set that app's entry in `VERSIONS` in `Scripts/generate-project.py` to the version you're shipping, run it, commit.
  3. On `main`, bump the same entry to the next version (1.2) straight away: TestFlight refuses builds of a version that's already been approved, so `main` must never build a shipped version.
  4. Both apps are free (since 2026-11-11), with no products to set up and no purchase code in them. [app-store-connect.md](app-store-connect.md) has what's on the store, and what a price would take.
  5. Push the release branch. A push to it starts nothing in Xcode Cloud: start a build of it by hand, or add a Release workflow (below). Then submit the build for review in App Store Connect. So far both apps have shipped `main`'s archives instead.
  6. Fixes for that release go on the release branch and are merged back to `main`. Tag what shipped (`lift-v1.1`).

Build numbers are Xcode Cloud's: it sets `CFBundleVersion` to its own build number on every archive, so they never collide. The version people see is `VERSIONS` in the generator.

## The checks in detail

- **Lint**: `Scripts/build.sh lint` runs `swift-format lint --strict` with the repo's `.swift-format` (4 spaces, 150 columns, Xcode's own swift-format, so no tool to install). `Scripts/build.sh format` fixes everything it can; Claude Code formats each Swift file it edits (`.claude/settings.json`).
- **Generator check**: CI runs `Scripts/generate-project.py` and fails if the Xcode projects, schemes or test plans differ from what's committed. Change the generator, never the project, and commit what it writes. The generator writes projects exactly as Xcode does, so opening one in Xcode leaves it unchanged.
- **Warnings are errors** on CI: GitHub passes `STRICT=1`, and the generated projects make Debug builds treat warnings as errors whenever the `CI` environment variable is set, which covers Xcode Cloud's Test actions. Local builds and Release archives only warn.
- **Package tests** run with `swift test` on the Mac, and include the catalog tests: CI fetches the catalogs from the release named in `Scripts/catalogs.manifest`. The four tests that run real Vision OCR are skipped on CI's virtual Macs (`NO_VISION_OCR`).
- **App test plans** (`Apps/<App>/<App>.xctestplan` and `<App>UI.xctestplan`, written by the generator) hold the app's own tests: unit and integration tests in `Apps/<App>/Tests`, UI tests in `Apps/<App>/UITests`. See [testing.md](testing.md).

## Setting up Xcode Cloud (once per app)

The repo carries everything Xcode Cloud needs (shared schemes, test plans, `ci_scripts`); the workflows themselves live in App Store Connect. In Xcode: **Report navigator → Cloud → Manage Workflows**, or App Store Connect → Xcode Cloud → the product → **Workflows**. Each app's `Default` is the Main column below, without its Test actions or file filter. The Release column is what a release branch would need; it doesn't exist. No workflow builds work branches: Xcode Cloud's hours go to `main` only.

| | Main (`Default`) | Release |
|---|---|---|
| Start condition | Branch Changes: `main` | Branch Changes: `release/<app>-*` (e.g. `release/lift-*`) |
| Files and folders | any file (or the app's folders, below) | the app's folders |
| Auto-cancel builds | on | off |
| Environment | latest Xcode 27 release, latest macOS | same |
| Actions | Archive for iOS, macOS and visionOS (three Archive actions), prepared for App Store Connect; optionally Test `<App>` and Test `<App>UI` first | Test `<App>`; Test `<App>UI`; Archive for iOS, macOS and visionOS, TestFlight and App Store |
| Post-actions | TestFlight Internal Testing (iOS): the `default` group | TestFlight External Testing: your beta group |

**The app's folders** (the file filter: start if any file here changes):

- Stadig Lift: `Apps/LiftTrack`, `Packages/SystemCore`, `Packages/ExerciseLibrary`, `Packages/SystemRecords`, `Packages/SystemStore`, `Packages/HealthBridge`, `Packages/LiftEngine`
- Stadig Macro: `Apps/MacroTrack`, `Packages/SystemCore`, `Packages/SystemRecords`, `Packages/SystemStore`, `Packages/HealthBridge`, `Packages/NutritionEngine`, `Packages/FoodDatabase`, `Packages/FoodLogging`, `Packages/FoodIntelligence`, `Packages/MealPlanner`, `Scripts/catalogs.manifest`

(`python3 Scripts/generate-project.py --packages <App>` prints each app's packages; keep these lists in step when an app gains one.)

**Environment variables**: Stadig Macro's workflows need the secret `CATALOG_TOKEN`, a fine-grained GitHub token with read-only Contents access to this repo, so `ci_post_clone.sh` can download the catalogs. Optional: `RUN_PACKAGE_TESTS=0` on a workflow skips the package tests (GitHub runs them anyway).

**What the scripts do** (`Apps/<App>/ci_scripts/`, each one line calling `Scripts/xcode-cloud.sh`):

- `ci_post_clone.sh` fetches the app's catalogs, or does nothing for Stadig Lift.
- `ci_pre_xcodebuild.sh` runs the tests of the packages the app links before a Test action builds, so a failing engine test stops the build.
- `ci_post_xcodebuild.sh` writes TestFlight's "What to Test" for each archive from the recent commits that touched the app.

**Every platform from one target**: each app is one multiplatform target (iPhone, iPad, the Mac and Apple Vision Pro, `SDKROOT = auto`), so one bundle id, one App Store Connect record and one purchase cover every device (universal purchase). Xcode Cloud archives once per platform: add an Archive action for iOS, one for macOS and one for visionOS to the Main and Release workflows. In App Store Connect, add the macOS and visionOS platforms to each app's record (the app page → **Add Platform**) before the first upload of those archives. The Mac archive is sandboxed and signed with `Config/<App>-macOS.entitlements` (no HealthKit: Health isn't on the Mac).

**Watch apps**: the iOS archives of Stadig Lift and Stadig Macro include their Watch apps and complications; no separate workflow. The Mac and visionOS archives leave them out. Xcode Cloud's automatic signing can't register a bundle id or turn on a capability, so a new target's id (`….watchkitapp`, `….watchkitapp.widgets`) and any new capability (iCloud, App Groups) must exist on developer.apple.com first. Archive once in Xcode with the team signed in, or register them by hand. Otherwise the export fails with "Automatic signing cannot register bundle identifier". A Watch app's background modes go in `UIBackgroundModes` (`remote-notification` for CloudKit's pushes). `WKBackgroundModes` takes only session types such as `workout-processing`, and App Store Connect rejects anything else there (ITMS-90362, shown in Xcode Cloud only as "Preparing build for App Store Connect failed").

**iCloud, once, before the first device build**: every app lists its own container (`iCloud.dev.svindland.stadig.lift`, `.macro`) and the family's, `iCloud.dev.svindland.stadig`, which carries the shared files (profile, calendar, summaries) between devices (`SystemStore`'s `FamilySync`). Xcode's automatic signing offers to create the family container the first time an app builds for a device with it; or create it in the developer portal (Identifiers → iCloud Containers) and tick it for each app id. After a development build has synced once, deploy each container's schema to production in the CloudKit Console (Schema → Deploy Schema Changes), or TestFlight and App Store builds can't sync. The symptom: every device keeps its data to itself, a second device opens on onboarding, and Settings says "Not syncing" with "iCloud's schema has no CD_RecordRow yet, so changes stay on this device" (or "iCloud turned down some changes" when iCloud couldn't be asked why). The server's own words, "Cannot create new type CD_RecordRow in production schema", are only in Console, or on a Mac: `/usr/bin/log show --last 1h --predicate 'process == "LiftTrack" AND eventMessage CONTAINS "production schema"'` (zsh's own `log` command shadows the tool, so give its path).

**Local Mac builds**: `Scripts/build.sh mac <app>` signs ad hoc with only the entitlements that need no profile (the sandbox, files, network, microphone), so it builds and runs on any Mac without an account; that build keeps its data on the Mac and says "This device only". Xcode's Run and the archives sign with the team and the full entitlements.

## Catalogs

The catalogs (`off.db`, `supplements.db`) aren't in git. After rebuilding one, run `Scripts/publish-catalogs.sh` (uploads them all as a new release, as private or public as the repository, with the data's licence notice in its notes, and rewrites `Scripts/catalogs.manifest`) and commit the manifest. The release is how `off.db` and its recipe are offered under the ODbL, so its tag has to sit on a commit that holds the scripts that built it: `main` by default, or `CATALOG_TARGET=<a pushed branch>` when they aren't merged yet; CI and Xcode Cloud then fetch the new ones. The repository has been public since 2026-11-21 and its releases with it, which is what offering `off.db` under the ODbL needs (`agent-docs/decisions.md`, "Public access to `off.db`").
