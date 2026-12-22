import Foundation
import HealthBridge
import NutritionEngine
import SystemCore
import Testing

@testable import MacroTrack

/// Health on a device, as the tests set it: what it allows, what the person will answer the system's
/// sheet, and every observer started and still running.
final class FakeDeviceHealth: DeviceHealth {
    final class Observer {
        let handler: @Sendable () -> Void
        init(_ handler: @escaping @Sendable () -> Void) { self.handler = handler }
    }
    struct Started { weak var observer: Observer? }

    var allowed: HealthConnection
    var answer: HealthConnection
    private(set) var asks = 0
    private(set) var started: [Started] = []
    var running: Int { started.filter { $0.observer != nil }.count }

    init(_ connection: HealthConnection = .notAsked, answer: HealthConnection = .connected) {
        allowed = connection
        self.answer = answer
    }

    var macros: [HealthMacro] = []

    func connection() async -> HealthConnection { allowed }
    func macrosOff() async -> [HealthMacro] { macros }

    /// As iOS does: the first ask settles it, and later ones show nothing.
    func ask() async {
        asks += 1
        if allowed == .notAsked { allowed = answer }
    }

    private(set) var addedAsks = 0
    func askAboutAdded() async { addedAsks += 1 }

    func observeChanges(_ handler: @escaping @Sendable () -> Void) -> AnyObject? {
        let observer = Observer(handler)
        started.append(Started(observer: observer))
        return observer
    }
}

/// Connecting Apple Health on a device: the card on Today for one that's never been asked, "Not now"
/// staying on it, what Settings says, and one observer for weigh-ins under what's allowed now.
@MainActor
struct HealthLinkTests {
    let environment = TestEnvironment()

    func model(_ health: FakeDeviceHealth, defaults: UserDefaults? = nil) async -> AppModel {
        let model = AppModel(
            store: environment.store, shared: environment.shared, widgetURL: environment.widgetURL, defaults: defaults, catalog: Catalogs.food,
            supplementCatalog: nil, health: health)
        // As the app does on opening, and each time it comes to the front.
        await model.healthLink.look()
        return model
    }

    func offers(_ model: AppModel) -> Bool { model.upNext(now: Date()).contains(.connectHealth) }

    @Test func aDeviceNeverAskedOffersToConnectUntilItIs() async {
        let health = FakeDeviceHealth()
        let model = await model(health)
        #expect(!offers(model), "not before setup")
        model.onboard()
        #expect(offers(model))
        #expect(health.asks == 0, "the system's sheet waits for Connect")

        await model.connectHealth()
        #expect(health.asks == 1 && model.healthLink.connection == .connected)
        #expect(!offers(model))
    }

    @Test(arguments: [HealthConnection.connected, .foodOnly, .weighInsOnly, .off, .unavailable])
    func aDeviceAskedBeforeOrWithoutHealthDoesnt(_ connection: HealthConnection) async {
        let model = await model(FakeDeviceHealth(connection))
        model.onboard()
        #expect(!offers(model))
    }

    @Test func savingToHealthOffHidesTheOffer() async {
        let model = await model(FakeDeviceHealth())
        model.onboard()
        // As an earlier version kept it, for every device.
        model.updateSettings { $0.saveToHealth = false }
        #expect(!offers(model))
        model.healthSaving = true
        #expect(offers(model), "this device's own answer outranks it")
        #expect(!model.settings.saveToHealth, "and stays on this device")
    }

    @Test func disconnectingStopsHealthHereUntilConnectedAgain() async throws {
        let suite = "HealthLinkTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let health = FakeDeviceHealth(.connected)
        let first = await model(health, defaults: defaults)
        first.onboard()
        first.startHealthObserving()
        #expect(first.savesToHealth && health.running == 1)

        first.disconnectHealth()
        #expect(!first.usesHealth && !first.savesToHealth && health.running == 0)
        await first.lookAtHealth()
        #expect(health.running == 0, "coming back to the app doesn't start it again")
        first.setTracksDrinks(true)
        await first.askHealth()
        #expect(health.asks == 0 && !first.usesHealth, "nor does turning on drinks")

        let relaunched = await model(health, defaults: defaults)
        #expect(!relaunched.usesHealth)
        // Another device over the same records is still connected.
        #expect(await model(FakeDeviceHealth(.connected)).savesToHealth)

        relaunched.healthSaving = false
        await relaunched.connectHealth()
        #expect(relaunched.savesToHealth && health.running == 1)
    }

    @Test func aDeviceDisconnectedBeforeItWasAskedIsntOffered() async {
        let model = await model(FakeDeviceHealth())
        model.onboard()
        model.disconnectHealth()
        #expect(!offers(model))
    }

    @Test func theOfferWaitsForICloud() async {
        let link = HealthLink(device: FakeDeviceHealth(), defaults: nil)
        await link.look()
        #expect(!link.offersToConnect(setUp: true, saves: true, arriving: true))
        #expect(link.offersToConnect(setUp: true, saves: true, arriving: false))
    }

    @Test func notNowStaysOnThisDevice() async throws {
        let suite = "HealthLinkTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = await model(FakeDeviceHealth(), defaults: defaults)
        first.onboard()
        first.healthLink.decline()
        #expect(!offers(first))
        let relaunched = await model(FakeDeviceHealth(), defaults: defaults)
        #expect(!offers(relaunched))
        // Another device over the same records has its own answer to give.
        let another = await model(FakeDeviceHealth())
        #expect(offers(another))
    }

