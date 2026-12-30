import SystemCore
import Testing

@Suite struct HealthChoiceTests {
    @Test func theSyncedSwitchStandsUntilThisDeviceHasItsOwn() {
        var choice = HealthChoice()
        #expect(choice.savesNow(synced: true) && !choice.savesNow(synced: false))
        choice.setSaves(false)
        #expect(!choice.savesNow(synced: true))
        choice.setSaves(true)
        #expect(choice.savesNow(synced: false), "another device's switch no longer counts here")
    }

    @Test func disconnectingStopsSavingAndConnectingTurnsItOn() {
        var choice = HealthChoice(saves: false)
        choice.disconnect()
        #expect(choice.isDisconnected && !choice.savesNow(synced: true))
        choice.connect()
        #expect(!choice.isDisconnected && choice.savesNow(synced: false))
    }
}
