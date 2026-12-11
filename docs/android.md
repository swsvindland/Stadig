# Android

## Portability notes

What didn't compile for Android in the shared packages, and what replaced it. One line per fix.

- `LiftEngine/WatchContext.swift`: `NSData.compressed` and `decompressed` (zlib) don't exist in Foundation on Android. They stay on Apple platforms under `#if canImport(Darwin)`; elsewhere the data is sent and read as it is, since the Watch link only runs between Apple devices.
