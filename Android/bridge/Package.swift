// swift-tools-version: 6.2
import PackageDescription

/// The bridge Stadig's Android apps call: LiftCore, a narrow face over LiftEngine that swift-java's
/// jextract turns into Java classes (JNI mode). It holds glue and sample data only; the rules stay in the
/// engine packages. Built for Android by the Gradle module in ../swift, and tested on the Mac with
/// `Scripts/build.sh android-bridge-test`.
let package = Package(
    name: "bridge",
    platforms: [.macOS(.v26)],
    products: [.library(name: "LiftCore", type: .dynamic, targets: ["LiftCore"])],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-java", exact: "0.7.0"),
        .package(path: "../../Packages/LiftEngine"),
        .package(path: "../../Packages/SystemCore"),
        .package(path: "../../Packages/ExerciseLibrary"),
    ],
    targets: [
        .target(
            name: "LiftCore",
            dependencies: [
                "LiftEngine", "SystemCore", "ExerciseLibrary",
                .product(name: "SwiftJava", package: "swift-java"),
            ],
            // Read by the plugin, not compiled.
            exclude: ["swift-java.config"],
            plugins: [.plugin(name: "JExtractSwiftPlugin", package: "swift-java"), "EmbedExerciseLibrary"]),
        .plugin(name: "EmbedExerciseLibrary", capability: .buildTool()),
        .testTarget(name: "LiftCoreTests", dependencies: ["LiftCore", "ExerciseLibrary"]),
    ],
    swiftLanguageModes: [.v6]
)