    @Test func theStateIsReadAgainOnComingBack() async {
        let health = FakeDeviceHealth(answer: .off)
        let model = await model(health)
        model.onboard()
        await model.connectHealth()
        #expect(model.healthLink.connection == .off)
        // Turned on in the Health app meanwhile.
        health.allowed = .connected
        await model.lookAtHealth()
        #expect(model.healthLink.connection == .connected)
    }

    @Test func connectingStartsAFreshObserverAndLeavesOneRunning() async {
        let health = FakeDeviceHealth()
        let model = await model(health)
        model.startHealthObserving()
        #expect(health.started.isEmpty, "Health would turn it down, and it would never report")

        await model.connectHealth()
        #expect(health.running == 1)
        model.startHealthObserving()
        #expect(health.started.count == 1, "a window opening doesn't start another")

        // Asked again (turning on drinks): a fresh one, and the one before it stopped.
        model.setTracksDrinks(true)
        #expect(await eventually { health.started.count == 2 })
        #expect(health.running == 1)
    }

    @Test func anObserverAlreadyRunningIsReplacedOnceAccessIsAskedFor() async {
        // As a launch leaves it when the person answered on an earlier one.
        let health = FakeDeviceHealth(.off)
        let model = await model(health)
        model.startHealthObserving()
        #expect(health.running == 1)
        await model.connectHealth()
        #expect(health.started.count == 2 && health.running == 1)
    }

    @Test func openingAsksAboutAddedTypesOnceAndOnlyWhereConnected() async {
        let health = FakeDeviceHealth(.connected)
        let connected = await model(health)
        await connected.lookAtHealth()
        await connected.lookAtHealth()
        #expect(health.addedAsks == 1, "coming back to the app doesn't ask again")

        let never = FakeDeviceHealth()
        await model(never).lookAtHealth()
        #expect(never.addedAsks == 0 && never.asks == 0, "the first ask waits for Connect")

        let left = FakeDeviceHealth(.connected)
        let disconnected = await model(left)
        disconnected.disconnectHealth()
        await disconnected.lookAtHealth()
        #expect(left.addedAsks == 0)
    }

    @Test func settingsNamesTheMacrosTurnedOff() async throws {
        let health = FakeDeviceHealth(.connected)
        health.macros = [.protein, .fat]
        let model = await model(health)
        #expect(model.healthLink.macrosOff == [.protein, .fat])
        #expect(HealthWords.status(.connected, macrosOff: [.protein]) == "Protein turned off in Health")
        #expect(HealthWords.status(.connected, macrosOff: [.protein, .fat]) == "Some macros turned off in Health")
        let note = try #require(HealthWords.note(.connected, saves: true, macrosOff: [.protein, .fat]))
        #expect(note.contains("protein") && note.contains("fat") && !note.contains("carbs") && note.contains(HealthWords.whereToTurnOn))
        #expect(try #require(HealthWords.note(.foodOnly, saves: true, macrosOff: [.carbs])).contains("Weigh-ins aren't saved either"))
        #expect(HealthWords.status(.connected, disconnected: true, macrosOff: [.protein]) == "Disconnected")
        // Turned on in the Health app meanwhile; and with food itself off, that's what there is to say.
        health.macros = []
        await model.lookAtHealth()
        #expect(model.healthLink.macrosOff.isEmpty)
        health.macros = [.protein]
        health.allowed = .weighInsOnly
        await model.lookAtHealth()
        #expect(model.healthLink.macrosOff.isEmpty)
    }

    /// Settings never says it saves when it doesn't, and where iOS won't ask again it says where to go.
    @Test func settingsSaysWhatHappens() throws {
        #expect(HealthWords.status(.notAsked) == "Not connected")
        #expect(HealthWords.status(.connected) == "Connected")
        #expect(HealthWords.status(.off) == "Turned off in Health")
        for saves in [true, false] {
            for connection in [HealthConnection.foodOnly, .weighInsOnly, .off] {
                let note = try #require(HealthWords.note(connection, saves: saves))
                #expect(note.contains(HealthWords.whereToTurnOn), "\(note)")
            }
            for connection in [HealthConnection.notAsked, .connected] {
                let note = try #require(HealthWords.note(connection, saves: saves))
                #expect(!note.contains(HealthWords.whereToTurnOn), "\(note)")
            }
        }
        for connection in [HealthConnection.notAsked, .off] {
            #expect(try #require(HealthWords.note(connection, saves: true)).hasPrefix("Nothing is saved to Health from this"))
        }
        for connection in [HealthConnection.connected, .foodOnly, .weighInsOnly, .off] {
            #expect(try #require(HealthWords.note(connection, saves: false)).hasPrefix("Nothing you log is saved to Health"))
            #expect(HealthWords.status(connection, disconnected: true) == "Disconnected")
            #expect(try #require(HealthWords.note(connection, saves: true, disconnected: true)).contains("Connect again"))
        }
        #expect(try #require(HealthWords.note(.connected, saves: true, refused: 3)).hasPrefix("Health didn't take 3 things"))
    }
}
