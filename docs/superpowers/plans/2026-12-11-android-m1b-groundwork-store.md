# Stadig on Android, M1b: groundwork for the store — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Swift on Android keeps each app's records in a SQLite file, with the same rows, migrations and newest-wins reading as SwiftData's `RecordRow`. FoodDatabase's catalog runs there too. The Apple apps behave exactly as before.

**Architecture:**
- **A new package, `SystemRecords`.** SystemStore's platform-free record contract moves into it: `StoredRecord`, record coding and migrations, the newest-wins rules, `SystemJSON`, the backup file, CSV and `SystemStoreError`. SystemStore re-exports it, so the apps change nothing.
- **Two more targets in `SystemRecords`.**
  - `SQLiteStore` holds `RecordDatabase`, a SQLite store with `RecordStore`'s API and rules.
  - `CSQLite` is SQLite's public-domain amalgamation, compiled only for Android and Linux. Apple builds keep the system's SQLite.
- **Record conformances move out of the apps.** Lift's go into LiftEngine. Profile and life mode, which both apps use, go into SystemRecords.
- **The bridge.** It opens a `LiftStore` at a path Kotlin gives it, and saves and reads a finished session through it.

**Tech Stack:** Swift 6.4.3 (Xcode's toolchain on the Mac; the Swift SDK for Android), SQLite 3.55.0 (amalgamation), swift-java 0.7.0 (JNI), Kotlin 2.5.0 with kotlinx.serialization (from M1a), GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-11-android-design.md`. These sections bind this part:
- Constraints: the dependency rule on Android;
- "Swift on Android": which packages come along;
- "Data on one device";
- "Backups and the move to the SaaS".

Also read the master plan, `docs/superpowers/plans/2026-12-11-android-apps.md`.

**M1 is two parts.** M1a, `2026-12-11-android-m1a-groundwork-bridge.md`, comes first. This part uses its `SwiftThread`, `DeviceZone`, `BridgeResult`, `BridgeProblem`, `BridgeJson`, the contract-file pattern and `android-connected`.

## Global Constraints

From the master plan, verbatim:
- Names people read say "Stadig Lift" and "Stadig Macro". No other fitness brand's name appears anywhere.
- No third-party dependencies. The Apple apps use Apple frameworks only. What ships on Android is Google's libraries, Kotlin's and the Swift project's (`stadig.allowed-groups` enforces it), plus the platform's zlib.
- Every rule, calculation, plan, parse or recommendation lives in a Swift package, with tests. When an iOS app model holds logic that Android needs, the logic moves into the package first, and the iOS app then uses it from there. The Apple apps' behaviour doesn't change, and their unit tests keep passing.
- Changing a published shared payload means a schema bump and a migration test (`docs/shared-container.md`).
- Every user-visible Android string goes in `strings.xml`.
- Interactive elements get `Modifier.testTag` with the iOS identifier.
- Dates pass `now`, `today` and the zone in. Foundation never reads `TimeZone.current` in an Android process until M1's fix lands.
- No reporting: no analytics, crash reporters or ads.

From the spec, for this part:
- The spec's dependency rule on Android (the owner's call) allows exactly one exception: "SQLite, compiled from its public-domain source for the Swift side on Android only, because Android's own SQLite can't be reached from native code. The Apple builds keep using the system's SQLite."
- "FoodDatabase compiles with SQLite built in for Android, and a small logging shim where it uses `os`."
- "SystemStore's platform-free parts come along… SwiftData, CloudKit, `FamilySync` and `notify` stay Apple-only."
- "Whether SystemStore splits into two packages or uses conditionals is the builder's call. Prefer the split if the conditionals sprawl."
- "Each app's database. A SQLite file holding the same rows as SwiftData's `RecordRow` (`kind`, `uuid`, `updatedAt`, `schemaVersion`, `payload`, `tombstone`), written by the Swift side. Same records, same migrations, same newest-wins reading."
- "Android writes and reads the same backup file iOS does (`BackupFile`, format `system-backup`, version 1), from the same Swift code. A backup from Android restores on iOS, and the other way round. That gets a test."
- "Auto Backup doesn't carry the database."
- The package tests run on an Android emulator too, not only on the Mac.
- Kotlin never decodes a record payload and never calculates anything.
- Errors become a small set of typed results the screens can show, never a crash.
- Each move out of an iOS app is a refactor with no change in behaviour. Identifiers never change: record kinds and schema versions included.

From CLAUDE.md:
- Swift 6 strict concurrency. Zero warnings. `Scripts/build.sh lint` clean.
- Swift Testing. Deterministic tests.
- No `*.xcodeproj` edits by hand; `python3 Scripts/generate-project.py` writes them.
- A package added means:
  - the table and diagram in `docs/architecture.md`;
  - the same diagram and the count in `README.md`;
  - the count in `CLAUDE.md`'s first paragraph;
  - the Xcode Cloud file filters in `docs/ci-cd.md`.
- Commits go through this worktree's own index, with explicit paths only. End every commit message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Rulings this part proposes

Task 7 writes these into `agent-docs/decisions.md`, each with what it costs if wrong.

- **M1.8 The store is SQLite's amalgamation under a Swift `RecordDatabase`.**
  - It is SQLite 3.55.0, compiled from its public-domain source into a `CSQLite` target, only for Android and Linux. Linux is there because CI's host lists the tests for the count check.
  - The spec allows exactly this. The planning brief said bundling it was forbidden; the spec wins (see the report).
  - Rejected:
    - a Kotlin-driven store over `android.database.sqlite`: Swift can't call Kotlin, so control would invert, and there would be no FTS5 for M5;
    - androidx `sqlite-bundled`: reachable only from Kotlin;
    - files of JSON: no transactions.
- **M1.9 SystemStore splits**, into `SystemRecords` (platform-free, with `SQLiteStore` and `CSQLite` targets) and SystemStore (SwiftData, CloudKit, the shared container, FamilySync). Conditionals would cover most of SystemStore's files and its tests.
- **M1.10 Record conformances live in packages.**
  - Lift's go in LiftEngine. Profile and life mode go in SystemRecords.
  - Macro's own stay in the app until Macro's milestone.
  - A test pins every kind and schema version.
- **M1.11 `RecordDatabase` throws where `RecordStore` logs.** A failed save on Android reaches the screen as `BridgeProblem.Storage`. iOS is unchanged.
- **M1.12 The database lives in `noBackupFilesDir`**, because the spec keeps it out of Auto Backup. Its name is `lift.sqlite`, and `macro.sqlite` later.
- **M1.13 `StadigLogger` in SystemCore.**
  - On Apple platforms it is `os.Logger`.
  - On Android it writes to the Android log, and on Linux to stderr.
  - Values print only with `privacy: .public`, as `os` does in release builds.

## Review Focus

