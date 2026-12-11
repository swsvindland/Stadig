# Stadig on Android

December 11, 2026. A full design: Stadig Lift and Stadig Macro for Android phones, foldables, tablets and Googlebooks, each with a Wear OS app, built over the same Swift packages the Apple apps use.

## Why

The feature set of both apps is close to done, and today the family only runs on Apple devices. The owner wants Stadig on Android too, so it isn't iPhone-only. A couple of people they know wear Pixel Watches. Both apps stay free, and the owner must not take on any running cost.

## Decided by the owner

- **Both apps, with Wear OS apps.** They should look good on a phone, a foldable, a tablet and a Googlebook (Google's Android laptop, which runs Android apps in desktop windows).
- **AI where the phone has a model.** Photo and Describe use Gemini Nano where the phone has it. Every other feature works on every phone.
- **Optional Google sign-in for sync,** in Settings, as long as it costs the owner nothing. Without it the apps are fully local.
- **No Google sync on iOS.** iOS keeps iCloud. Sync across iOS and Android will be the owner's separate SaaS version of the apps, which isn't in this repo. What's needed here is a way for a person to move their data to it.
- **Feature parity, by the map under The design**, which the owner read and agreed with. The one gap is Private Cloud Compute (below).
- **The approach: shared Swift engines, with Kotlin screens** (Approaches, below).
- **Use ML Kit, and disclose it.** On Android, barcodes, label text and Gemini Nano are only reachable through Google's ML Kit. ML Kit sends Google device information and performance metrics, with no switch to turn that off; photos, text and logged food stay on the phone. The owner accepts this, on condition it's said plainly on the privacy page and in Play's Data safety form.
- **The Play Console account dates from 2019.** It's exempt from the closed-test rule for accounts made after November 2023, so the apps can go to production when ready. The owner already publishes other Android apps.

## Goals

- Someone with only Android devices gets everything the iPhone apps do, laid out properly for their screen, and Stadig Lift on their Pixel Watch.
- One copy of every rule. A fix or a new feature in a package reaches iOS and Android together, and the package tests guard both.
- No running cost to the owner, now or at scale. No server, no analytics and no accounts, except the optional Google sign-in for sync.
- A person can move from either platform to the owner's SaaS by exporting each app's backup file. That's one file per app, the backup each app already writes (my call: a combined file would be a new format, and an iOS change).

## Non-goals

- Sync between iOS and Android, or Google sync on iOS, or iCloud on Android.
- A cloud model for phones without Gemini Nano (Private Cloud Compute has no free counterpart). Those phones work the way an iPhone without Apple Intelligence does today.
- Localization. The owner floated it, and it's a project of its own. Android text goes into string resources from the first screen, so it isn't blocked later.
- The SaaS itself.
- Android XR, Android TV and Android Auto. Android XR will show the tablet layout in a window without any work, and nobody checks it.
- Anything iOS users would notice. iOS changes only by moving logic from its app models into packages (below), with no change in behaviour.

## Anti-goals

- **A rule written twice.** If Kotlin calculates something a package already knows, or that the iOS app model calculates today, the design has failed even if the screens work.
- **An iPhone app in Android clothes,** or stock Material with Stadig's name on it. That includes iOS back chevrons, iOS-style sheets, a back gesture that does nothing, and wallpaper-tinted colours.
- **Sync that can bill the owner,** loses data, or can't be turned off cleanly.
- **iOS getting worse** because of this work: regressions, new warnings, a slower app.
- **A dead control** where a device lacks the hardware (the rule the iOS apps already follow).
- **Breaking the privacy promise.** No Firebase, crash reporters, ad or analytics SDKs, in any form. ML Kit's own diagnostics are the one exception the owner accepted, and they're disclosed. Nothing else that ships reports anything to anyone.

## Constraints

- **The repo's rules carry over:** logic in packages with tests, zero warnings, lint clean, and generated projects (`Scripts/generate-project.py` doesn't touch Android). The names rule applies too: people read Stadig Lift and Stadig Macro, and code may keep `lift`, `macro`, `LiftEngine`.
- **The dependency rule on Android (my call, for `agent-docs/decisions.md`).** What ships may use only:
  - Google's libraries: AndroidX and Jetpack, Compose, Play services' identity and authorization, ML Kit, Health Connect, the Wear OS libraries and Play Asset Delivery;
  - Kotlin's and the Swift project's own libraries (`swift-java`);
  - SQLite, compiled from its public-domain source for the Swift side on Android only, because Android's own SQLite can't be reached from native code. The Apple builds keep using the system's SQLite.

  Test and build tools that don't ship follow the platform's standard (AndroidX Test, JUnit, the Android Gradle Plugin). CI fails the build if a shipping dependency comes from any other group.
