import Foundation
import SystemCore
import Testing

@testable import NutritionEngine

/// The life modes Stadig Macro's Settings starts and lists.
@Suite("Stadig Macro's life modes")
struct MacroLifeModesTests {
    let today = Day(year: 2026, month: 12, day: 7)
    let id = UUID(uuidString: "00000000-0000-0000-0000-000000000007")!
    let now = Date(timeIntervalSince1970: 1_796_600_000)

    func period(_ kind: LifeModeKind = .vacation, from start: Int, to end: Int?) -> LifeModePeriod {
        LifeModePeriod(kind: kind, start: today.adding(days: start), end: end.map { today.adding(days: $0) }, createdBy: .liftTrack)
    }

    @Test func aVacationAndACrunchRunAWeekFromToday() {
        let sunday = today.adding(days: 6)
        #expect(
            MacroLifeModes.vacation.period(from: today, id: id, now: now)
                == LifeModePeriod(id: id, kind: .vacation, start: today, end: sunday, createdBy: .macroTrack, updatedAt: now))
        #expect(
            MacroLifeModes.crunch.period(from: today, id: id, now: now)
                == LifeModePeriod(id: id, kind: .crunch(CrunchDials()), start: today, end: sunday, createdBy: .macroTrack, updatedAt: now))
    }

    @Test func anIllnessIsOpenEnded() {
        let ill = MacroLifeModes.ill.period(from: today, id: id, now: now)
        #expect(ill == LifeModePeriod(id: id, kind: .illness(.systemic), start: today, createdBy: .macroTrack, updatedAt: now))
        #expect(MacroLifeModes.allCases.allSatisfy { $0.period(from: today, id: id, now: now).isValid }, "each can be saved as it opens")
    }

    @Test func aPeriodThatEndsTodayIsStillListed() {
        let over = period(from: -9, to: -1)
        let last = period(from: -9, to: 0)
        let ahead = period(from: 20, to: 27)
        let open = period(.illness(.aboveNeck), from: -3, to: nil)
        #expect(MacroLifeModes.listed([ahead, over, last, open], today: today) == [ahead, last, open], "in the order given")
    }

    @Test func oneThatHasntStartedCantBeEnded() {
        #expect(!MacroLifeModes.canEndToday(period(from: 1, to: 8), today: today))
        #expect(MacroLifeModes.canEndToday(period(from: 0, to: 8), today: today))
        #expect(MacroLifeModes.canEndToday(period(from: -8, to: 8), today: today))
    }
}
