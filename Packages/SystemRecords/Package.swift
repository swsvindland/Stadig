// swift-tools-version: 6.2
import PackageDescription

/// The record contract every store of an app's records shares, with no database of its own and no
/// Apple-only framework: what a stored record is (`StoredRecord`, its migrations), the newest-wins
/// rules, the JSON coding, the backup file, CSV and the store's errors. `SystemStore` keeps them in
/// SwiftData and CloudKit; the Android build keeps them in SQLite.
let package = Package(
    name: "SystemRecords",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26), .visionOS(.v26)],
    products: [.library(name: "SystemRecords", targets: ["SystemRecords"])],
    dependencies: [.package(path: "../SystemCore")],
    targets: [
        .target(name: "SystemRecords", dependencies: ["SystemCore"]),
        .testTarget(name: "SystemRecordsTests", dependencies: ["SystemRecords", "SystemCore"]),
    ],
    swiftLanguageModes: [.v6]
)
