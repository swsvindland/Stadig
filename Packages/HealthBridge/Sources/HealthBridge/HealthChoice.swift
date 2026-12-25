import Foundation
import SystemRecords

/// What the person chose about Apple Health in one app on one device: whether the app uses Health at
/// all, and whether it saves to it. It lives in the app's own `UserDefaults`, never in a synced record
/// or the App Group, since Health's permission is each app's and each device's own: turning Health on
/// in one app says nothing about the other, or about the person's other devices.
public struct HealthChoice: Hashable, Sendable {
    static let disconnectedKey = "health.disconnected"
    static let savesKey = "health.saves"

    /// The person disconnected Health here: the app reads and writes nothing until they connect again.
    /// iOS gives an app no way to hand its permission back, so the permission itself stays.
    public private(set) var isDisconnected: Bool
    /// Their answer to saving on this device; nil until they give one.
    public private(set) var saves: Bool?

    public init(isDisconnected: Bool = false, saves: Bool? = nil) {
        self.isDisconnected = isDisconnected
        self.saves = saves
    }

    /// What's kept on this device; nothing chosen where nothing is kept.
    public init(_ defaults: UserDefaults?) {
        self.init(isDisconnected: defaults?.bool(forKey: Self.disconnectedKey) ?? false, saves: defaults?.object(forKey: Self.savesKey) as? Bool)
    }

    public func keep(in defaults: UserDefaults?) {
        defaults?.set(isDisconnected, forKey: Self.disconnectedKey)
        if let saves { defaults?.set(saves, forKey: Self.savesKey) }
    }

    public mutating func disconnect() { isDisconnected = true }

    /// Connecting is asking for it to work, so it turns saving on too, whatever was chosen before.
    public mutating func connect() {
        isDisconnected = false
        saves = true
    }

    public mutating func setSaves(_ on: Bool) { saves = on }

    /// Whether saving is switched on here. Until this device has an answer of its own, `synced` stands:
    /// the switch as earlier versions kept it, one for all of the person's devices. So an update
    /// doesn't start saving for someone who had turned it off.
    public func savingIsOn(synced: Bool) -> Bool { saves ?? synced }

    /// Whether to save to Health from this device now.
    public func savesNow(synced: Bool) -> Bool { !isDisconnected && savingIsOn(synced: synced) }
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