1. **An app upgraded with old records.**
   - A row at an older record schema reads migrated, and stays as it was until the record is saved.
   - A row at a newer schema is left out of reads, is never overwritten, and still goes into a backup.
   - A database file from a newer app is refused and left untouched.
   - On iOS, every kind and schema version stays what it was.
   - Tests: Task 3's `RecordDatabaseUpgradeTests`, Task 4's `RecordKindsTests`, and Task 6's `aNewerDatabaseIsReportedNotOpened`.
2. **A save interrupted mid-transaction.** Nothing of it is written, the store reopens, and the next save works. Tests: Task 3's `aFailedCommitWritesNothing` and `reopensAfterARolledBackSave`.
3. **A catalog missing on first launch.** FoodDatabase without `off.db`, or with a path that isn't there, searches what it has and doesn't crash, on the emulator too. Test: Task 5's `aMissingCatalogSearchesWhatIsThere`.
4. **A backup that crosses platforms.** iOS to Android and back gives the same records, deletions and versions. Test: Task 3's `RecordDatabaseParityTests.backupsCrossBothWays`.
5. **A session finished in one zone and read in another.** It stays on the day it was done. Test: Task 6's `aSessionFinishedInTokyoStaysOnItsDay`.

## Files this part touches

| Area | Files |
|---|---|
| New package | `Packages/SystemRecords/` (`Package.swift`; `Sources/SystemRecords/*`; `Sources/SQLiteStore/*`; `Sources/CSQLite/{sqlite3.c,include/sqlite3.h}`; `Tests/SystemRecordsTests/*`) |
| SystemStore | `Package.swift`; `Sources/SystemStore/{StoredRecord,RecordStore,SystemJSON,Backup,CSVTable,SystemStoreError}.swift` (moved or trimmed); `Tests/SystemStoreTests/RecordDatabaseParityTests.swift` |
| SystemCore | `Sources/SystemCore/Foundation/StadigLogger.swift`, `Package.swift` (liblog on Android) |
| LiftEngine | `Package.swift`, `Sources/LiftEngine/StoredRecords.swift`, `Tests/LiftEngineTests/{RecordKindsTests,RecordMigrationTests}.swift` |
| FoodDatabase | `Package.swift`, `Catalog/SQLite.swift`, `API.swift`, `Tests/FoodDatabaseTests/Support.swift`, `CatalogTests.swift` |
| Apps | delete `Apps/LiftTrack/iOS/App/StoredRecords.swift`; trim `Apps/MacroTrack/Records/MacroRecords.swift`; generated projects |
| Bridge | `Android/bridge/Package.swift`, `Sources/LiftCore/{LiftStore,HistoryScreen,SampleSession,SampleSession+Store}.swift`, `Tests/LiftCoreTests/*`, `Contract/history-screen.json` |
| Android | `:swift` (`build.gradle.kts` `swiftSources`, `Bridge.kt`, `SwiftProcess.kt`), `:lift:shared` (`HistoryScreen.kt`, tests), `:lift:app` (`LiftApplication.kt`, `LiftStoreDeviceTest.kt`), `:lift:wear` (`WearApplication.kt`) |
| Scripts, CI, generator | `Scripts/android.sh`, `Scripts/android-versions.env`, `Scripts/generate-project.py`, `.gitattributes` |
| Docs | `docs/architecture.md`, `README.md`, `CLAUDE.md`, `CONTRIBUTING.md` (if it gives the count), `docs/android.md`, `docs/ci-cd.md`, `docs/package-tests.md`, `docs/shared-container.md` (where the record contract now lives) |

---

### Task 1: `SystemRecords` — SystemStore's record contract, platform-free

A move with no change in behaviour. RecordStore's newest-wins decisions become named rules that `RecordDatabase` will share. RecordStore's 34 tests and the apps' tests pass unchanged.

**Files:**
- Create: `Packages/SystemRecords/Package.swift`, using the new-package skill's shape:
  - platforms: the four Apple ones;
  - dependency: SystemCore;
  - product and target `SystemRecords`;
  - test target `SystemRecordsTests`.
- Move with `git mv`, then trim, into `Packages/SystemRecords/Sources/SystemRecords/`:
  - `StoredRecord.swift`: the protocol only. `RecordRow`, `RecordStoreSchemaV1` and `RecordStoreMigrationPlan` stay in SystemStore, in a new `RecordRow.swift`.
  - `RecordVersion.swift`: `RecordVersion`, `RecordCoding`, `RecordOrder` and `RowKey`, from `StoredRecord.swift` and `RecordStore.swift:798-819`.
  - `SystemJSON.swift`: without `storeLog`, which moves to `RecordStore.swift`.
  - `Backup.swift`, `CSVTable.swift`, `SystemStoreError.swift`.
- Create: `Packages/SystemRecords/Sources/SystemRecords/RecordRules.swift`
- Modify:
  - `Packages/SystemStore/Package.swift`: the dependency `.package(path: "../SystemRecords")`, plus `"SystemRecords"` in the target's dependencies.
  - `Sources/SystemStore/RecordStore.swift`: its decisions go through `RecordRules`.
  - a new `Sources/SystemStore/Exports.swift`: `@_exported import SystemRecords`, with a comment saying why: the apps and tests keep importing SystemStore alone.
- Test: `Packages/SystemRecords/Tests/SystemRecordsTests/{RecordRulesTests,RecordCodingTests,BackupFileTests}.swift`, with a `Fixtures.swift` holding a copy of SystemStoreTests' `Lift` record (v2, with its v1 migration). These are new. They are the moved types' tests that run without SwiftData, so on Android too. SystemStoreTests stays as it is.
- Modify:
  - `Scripts/generate-project.py`: add `"SystemRecords"` to `LIFT_PACKAGES`, `MACRO_PACKAGES` and the Macro Watch's list (line 333), then run it.
  - `docs/architecture.md`, `README.md`, `CLAUDE.md` and `CONTRIBUTING.md`: "nine" becomes "ten", with a row and a diagram node.
  - `docs/ci-cd.md`: add `Packages/SystemRecords` to both apps' Xcode Cloud file filters. Tell the owner (Task 7) that the workflows in App Store Connect need the same.
  - `docs/shared-container.md` and `docs/package-tests.md`.

