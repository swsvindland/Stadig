import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// A session runs lifts, then cardio, then an optional mobility block after the session's time.
@Suite("Lifts, then cardio, then mobility")
struct SessionOrderTests {
    static func slot(_ role: SlotRole, id: UUID = UUID()) -> SlotPlan {
        SlotPlan(id: id, exerciseID: "back-squat", role: role, sets: [3], repRange: RepRange(6, 10), restSeconds: 90)
    }

    static let limiterSlotIDs = [UUID()]
    static let cooldownSlotIDs = [UUID(), UUID()]

    /// A day as the old generator built it: warm-up and limiter first, a cool-down last.
    static let legacyDay = PlannedDay(
        name: "Full body", focus: .full,
        blocks: [
            SessionBlockPlan(kind: .warmup, minutes: 5, slots: [slot(.warmup)]),
            SessionBlockPlan(kind: .limiter, minutes: 4, slots: limiterSlotIDs.map { slot(.mobility, id: $0) }),
            SessionBlockPlan(kind: .main, minutes: 30, slots: [slot(.main)]),
            SessionBlockPlan(kind: .accessory, minutes: 10, slots: [slot(.accessory)]),
            SessionBlockPlan(kind: .conditioning, minutes: 11, slots: [slot(.conditioning)]),
            SessionBlockPlan(kind: .cooldown, minutes: 5, slots: cooldownSlotIDs.map { slot(.stretch, id: $0) }),
        ])

    var legacyDay: PlannedDay { Self.legacyDay }
    var limiterSlotIDs: [UUID] { Self.limiterSlotIDs }
    var cooldownSlotIDs: [UUID] { Self.cooldownSlotIDs }

    @Test func mobilityIsOutsideTheDaysMinutes() {
        #expect(legacyDay.minutes == 5 + 4 + 30 + 10 + 11)  // the cool-down (mobility) block isn't counted
        #expect(legacyDay.mobilityMinutes == 5)
    }

    @Test func oldDaysPlanInTheNewOrder() {
        let day = legacyDay.inSessionOrder(offeringMobility: true)
        #expect(day.blocks.map(\.kind) == [.main, .accessory, .conditioning, .cooldown])
        // The limiter's drills come first in the mobility block, then the old cool-down's stretches; ids kept.
        #expect(day.blocks.last?.slots.map(\.id) == limiterSlotIDs + cooldownSlotIDs)
        #expect(day.mobilityMinutes == 4 + 5)
        #expect(legacyDay.inSessionOrder(offeringMobility: false).blocks.map(\.kind) == [.main, .accessory, .conditioning])
    }

    @Test func mobilityAfterTrainingIsOnUnlessTurnedOff() throws {
        let old = try JSONDecoder().decode(LiftSettings.self, from: JSONEncoder().encode(LiftSettings()))
        #expect(old.mobilityAfterTraining == nil && old.offersMobility)
        var off = LiftSettings()
        off.offersMobility = false
        #expect(off.mobilityAfterTraining == false && !off.offersMobility)
    }

    @Test func blockLabels() {
        #expect(SessionBlockKind.cooldown.label == "Mobility")
        #expect(SessionBlockKind.limiter.label == "Mobility drills")
        #expect(
            SessionBlockKind.cooldown.isOptionalExtra && SessionBlockKind.recovery.isOptionalExtra && !SessionBlockKind.conditioning.isOptionalExtra)
    }
}
