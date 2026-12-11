# Stadig on Android: both apps in one run

> **For agentic workers:** this is the run's master plan. Each milestone below gets its own detailed plan in this folder (`2026-12-11-android-m<N>-<topic>.md`), written just before it runs by a planning agent that reads the code as it stands then, and executed with superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Stadig Lift and Stadig Macro on Android phones, foldables, tablets and Chromebooks, and on Wear OS, at parity with the Apple apps, with optional Google Drive sync. All of it lands on `main`.

**Architecture:** as in the spec. The Swift packages run on Android, compiled with the Swift SDK for Android. Kotlin and Compose screens call them through `Android/bridge` (swift-java jextract, JNI). Kotlin holds views, the Android app model, and platform glue (Health Connect, notifications, CameraX, widgets, the Data Layer, Drive). Every rule stays in Swift.

**Tech stack:** the phase 0 foundation, all pinned in `Scripts/android-versions.env` and `Android/gradle/libs.versions.toml`.
- Swift 6.4.3 and the Swift SDK for Android, with NDK r30.
- swift-java 0.7.0.
- AGP 9.5.3, Kotlin 2.5.0, Compose BOM 2026.09.00, Wear Compose 1.7.2.

Added as each milestone needs them, Google's libraries only:
- Health Connect, CameraX, ML Kit, ML Kit GenAI (Gemini Nano), Glance widgets, the Wear Data Layer and Health Services;
- Play services identity and authorization;
- Play Asset Delivery.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. Phase 0's results and its "Phase 1, in order" list are in `agent-docs/android-foundation-report.md`.

## How the run goes (the owner's call, 2026-12-11)

- **One run, no stops between milestones.** The owner said "Yes, go" to building both apps in one run, landing on `main`, with no pull requests.
  - Plans aren't held for review. They're committed here for the record.
  - Product calls made along the way go in `agent-docs/decisions.md` and the run's final summary, each with what it costs if wrong.
- **Work happens on `claude/android-apps`.** That branch is pushed so GitHub's CI checks it.
- **A milestone reaches `main` only when all of these hold:**
  - its whole-milestone review is clean;
  - CI is green on the branch;
  - the Apple apps still build.

  Then `git push origin HEAD:main`, as a fast-forward. Merge `origin/main` first if it moved.
- **Push to `main` only at those points.** Every push to `main` starts Xcode Cloud archives of both apps, whatever changed (`docs/ci-cd.md`), and its monthly hours are limited.
- **What the owner must do by hand stays the owner's:**
  - the Google account sign-in;
  - the Cloud project;
  - Play Console;
  - a real watch;
  - a phone with Gemini Nano;
  - installing SDK packages.

  Each is built against emulators and test stand-ins, then listed in `agent-docs/verification.md` as pending with exact steps.
- **The quality bar is the same as phase 0:**
  - CLAUDE.md's rules hold;
  - zero warnings;
  - Lint `warningsAsErrors` and ktlint clean;
  - `Scripts/build.sh lint` clean;
  - every package's tests pass on the Mac and on the Android emulator;
  - screens are looked at on an emulator (phone, and the wide sizes where they apply);
  - test tags match iOS identifiers.

## Global constraints

- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere.
- No third-party dependencies. The Apple apps use Apple frameworks only. What ships on Android is Google's libraries, Kotlin's and the Swift project's (`stadig.allowed-groups` enforces it), plus the platform's zlib.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. When an iOS app model holds logic that Android needs, the logic moves into the package first, and the iOS app then uses it from there. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Changing a published shared payload means a schema bump and a migration test (`docs/shared-container.md`).
- Every user-visible Android string goes in `strings.xml`.
- Interactive elements get `Modifier.testTag` with the iOS identifier.
- Dates pass `now`, `today` and the zone in. Foundation never reads `TimeZone.current` in an Android process until M1's fix lands.
- No reporting: no analytics, crash reporters or ads.

## Milestones, in order

Each milestone builds on the ones before it. A milestone too big for one plan of about 12 tasks is split into parts (M2a, M2b, …), each with its own plan, run and review. It still reaches `main` as one milestone, or part by part where each part works on its own.

