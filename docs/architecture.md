# Architecture

Stadig is two apps, Stadig Lift and Stadig Macro. Each is one multiplatform SwiftUI target for iPhone, iPad, the Mac and Apple Vision Pro, with a Watch app, and each is a thin shell over local Swift packages that hold all the logic.

The code keeps the names it started with: `Apps/LiftTrack`, `Apps/MacroTrack`, `LiftEngine`, `SystemCore` ("the System" was the family's working name). Anything a person reads says Stadig Lift and Stadig Macro.

## The packages

```mermaid
flowchart TB
  Lift["Stadig Lift<br/>Apps/LiftTrack"]
  Macro["Stadig Macro<br/>Apps/MacroTrack"]

  subgraph training["Training"]
    LiftEngine --> ExerciseLibrary
  end

  subgraph nutrition["Nutrition"]
    NutritionEngine
    FoodLogging --> NutritionEngine
    FoodLogging --> FoodDatabase
    MealPlanner --> NutritionEngine
    MealPlanner --> FoodDatabase
    FoodIntelligence --> FoodDatabase
  end

  subgraph shared["Both apps"]
    SystemStore --> SystemRecords
    HealthBridge --> SystemRecords
  end

  LiftEngine --> SystemRecords
  NutritionEngine --> SystemRecords
  FoodLogging --> SystemRecords
  MealPlanner --> SystemRecords
  Lift --> training
  Lift --> shared
  Macro --> nutrition
  Macro --> shared
  training --> SystemCore
  nutrition --> SystemCore
  shared --> SystemCore
```

| Package | What it holds |
|---|---|
| `SystemCore` | Shared models and every rule that must give the same answer everywhere, the stats both apps show (`StatsBoard`), the studies both cite (`SystemSources`) and what a phone's health data means (`HealthMath`: nights, daily averages, an intensity from a heart rate, and what a reading that was cut short says; `HealthChoice`; and for Health Connect `HealthStanding` and `HealthWorkoutType`) among them |
| `ExerciseLibrary` | 349 tagged exercises, substitutions, injury filtering, drills, the search each list of them uses, and what an exercise's page says of any of them (`ExerciseLabels`) |
| `SystemRecords` | The record contract with no Apple-only framework: `StoredRecord` and its migrations, the newest-wins rules (`RecordRules`), the JSON coding, the backup file, how it's laid out (`BackupLayout`) and read (`BackupReader`), CSV and the store's errors, the kinds and versions of the records both apps keep (life mode, profile, a day's scores), when a day's scores are worth saving (`ScoreHistory.recorded`), the shared files' keys, envelopes and rules (`SharedKey`, `SharedFiles`), what one app takes from the other where each has a folder of its own (`SharedExchange`, for Android), and ids made from text that are the same on every platform (`StableID`) |
| `SystemStore` | Each app's CloudKit-synced database (SwiftData, over `SystemRecords`), the shared App Group container (`SharedContainer`: the group, the file coordination and the news, over `SystemRecords`' files; and `FamilySync`, which carries it to the person's other devices), recording a day's scores in the database, backups |
| `HealthBridge` | HealthKit read and write, and the Watch's live workout session (over `SystemRecords`, for how a log says an error). What a reading means is `SystemCore`'s `Health/`, which Android uses too |
| `LiftEngine` | Stadig Lift's engine: gyms, generator, assessment, session planner, live session, analysis, Stadig Lift's record kinds, schema versions and migrations (over `SystemRecords`, so Swift on Android reads the same records), and the app model's rules, so the iOS `AppModel` and Android's `LiftApp` decide the same way: reading the records (`LiftReading`), block generation and today's plan (`LiftSnapshot`), onboarding's steps and what finishing saves, Today's hero, week and note (`TodayFacts`) and its rows, scores and next steps (`TodayRows`); the drafts behind the sheets for a life mode, an activity and a check-in (`LifeModeEditing`, `ActivityDraft`, `CheckInDraft`); what Plan shows and offers (`PlanFacts`) and an exercise's page, with the person's record on it and where it stands in the plan (`ExercisePage`, `ExerciseStanding`); what Progress, the history, a session's page and Body show (`ProgressFacts`, `HistoryFacts`, `SessionDetailFacts`, `BodyFacts`), how far each score has moved (`ScoreStandings`) and the size a progress photo is kept at (`PhotoRule`); how often the phone's health data is read, how far back, and which workouts come in and go out (`HealthWindows`, `HealthWorkouts`); and the live session's rules: its file and when a session left open is closed (`LiveSessionFile`, `SessionEnding`), the set in front and what a typed entry means (`SessionDraft`, `SessionEntry`, `HeatEntry`), the dock, set lines and session page (`DockFacts`, `SetLineFacts`, `SessionPageFacts`), the scoreboard and its tape (`BoardFacts`, `TapeFacts`), the summary's facts (`SummaryFacts`) and the sample lifter debug builds and shots use (`SampleLifter`) |
| `NutritionEngine` | Stadig Macro's engine: weight trend, maintenance, assessment, phase planner, check-ins, targets |
| `FoodDatabase` | The offline food catalogs (USDA, Open Food Facts), search, portions, barcodes, where the words of a label stand (`LabelText`) and what they say, a package read as it's filmed (`PackageScan`) and its label checked (`LabelReview`), and the NIH supplement label catalog with its Supplement Facts parser |
| `FoodLogging` | What Stadig Macro makes of the log and the catalog together: an entry from a food and an amount (`FoodEntries`), the foods a person eats and how much of each (`PersonalFoods`), the records of their own foods, favourites and corrections with the rules around them (`OwnFoods`, `FoodNumbers`), what a barcode turns out to be (`BarcodeLookup`), what a search for a supplement lists (`SupplementMatches`), the amount being set (`AmountDraft`), a quick add, what the composer reads in what's typed (`ComposerReading`), what Return logs of it (`ComposerSubmission`), the one-tap tiles (`ComposerTiles`), the drinks a tap logs (`QuickDrink`, `UsualDrinks`), the logger's words and list (`LoggerWords`, `LoggerList`), the one-tap food for a short nutrient or a week without anything fermented (`MicroFix`, `FermentedFix`), and a portion's vitamins and minerals (`PortionNutrients`). Not built for the Watch, which doesn't carry the catalog; what needs only the log is `NutritionEngine`'s |
| `FoodIntelligence` | Meal photos, descriptions and label photos through Apple's models; nutrients from the catalog |
| `MealPlanner` | A week of prep-friendly meals sized to the targets, the grocery list, a timed prep day, and the plan's stored record |

## Where code goes

- **One target per app, every platform.** Screens choose layouts by size class: compact keeps the iPhone design, and regular (iPad, the Mac, Vision Pro) gets the desktop one. Platform differences are spelled through `Platform/Adaptive.swift`, not scattered `#if`. Hardware a platform lacks (a camera, Pencil, Health on the Mac) gets that platform's substitute, never a dead control.
- **Logic lives in a package, with tests.** Rules, calculations, planning, parsing, anything with a right answer: the engine package for that app, or `SystemCore` when both apps must agree. Apps hold views, the app model, platform glue (Health, notifications, the camera, widgets) and DEBUG seeding.
- **No third-party dependencies**, in apps or packages. Apple frameworks only.
- **No server.** Each app's data is in its own database, synced through the person's private iCloud database. There are no accounts and no analytics.

## The repository

```
Packages/             Local Swift packages: all the logic, each with its own tests
Apps/<App>/           LiftTrack, MacroTrack: thin SwiftUI shells over the packages
  iOS/                The app for iPhone, iPad, the Mac and Vision Pro (one multiplatform target), one folder
                      per feature; Platform/Adaptive.swift spells what differs between platforms
  Tests/              The app's unit and integration tests (Swift Testing, hosted in the app)
  UITests/            UI tests of first run and the tabs, and the store screenshots
  Widgets/, Shared/   Widgets and Live Activities, and the snapshot they share with the app
  Watch/, WatchWidgets/   Stadig Lift's and Stadig Macro's Watch apps and their complications
  Records/            Stadig Macro's records that its iPhone and Watch apps both compile
  Catalogs/           Stadig Macro's bundled catalogs (not in git; see the README there)
  Config/             Info plists and entitlements (the Mac's in <App>-macOS.entitlements)
  ci_scripts/         What Xcode Cloud runs around each build (one line each, calling Scripts/xcode-cloud.sh)
  <App>.xcodeproj, <App>.xctestplan, <App>UI.xctestplan   Written by Scripts/generate-project.py: don't edit
Scripts/              build.sh (build, lint, test), generate-project.py, xcode-cloud.sh, the catalog builders
                      and fetch/publish scripts, the icon drawers
docs/                 How the apps work and how to build them
agent-docs/           The working notes coding agents keep: calls to check, and what was verified
Android/              Stadig on Android, in progress: the Gradle build, the bridge to the packages and the Compose
                      screens (below, and docs/android.md)
Site/                 stadig.dev, the marketing site (Astro; its own README)
Store/                The App Store listing and screenshots: a storeassets project per app and Watch app
.claude/              Skills and hooks for Claude Code sessions
.github/workflows/    GitHub Actions: lint and package tests on every push, the Android build, the site build
```

## Android (in progress)

Stadig Lift and Stadig Macro are coming to Android as Compose screens over the same packages, through a narrow bridge, so a rule is written once ([android.md](android.md) has the design's map and what's built). Kotlin holds screens, ViewModels and platform glue, never a rule: what an Android screen needs that the iOS app model works out moves into a package first. The packages build for Android unchanged but for a few `#if`s where Foundation differs there ([android.md](android.md#portability-notes)). So far SystemCore, SystemRecords, ExerciseLibrary, LiftEngine, NutritionEngine, FoodDatabase, FoodLogging and MealPlanner build and pass their tests on Android; the others come with Stadig Macro.

| Module | What it holds |
|---|---|
| `Android/bridge` | A Swift package with a library for each app: `LiftCore`, over LiftEngine, ExerciseLibrary, SystemCore and SystemRecords, is the coarse calls Stadig Lift's Kotlin makes (`LiftApp`: the store in `lift.sqlite`, onboarding, Today, Plan with the block it's planning, Progress, the history with a session in full, Body with the tape and the progress photos, an exercise's page and the live session with its file), and `MacroCore`, over NutritionEngine, FoodLogging, FoodDatabase, MealPlanner, SystemCore and SystemRecords, is Stadig Macro's. swift-java generates the Java for them. Not one of the eleven packages: no Apple app uses it. |
| `Android/swift`, `Android/macro/swift` | Build an app's half of the bridge (`LiftCore`, `MacroCore`) for each Android ABI and pack it with the Swift runtime, Foundation and ICU |
| `Android/swiftcall` | How both apps call Swift: the one Swift thread, a call's result, what failed and is still to be said (`AppProblem`), and the draft of a sheet that Swift answers for (`SheetEditor`) |
| `Android/sharing` | How the two apps read each other's shared files, and nobody else does: the provider, the reader and the link between them, in Kotlin alone |
| `Android/swiftkit-core` | The Java the generated classes call (arenas, errors), compiled from the pinned swift-java's source |
| `Android/design` | Stadig's components in Compose: `Ink`, the numerals, the ruler, the card |
| `Android/lift/shared` | What Stadig Lift's phone and Wear apps share: `LiftAppModel` over the bridge's Swift handle, the ViewModels, the contract's types, the strings |
| `Android/files` | Saving, sharing and taking in files, for both phone apps: no Swift in it, and no words |
| `Android/platform/alerts` | Alarms that are on time, the notification for what goes on, and word of a restart, for both phone apps: no Swift in it, and no words |
| `Android/platform/health` | What both phone apps read and write of Health Connect, handed over as it's read, and the rounds that do it: no Swift in it, and nothing decided but when |
| `Android/platform/widgets` | What a home screen widget is drawn with and when it's drawn again, for both phone apps, on Glance: no Swift in it, and no words |
| `Android/lift/app`, `Android/lift/wear` | Stadig Lift on a phone (onboarding, and Today, Plan and Progress as tabs with the session over them, on Navigation 3; and outside its window the session's notification, the rest's alarm, the widget and the icon's shortcut) and on a watch (the sample screen, for now) |
| `Android/macro/shared` | The same for Stadig Macro: `MacroAppModel`, the ViewModels, the contract's types, the strings |
| `Android/macro/app` | Stadig Macro on a phone |
| `Android/build-logic` | Gradle's convention plugins and the check that only allowed groups ship |

## How the apps talk to each other

Through the shared App Group container, which reaches the person's other devices through the family iCloud container (so Stadig Macro on the iPad sees what Stadig Lift wrote on the iPhone). Stadig Macro publishes the nutrition phase and day-by-day logging, and Stadig Lift publishes its training calendar, measurements and strength. Each publishes its stats, which either app can read merged with the other's.

[shared-container.md](shared-container.md) has the contract. Changing a published payload means a schema version bump and a migration test.

## Identifiers

The generator sets `DEVELOPMENT_TEAM` to `9HAG9PT8LJ` for every target.

| | Stadig Lift | Stadig Macro |
|---|---|---|
| Bundle ids | `dev.svindland.stadig.lift` (`.widgets`, `.watchkitapp`, `.watchkitapp.widgets`) | `dev.svindland.stadig.macro` (`.widgets`, `.watchkitapp`, `.watchkitapp.widgets`) |
| iCloud containers | `iCloud.dev.svindland.stadig.lift`, and the family's `iCloud.dev.svindland.stadig` | `iCloud.dev.svindland.stadig.macro`, and the family's |
| App Group | `group.dev.svindland.stadig`, shared by the whole family | same |
| URL scheme | `lifttrack://start` | `macrotrack://log`, `scan`, `camera`, `describe`, `quickadd`, `weigh`, `plan`, `supplements` |

Each bundle id covers the iPhone, iPad, Mac and Vision Pro builds. The ids moved under `dev.svindland.stadig` on 2026-10-18, before anything reached App Store Connect. Before that they were `dev.svindland.lifttrack`, `macrotrack` and `group.dev.svindland.system`. Health still treats samples from the old ids as the app's own (`AppModel.ownBundlePrefixes`).