- **Swift 6.3 or later with the official Swift SDK for Android.** `swift-java` isn't at 1.0 yet. Its JNI-mode generated code is reported to need API 31.
- **`minSdk` 31, Android 12 (my call).** That covers the bridge's floor, ML Kit's GenAI APIs (API 26+) and Health Connect. The target SDK is whatever Play currently requires.
- **Identifiers never change once published.**
  - Application ids: `dev.svindland.stadig.lift` and `dev.svindland.stadig.macro`, the same as the iOS bundle ids. Each Wear OS app shares its phone app's id, as the Wear Data Layer requires.
  - Signing: both apps, and their watch apps, must be signed with **the same app signing key**, so the provider that shares data between them can check the signature. Under Play App Signing, that means choosing to reuse the first app's key when the second app is first uploaded. That choice can't be undone.
- **Play's size limits.** The base download is capped at 200 MB, and asset packs are capped at 1.5 GB each (check the current Play Console limits at the time). `usda.db` (4.5 MB) ships in the app. `off.db` (about 600 MB) and `supplements.db` (about 43 MB) don't fit in the base, so they go in asset packs.
- **Some checks need real hardware** (my call):
  - whether Swift fits on a Wear OS watch;
  - Gemini Nano;
  - heart rate from Health Services;
  - foldable postures;
  - a Googlebook's windows and keyboard.

  When a device is connected to the Mac over `adb`, sessions run these checks themselves. Otherwise the builder hands the owner short steps, and the check stays marked unverified in `agent-docs/verification.md` until it's done. The phase 0 watch check gates phases 2 and 4, not phase 1.
- **No running cost.** The Drive API's standard tier is free, with per-minute limits (a million units a minute per project) and 1 TB a day of egress. The Google Cloud project for sign-in **never gets a billing account**: then nothing can be charged, and the worst case at scale is throttled requests.

## Approaches

1. **Shared Swift engines, with Kotlin and Compose screens (picked).**
   - The logic packages compile for Android with the Swift SDK, and each app gets a narrow bridge its Kotlin side calls.
   - Gains: one copy of the rules, so a change lands once and both platforms agree, and the 29,000 lines of package tests (simulated users among them) guard Android too.
   - Costs: the bridge tooling is pre-1.0; the Swift runtime adds tens of megabytes to each app; Android Studio can't edit Swift; and builds need two toolchains.
2. **Port the engines to Kotlin.**
   - Gains: a pure Android project, the best tooling, smaller apps and no bridge risk.
   - Costs: about 38,000 lines of rules and 29,000 of tests rewritten, then every change made twice, with the subtle parts (trust calibration, the maintenance estimate) drifting quietly.
   - Kept as the fallback if the foundation phase shows the bridge can't carry the apps.

Dropped:
- **Kotlin Multiplatform** would mean rewriting the engines in Kotlin and replacing the Swift on iOS.
- **Tools that turn SwiftUI into Compose** are third-party, and the iOS screens lean on Apple-only frameworks, so most screens would be rewritten anyway.

## The design

### What carries over, and what stands in for what

