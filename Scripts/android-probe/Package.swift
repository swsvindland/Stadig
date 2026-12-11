// swift-tools-version:6.0
import PackageDescription

// What Scripts/android.sh's android_test runs on the emulator under each TZ, to prove Foundation follows it.
let package = Package(name: "probe", targets: [.executableTarget(name: "probe")])
