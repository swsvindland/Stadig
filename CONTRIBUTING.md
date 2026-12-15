# Contributing

Stadig Lift and Stadig Macro are one person's project, free software under the [GPL-3.0](LICENSE), and help is welcome: a bug report, a fix, a correction to the docs. This page is what a change needs before it's merged.

Much of the work here is done by coding agents, and they follow the same rules, written out in full in [CLAUDE.md](CLAUDE.md). It's a good checklist for people too; this page is the short version.

## Ways to help

- **A bug or an idea:** [open an issue](https://github.com/swsvindland/Stadig/issues/new). Say which app and version, the device and OS version, what you did, what you saw and what you expected. A screenshot helps. Without a GitHub account, use the form at [stadig.dev/support](https://stadig.dev/support).
- **A security problem:** don't open an issue. Report it privately, as [SECURITY.md](SECURITY.md) says.
- **A food or supplement whose numbers are wrong:** an issue or the support form, with the food's name and barcode if it has one.
- **A fix or a feature:** a pull request. For anything bigger than a bug fix, open an issue first. How the apps behave follows a design whose record is [docs/lift.md](docs/lift.md) and [docs/macro.md](docs/macro.md), so a new screen or rule starts as a conversation.

## Getting set up

You need Xcode 27 and nothing else.

```sh
git clone https://github.com/swsvindland/Stadig.git
cd Stadig
Scripts/build.sh test                    # every package's tests
open Apps/LiftTrack/LiftTrack.xcodeproj  # or Apps/MacroTrack/MacroTrack.xcodeproj
```

Simulator builds, and Mac builds through `Scripts/build.sh`, need no developer account. Launch a DEBUG build with `-inMemoryStore -seedSampleData` to see an app with data in it. [docs/building.md](docs/building.md) has the rest, including the optional food catalogs and building for your own devices.

Android (in progress, in `Android/`) needs more: a second Swift toolchain, the Swift SDK for Android, the Android SDK and NDK. `Scripts/build.sh android-doctor` says what's missing and how to get it, and [docs/android.md](docs/android.md) has the commands (`android-test`, `android-build`, `android-lint`, `android-connected` for the device tests, which fails when a module ran no tests or left no results, and the rest, and `android-shot <name> [args…]` for a screenshot of the debug build on the phone emulator, to look at a screen change; `SIZE=phone|foldable|tablet` puts it on the Pixel 9's, the fold's or the tablet's screen, as far as this checkout's emulator allows: its small screen holds a size to 1920 px a side, so the phone's height is cut).

## Where code goes

- **Logic lives in a package, with tests.** Rules, calculations, planning, parsing, anything with a right answer goes in the app's engine package (`LiftEngine`, `NutritionEngine`, …), or in `SystemCore` when both apps must agree. The apps hold views, the app model, platform glue (Health, notifications, the camera, widgets) and DEBUG seeding. [docs/architecture.md](docs/architecture.md) has what each package is for.
- **One target per app, every platform.** Screens choose a layout by size class, and platform differences are spelled in `Platform/Adaptive.swift`, not scattered `#if`. Hardware a platform lacks gets that platform's substitute, never a dead control.
- **No third-party dependencies**, in the apps or the packages. Apple frameworks only.
- **On Android**, what ships comes only from Google's libraries, Kotlin's and the Swift project's (`swift-java`); the build fails on any other Maven group. Kotlin holds screens and platform glue, never a rule. The platform's zlib, which LiftEngine links on Android and Linux only, counts as a platform library like libc. SQLite is the one other thing: compiled from its public-domain source (`CSQLite` in SystemRecords, pinned by size and SHA3-256 when downloaded; an integrity check of the committed files is carried to M2) for the Android and Linux builds only, as the spec allows, while Apple builds use the system's.
- **Never edit `*.xcodeproj`, schemes or `*.xctestplan` by hand.** Change `Scripts/generate-project.py` and run it; CI fails if they drift. New files in an app's folders need nothing.
- **What the two apps share is a contract.** Changing a payload in the shared container means a schema version bump and a migration test ([docs/shared-container.md](docs/shared-container.md)).

## How the code is written

- Swift 6 language mode with strict concurrency. App targets are `@MainActor` by default; heavy work runs off the main actor.
- State is `@Observable`, injected with `.environment`. No `ObservableObject` in new code.
- Screens are built from `Components/Stadig.swift` (the same file in both apps, so change both): the palette, the numerals, the ruler and the cards in [docs/design.md](docs/design.md).
- No force unwraps or `try!` on data from people, files, the network or the store. Errors that matter are logged or shown, not swallowed with `try?`.
- Dates: pass `now` and a `Calendar` in; never call `Date()` deep in logic.
- Interactive views get an `accessibilityIdentifier` and a readable accessibility label.
- Formatting is swift-format's (4 spaces, 150 columns): `Scripts/build.sh format` fixes it, `Scripts/build.sh lint` checks it.
- Comments say why, not what.

The full list is under "Swift and SwiftUI conventions" in [CLAUDE.md](CLAUDE.md).

