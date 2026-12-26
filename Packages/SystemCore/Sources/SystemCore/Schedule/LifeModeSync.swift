import Foundation

/// What an app does once it has read the shared file of life modes beside the copies in its own store: what it goes on with, what it
/// keeps and whether it writes the file.
public struct LifeModeSync: Hashable, Sendable {
    /// Every app's and device's periods, the newest edit or delete of each (`LifeModePeriod.merge`), tombstones among them.
    public let merged: [LifeModePeriod]
    /// Those the app's own store lacks, or has otherwise. Saved there too, they reach the app on the person's other devices.
    public let arrived: [LifeModePeriod]
    /// Whether the merged list goes back to the file, so the other apps hear about this app's changes and what sync brought.
    public let fileIsBehind: Bool
}

extension LifeModePeriod {
    /// The shared `file` and an app's `own` copies as one, the same in both apps. The file goes first, so that on a tie its copy wins and
    /// no app rewrites it.
    public static func synced(file: [LifeModePeriod], own: [LifeModePeriod]) -> LifeModeSync {
        let merged = merge([file, own])
        let mine = Dictionary(own.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return LifeModeSync(merged: merged, arrived: merged.filter { mine[$0.id] != $0 }, fileIsBehind: merged != file)
    }
}
