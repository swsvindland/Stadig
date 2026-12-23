// swift-tools-version: 6.2
import PackageDescription

/// Stadig Macro's engine: the weight trend, maintenance estimated from intake and weigh-ins, the
/// assessment, phase planning, adaptive targets and the analysis behind every "do this next".
/// It also holds Stadig Macro's stored records, how they're read and what a recompute may save, so
/// every platform's app agrees. Pure Swift over SystemCore and SystemRecords, so `swift test` runs it
/// on a Mac.
let package = Package(
    name: "NutritionEngine",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26), .visionOS(.v26)],
    products: [.library(name: "NutritionEngine", targets: ["NutritionEngine"])],
    dependencies: [.package(path: "../SystemCore"), .package(path: "../SystemRecords")],
    targets: [
        .target(name: "NutritionEngine", dependencies: ["SystemCore", "SystemRecords"]),
        .testTarget(name: "NutritionEngineTests", dependencies: ["NutritionEngine"]),
    ],
    swiftLanguageModes: [.v6]
)