1. **M1: Groundwork.** The report's phase 1 list, items 1–11:
   - time zones (set `TZ` from the phone's zone, plus a probe with `TZ` unset);
   - resources (ExerciseLibrary's catalog, and FoodDatabase by path);
   - `Format.load` and set numbering moved into LiftEngine;
   - the `Prompt`↔`SetPrompt` contract test;
   - an API 31 emulator run;
   - the remaining items.

   Also:
   - the bridge's type-mapping decision (generated types or JSON), applied;
   - the on-device store (each app's SQLite record store, written by Swift, with the same rows, migrations and newest-wins reading as SwiftData's `RecordRow`);
   - the commit hashes in the phase 0 docs, which a history rewrite made stale.
2. **M2: Stadig Lift on phones.** Every Lift screen at the compact width, built from the iOS screens (`Apps/LiftTrack`):
   - onboarding;
   - Today and the session;
   - the rest timer;
   - history and records;
   - the program and plan;
   - exercises;
   - settings;
   - backups to a file.

   It also needs:
   - the app model in Kotlin over the bridge;
   - the shared container through a content provider;
   - Android's manners: edge-to-edge, predictive back, bottom sheets, snackbars and the share sheet.
3. **M3: Stadig Lift on wide screens, with Health Connect, widgets and the live notification.**
   - Medium and expanded layouts from the iPad and Mac designs: a navigation rail, a sidebar, foldables that keep state, and Chromebook keyboard, hover and right-click.
   - The Health Connect type map.
   - Glance widgets that match `Apps/LiftTrack/Widgets`.
   - The rest timer as an ongoing notification, and a Live Update on Android 16 and later.
4. **M4: Stadig Lift on Wear OS.**
   - The Watch app's screens (`Apps/LiftTrack/Watch/Views`).
   - The session runs in Swift on the watch.
   - The Data Layer carries what WatchConnectivity carries.
   - Rest by heart rate through Health Services.
   - Tiles and complications.
5. **M5: Stadig Macro on phones and wide screens** (`Apps/MacroTrack`).
   - Today and logging.
   - The catalogs, as asset packs.
   - The camera: CameraX, with ML Kit barcode and text.
   - Gemini Nano through ML Kit GenAI where the device has it, disclosed; everything works without it.
   - The meal plan, supplements, fasting and weigh-ins.
   - Health Connect, widgets, the fast's live notification, and the wide layouts.
   - The shared container with Lift.
6. **M6: Stadig Macro on Wear OS.**
   - Today, logging, the fast, weigh-ins and complications.
   - The watch keeps its own Swift record store and catches up over the Data Layer, with newest-wins merging.
   - The phone relays what the watch reads from Lift.
7. **M7: Sync with Google, and backups.**
   - The optional sign-in in Settings, for both apps.
   - Drive `appDataFolder` sync, as in the spec.
   - Android's backup rules.
   - `docs/backup-format.md`, a versioned contract the owner's SaaS can import from.
8. **M8: Finish.**
   - Docs: `docs/android.md`, `docs/lift.md`, `docs/macro.md`, `docs/architecture.md`, `docs/testing.md`, CLAUDE.md and CONTRIBUTING.md.
   - The README's Android lines.
   - The owner's hand-check list.
   - A whole-run review.

   The Play listing, the site and release stay with the owner (the spec's phase 6), since they publish.

## Each milestone's gate

Before a milestone's commits go to `main`:
- **Swift:** `Scripts/build.sh lint`, and `Scripts/build.sh test` for every package it touched.
- **Android:** `Scripts/build.sh android-build`, `android-lint`, and `android-test` on the arm64 emulator.
- **Apple apps:**
  - `Scripts/build.sh unit lift` and/or `unit macro`, for any app whose package or model changed;
  - builds for iOS, Watch, Mac and visionOS, for any app whose package changed.
- **Emulators:** the new screens looked at on one, with screenshots kept in the run's workspace and what was checked written into `agent-docs/verification.md`.
- **Docs:** each app's doc, `docs/android.md`, and `agent-docs/decisions.md` updated as the milestone changes things.
- **CI:** green on the branch's head.
