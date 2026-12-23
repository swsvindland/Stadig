import Foundation
import SystemCore
import Testing

@testable import LiftEngine

@Suite("Logging an activity")
struct ActivityDraftTests {
    static let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt
    /// Wednesday 16 December 2026, 20:00.
    let now = Day(year: 2026, month: 12, day: 16).at(hour: 20, minute: 0, timeZone: oslo)

    private var start: Date { now.addingTimeInterval(-2 * 3600) }

    @Test func aDeclaredClassOpensAsDeclared() {
        let tuesdays = RecurringActivity(activity: .judo, weekdays: [.tuesday], minutes: 75, intensity: 7)
        let draft = ActivityDraft(declared: tuesdays, start: start)
        #expect(draft.type == .judo && draft.minutes == 75 && draft.intensity == 7 && draft.start == start && draft.declared == tuesdays)
        #expect(draft.classType == .technique && draft.rounds == 0 && draft.gassed == nil && draft.note.isEmpty)
    }

    @Test func aNewOneOpensAtItsUsual() {
        let run = ActivityDraft(type: .running, start: start)
        #expect(run.type == .running && run.minutes == 60 && run.intensity == 6 && run.declared == nil)
        let first = ActivityDraft(start: start)
        #expect(first.type == .bjj && first.minutes == 60 && first.intensity == 8)
    }

    @Test func changingTheActivityKeepsTheEffort() {
        var draft = ActivityDraft(start: start)
        draft.type = .running
        #expect(draft.log(now: now).intensity == 8)
    }

    @Test func effortWords() {
        func effort(_ intensity: Int) -> ActivityEffort {
            var draft = ActivityDraft(start: start)
            draft.intensity = intensity
            return draft.effort
        }
        #expect(effort(1) == .easy && effort(3) == .easy)
        #expect(effort(4) == .moderate && effort(6) == .moderate)
        #expect(effort(7) == .hard && effort(8) == .hard)
        #expect(effort(9) == .allOut && effort(10) == .allOut)
    }

    @Test func normalizedKeepsItInRange() {
        func normalized(_ change: (inout ActivityDraft) -> Void) -> ActivityDraft {
            var draft = ActivityDraft(start: start)
            change(&draft)
            return draft.normalized(now: now)
        }
        #expect(normalized { $0.minutes = 2 }.minutes == 5)
        #expect(normalized { $0.minutes = 301 }.minutes == 300)
        #expect(normalized { $0.minutes = 47 }.minutes == 47, "not snapped to the stepper's fives")
        // As long or as short as a regular class can be declared, or logging one would change its minutes.
        let declared = RecurringActivity.editorMinutes
        #expect(ActivityDraft.minutesRange.contains(declared.lowerBound) && ActivityDraft.minutesRange.contains(declared.upperBound))
        #expect(normalized { $0.intensity = 0 }.intensity == 1)
        #expect(normalized { $0.intensity = 11 }.intensity == 10)
        #expect(normalized { $0.rounds = 31 }.rounds == 30)
        #expect(normalized { $0.rounds = -1 }.rounds == 0)

        func gassed(_ gassed: Int, of rounds: Int) -> Int? {
            normalized {
                $0.rounds = rounds
                $0.gassed = gassed
            }.gassed
        }
        #expect(gassed(3, of: 3) == 3)
        #expect(gassed(4, of: 3) == nil, "the rounds came down past it")
        #expect(gassed(2, of: 0) == nil)
        #expect(gassed(0, of: 3) == nil)

        #expect(normalized { $0.start = now.addingTimeInterval(3600) }.start == now)
        let untouched = ActivityDraft(start: start)
        #expect(untouched.normalized(now: now) == untouched)
    }

    @Test func theLogIsWhatTheSheetSaid() {
        var rolled = ActivityDraft(start: start)
        rolled.classType = .sparring
        rolled.rounds = 5
        rolled.gassed = 4
        rolled.note = "Rolled"
        let log = rolled.log(now: now)
        #expect(
            log
                == ActivityLog(
                    id: rolled.id, type: .bjj, start: start, minutes: 60, intensity: 8, source: .manual,
                    martialArts: MartialArtsDetails(classType: .sparring, sparringRounds: 5, roundsBeforeGassed: 4), note: "Rolled"))
        #expect(rolled.log(now: now).id == log.id, "saved twice, it's one row")

        let tuesdays = RecurringActivity(activity: .bjj, weekdays: [.tuesday])
        #expect(ActivityDraft(declared: tuesdays, start: start).log(now: now).source == .declared(tuesdays.id))

        // Changed to a run after the class was filled in.
        rolled.type = .running
        #expect(rolled.log(now: now).martialArts == nil)
    }

    @Test func theLogIsInRange() {
        var draft = ActivityDraft(start: now.addingTimeInterval(3600))
        draft.minutes = 400
        draft.rounds = 3
        draft.gassed = 5
        let log = draft.log(now: now)
        #expect(log.start == now && log.minutes == 300)
        #expect(log.martialArts?.sparringRounds == 3 && log.martialArts?.roundsBeforeGassed == nil)
    }

    @Test func creditsAreTheStatsByName() {
        func credits(_ type: ActivityType) -> [StatKind] { ActivityDraft(type: type, start: start).credits }
        #expect(credits(.bjj) == [.endurance])
        #expect(credits(.climbing) == [.endurance, .strength])
        #expect(credits(.hiking) == [.endurance, .vitality])
        #expect(credits(.yoga).isEmpty, "Agility moves with the mobility tests alone")
    }
}
