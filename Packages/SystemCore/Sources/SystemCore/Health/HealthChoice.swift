/// What the person chose about Apple Health, or Health Connect on Android, in one app on one device: whether the app uses it at
/// all, and whether it saves to it. Each app keeps its own on the device, on Apple in its own `UserDefaults` and on Android in the
/// preferences Kotlin keeps for it, never in a synced record or in what the apps share, since Health's permission is each app's and each
/// device's own: turning Health on in one app says nothing about the other, or about the person's other devices.
public struct HealthChoice: Hashable, Sendable {
    /// The person disconnected Health here: the app reads and writes nothing until they connect again.
    /// iOS gives an app no way to hand its permission back, so the permission itself stays.
    public private(set) var isDisconnected: Bool
    /// Their answer to saving on this device; nil until they give one.
    public private(set) var saves: Bool?

    public init(isDisconnected: Bool = false, saves: Bool? = nil) {
        self.isDisconnected = isDisconnected
        self.saves = saves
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
