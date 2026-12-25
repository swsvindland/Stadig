// swift-tools-version: 6.2
import PackageDescription

/// The record contract every store of an app's records shares, with no database of its own and no
/// Apple-only framework: what a stored record is (`StoredRecord`, its migrations), the newest-wins
/// rules, the JSON coding, the backup file, CSV and the store's errors. `SystemStore` keeps them in
/// SwiftData and CloudKit; the Android build keeps them in SQLite.
let package = Package(
    name: "SystemRecords",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26), .visionOS(.v26)],
    products: [
        .library(name: "SystemRecords", targets: ["SystemRecords"]),
        .library(name: "CSQLite", targets: ["CSQLite"]),
        .library(name: "SQLiteStore", targets: ["SQLiteStore"]),
    ],
    dependencies: [.package(path: "../SystemCore")],
    targets: [
        .target(name: "SystemRecords", dependencies: ["SystemCore"]),
        // SQLite's public-domain amalgamation, unedited (Scripts/android.sh android_sqlite_update fetches it, pinned by
        // SHA3-256, and android_sqlite_check compares these files with their SHA-256 in CI), for Android and Linux only: the
        // Apple apps use the system's SQLite and never compile this.
        .target(
            name: "CSQLite",
            cSettings: [
                .define("SQLITE_ENABLE_FTS5"),
                .define("SQLITE_TEMP_STORE", to: "3"),
                .define("SQLITE_OMIT_LOAD_EXTENSION"),
                .define("SQLITE_DQS", to: "0"),
                .define("SQLITE_DEFAULT_WAL_SYNCHRONOUS", to: "1"),
                .define("SQLITE_OMIT_DEPRECATED"),
                // Warnings in SQLite's own source, which is never edited here; these two names are all clang finds in it.
                // They matter on the Mac too: `swift test` in this package compiles every target, this one included.
                // A package fetched by version couldn't use this one because of them (SwiftPM refuses unsafe flags
                // there). Everything here uses it by path, which may have them.
                .unsafeFlags(["-Wno-shorten-64-to-32", "-Wno-ambiguous-macro"]),
            ]),
        // RecordDatabase: the records in a SQLite file, for Swift on Android.
        .target(
            name: "SQLiteStore",
            dependencies: [
                "SystemRecords", "SystemCore",
                .target(name: "CSQLite", condition: .when(platforms: [.android, .linux])),
            ],
            linkerSettings: [.linkedLibrary("sqlite3", .when(platforms: [.macOS, .iOS, .watchOS, .visionOS]))]),
        .testTarget(
            name: "SystemRecordsTests",
            dependencies: ["SystemRecords", "SystemCore", "SQLiteStore", .target(name: "CSQLite", condition: .when(platforms: [.android, .linux]))]),
    ],
    swiftLanguageModes: [.v6]
)
