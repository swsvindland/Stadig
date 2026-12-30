import Foundation
import HealthBridge
import Observation
import SystemCore

/// Health on this device as the app model needs it, so tests can stand in for it.
protocol DeviceHealth {
    /// What may be saved now. Asks nothing.
    func connection() async -> HealthConnection
    /// The macros it won't take now, though it may take the food.
    func macrosOff() async -> [HealthMacro]
    /// Shows the system's sheet, once ever on a device; after that it returns at once.
    func ask() async
    /// Shows the sheet for what a newer version of the app added since the person answered, if anything.
    func askAboutAdded() async
    /// Calls `handler` as weigh-ins arrive, until the token is released.
    func observeChanges(_ handler: @escaping @Sendable () -> Void) -> AnyObject?
}

struct LiveDeviceHealth: DeviceHealth {
    func connection() async -> HealthConnection { await HealthBridge.shared.nutritionConnection() }

    func macrosOff() async -> [HealthMacro] { await HealthBridge.shared.macrosTurnedOff() }

    func ask() async { _ = await HealthBridge.shared.requestAuthorization(.nutrition) }

    func askAboutAdded() async { await HealthBridge.shared.requestAddedTypes(.nutrition) }

    func observeChanges(_ handler: @escaping @Sendable () -> Void) -> AnyObject? { HealthBridge.shared.observeChanges(handler) }
}

/// This device's side of Apple Health: what it lets the app save, whether the person has been asked,
/// what they chose here (`HealthChoice`), and the observer that brings a scale's weigh-ins in. None of
/// it syncs or is shared with Stadig Lift: a phone whose setup came from iCloud has never been asked,
/// whatever the person's other devices were told.
@MainActor @Observable
final class HealthLink {
    static let declinedKey = "health.declinedConnecting"

    /// As last looked at; nil until Health answers the first `look()`, which comes as the app opens.
    private(set) var connection: HealthConnection?
    /// The macros food is saved to Health without, since the person has them turned off there.
    private(set) var macrosOff: [HealthMacro] = []
    /// "Not now", on Today's card or in setup: the card doesn't come back on this device. Settings
    /// still offers to connect.
    private(set) var declined: Bool
    /// The person's own choice for Stadig Macro on this device: connected or not, and whether it saves.
    private(set) var choice: HealthChoice
    /// The system's sheet is up.
    private(set) var isAsking = false

    @ObservationIgnored private let device: any DeviceHealth
    /// Where Not now is kept; nil keeps it for this run.
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private var observer: AnyObject?
    /// This launch has asked about added types. Once is enough: a sheet closed unanswered would
    /// otherwise come back as the app does.
    @ObservationIgnored private var askedAboutAdded = false
    /// Looks begun, so an answer that comes after a later look's isn't taken for news.
    @ObservationIgnored private var looks = 0

    init(device: any DeviceHealth, defaults: UserDefaults?) {
        self.device = device
        self.defaults = defaults
        declined = defaults?.bool(forKey: Self.declinedKey) ?? false
        choice = HealthChoice(defaults)
    }

    /// The person asked to connect: Health is used here again, and saved to.
    func connect() {
        choice.connect()
        choice.keep(in: defaults)
    }

    /// Nothing more is read from Health or written to it on this device until `connect()`. Stadig
    /// Macro's permission stays as it is: only the Health app can take that back.
    func disconnect() {
        choice.disconnect()
        choice.keep(in: defaults)
        stopObserving()
    }

    func setSaves(_ on: Bool) {
        choice.setSaves(on)
        choice.keep(in: defaults)
    }

    /// Reads what Health allows again: the person may have been in the Health app since.
    func look() async {
        looks += 1
        let look = looks
        let now = await device.connection()
        let off = now.savesFood ? await device.macrosOff() : []
        guard look == looks else { return }
        if now != connection { connection = now }
        if off != macrosOff { macrosOff = off }
    }

    /// The system's sheet, and what came of it. Does nothing while it's already up.
    func ask() async {
        guard !isAsking else { return }
        isAsking = true
        await device.ask()
        await look()
        isAsking = false
    }

    /// Asks about what's new since the person answered, once a launch, and only where they connected.
    /// The first ask of all waits for them.
    func askAboutAdded() async {
        guard !askedAboutAdded, !isAsking, !choice.isDisconnected, let connection, connection != .unavailable, connection != .notAsked else {
            return
        }
        askedAboutAdded = true
        isAsking = true
        await device.askAboutAdded()
        await look()
        isAsking = false
    }

    func decline() {
        declined = true
        defaults?.set(true, forKey: Self.declinedKey)
    }

    /// Whether Today offers to connect: setup is done here (`setUp`), the person saves to Health
    /// (`saves`), nothing is still on its way from iCloud that could say otherwise (`arriving`), and
    /// this device has neither been asked, told "Not now" nor disconnected.
    func offersToConnect(setUp: Bool, saves: Bool, arriving: Bool) -> Bool {
        setUp && saves && !arriving && !declined && !choice.isDisconnected && connection == .notAsked
    }

    /// Starts watching for weigh-ins, unless that's under way. False when there's nothing to start:
    /// before the person has been asked, Health turns the query down and it never reports, and once
    /// they've disconnected there's to be none.
    func observe(_ handler: @escaping @Sendable () -> Void) -> Bool {
        guard observer == nil, !choice.isDisconnected, let connection, connection != .unavailable, connection != .notAsked else { return false }
        observer = device.observeChanges(handler)
        return observer != nil
    }

    /// Stops watching, so the next `observe` starts a query under what's allowed now.
    func stopObserving() { observer = nil }
}