| On iOS | On Android |
|---|---|
| The logic packages | The same packages, compiled for Android |
| SwiftUI screens, one target per app | Compose screens, one app per product, adaptive across phone, foldable, tablet and Googlebook |
| Apple's model: Photo, Describe, plan requests, suggestion order | Gemini Nano through ML Kit's GenAI Prompt API, on phones that have it. Elsewhere the word rules, as on an iPhone without Apple Intelligence. |
| Vision: barcodes and label text, live | CameraX with ML Kit's barcode scanning and text recognition (bundled models, so they work offline), on any phone |
| HealthKit (`HealthBridge`) | Health Connect |
| Live Activities (rest timer, fast) | An ongoing notification, shown as a Live Update on Android 16 and later |
| Widgets | Home-screen widgets (Glance) |
| Watch apps and complications | Wear OS apps with tiles and complications. Heart rate comes from Health Services. |
| WatchConnectivity | The Wear Data Layer (`DataClient`, `MessageClient`) |
| The App Group container | Each app's published files, served to the other through a content provider guarded by a signature permission |
| Darwin notifications between the apps | `ContentObserver` on the provider's URIs |
| CloudKit (each app's database, the family container) | Optional sync through Drive's app data folder |
| iCloud keeping data on a new phone | Android's own backup (Auto Backup) |
| URL schemes (`macrotrack://scan` …) | Deep links and app shortcuts on the launcher icon |
| Control Center controls (Snap a Meal, Scan Barcode, Log Food, Weigh In) | Quick Settings tiles (my call) |
| Siri and Shortcuts (Macro's nine App Intents) | No counterpart (my call). Android's route for voice into apps is limited and in flux, and Gemini Nano won't run in the background, so "log this description" from a voice assistant can't carry over. The widgets, launcher shortcuts and tiles cover the quick ways in. A known gap, listed in `docs/android.md`. |
| iPad, Mac and Vision Pro layouts | The wide layouts on unfolded foldables, tablets and Googlebooks |
| Pencil, Vision Pro | No counterpart. Not needed. |

### Where it lives

All of it goes in this repo, beside the Apple apps (my call), because the packages are shared:

```
Packages/             unchanged place; packages gain Android conditionals
Android/              one Gradle build (Kotlin DSL)
  bridge/             the Swift side of the bridge: a package with LiftCore and MacroCore, over the engine packages
  swift/              the Gradle module that cross-compiles the Swift for each ABI and packs the .so files and generated Java
  design/             Stadig's components in Compose, used by both apps
  platform/           Kotlin glue both apps use: the shared-container provider and client, Health Connect,
                      Drive sync, model availability, logging
  lift/app, lift/wear
  macro/app, macro/wear
Scripts/build.sh      gains android commands
```

On iOS, `Components/Stadig.swift` is copied into both apps because there's no shared UI package. On Android, `design/` is one module both apps use (my call).

### Swift on Android

- **ABIs.** The packages compile for arm64-v8a (phones, tablets, Googlebooks), x86_64 (emulators and some Googlebooks), and whatever ABI the Wear OS watches run. Many run 32-bit userspace, so armeabi-v7a is likely; the foundation phase confirms on a Pixel Watch.
- **Which packages come along.**
  - SystemCore, ExerciseLibrary, LiftEngine and NutritionEngine compile as they are; they use only Foundation.
  - FoodDatabase compiles with SQLite built in for Android, and a small logging shim where it uses `os`.
  - FoodIntelligence and MealPlanner keep their Apple model files behind `#if canImport(FoundationModels)`. Their matching, portions and word rules come along.
  - HealthBridge's mappings come along; its HealthKit calls don't.
  - SystemStore's platform-free parts come along: record coding and migrations, the backup file, CSV, `SystemJSON`, the shared-container envelopes, the newest-wins merge and `StatsBoard` reading. SwiftData, CloudKit, `FamilySync` and `notify` stay Apple-only.

  Whether SystemStore splits into two packages or uses conditionals is the builder's call. Prefer the split if the conditionals sprawl.
- **Foundation differs on Android.** Time zones, locales, ICU, `DateFormatter` and JSON number formatting can all behave differently there. So the package tests run on an Android emulator too, not only on the Mac. The Mac run stays the everyday one. The emulator run happens in CI for the engine packages (at least on a schedule) and by hand before each Android release.

### The bridge

- **One Swift module per app, `LiftCore` and `MacroCore`, plus a small shared one for what both use** (the shared container, stats, backup). Their APIs are coarse: a call per user action or screen load, with plain data in and plain data out. Kotlin never decodes a record payload and never calculates anything.
- **The Swift side owns:** the record store, the engines, and the orchestration that iOS's app models do today, once it has moved into packages (next section).
- **Kotlin owns:** screens, ViewModels that hold the bridged state as `StateFlow`, and platform glue (permissions, notifications, the camera, Health Connect, the model, Drive, Wear).
- **Types.** The builder decides after the foundation phase between `swift-java`'s generated Java types and JSON strings decoded into Kotlin data classes. Either way, the types are mirrored and the rules aren't, and a contract test on each side holds them in step.
- **Threading.** Calls run off the main thread (`Dispatchers.Default`), as heavy work does on iOS.
- **Errors** arrive in Kotlin as exceptions. The bridge turns them into a small set of typed results the screens can show, never a crash.

### Moving logic out of the iOS app models

The iOS app models (`AppModel` and its extensions: about 12,000 lines across the two apps) do more than glue: loading, saving, the week's questions, sessions, logging, corrections, estimates, the plan. Android must not write any of that a second time.

- **The rule:** when an Android screen needs something the iOS app model works out, that code moves into a package first, with tests, and the iOS app model calls it. Then the bridge exposes it.
- Each move is an iOS refactor with no change in behaviour: the iOS app's unit tests pass, and it's checked in the running app as usual.
- Glue (permission prompts, notification scheduling, the camera session, Health) is written once per platform, and that's expected.

### Data on one device

- **Each app's database.** A SQLite file holding the same rows as SwiftData's `RecordRow` (`kind`, `uuid`, `updatedAt`, `schemaVersion`, `payload`, `tombstone`), written by the Swift side. Same records, same migrations, same newest-wins reading.
- **The shared container.**
  - Each app keeps the files it publishes (the table in `docs/shared-container.md`, unchanged) in its own storage. It serves them through a content provider guarded by a signature-level permission.
  - The other app reads them through that provider, and learns of changes with a `ContentObserver`.
  - Same envelopes, same schema versions, same rules for changing a payload.
  - With only one app installed, everything works alone, as on iOS.

### Sync with Google (optional)

- **Settings → Sync with Google**, off by default.
  - Turning it on signs in with Google's Credential Manager and asks for one permission, Drive's app data folder (`drive.appdata`), through Google's authorization client. No Firebase.
  - The folder is hidden from the person and from every other app. It counts its few megabytes against their own Drive storage.
  - Google rates `drive.appdata` non-sensitive, so it needs only basic verification. That means an OAuth consent screen with the app's name and logo, stadig.dev verified, and the site's privacy page (which needs a paragraph on sync).
- **One Google Cloud project for both apps**, so Lift and Macro share one folder, the role the family iCloud container plays on iOS. The foundation phase confirms that two apps' clients in one project really see one app data folder. If they don't, the builder comes back with the fallback before building sync.
- **What syncs (my call).**
  - Each device writes its own file in the existing backup format (`system-backup`): its records and its shared files.
  - It reads the other devices' files and merges them with the backup's merge, record by record, newest wins, tombstones included.
  - One format for backup, sync and the move to the SaaS.
  - Progress photos (`ProgressPhoto`, a JPEG of up to 1,400 px inside its record) are the exception. Each is its own file in the folder, written once and deleted with a tombstone, so a device's file doesn't re-upload every photo on each change.
  - If the files grow large enough to matter, the builder may switch to incremental change files in the same record shape. The merge stays the same.
- **Thrifty by design.**
  - Upload after changes settle, at most every few minutes, and when the app goes to the background.
  - Check for others' newer files when the app comes forward and on an infrequent background job.
  - One list call per check, never a poll loop.
- **Turning it off** stops syncing and keeps everything on the device. "Delete synced data" removes the folder's files.
- **The watch never uses Drive.** It talks to its phone over the Data Layer.

### Backups and the move to the SaaS

- Android writes and reads the same backup file iOS does (`BackupFile`, format `system-backup`, version 1), from the same Swift code. A backup from Android restores on iOS, and the other way round. That gets a test.
- **`docs/backup-format.md` (new)** describes the format as a versioned public contract, so the SaaS can import it without this repo's code. A change to the format follows the same rule as a shared-container payload: a version bump and a migration test.
- **Android's Auto Backup** has a 25 MB limit per app, and past it, it backs up nothing at all. Lift's progress photos would pass that within a year or two. So (my call):
  - Auto Backup doesn't carry the database. It carries a backup file each app writes into its backup folder as data changes, holding every record except progress photos, plus the settings.
  - It excludes the catalogs (they re-download) and sign-in state.
  - Progress photos reach a new phone through Google sync or an exported backup, and Settings says so beside the photos.
  - The builder measures a heavy seeded user's file without photos and reports how close it comes to the limit.

### AI

- **ML Kit's GenAI Prompt API, called from Kotlin,** stands in for Foundation Models everywhere FoodIntelligence and MealPlanner use it:
  - naming the foods and amounts in a photo or a description;
  - the second pass that breaks near-ties;
  - reading a request for next week's plan;
  - ordering search suggestions.
- **The model only names foods and amounts.** Matching, portions and nutrients stay in the Swift pipeline, as on iOS. The builder decides how a two-pass read crosses the bridge. Prefer Kotlin driving the steps (model, then Swift, then model, then Swift) over Swift calling back into Kotlin.
- **The `@Generable` guides become the prompt's structured-output schema.** The wording carries over, so both models are asked the same thing.
- **Availability mirrors `MealAIAvailability`:**
  - model present: Photo and Describe show;
  - model downloading: Photo and Describe say so;
  - no model: they aren't offered, and the plan assistant's word rules read requests alone, exactly as on iOS without a model.
- **Model quality** is checked by hand on a Pixel against the same meals the iOS checks used, and recorded in `agent-docs/verification.md`. Matching stays covered by the Swift tests.

### Camera, barcodes and labels

- CameraX with ML Kit barcode scanning and text recognition: Latin script, bundled models, so they work offline.
- The same one camera with two modes as iOS (Barcode | Photo, `2026-12-08-macro-camera-modes-design.md`).
- Recognized text reaches FoodDatabase's label parser in the shape it reads today, lines with their boxes, so the parser doesn't fork.
- A device without a back camera (some tablets and Googlebooks) gets the Mac's substitutes: a typed barcode and choosing a photo. Never a dead camera button.

### Health Connect

- The same reads and writes HealthBridge does on iOS (`docs/lift.md` and `docs/macro.md` list them), mapped to Health Connect's record types, with the pure mappings shared.
- The builder writes the type-by-type map into `docs/android.md`, and marks anything Health Connect lacks.
- Where Health Connect isn't available (likely some Googlebooks), Health features hide, as on the Mac.

### Screens and layouts

- **The look is Stadig's.** Ink and paper (following the system's dark setting), the numerals, the ruler, Your shape, the two accents, from `docs/design.md`.
  - Material 3 components are restyled in `Ink`, with no dynamic (wallpaper) colour.
  - Numerals use the system font with tabular figures, set as `.numeral` sets them.
- **The manners are Android's.**
  - Edge-to-edge and the predictive back gesture.
  - A navigation bar on phones, a rail on medium widths, and the sidebar layout on wide ones (Compose's adaptive navigation suite).
  - Bottom sheets where iOS has sheets.
  - Material date and time pickers, styled.
  - Snackbars, not alerts, for undo.
  - The system share sheet.
- **Size classes.** Compact keeps the iPhone design. Medium and expanded widths get the iPad and Mac layouts.
  - Foldables switch as they unfold, without losing state.
  - Googlebooks get keyboard shortcuts, hover states and right-click menus where the Mac app has context menus, and windows that resize freely.
- **Accessibility.** TalkBack labels, layouts that hold up to 200% font scale (the Dynamic Type rules in `docs/design.md`), and `Ink`'s stronger set when high-contrast text is on.
- **Test tags.** Interactive elements get `Modifier.testTag("screen.element")`, with the same identifiers as iOS.

### Widgets and live notifications

- Home-screen widgets that match the iOS ones (`Apps/*/Widgets`).
- The rest timer and a running fast become an ongoing notification. On Android 16 and later it's promoted as a Live Update with its progress.

### Wear OS

- **Stadig Lift's Wear app** has the Watch app's screens (`Apps/LiftTrack/Watch/Views`) in Compose for Wear OS. The same `LiveSession` runs in Swift on the watch.
  - Started on the watch, the watch runs the session. Started on the phone, the watch logs into it.
  - The Data Layer carries what WatchConnectivity carries today, including the application context.
  - Rest by heart rate uses Health Services' exercise client.
  - Tiles and complications stand in for the Watch faces.
- **Stadig Macro's Wear app** has Today, logging, the fast, weigh-ins and complications (`Apps/MacroTrack/Watch/Views`).
  - On iOS it runs on its own, with or without the phone nearby, because it opens Macro's CloudKit store directly. Parity means the same here (my call).
  - The Wear app keeps its own Swift record store and catches up with the phone over the Data Layer whenever they're in reach, record by record with the same newest-wins merge.
  - The phone relays what the watch reads from Lift (the calendar, the summary, life modes), since the watch can't reach the content provider.
- **Risk: the Swift runtime on a watch** (ABI, size, memory). It applies to both Wear apps. If the foundation phase shows Swift doesn't fit, the fallback is a watch that the phone does the working-out for. Lift's watch would drive the phone's session, and Macro's watch would show the phone's numbers and send its logs. Neither would work without the phone nearby. That's a change the owner signs off on before it's built.

### Build, test and CI

- **`Scripts/build.sh` gains Android commands:**
  - build the Swift for each ABI;
  - build each app and its Wear app;
  - run the Kotlin unit tests;
  - run Android Lint (warnings are errors);
  - run the package tests on an emulator.

  Exact names are the builder's. They go in `CLAUDE.md`'s command list and `docs/building.md`.
- **Kotlin formatting** uses a tool that never ships in the app. The builder picks it and records the pick.
- **Tests.**
  - Rules stay tested in the packages.
  - Kotlin unit tests cover the ViewModels and glue, over a fake bridge where that's simpler.
  - The contract tests hold the bridge's types in step.
  - A few Compose UI tests cover first run and walking the tabs, as on iOS.
- **CI (GitHub Actions)** keeps its jobs and adds an Android job: cross-compile the packages, build both apps and both Wear apps, run unit tests, lint, and check the dependency allow-list. The emulator run of the package tests goes in that job, or on a schedule if it's slow.
- **Releases.** Signed app bundles are uploaded by hand to begin with. The release skill and `docs/ci-cd.md` gain the Android steps. Android keeps its own version numbers, starting at 1.0, and the changelog says which platform a line is for.

### Store, site and docs

- **Play listings for both apps.** Screenshots for phone, 7- and 10-inch tablet, Wear OS and Chromebook/Googlebook go in `Store/`, beside the App Store's.
- **The Data safety form** is filled in by Play's definitions. It declares what ML Kit collects, as its data disclosure page lists it for the features used. Sync to the person's own Drive is the other item to read carefully.
- **stadig.dev** gets the Play badges. Its privacy page gets an Android section:
  - ML Kit sends Google device information and performance metrics, and never photos, text or what you log;
  - Gemini Nano runs on the phone;
  - optional Google sync stores data in a hidden folder in your own Drive;
  - Health Connect data stays in the apps.

  The page's "no third-party code" and "no analytics" lines are reworded so they stay true on Android. This lands with the first Android release, not after it.
- **The README** says Android. Its platform line and diagram change.
- **Docs to update:**
  - `docs/android.md` (new): how Android maps to iOS, the Health Connect map, DEBUG and seeding;
  - `docs/architecture.md`;
  - `docs/building.md`;
  - `docs/ci-cd.md`;
  - `docs/testing.md`;
  - `docs/backup-format.md` (new);
  - `CLAUDE.md` and `CONTRIBUTING.md`, which keep in step;
  - `agent-docs/decisions.md`, which gets every "my call" in this document;
  - `CHANGELOG.md`.

## The order

Six phases (my call). Each gets its own implementation plan, branch and pull request.

0. **Foundation.** Answers every "the foundation phase confirms" in this document before anything is built on top.
   - The toolchain in `Scripts/build.sh` and CI.
   - SystemCore and LiftEngine compiling for Android, with their tests passing on an emulator.
   - The bridge with one real call from a Compose screen.
   - The app's size measured.
   - The Swift runtime on a real Wear OS watch. An emulator on an Apple-silicon Mac runs arm64, so it can't show what a watch runs.
   - The shared Drive folder across two clients.
   - `design/` with `Ink`, the numerals, the ruler and the card.

   It ends with a short report to the owner, who makes the go or no-go call on approach 1 either way (my call: it's the most expensive decision in the project). The report covers:
   - each check's result;
   - the download size the Swift adds to a phone app and a Wear app (Play delivers one ABI per device, so per ABI);
   - any bridge failures.

   The builder's recommendation goes with it. As a starting line, a no-go is any of these:
   - package tests that can't be made to pass on Android;
   - a bridge that can't carry a session's calls;
   - more than about 50 MB added to a phone app's download.

   On a no-go, the Kotlin port is the fallback.
1. **Stadig Lift for Android.** Phone first, then the wide layouts, Health Connect, widgets and the live notification. App-model logic moves into packages as each screen needs it.
2. **Stadig Lift for Wear OS.**
3. **Stadig Macro for Android.** Catalog asset packs, the camera, ML Kit, Gemini Nano, the meal plan, supplements and fasting.
4. **Stadig Macro for Wear OS.**
5. **Sync with Google and Android backups**, for both apps, with `docs/backup-format.md`.
6. **Play listings, the site and the README.** Then release.

Lift goes first because it's the smaller app (about 20,000 lines of screens against 31,000), it has no catalog, camera or model, and its Wear app is the one the Pixel Watch wearers would use. Sync comes late because it's optional, and both apps must exist before it means anything.

## Left to the builder

- The bridge's type mapping: generated types or JSON.
- SystemStore: split, or conditionals.
- The Kotlin formatter.
- The exact `Scripts/build.sh` command names.
- Sync's debounce and check intervals, and whether the sync files go incremental.
- The Health Connect type map.
- How a two-pass model read crosses the bridge.
- Which phone and Watch screens need which app-model moves.

Each goes in `agent-docs/decisions.md` when made.

## Risks

- **`swift-java` before 1.0.** An update may change generated code. Kept to the bridge layer.
- **Foundation on Android behaving differently** with dates, time zones and locales. Caught by running the package tests there.
- **App size.** The Swift runtime and Foundation's ICU data add tens of megabytes. Measured in phase 0.
- **The Swift runtime on Wear OS.** Checked in phase 0, with a fallback the owner signs off on.
- **Gemini Nano reads meals less well than Apple's model.** The review screen already makes a wrong match one tap to fix. Checked by hand.
- **Two apps' Drive clients not sharing one folder.** Checked in phase 0.
- **The shared signing key is a one-way choice** at the second app's first upload. Called out in the release steps.
- **A 600 MB catalog in an asset pack.** It must be a pack delivered as a file on disk (fast-follow), not one inside the APK, so SQLite can open it by path. Until it arrives, the app works with the USDA catalog, as iOS does without the catalogs.
