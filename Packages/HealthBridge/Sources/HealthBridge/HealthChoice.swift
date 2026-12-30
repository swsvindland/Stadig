import Foundation
import SystemCore
import SystemRecords

/// `HealthChoice` as it's kept on this device, in the app's own `UserDefaults`.
extension HealthChoice {
    static let disconnectedKey = "health.disconnected"
    static let savesKey = "health.saves"

    /// What's kept on this device; nothing chosen where nothing is kept.
    public init(_ defaults: UserDefaults?) {
        self.init(isDisconnected: defaults?.bool(forKey: Self.disconnectedKey) ?? false, saves: defaults?.object(forKey: Self.savesKey) as? Bool)
    }

    public func keep(in defaults: UserDefaults?) {
        defaults?.set(isDisconnected, forKey: Self.disconnectedKey)
        if let saves { defaults?.set(saves, forKey: Self.savesKey) }
    }
}

/// Saves a batch in one write, and when that's refused, by halves: Health takes a batch whole or not
/// at all, so one thing it won't have would otherwise keep out everything beside it. Returns what
/// went in. An error that's about Health rather than what's being saved (`stops`: the device locked,
/// permission gone) ends it, since every smaller write would fail the same way.
func savingWhatItCan<Item: Sendable>(
    _ items: [Item], stops: (any Error) -> Bool, save: ([Item]) async throws -> Void
) async -> [Item] {
    var saved: [Item] = []
    var waiting = items.isEmpty ? [] : [items]
    while let batch = waiting.popLast() {
        do {
            try await save(batch)
            saved += batch
        } catch {
            healthLog.error("Couldn't save \(batch.count) to Health: \(LogWords.of(error), privacy: .public)")
            if stops(error) { return saved }
            guard batch.count > 1 else { continue }
            let half = batch.count / 2
            waiting.append(Array(batch[half...]))
            waiting.append(Array(batch[..<half]))
        }
    }
    return saved
}
