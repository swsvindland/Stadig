import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// The sauna for a gym set up before setup asked about one: Today asks once, and the answer puts it
/// at the end of every session, on the plan and on the program, in the person's degrees.
@MainActor
@Suite("Sauna question")
struct RecoveryQuestionTests {
    @Test("A gym from before setup asked is asked once, and a sauna then ends every session")
    func askedOnce() throws {
        let app = TestApp()
        // Onboarded with a plain preset, as every gym was before setup asked.
        let model = app.onboarded()
        #expect(model.asksAboutRecovery)
        #expect(model.heatOffer == nil)
        #expect(try #require(model.plan()).items.allSatisfy { $0.block != .recovery })

        model.answerRecovery([.sauna])
        #expect(!model.asksAboutRecovery && model.gym.apparatus.contains(.sauna))
        let offer = try #require(model.heatOffer)
        #expect(offer.room.id == "sauna" && offer.minutes == 10)
        let plan = try #require(model.plan())
        #expect(plan.items.last?.exerciseID == "sauna" && plan.items.last?.seconds == offer.minutes * 60)
        #expect(HeroLine.heat(plan: plan, catalog: model.catalog) == "10 min sauna")
        #expect(!app.model().gym.asksAboutRecovery, "still answered after a relaunch")
    }

    @Test("Neither is an answer: nothing is added and Today doesn't ask again")
    func neither() throws {
        let app = TestApp()
        let model = app.onboarded()
        let rooms = model.gym.apparatus
        model.answerRecovery([])
        #expect(!model.gym.asksAboutRecovery && model.gym.apparatus == rooms)
        let plan = try #require(model.plan())
        #expect(model.heatOffer == nil && HeroLine.heat(plan: plan, catalog: model.catalog) == nil)
        #expect(!app.model().gym.asksAboutRecovery)
    }

    @Test("A stand-in gym isn't asked about: the answer would be saved over the person's own, still syncing")
    func notAStandIn() throws {
        let app = TestApp()
        let model = app.onboarded()
        let saved = model.gym
        // A second device: the settings are here and the gym they name isn't yet.
        app.store.delete(Gym.self, id: saved.id)
        model.reload()
        #expect(model.gym.asksAboutRecovery && !model.asksAboutRecovery)
        // Then it arrives, newer than the deletion that stood in for "not here yet".
        var arrived = saved
        arrived.updatedAt = Date().addingTimeInterval(60)
        app.store.save(arrived)
        model.reload()
        #expect(model.gym.id == saved.id && model.asksAboutRecovery)
    }

    @Test("In pounds the thermometer starts at 175 °F and the first sauna is ten minutes")
    func fahrenheit() throws {
        let model = TestApp().model()
        var profile = TestApp.profile()
        profile.units.weight = .lb
        model.completeOnboarding(
            profile: profile, settings: LiftSettings(selfReportedPhase: .maintaining, saveToHealth: false),
            gym: Gym.preset(.fullGym, unit: .lb).answeringRecovery([.sauna]), measurements: nil)
        #expect(model.fahrenheit && !model.gym.asksAboutRecovery)
        let offer = try #require(model.heatOffer)
        #expect(Format.temperature(offer.plan.temperatureC, fahrenheit: true) == "175°F" && offer.minutes == 10)
    }
}
