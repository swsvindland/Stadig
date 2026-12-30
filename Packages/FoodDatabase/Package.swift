// swift-tools-version: 6.2
import PackageDescription

/// The offline food catalog: USDA SR Legacy and FNDDS's restaurant foods bundled here, and Open
/// Food Facts when the app ships it. Read-only SQLite with FTS5, the search ranker, portion units,
/// barcodes and the nutrition label parser. Pure Swift over the system's SQLite (SQLite's own source on Android).
let package = Package(
    name: "FoodDatabase",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26), .visionOS(.v26)],
    products: [.library(name: "FoodDatabase", targets: ["FoodDatabase"])],
    dependencies: [.package(path: "../SystemCore"), .package(path: "../SystemRecords")],
    targets: [
        .target(
            name: "FoodDatabase",
            dependencies: ["SystemCore", .product(name: "CSQLite", package: "SystemRecords", condition: .when(platforms: [.android, .linux]))],
            resources: [.copy("Resources/usda.db"), .copy("Resources/ATTRIBUTION.md")],
            linkerSettings: [.linkedLibrary("sqlite3", .when(platforms: [.macOS, .iOS, .watchOS, .visionOS]))]),
        .testTarget(
            name: "FoodDatabaseTests",
            dependencies: ["FoodDatabase", .product(name: "CSQLite", package: "SystemRecords", condition: .when(platforms: [.android, .linux]))],
            // The made-up labels the scan's tests read, and that Android draws for its own reader.
            resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