**Interfaces:**
- Produces (SystemRecords). Everything that was internal and that RecordStore now reaches across a module becomes `public`, with a doc comment:
  ```swift
  public protocol StoredRecord                                    // unchanged
  public struct RecordVersion: Sendable, Equatable { public var kind, uuid, updatedAt, schemaVersion, payload, deleted; public init(...); public func precedes(_ other: RecordVersion) -> Bool }
  public enum RecordCoding { public static func decode<T: StoredRecord>(_: T.Type, payload: Data, schemaVersion: Int, decoder: JSONDecoder) throws -> T }
  public struct RecordOrder { public init(_ version: RecordVersion); public func comesBefore(_ other: RecordOrder) -> Bool }
  public struct RowKey: Hashable { public var kind: String; public var uuid: UUID; public init(kind:uuid:) }
  extension Date { public var wholeMilliseconds: Int64; public init(wholeMilliseconds: Int64); public var roundedToMilliseconds: Date }
  extension BackupRecord { public init(_ version: RecordVersion) }   extension RecordVersion { public init(_ record: BackupRecord) }
  public enum RecordRules {
      /// The version that speaks for a record among its copies (CloudKit may deliver two): the greatest by `precedes`.
      public static func newest(_ versions: some Sequence<RecordVersion>) -> RecordVersion?
      public enum SaveDecision: Equatable, Sendable { case write, olderThanStored, newerSchemaStored }
      /// A save is ignored when older to the millisecond (a save in a deletion's own millisecond wins), or when a live copy has a newer schema.
      public static func save(_ incoming: RecordVersion, over current: RecordVersion?, knownSchema: Int) -> SaveDecision
      /// Whether a delete has anything to do: some copy is live or still holds a payload.
      public static func needsTombstone(_ copies: [RecordVersion]) -> Bool
      /// A tombstone's stamp: now, or a millisecond past the last edit when that is later.
      public static func deletionStamp(now: Date, after current: RecordVersion) -> Date
      /// An imported version replaces the stored one only when the stored one precedes it.
      public static func importReplaces(_ incoming: RecordVersion, over current: RecordVersion?) -> Bool
      /// A backup's order: kind, then updatedAt, then the id's string.
      public static func backupOrder(_ a: RecordVersion, _ b: RecordVersion) -> Bool
  }
  ```
- `RecordStore` keeps its public API and its log messages. Its `newest(_ rows:)`, its save check (the lines from `if let current` to `continue`), its delete guard and stamp, the `restore` check and the `backupRecords` sort each call the rule.
- Consumed by: Tasks 3, 4 and 6.

- [ ] **Step 1: Write the rule tests** (`RecordRulesTests`). They use fixed dates: `let t = Date(wholeMilliseconds: 1_781_000_000_000)`.
  - `newestPicksByMillisecondThenDeletionThenSchemaThenBytes`: four pairs, one for each tiebreak in `precedes`, and `newest([]) == nil`.
  - `anOlderSaveIsIgnored`: an incoming version at `t - 1 ms` over `t` gives `.olderThanStored`.
  - `aSaveInADeletionsMillisecondWins`: incoming live at `t` over a tombstone at `t` gives `.write`.
  - `aNewerSchemaIsNotOverwritten`: incoming v2 over a live v3 at `t - 1` gives `.newerSchemaStored`, and over a deleted v3 gives `.write`.
  - `aDeletionStampsPastTheLastEdit`:
    - `deletionStamp(now: t, after: v@t+5ms) == t+6ms`;
    - `deletionStamp(now: t+10ms, after: v@t) == t+10ms`.
  - `deletingNothingDoesNothing`:
    - `needsTombstone([])` is false;
    - `needsTombstone([tombstone with empty payload])` is false;
    - `needsTombstone([live])` is true;
    - `needsTombstone([tombstone, live])` is true.
  - `anImportReplacesOnlyOlder`: equal versions give false, an older incoming gives false, a newer one true, and nil true.
  - `backupOrderSortsByKindThenTimeThenID`.

  And the moved types:
  - `RecordCodingTests.migratesStepByStep`: a v1 `Lift` payload decodes at v2 with its migrated field.
  - `RecordCodingTests.refusesANewerSchema`: a v3 payload throws `.newerRecordSchema(kind: Lift.kind, stored: 3, known: 2)`.
  - `BackupFileTests.refusesWhatIsNotABackup`: `{}` throws `.notABackup`.
  - `BackupFileTests.refusesANewerFormat`: `formatVersion: 2` throws `.backupFromNewerVersion(formatVersion: 2)`.
  - `BackupFileTests.payloadsEmbedAsJSON`: an encoded backup holds the payload as an object, not base64, and decodes back to the same bytes.
- [ ] **Step 2: Run them and check that they fail.** `cd Packages/SystemRecords && swift test`. Expected: a compile error, because `RecordRules` isn't defined.
- [ ] **Step 3: Move and implement.**
  - Do the moves with `git mv` so history follows, then implement `RecordRules`.
  - Point RecordStore at the rules. Line for line, the decisions must read the same; a reviewer compares them side by side.
- [ ] **Step 4: Check the new package has no Apple-only imports.** `grep -rn "^import" Packages/SystemRecords/Sources/SystemRecords` → only `Foundation` and `SystemCore`.
- [ ] **Step 5: Run the checks.**
  - `STRICT=1 Scripts/build.sh test SystemRecords` → all pass.
  - `STRICT=1 Scripts/build.sh test SystemStore` → 92 tests pass, unchanged (34 + 17 + 14 + 12 + 7 + 4 + 2 + 2).
  - `Scripts/build.sh android-packages SystemRecords` → builds for the three ABIs.
  - `python3 Scripts/generate-project.py && git status --short Apps` → only the two projects change.
  - `Scripts/build.sh unit lift`, then `Scripts/build.sh unit macro` → TEST SUCCEEDED, each.
  - `Scripts/build.sh ios`, `watch`, `macro` and `macro-watch`; `mac lift`, `mac macro`, `vision lift` and `vision macro` → BUILD SUCCEEDED, no warnings.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 6: Commit** the moves, the new files, the generated projects and the docs, all by explicit path. Message: "Split SystemStore's record contract into SystemRecords, with newest-wins as named rules".

Apple:
- `unit lift`, `unit macro`.
- Builds: `ios`, `watch`, `macro`, `macro-watch`, `mac lift`, `mac macro`, `vision lift`, `vision macro`.
- A look in the running apps comes at the gate.

---

### Task 2: SQLite for Swift on Android, and a logger that runs there

**Files:**
- Create: `Packages/SystemRecords/Sources/CSQLite/sqlite3.c` and `Sources/CSQLite/include/sqlite3.h`. These are the 3.55.0 amalgamation, unedited.
- Modify: `Packages/SystemRecords/Package.swift`. Add a target and a product `CSQLite`, with these `cSettings`:
  - `.define("SQLITE_ENABLE_FTS5")`
  - `.define("SQLITE_TEMP_STORE", to: "3")`
  - `.define("SQLITE_OMIT_LOAD_EXTENSION")`
  - `.define("SQLITE_DQS", to: "0")`
  - `.define("SQLITE_DEFAULT_WAL_SYNCHRONOUS", to: "1")`
  - `.define("SQLITE_OMIT_DEPRECATED")`
- Modify: `Scripts/android-versions.env`:
  - `SQLITE_VERSION=3.55.0`
  - `SQLITE_AMALGAMATION_URL=https://sqlite.org/2026/sqlite-amalgamation-3550000.zip`
  - `SQLITE_AMALGAMATION_SHA3=d1ae05ff834bde94ce8d795034d3727ea12fae09711b96703539ba580b824214`
  - `SQLITE_AMALGAMATION_SIZE=3076745`
- Modify: `Scripts/android.sh`:
  - new `android_sqlite_update`, which downloads, checks size and SHA3-256, and unpacks `sqlite3.c` and `sqlite3.h` into place;
  - `SystemRecords` added to `android_packages`'s and `android_test`'s defaults;
  - `android_test_one` pushes a `tmp` folder and runs the runner with `TMPDIR=<dir>/tmp`. Android has no `/tmp`, and Foundation's temporary directory reads `TMPDIR`.
