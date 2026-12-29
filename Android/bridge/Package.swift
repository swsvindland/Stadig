// swift-tools-version: 6.2
import PackageDescription

/// The bridge Stadig's Android apps call: a narrow face for each app over its engine and its records (SystemRecords'
/// RecordDatabase) that swift-java's jextract turns into Java classes (JNI mode). LiftCore is Stadig Lift's, MacroCore
/// Stadig Macro's, and an app builds and packs only its own. They hold glue and sample data only; the rules stay in the
/// engine packages. Built for Android by the Gradle modules in ../swift and ../macro/swift, and tested on the Mac with
/// `Scripts/build.sh android-bridge-test`.
let package = Package(
    name: "bridge",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "LiftCore", type: .dynamic, targets: ["LiftCore"]),
        .library(name: "MacroCore", type: .dynamic, targets: ["MacroCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-java", exact: "0.7.0"),
        .package(path: "../../Packages/LiftEngine"),
        .package(path: "../../Packages/NutritionEngine"),
        .package(path: "../../Packages/SystemCore"),
        .package(path: "../../Packages/ExerciseLibrary"),
        .package(path: "../../Packages/FoodDatabase"),
        .package(path: "../../Packages/FoodLogging"),
        .package(path: "../../Packages/MealPlanner"),
        .package(path: "../../Packages/SystemRecords"),
    ],
    targets: [
        // What both cores use, `package` rather than public, so neither core's Java has any of it: no jextract here.
        .target(name: "BridgeSupport", dependencies: ["SystemCore"]),
        .target(
            name: "LiftCore",
            dependencies: [
                "BridgeSupport", "LiftEngine", "SystemCore", "ExerciseLibrary",
                .product(name: "SystemRecords", package: "SystemRecords"),
                .product(name: "SQLiteStore", package: "SystemRecords"),
                .product(name: "SwiftJava", package: "swift-java"),
            ],
            // Read by the plugin, not compiled.
            exclude: ["swift-java.config"],
            plugins: [.plugin(name: "JExtractSwiftPlugin", package: "swift-java")]),
        .target(
            name: "MacroCore",
            dependencies: [
                "BridgeSupport", "NutritionEngine", "FoodDatabase", "FoodLogging", "MealPlanner", "SystemCore",
                .product(name: "SystemRecords", package: "SystemRecords"),
                .product(name: "SQLiteStore", package: "SystemRecords"),
                .product(name: "SwiftJava", package: "swift-java"),
            ],
            // Read by the plugin, not compiled.
            exclude: ["swift-java.config"],
            plugins: [.plugin(name: "JExtractSwiftPlugin", package: "swift-java")]),
        // SQLiteStore for its internal SQLiteConnection (`@testable`), which writes a file a newer app would leave.
        .testTarget(
            name: "LiftCoreTests",
            dependencies: [
                "BridgeSupport", "LiftCore", "ExerciseLibrary", .product(name: "SQLiteStore", package: "SystemRecords"),
            ]),
        .testTarget(
            name: "MacroCoreTests",
            dependencies: ["BridgeSupport", "MacroCore", .product(name: "SQLiteStore", package: "SystemRecords")]),
    ],
    swiftLanguageModes: [.v6]
)
