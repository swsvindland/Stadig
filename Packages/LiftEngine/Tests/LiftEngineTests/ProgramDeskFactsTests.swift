import ExerciseLibrary
import Foundation
import SystemCore
import Testing

@testable import LiftEngine

/// The program desk's facts in the states a block goes through, held to the text iOS's own desk was written out as before its rules
/// moved here (`program-desk.txt`). Stadig Lift's `ProgramDeskTests` holds the desk itself to the same file, and says how it's written.
@Suite("The program desk's facts")
struct ProgramDeskFactsTests {
    /// `program-desk.json`: everything the states share, by the names each state has for its own.
    struct Desks: Decodable {
        struct State: Decodable {
            var name: String
            var today: Day
            var blocks: [String]
            var shows: String
            var settings: String
            var gym: String
        }

        var profile: SharedProfile
        var settings: [String: LiftSettings]
        var gyms: [String: Gym]
        var blocks: [String: Mesocycle]
        var sessions: [SessionRecord]
        var states: [State]
    }

    @Test func theDeskAsItWas() throws {
        let desks = try desks()
        #expect(desks.states.count == 11)
        let lines = try desks.states.flatMap { try text($0, of: desks) }
        let kept = String(decoding: try SavedJSON.fixture("program-desk.txt"), as: UTF8.self)
            .split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
        for (line, asItWas) in zip(lines, kept) { #expect(line == asItWas) }
        #expect(lines.count == kept.count)
    }

    /// A block on offer can start today, once the one before it is over: what's lit or done goes by which block is running, not the day.
    @Test func aBlockThatIsntRunningHasNothingLitOrDone() throws {
        let desks = try desks()
        let known = try known(try #require(desks.states.first { $0.name == "last loading week" }), of: desks)
        let block = try #require(known.snapshot.analysis?.mesocycle)
        let running = ProgramDeskFacts(block, current: true, in: known.snapshot, sessions: known.sessions)
        #expect(running.nowIndex == 3 && running.weeks.contains(where: \.isDone), "the day would light a week of it")
        let looked = ProgramDeskFacts(block, current: false, in: known.snapshot, sessions: known.sessions)
        #expect(looked.nowIndex == nil && !looked.weeks.contains { $0.isNow || $0.isDone })
        #expect(looked.weeks.map(\.state) == [nil, nil, .heaviest, nil, .deload])
        #expect(looked.days.flatMap(\.weeks).allSatisfy { $0.done == nil && !$0.isNext } && looked.days.allSatisfy { $0.nextMinutes == nil })
        #expect(looked.days.flatMap(\.lifts).flatMap(\.cells).allSatisfy { $0.state != .done && $0.state != .next })
    }

    private func desks() throws -> Desks { try SavedJSON.decoder().decode(Desks.self, from: SavedJSON.fixture("program-desk.json")) }

    private func known(_ state: Desks.State, of desks: Desks) throws -> (snapshot: LiftSnapshot, sessions: [SessionRecord]) {
        let settings = try #require(desks.settings[state.settings])
        let gym = try #require(desks.gyms[state.gym])
        let sessions = desks.sessions.filter { $0.day < state.today }
        let known = LiftState(
            profile: desks.profile, settings: settings, gym: gym, catalog: Fixture.catalog, sessions: sessions,
            mesocycles: try state.blocks.map { try #require(desks.blocks[$0]) }, today: state.today, now: state.today.date())
        let analysis = Analyst.analyse(known)
        let snapshot = LiftSnapshot(
            profile: known.profile, settings: settings, gym: gym, catalog: known.catalog, mesocycles: known.mesocycles, nutrition: nil,
            analysis: analysis, bodyweightKg: known.effectiveBodyweight, today: state.today)
        return (snapshot, sessions)
    }

    private func text(_ state: Desks.State, of desks: Desks) throws -> [String] {
        let (snapshot, sessions) = try known(state, of: desks)
        let analysis = try #require(snapshot.analysis)
        let gym = snapshot.gym
        let current = state.shows == "current"
        let mesocycle = try #require(current ? analysis.mesocycle : analysis.upcoming)
        let desk = ProgramDeskFacts(mesocycle, current: current, in: snapshot, sessions: sessions)
        let heat = HeatDose.offered(
            HeatDose.offer(catalog: snapshot.catalog.all, availability: snapshot.gymForToday.availability, history: analysis.heat, fahrenheit: false),
            afterMinutes: mesocycle.minutesPerSession)

        var lines = ["# \(state.name), \(state.today)"]
        let after = heat.map { "\($0.room.id) \($0.minutes) min" } ?? "none"
        lines.append("lit \(desk.nowIndex.map(String.init) ?? "none") · \(gym.unit.symbol) · heat \(after)")
        for week in desk.weeks {
            lines.append(
                "\(week.isDeload ? "Deload" : "Week \(week.number)") | \(week.range.start) – \(week.range.end) | \(words(week.state)) | "
                    + "load \(two(week.load))" + (week.isNow ? " | now" : "") + (week.isDone ? " | done" : ""))
        }
        for day in desk.days {
            let caption = "\(day.lifts.count) \(day.lifts.count == 1 ? "lift" : "lifts") · \(day.workSets) sets · ~\(day.minutes) min"
            let mobility = day.mobilityMinutes > 0 ? "+\(day.mobilityMinutes) min mobility" : nil
            let line = [caption, mobility].compactMap(\.self).joined(separator: " · ")
            lines.append("\(day.name) | \(caption) | \(mobility ?? "-") | \(line) | next \(day.nextMinutes.map { "\($0) min" } ?? "-")")
            lines.append(
                "  days: "
                    + day.weeks.map { ($0.done.map { "\($0)" } ?? "-") + ($0.isNext ? " next" : "") + ($0.missed ? " missed" : "") }
                    .joined(separator: " | "))
            for lift in day.lifts {
                lines.append("  " + words(lift.row))
                let numbers = "score \(lift.score.map(two) ?? "-") · estimate \(lift.estimateKg.map(two) ?? "-")"
                lines.append("    \(numbers) · bars \(lift.volume.map(two).joined(separator: " "))")
                lines += lift.cells.map { "    " + words($0) }
            }
            lines += day.conditioning.map { "  " + words($0) }
            for extra in day.extras { lines += ["  \(extra.kind.label):"] + extra.rows.map { "    " + words($0) } }
        }
        let rows = desk.days.flatMap { $0.lifts.map(\.row) + $0.conditioning + $0.extras.flatMap(\.rows) }
        lines.append("order: " + desk.order.map { id in rows.first { $0.id == id }?.exerciseID ?? "?" }.joined(separator: ", "))
        return lines + [""]
    }

    private func words(_ state: ProgramDeskFacts.Week.State?) -> String {
        switch state {
        case .now: "Now"
        case .done: "Done"
        case .deload: "Deload"
        case .heaviest: "Heaviest"
        case nil: "-"
        }
    }

    private func words(_ row: ProgramRow) -> String {
        let marks = (row.superset.isEmpty ? "" : " [\(row.superset)]") + (row.setAside ? " [set aside]" : "") + (row.isStrength ? "" : " [no lift]")
        return "\(row.exercise) (\(row.exerciseID))\(marks) | \(row.role) | \(row.sets) | \(row.reps) | rest \(row.rest) | \(row.why)"
    }

    private func words(_ cell: ProgramLayout.LedgerCell) -> String {
        [
            "\(cell.week): \(cell.state) \(cell.sets) × \(cell.reps)", cell.loadKg.map { "\(two($0)) kg" }, cell.seconds.map { "\($0) s" },
            cell.changeKg.map { "change \(two($0))" }, cell.style?.rawValue,
            cell.ratings.isEmpty ? nil : cell.ratings.map(\.rawValue).joined(separator: " "),
        ]
        .compactMap(\.self).joined(separator: ", ")
    }

    private func two(_ value: Double) -> String { String(format: "%.2f", value) }
}