- Modify: `.gitattributes` (it exists): add `Packages/SystemRecords/Sources/CSQLite/** linguist-vendored -diff`.
- Create: `Packages/SystemCore/Sources/SystemCore/Foundation/StadigLogger.swift`
- Modify: `Packages/SystemCore/Package.swift`: `linkerSettings: [.linkedLibrary("log", .when(platforms: [.android]))]` on the SystemCore target.
- Test:
  - `Packages/SystemRecords/Tests/SystemRecordsTests/SQLiteTests.swift`. The test target gains the dependency `"CSQLite"` with `.when(platforms: [.android, .linux])`.
  - `Packages/SystemCore/Tests/SystemCoreTests/StadigLoggerTests.swift`.
- Modify: `docs/android.md` ("What may ship": SQLite's version, flags, and how to update it), `docs/package-tests.md`.

**Interfaces:**
- Produces: the module `CSQLite`, which has SQLite's C API. Swift reaches SQLite this way everywhere:
  ```swift
  #if canImport(SQLite3)
  import SQLite3
  #else
  import CSQLite
  #endif
  ```
  `SQLite3` exists on every Apple SDK and nowhere else, so Apple builds never compile `CSQLite`. A target that uses it depends on `CSQLite` with `.when(platforms: [.android, .linux])`, as LiftEngine's `CZlib` does.
- Produces (SystemCore):
  ```swift
  #if canImport(os)
  public typealias StadigLogger = os.Logger
  #else
  public struct StadigLogger: Sendable {
      public init(subsystem: String, category: String)
      public func debug(_ message: StadigLogMessage); func info(_:); func notice(_:); func error(_:); func fault(_:)
  }
  public struct StadigLogMessage: ExpressibleByStringInterpolation { var text: String }  // appendInterpolation(_ value: some Any, privacy: StadigLogPrivacy = .auto)
  public enum StadigLogPrivacy: Sendable { case auto, `public`, `private` }
  #endif
  ```
  - `.auto` follows `os`: integers, floating-point numbers and Bools print, and anything else prints `<private>`. `.public` always prints.
  - Android: `__android_log_write` (`import android_apis.log`) with the tag `subsystem/category`; the priorities are DEBUG, INFO, INFO, ERROR and FATAL.
  - Linux: one line to stderr.
  - Callers write `privacy: .public` on every platform.

- [ ] **Step 1: Write the failing tests.**
  - `SQLiteTests`, with the `#if canImport(SQLite3)` import:
    - `hasFullTextSearch`: an in-memory db; `CREATE VIRTUAL TABLE t USING fts5(x)`, insert "lifting heavy things", and `MATCH 'heavy'` returns 1 row.
    - `theVendoredBuildIsTheOneChosen`. Inside the body, `#if !canImport(SQLite3)`:
      - `String(cString: sqlite3_libversion()) == "3.55.0"`;
      - `sqlite3_compileoption_used` is 1 for each of "ENABLE_FTS5", "TEMP_STORE=3", "OMIT_LOAD_EXTENSION", "DQS=0", "DEFAULT_WAL_SYNCHRONOUS=1" and "OMIT_DEPRECATED".

      `#else`, it expects `sqlite3_libversion_number() / 1_000_000 == 3`.

      The `#if` goes inside the test body, never around the `@Test`, so the test count is the same everywhere: `android_test_one` compares it with the host's.
  - `StadigLoggerTests`:
    - `privacyFollowsOS`, off Apple only and compiled in the body: `StadigLogMessage("\(42) \("secret") \("shown", privacy: .public)").text == "42 <private> shown"`.
    - On Apple it checks that `StadigLogger(subsystem: "test", category: "test")` builds and logs.
- [ ] **Step 2: Check that they fail where they matter.** `Scripts/build.sh android-packages SystemRecords` → fails: no such module `CSQLite`. On the Mac they already pass, because Apple's SQLite has FTS5. That is expected.
- [ ] **Step 3: Fetch SQLite.** Run `Scripts/android.sh android_sqlite_update`.
  - The download needs network access (sqlite.org).
  - The function checks SHA3-256 with `python3 -I -c 'import hashlib,sys;print(hashlib.sha3_256(open(sys.argv[1],"rb").read()).hexdigest())'` against the env file. A mismatch deletes the download and fails.
  - Expected: the two files are in place, and `head -c 200 sqlite3.h` names 3.55.0.
- [ ] **Step 4: Implement** `StadigLogger`, the manifests, the scripts and `.gitattributes`.
- [ ] **Step 5: Check that C compiles clean.** `cd Packages/SystemRecords && swift build --target CSQLite 2>&1 | grep -c "warning:"` → 0.
  - If clang warns, silence that warning by name in `cSettings` (`.unsafeFlags(["-Wno-…"])`; SwiftPM allows it for local packages), with a comment.
  - Never edit `sqlite3.c`.
- [ ] **Step 6: Run the checks.**
  - `STRICT=1 Scripts/build.sh test SystemRecords` and `STRICT=1 Scripts/build.sh test SystemCore` → pass.
  - `Scripts/build.sh android-packages SystemCore SystemRecords` → builds for the three ABIs.
  - `Scripts/build.sh android-test SystemCore SystemRecords` → both "as the host lists", under both zones, with the SQLite tests among them.
  - `Scripts/build.sh lint` → clean. swift-format skips C.
  - `Scripts/build.sh unit lift` and `unit macro` → TEST SUCCEEDED. SystemCore changed, though not on Apple; this confirms it.
- [ ] **Step 7: Commit** with the message "Compile SQLite's public-domain source for Swift on Android, and give SystemCore a logger that runs there". The amalgamation is in its own commit's file list, so review can skip it.

Apple:
- `unit lift`, `unit macro`.
- Builds: none beyond them, because Apple compiles neither new piece. The typealias makes `StadigLogger` `os.Logger`.

---

### Task 3: `RecordDatabase` — the records in a SQLite file

**Files:**
- Create: `Packages/SystemRecords/Sources/SQLiteStore/RecordDatabase.swift`, `SQLiteConnection.swift`
- Modify: `Packages/SystemRecords/Package.swift`
  - Add the target and product `SQLiteStore`. Its dependencies are `"SystemRecords"` and `.target(name: "CSQLite", condition: .when(platforms: [.android, .linux]))`, plus `linkerSettings: [.linkedLibrary("sqlite3", .when(platforms: [.macOS, .iOS, .watchOS, .visionOS]))]`.
  - The test target gains `"SQLiteStore"`.
- Modify: `Packages/SystemRecords/Sources/SystemRecords/SystemStoreError.swift`. Add these cases, with `errorDescription` in the file's voice:
  - `case database(code: Int32, message: String)`: "The data couldn't be read or saved."
  - `case newerDatabase(stored: Int, known: Int)`: "This data was saved by a newer version of the app. Update the app to open it."

  Apps never switch on this enum (checked at planning: `grep -rn "case .storeUnavailable" Apps` → none).
- Test: `Packages/SystemRecords/Tests/SystemRecordsTests/RecordDatabaseTests.swift`, `RecordDatabaseUpgradeTests.swift`
- Test: `Packages/SystemStore/Tests/SystemStoreTests/RecordDatabaseParityTests.swift`. SystemStore's test target gains `.product(name: "SQLiteStore", package: "SystemRecords")`.
- Modify: `docs/android.md` (the store: file, table, rules, what throws), `docs/package-tests.md`

**Interfaces:**
- Produces (SQLiteStore):
  ```swift
  /// One app's records in a SQLite file: RecordStore's rows, rules and API, for Swift on Android (and any platform
  /// without SwiftData). Not thread-safe: one caller at a time (the bridge's Swift thread).
  public final class RecordDatabase {
      public static let fileVersion = 1                       // PRAGMA user_version
      public init(url: URL) throws(SystemStoreError)          // creates the file and table, or opens them; a newer user_version throws .newerDatabase and leaves the file alone
      public static func inMemory() throws(SystemStoreError) -> RecordDatabase
      public func all<T: StoredRecord>(_ type: T.Type) throws(SystemStoreError) -> [T]
      public func deletedIDs<T: StoredRecord>(_ type: T.Type) throws(SystemStoreError) -> Set<UUID>
      public func get<T: StoredRecord>(_ type: T.Type, id: UUID) throws(SystemStoreError) -> T?
      public func save<T: StoredRecord>(_ records: [T]) throws(SystemStoreError)
      @discardableResult public func insert<T: StoredRecord>(_ records: [T]) throws(SystemStoreError) -> [T]
      public func delete<T: StoredRecord>(_ type: T.Type, ids: some Collection<UUID>, now: Date) throws(SystemStoreError)
      public func eraseAll() throws(SystemStoreError)
      public func exportBackup(app: AppID, created: Date) throws(SystemStoreError) -> Data
      public func importBackup(_ data: Data, app: AppID) throws(SystemStoreError) -> BackupSummary
      var nextCommitFailure: SystemStoreError?                 // tests: the next commit rolls back and throws this
  }
  ```
- The file:
  ```sql
  CREATE TABLE record (kind TEXT NOT NULL, uuid TEXT NOT NULL, updatedAt INTEGER NOT NULL, schemaVersion INTEGER NOT NULL,
                       payload BLOB NOT NULL, tombstone INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (kind, uuid)) WITHOUT ROWID;
  ```
  - `updatedAt` is whole milliseconds, and `uuid` is `uuidString`.
  - `journal_mode=WAL` for files, `synchronous=NORMAL`, `busy_timeout=2000`.
  - The table and `user_version = 1` are written in one transaction.
- Rules, all from `RecordRules`:
  - **Reads** drop tombstones, sort by `RecordOrder`, and decode through `RecordCoding`. A record that won't decode, or has a newer schema, is logged with `StadigLogger(subsystem: "dev.svindland.stadig", category: "records")` and left out, as RecordStore does.
  - **`save`** stamps `updatedAt.roundedToMilliseconds`, runs `RecordRules.save` per record, and upserts. The whole batch is one transaction: all or nothing.
  - **`delete`** writes tombstones stamped by `deletionStamp(now:after:)`, with the payload cleared.
  - **`importBackup`** checks the app (`.backupFromOtherApp`) and applies `importReplaces`, in one transaction. It writes no shared files; that is the content provider's job, in a later milestone. Say so in the doc comment.
  - **`exportBackup`** writes every row, tombstones included, in `backupOrder`, with an empty `shared`, through `SystemJSON.encoder(pretty: true)`.
- Errors:
  - every SQLite failure is `.database(code:message:)`, with `sqlite3_errmsg`'s text;
  - a newer file is `.newerDatabase`;
  - backup errors are as `BackupFile(data:)` throws them;
  - nothing traps.

- [ ] **Step 1: Write the failing tests.** Use the `Lift` fixture from Task 1 and `let t = Date(wholeMilliseconds: 1_781_000_000_000)`.
  - `RecordDatabaseTests`:
    - `savesAndReadsNewestFirst`
    - `anOlderSaveIsIgnored`
    - `aDeleteIsATombstone`: gone from `all`, present in `deletedIDs`, `get` is nil, and the backup holds `deleted: true` with no payload.
    - `aSaveInADeletionsMillisecondWins`
    - `insertReturnsWhatWasStored`: dates come back at millisecond precision.
    - `aFailedCommitWritesNothing`: set `nextCommitFailure = .database(code: 13, message: "full")`, then save three records. It throws that error, `all` is unchanged, and the next save works.
    - `reopensAfterARolledBackSave`: on a file in `FileManager.default.temporaryDirectory/<UUID>/records.sqlite`, a failed commit, then `nil` the database, reopen it at the same URL, and expect `all` unchanged.
    - `eraseAllEmptiesEveryKind`
    - `aBackupFromAnotherAppIsRefused`
  - `RecordDatabaseUpgradeTests` writes rows the way an older or newer app would. It uses `importBackup` with crafted `BackupRecord`s at any schema version, so no test-only SQL is needed.
    - `anOlderRowReadsMigrated`: a v1 `Lift` row reads with its v2 field filled in, and the row in the exported backup still says `schemaVersion: 1`.
    - `aNewerRowIsLeftOutAndKept`:
      - a v3 row is left out of `all`, and `get` is nil;
      - `save` of a v2 record over it (at a later time) leaves it at v3;
      - the export still holds it.
    - `aNewerFileIsRefusedAndUntouched`:
      1. Make a file, then set `PRAGMA user_version = 2` through a raw connection (the `SQLiteConnection` helper, internal, `@testable`).
      2. `RecordDatabase(url:)` throws `.newerDatabase(stored: 2, known: 1)`.
      3. The file's bytes are unchanged (compare `Data(contentsOf:)` before and after).
    - `aFileWithoutTheTableGetsIt`: an empty SQLite file at `user_version` 0 opens, and reads as empty.
  - `RecordDatabaseParityTests` (SystemStore, `@MainActor`, `memoryStore()` beside `RecordDatabase.inMemory()`). Records are stamped in 2096 (`Date(wholeMilliseconds: 4_000_000_000_000)`), so both stores stamp a tombstone at "the last edit + 1 ms", whatever the real clock says.
    - `sameWritesReadTheSame`. Apply this script to both stores:
      1. save a and b;
      2. save an older a;
      3. delete b;
      4. save b again in its tombstone's millisecond;
      5. save c, then delete it;
      6. import a backup holding a v1 row d and a v3 row e.

      Then compare: `all(Lift.self)`, `deletedIDs(Lift.self)`, `get` of each id, and the decoded `BackupFile.records` of each store's export (ignoring `created`). All equal.
    - `backupsCrossBothWays`:
      - RecordStore's export, imported into an empty RecordDatabase, exports the same records.
      - That export, imported into an empty RecordStore, exports the same records again.
      - The summaries agree.
- [ ] **Step 2: Run them and check that they fail.** `cd Packages/SystemRecords && swift test` → a compile error.
- [ ] **Step 3: Implement** `SQLiteConnection` (prepare, bind, step and finalize over the C API; `sqlite3_errmsg` into `.database`; `SQLITE_TRANSIENT` as `unsafeBitCast(-1, to: sqlite3_destructor_type.self)`, as FoodDatabase does) and `RecordDatabase`.
- [ ] **Step 4: Run the checks.**
  - `STRICT=1 Scripts/build.sh test SystemRecords` → pass.
  - `STRICT=1 Scripts/build.sh test SystemStore` → 92 + 2 pass.
  - `Scripts/build.sh android-packages SystemRecords` → builds.
  - `Scripts/build.sh android-test SystemRecords` → "as the host lists", under both zones. The file tests run in the pushed `TMPDIR`.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Commit** with the message "Add RecordDatabase: RecordStore's rows and rules in a SQLite file, for Swift on Android".

Apple: none. The apps don't link `SQLiteStore`, and SystemStore's change is in its tests only.

---

### Task 4: The record conformances move into the packages

The kinds, schema versions and migrations that only the apps held today. Android needs them for "same records, same migrations". This is an iOS refactor with no change in behaviour.

**Files:**
- Create: `Packages/LiftEngine/Sources/LiftEngine/StoredRecords.swift`. These are the twelve Lift conformances from `Apps/LiftTrack/iOS/App/StoredRecords.swift`, unchanged but for dropping `@retroactive` and `nonisolated`, which are package defaults. The header comment comes along.
- Create: `Packages/SystemRecords/Sources/SystemRecords/ProfileRecords.swift`, with `LifeModeRecord` (life-mode, 2) and `ProfileRecord` (profile, 1), comments kept.
- Delete: `Apps/LiftTrack/iOS/App/StoredRecords.swift`.
- Modify: `Apps/MacroTrack/Records/MacroRecords.swift`. Remove its `LifeModeRecord` and `ProfileRecord` conformances; Macro's own stay (Macro's milestone moves them).
- Modify: `Packages/LiftEngine/Package.swift`: add `.package(path: "../SystemRecords")`, and `"SystemRecords"` in LiftEngine's dependencies.
- Modify: `Android/swift/build.gradle.kts`: add `Packages/SystemRecords/**` to `swiftSources`, so a change there rebuilds LiftCore.
- Test: `Packages/LiftEngine/Tests/LiftEngineTests/RecordKindsTests.swift`, `RecordMigrationTests.swift` (the latter needs `SQLiteStore` in LiftEngine's test target: `.product(name: "SQLiteStore", package: "SystemRecords")`)
- Test: `Packages/SystemRecords/Tests/SystemRecordsTests/ProfileRecordsTests.swift`
- Modify: `docs/lift.md` and `docs/macro.md`, where they say the conformances live in the app; `docs/architecture.md`, LiftEngine's row (it now depends on SystemRecords).

**Interfaces:**
- Consumes: `StoredRecord`, `RecordDatabase` (Tasks 1 and 3).
- Produces: `LiftSettings`, `Gym`, `Mesocycle`, `SessionRecord`, `ActivityRecord`, `MeasurementRecord`, `ProgressPhoto`, `MobilityRecord`, `BenchmarkRecord`, `WeekAnswers`, `LifeModeRecord` and `ProfileRecord` are `StoredRecord` wherever LiftEngine or SystemRecords is imported. That includes the bridge.

- [ ] **Step 1: Write the pinning tests.**
  - `RecordKindsTests.liftKindsAndVersionsNeverChange`, a table:
    - settings 2, gym 1, mesocycle 2, session 1, activity 1, measurement 2, photo 1, mobility 1, benchmark 1, week 1;
    - from SystemRecords: life-mode 2, profile 1;
    - all kinds distinct.

    Each line is `#expect(LiftSettings.kind == "settings" && LiftSettings.schemaVersion == 2)`, and so on.
  - `ProfileRecordsTests.kindsAndVersionsNeverChange`: life-mode 2 and profile 1.
  - `RecordMigrationTests`, through `RecordDatabase.inMemory()` and `importBackup` of hand-written v1 JSON payloads:
    - `settingsV1GainsNoFocus`: a v1 `settings` payload (no `focus`) reads with `focus == []`.
    - `measurementV1HipsBecomeGlutes`: a v1 `measurement` with `measurements.hipsCm = 98` reads with `glutesCm == 98` and `hipsCm == nil`.
    - `aSessionRoundTripsWithItsZone`: a `SessionRecord` with `timeZoneID: "Asia/Tokyo"` saved and read back is equal, to the millisecond.
- [ ] **Step 2: Run them and check that they fail.** `cd Packages/LiftEngine && swift test --filter "RecordKindsTests|RecordMigrationTests"` → compile errors (`LiftSettings` isn't a `StoredRecord` here).
- [ ] **Step 3: Move the conformances.** Delete the Lift app's file (`git rm`), trim Macro's, and regenerate (`python3 Scripts/generate-project.py`; synchronized folders need nothing).
- [ ] **Step 4: Run the checks.**
  - `STRICT=1 Scripts/build.sh test LiftEngine`, `test SystemRecords` and `test SystemStore` → pass.
  - `Scripts/build.sh unit lift` → TEST SUCCEEDED. `BackupAndMigrationTests` passes unchanged.
  - `Scripts/build.sh unit macro` → TEST SUCCEEDED. `DataTests` passes unchanged.
  - `Scripts/build.sh ios`, `watch`, `macro`, `macro-watch`, `mac lift`, `mac macro`, `vision lift`, `vision macro` → BUILD SUCCEEDED, no warnings.
  - `Scripts/build.sh android-packages LiftEngine` and `android-test LiftEngine` → as the host lists.
  - `STRICT=1 Scripts/build.sh android-bridge-test` and `Scripts/build.sh android-build` → pass.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Commit** with the message "Move Stadig Lift's record kinds and migrations into LiftEngine, and the shared ones into SystemRecords".

Apple:
- `unit lift`, `unit macro`.
- Builds: all eight.
- Both apps get a look at the gate, including an upgrade over old data.

---

### Task 5: FoodDatabase on Android

**Files:**
- Modify: `Packages/FoodDatabase/Package.swift`
  - Add the dependency `.package(path: "../SystemRecords")`.
  - Add the target dependency `.product(name: "CSQLite", package: "SystemRecords", condition: .when(platforms: [.android, .linux]))`.
  - `linkerSettings: [.linkedLibrary("sqlite3", .when(platforms: [.macOS, .iOS, .watchOS, .visionOS]))]`.
- Modify: `Sources/FoodDatabase/Catalog/SQLite.swift`
  - the `#if canImport(SQLite3)` import;
  - `import os` goes;
  - `catalogLog` becomes a `StadigLogger`, with the same subsystem and category.
- Modify: `Sources/FoodDatabase/API.swift`: `static var bundledUSDA: URL?` (internal): `Bundle.module.url(forResource: "usda", withExtension: "db")`, used by `standard()`.
- Modify: `Tests/FoodDatabaseTests/Support.swift`: `Catalogs.usdaURL = FoodCatalog.bundledUSDA!` replaces the `#filePath` path, so it is found wherever the test bundle is. A missing bundle is a programmer error in a test.
- Test: `Tests/FoodDatabaseTests/CatalogTests.swift`
- Modify: `Scripts/android.sh` (`FoodDatabase` in both default lists), `docs/android.md` (the Portability notes: FoodDatabase builds and passes there), `docs/architecture.md`'s Android paragraph ("So far …")

**Interfaces:**
- Consumes: `CSQLite`, `StadigLogger` (Task 2).
- Produces: FoodDatabase builds and passes its tests on Android. `FoodCatalog(usda:off:region:)` takes paths on disk, as M5's asset-pack catalog needs.

- [ ] **Step 1: Write the failing test.** `CatalogTests.aMissingCatalogSearchesWhatIsThere`:
  - `FoodCatalog(usda: Catalogs.usdaURL, off: URL(fileURLWithPath: "/nonexistent/off.db"), region: "us")` returns results for "chicken breast";
  - `FoodCatalog(usda: URL(fileURLWithPath: "/nonexistent/usda.db"), off: nil, region: "us").search("chicken")` is empty;
  - neither crashes.

  On the Mac it passes today. Its job is the emulator.
- [ ] **Step 2: Check that it fails on Android.** `Scripts/build.sh android-packages FoodDatabase` → fails on `import SQLite3` (no such module).
- [ ] **Step 3: Implement** the manifest, import and logger changes, and `bundledUSDA`.
- [ ] **Step 4: Run the checks.**
  - `STRICT=1 Scripts/build.sh test FoodDatabase` → pass, with the same count plus 1.
  - `Scripts/build.sh android-packages FoodDatabase` → builds for the three ABIs.
  - `Scripts/build.sh android-test FoodDatabase` → "as the host lists" under both zones. The OFF suites are skipped and counted, as SystemCore's skipped tests were.
    - If the Linux host can't build a test that uses a Darwin-only API, change the test to Foundation API that runs on both. Never `#if` out an `@Test`.
    - If a search ranks differently on Android (ICU, the locale's collation), that is a real finding: fix it in FoodDatabase, not in the test, and record it in docs/android.md's Portability notes.
  - `Scripts/build.sh unit macro` → TEST SUCCEEDED.
  - `Scripts/build.sh macro`, `macro-watch`, `mac macro`, `vision macro` → BUILD SUCCEEDED, no warnings.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 5: Commit** with the message "Build FoodDatabase for Android over the vendored SQLite, with its log through StadigLogger".

Apple:
- `unit macro`.
- Builds: `macro`, `macro-watch`, `mac macro`, `vision macro`.
- Not needed: Lift (it doesn't link FoodDatabase).

---

### Task 6: The bridge keeps a finished session in `lift.sqlite`

The first real store call, end to end: a finished sample session is saved through `RecordDatabase` in the app's `noBackupFilesDir`, and read back as a history screen. It proves the store, the zone and the error mapping on a device, at both API levels in CI.

**Files:**
- Create: `Android/bridge/Sources/LiftCore/LiftStore.swift`, `HistoryScreen.swift`, `SampleSession+Store.swift`
- Modify: `Android/bridge/Package.swift`: add `.package(path: "../../Packages/SystemRecords")` and `.product(name: "SQLiteStore", package: "SystemRecords")`.
- Modify: `Android/bridge/Sources/LiftCore/SampleSession.swift`. `LiftCoreError` gains `case storage(String)` and `case newerData`.
- Create: `Android/bridge/Contract/history-screen.json`
- Test: `Android/bridge/Tests/LiftCoreTests/LiftStoreTests.swift`, and `ContractTests.swift` (one test for the history file)
- Modify: `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/Bridge.kt`: `problem()` maps `STORAGE` to `Storage` and `NEWERDATA` to `NewerData`.
- Create: `Android/swift/src/main/kotlin/dev/svindland/stadig/swift/SwiftProcess.kt`
- Modify: `LiftApplication.kt`, `WearApplication.kt`. Both call `SwiftProcess.start(this)` in place of `DeviceZone.start(this)`; `SwiftProcess.start` calls it.
- Create: `Android/lift/shared/src/main/kotlin/dev/svindland/stadig/lift/shared/HistoryScreen.kt`
- Test: `Android/lift/shared/src/test/.../ContractTest.kt` (the history file), `Android/lift/app/src/androidTest/kotlin/dev/svindland/stadig/lift/LiftStoreDeviceTest.kt`
- Modify: `docs/android.md` (where the database lives and why; `SwiftProcess`)

**Interfaces:**
- Produces (LiftCore, public, so jextract generates them):
  ```swift
  /// Stadig Lift's records on this device. One per process, used on the bridge's Swift thread.
  public final class LiftStore {
      public init(path: String) throws(LiftCoreError)               // .newerData for a newer file; .storage otherwise
      public func historyJSON() throws(LiftCoreError) -> String     // HistoryScreen
  }
  extension SampleSession {
      /// Saves the session as finished (LiveSession.record, in the zone it was started in) and returns the history after it.
      public func finish(into store: LiftStore, nowMillis: Int64) throws(LiftCoreError) -> String
  }
  ```
  - Internal DTOs:
    - `struct HistoryScreen: Codable, Equatable { var sessions: [HistoryRow] }`
    - `struct HistoryRow: Codable, Equatable { var id: String; var title: String; var day: String; var sets: Int }`
  - `day` is `SessionRecord.day.iso`, in the session's own zone. `sets` is `record.sets.count`. Sessions run newest first.
  - `SampleSession` keeps its start zone in order to pass it to `record(feedback:now:timeZone:)`.
  - jextract 0.7.0 in JNI mode takes a Swift class as a parameter: swift-java's `Samples/SwiftJavaExtractJNISampleApp` has `decorate(_ object: MySwiftClass)`, in the bridge's `.build/checkouts`.
- Produces (Kotlin):
  - `object SwiftProcess { fun start(context: Context) }`. It sets `Os.setenv("TMPDIR", context.cacheDir.path, true)`, then calls `DeviceZone.start(context)`, before Swift loads.
  - `fun liftStorePath(context: Context): String = File(context.noBackupFilesDir, "lift.sqlite").path`, in `:swift`.
  - `@Serializable data class HistoryScreen(val sessions: List<HistoryRow>)` and `@Serializable data class HistoryRow(val id: String, val title: String, val day: String, val sets: Int)`.
- M1b builds no history screen. M2 does.

- [ ] **Step 1: Write the Swift tests.**
  - `LiftStoreTests`, over a file in the temporary directory:
    - `aFinishedSessionIsKept`: run a sample session to completion, then `finish`. The returned history has one row with the session's title and `sets` equal to the session's total. A new `LiftStore` at the same path reads the same JSON.
    - `aSessionKeepsTheDayItWasDoneOn`: started in `"Asia/Tokyo"` at 1_781_035_200_000 and finished an hour later, its row's `day` is `"2026-06-10"`, while the process's `TZ` is America/Los_Angeles (`setenv` plus `systemZoneChanged()`, restored after).
    - `aNewerFileIsNewerData`: a `user_version` 2 file gives `.newerData`.
    - `anUnopenablePathIsStorage`: `/nonexistent/dir/lift.sqlite` gives `.storage`.
  - `ContractTests.historyScreenMatchesTheContract`: the same pattern as M1a's, with a two-row fixture.
- [ ] **Step 2: Run them and check that they fail.** `STRICT=1 Scripts/build.sh android-bridge-test` → a compile error.
- [ ] **Step 3: Implement the Swift side**, and write the contract file with `UPDATE_CONTRACT=1`. Then `STRICT=1 Scripts/build.sh android-bridge-test` → pass.
- [ ] **Step 4: Write the Kotlin tests.**
  - `ContractTest`: `historyScreenDecodes` and `historyEncodingGivesTheContractBack`.
  - `LiftStoreDeviceTest`. Each test uses its own file under `noBackupFilesDir` and deletes it after. Calls run on `SwiftThread.dispatcher`.
    - `aFinishedSessionIsInTheHistoryAfterReopening`: through `BridgeResult`s, every one `Ok`, strictly decoded.
    - `aSessionFinishedInTokyoStaysOnItsDay`: `DeviceZone.apply("Asia/Tokyo")`, then start, run and finish the session; then `DeviceZone.apply("America/Los_Angeles")` and reopen. The row's day is `"2026-06-10"`. Afterwards, apply the phone's zone again.
    - `aNewerDatabaseIsReportedNotOpened`:
      1. Make the file with the platform's own SQLite: `SQLiteDatabase.openOrCreateDatabase(file, null).use { it.version = 2 }`. This is test code only. It also checks that the two SQLites agree on the file format.
      2. Opening it gives `Failed(NewerData)`.
      3. The file's length and bytes are unchanged.
    - `theAppPointsTMPDIRAtItsCache`: `Os.getenv("TMPDIR") == context.cacheDir.path`.
- [ ] **Step 5: Implement the Kotlin side.** `Bridge.kt` mapping, `SwiftProcess`, `liftStorePath`, `HistoryScreen.kt`, and both Application classes.
- [ ] **Step 6: Run the checks.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-gradle :lift:shared:testDebugUnitTest` → pass.
  - `Scripts/build.sh android-connected` → pass, the four new device tests among them.
  - The Wear device test (`ANDROID_SERIAL=$(Scripts/android.sh android_serial wear) Scripts/build.sh android-gradle :lift:wear:connectedDebugAndroidTest`) → pass.
  - `Scripts/build.sh lint` → clean.
- [ ] **Step 7: Commit** with the message "Keep a finished session in Stadig Lift's own SQLite file on Android, and read it back as history".

Apple: none.

---

### Task 7: The M1b gate

**Files:**
- Modify: `agent-docs/decisions.md`: an entry, "Android M1b: groundwork for the store", with rulings M1.8–M1.13. Each gives what was decided, why, and what it costs if wrong.
- Modify: `agent-docs/verification.md`: what ran, what was looked at, what wasn't run.
- Check, and fix anything missed:
  - `docs/android.md`, `docs/architecture.md`, `README.md` (count and diagram), `CLAUDE.md` (count; `android-test`'s package list in Commands);
  - `CONTRIBUTING.md`, `docs/building.md`, `docs/ci-cd.md` (Xcode Cloud filters), `docs/package-tests.md`, `docs/lift.md`, `docs/macro.md`, `docs/shared-container.md`.
  - No CHANGELOG line: nothing someone using the Apple apps sees changed.

- [ ] **Step 1: Swift.**
  - `Scripts/build.sh lint` → clean.
  - `STRICT=1 Scripts/build.sh test` → every package passes, SystemRecords among them.
  - `STRICT=1 Scripts/build.sh android-bridge-test` → pass.
- [ ] **Step 2: Android.**
  - `Scripts/build.sh android-build` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-lint` → BUILD SUCCESSFUL.
  - `Scripts/build.sh android-packages` → the six default packages, three ABIs.
  - `Scripts/build.sh android-test`: SystemCore, ExerciseLibrary, LiftEngine, NutritionEngine, SystemRecords and FoodDatabase, with both probe passes → every package as the host lists, under both zones.
  - `Scripts/build.sh android-connected` and the Wear device test → pass.
  - `Scripts/build.sh android-size` → record the APK sizes next to M1a's, in `agent-docs/verification.md`. SQLite adds about 1 MB per ABI.
- [ ] **Step 3: Apple.**
  - `Scripts/build.sh unit lift` and `unit macro` → TEST SUCCEEDED.
  - `Scripts/build.sh ios`, `watch`, `macro`, `macro-watch`, `mac lift`, `mac macro`, `vision lift` and `vision macro` → BUILD SUCCEEDED, no warnings.
- [ ] **Step 4: An upgrade over old data, in the running apps** (the `run-app` skill). For each app, on this checkout's iPhone simulator:
  1. Build `origin/main` in a scratch worktree (`git worktree add $TMPDIR/stadig-m1b-base origin/main`).
  2. Install it, and launch once with the DEBUG seeding arguments but without the in-memory store (each app's doc lists them), so the seeded records land on disk.
  3. Then build this branch, install it over the top, and launch with no arguments.
  4. Check that History, the week, settings and the profile read as before. Take a screenshot of each into `.superpowers/sdd/2026-12-11-android-apps/m1b-shots/`.
  5. Remove the scratch worktree, then run `Scripts/build.sh prune`.
- [ ] **Step 5: Review.**
  - A whole-part review of the M1b commits (superpowers:requesting-code-review).
  - Have it compare `RecordStore`'s decisions before and after Task 1, and check that no Apple target compiles `CSQLite`: `grep -c sqlite3.c` in an iOS build log is 0.
  - Fix what it finds.
- [ ] **Step 6: Commit the docs**, with explicit paths. Message: "Record M1b's rulings and checks".
- [ ] **Step 7: Push and watch CI.**
  - `git push origin claude/android-apps`.
  - `gh run watch <id> --exit-status` for ci.yml and android.yml on the head.
  - Then `gh workflow run android.yml --ref claude/android-apps`, and watch that run.
  - Expected: green everywhere. That includes the `packages` job (SystemRecords on macOS), `build` (the six packages for three ABIs, including the Linux host's `swift test list` for SystemRecords and FoodDatabase), and both emulator legs, with `LiftStoreDeviceTest` at API 31.
- [ ] **Step 8: Report.** Give the head commit, the green run ids, the APK sizes, what wasn't run and why, the rulings, and the owner's items:
  - the Xcode Cloud workflows' file filters, which are set in App Store Connect;
  - ruling M1.8, against the planning brief's premise.