## Names

- Anything a person reads (app text, the store listing, the site, the docs) says **Stadig Lift** and **Stadig Macro** (and **Stadig Premium**, the paid app, which is closed source and isn't in this repo), and Stadig for the family. Code keeps its older names (`Apps/LiftTrack`, `LiftEngine`), and identifiers (bundle IDs, the App Group, iCloud containers) never change.
- No other fitness brand's name, or the names of its programs, apps, coaches or methods, appears anywhere in the repo: code, comments, tests, docs, commit messages and pull requests. Say what the idea is in plain words. Published science by its authors' names (Mifflin–St Jeor) and the data sources the apps credit (USDA, Open Food Facts) are fine.

## Tests

- Swift Testing for everything but UI tests, which use XCTest.
- Engine behaviour gets package tests, with a simulated user when it plays out over weeks. App models are tested over an in-memory store.
- Tests are deterministic: fixed dates, seeded randomness.
- UI tests are few on purpose: first run, a walk through the tabs and the store screenshots. A new flow doesn't get a UI test; what it decides goes in a unit test.

[docs/testing.md](docs/testing.md) has the details.

## Before you open a pull request

- [ ] `Scripts/build.sh lint` is clean.
- [ ] No warnings: `STRICT=1 Scripts/build.sh test <Package>` for each package you changed, as CI runs it.
- [ ] The tests for what you changed pass: the package's tests for an engine change, and `Scripts/build.sh unit lift` or `unit macro` when an app's screens or model changed.
- [ ] A change to an app's screens builds for every platform it runs on (`Scripts/build.sh ios` or `macro` for the iPhone, `mac lift|macro`, `vision lift|macro`, and `watch` or `macro-watch` for a Watch app), and you've looked at it running.
- [ ] After changing targets, settings, Info.plist keys or packages, `python3 Scripts/generate-project.py` has run and what it wrote is committed.
- [ ] The docs say what changed: behaviour and DEBUG launch arguments in [docs/lift.md](docs/lift.md) or [docs/macro.md](docs/macro.md), new tests in [docs/package-tests.md](docs/package-tests.md), build changes in [docs/building.md](docs/building.md). "Docs to keep current" in [CLAUDE.md](CLAUDE.md) has the whole list.
- [ ] If someone using the app would notice the change, it has a line in [CHANGELOG.md](CHANGELOG.md) under Unreleased.

## Branches, commits and pull requests

- Branch from `main` as `feature/<topic>` or `fix/<topic>` (in a fork, if you don't have write access), and open the pull request against `main`.
- A commit's first line is a short summary, in the imperative, of what changed for the person using the app: "Keep what's typed in Log's composer when an iPad window narrows or widens". The body says why, and anything you didn't check.
- The pull request says what changed for the person using the app, why, and which tests and builds you ran and which you didn't. A screen that changed gets a screenshot.
- GitHub Actions lints, checks the generated projects and runs every package's tests with warnings as errors on every push, and builds and checks Android when Android or the packages change. Nothing on CI builds the Apple apps for a branch, so build them yourself before asking for a review.
- `main` is always shippable: every merge becomes an internal TestFlight build of both apps. Releases are cut from release branches ([docs/ci-cd.md](docs/ci-cd.md)).
- Changes to the website are in `Site/` ([Site/README.md](Site/README.md)).

## The changelog

[CHANGELOG.md](CHANGELOG.md) is written for the people who use the apps. A change they'd notice adds to Unreleased in the same pull request:

- Under the app's heading (Stadig Lift or Stadig Macro), then Added, Changed or Fixed. A change to both apps goes under each, in that app's words. A change to the build, CI or the repo that a contributor should know about goes under The project.
- One line, in plain words, for what the person sees, not how it's built: "Food logged for later in the day counts in that day's calories", not "`DayIntake` no longer filters by time". A headline feature leads with its name in bold.
- Leave out what nobody would notice: refactors, tests, docs.

When an app is released, its entries move from Unreleased into a heading of their own with the version and the day it reached the App Store, such as `## Stadig Lift 1.1 (2027-01-12)`. The `release` skill in `.claude/skills/` does this.

## Working with a coding agent

You're welcome to use one. [CLAUDE.md](CLAUDE.md) is its instructions ([AGENTS.md](AGENTS.md) points other tools at it), and `.claude/skills/` has step-by-step skills for building, testing, running an app, adding a feature, reviewing and committing. Read what it writes as you'd read your own: the pull request is yours.

## Licence

Stadig is under the [GNU General Public License, version 3](LICENSE). By opening a pull request you agree that your contribution is licensed under the same terms. Don't add code, text, images or data you can't license that way; the food data's sources and their terms are in [ATTRIBUTION.md](Packages/FoodDatabase/Sources/FoodDatabase/Resources/ATTRIBUTION.md). The exercise drawings in `Scripts/exercise-drawings` are under CC BY-SA 4.0 instead, and so is any you change or add: [theirs](Scripts/exercise-drawings/ATTRIBUTION.md) lists each one.
