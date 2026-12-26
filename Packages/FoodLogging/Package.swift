// swift-tools-version: 6.2
import PackageDescription

/// What Stadig Macro makes of the food log and the food catalog together: an entry from a food and an
/// amount, the foods a person eats and how much of each, their own foods and the numbers they
/// corrected, the amount being set, and a quick add. What
/// needs only the log is NutritionEngine's, where the Watch app and the widgets can have it. This
/// isn't built for watchOS: the Watch app doesn't carry the catalog.
let package = Package(
    name: "FoodLogging",
    platforms: [.iOS(.v26), .macOS(.v26), .visionOS(.v26)],
    products: [.library(name: "FoodLogging", targets: ["FoodLogging"])],
    dependencies: [
        .package(path: "../SystemCore"), .package(path: "../SystemRecords"), .package(path: "../NutritionEngine"), .package(path: "../FoodDatabase"),
    ],
    targets: [
        .target(name: "FoodLogging", dependencies: ["SystemCore", "SystemRecords", "NutritionEngine", "FoodDatabase"]),
        // Fixtures: a catalog of two foods, for names that nothing in it quite fits.
        .testTarget(
            name: "FoodLoggingTests", dependencies: ["FoodLogging", "NutritionEngine", "FoodDatabase", "SystemCore", "SystemRecords"],
            resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
