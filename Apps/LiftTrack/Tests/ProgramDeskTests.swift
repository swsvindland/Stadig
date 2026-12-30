import ExerciseLibrary
import Foundation
import LiftEngine
import SystemCore
import SystemStore
import Testing

@testable import LiftTrack

/// The program desk (the iPad's and the Mac's) in the states a block goes through, written out as text and held to `program-desk.txt`
/// in LiftEngine's fixtures, which `ProgramDeskFactsTests` there holds the engine's half to.
///
/// What the desk is made from was written once, as `program-desk.json` beside it: the assessment of a made-up person, the block after it
/// and a next one, with a few things put in by hand that such a block seldom has (a pair, a hold, a day not done, a lift left out, a sauna
/// of an older version's, a day of one lift). After a change that's meant to change the desk:
/// `TEST_RUNNER_UPDATE_DESK=1 ONLY=ProgramDeskTests Scripts/build.sh unit lift`, and read the difference.
@MainActor
@Suite("The program desk")
struct ProgramDeskTests {
    /// Everything the states share, by the names each state has for its own.
    struct Desks: Decodable {
        struct State: Decodable {
            var name: String
            var today: Day
            var blocks: [String]
            /// "upcoming" for the next block's desk, "reshaped" for this one's as the trip leaves it.
            var shows: String
            var settings: String
            var gym: String
            /// Days away, which move the block.
            var trip: DayRange?
        }

        var profile: SharedProfile
        var settings: [String: LiftSettings]
        var gyms: [String: Gym]
        var blocks: [String: Mesocycle]
        var sessions: [SessionRecord]
        var states: [State]
    }

    /// The fixtures in the source tree: an app's test bundle has no copy of a package's.
    private static func fixture(_ name: String) -> URL {
        URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../Packages/LiftEngine/Tests/LiftEngineTests/Fixtures/\(name)").standardizedFileURL
    }

    @Test("The desk in thirteen states of a block")
    func theDeskAsItWas() throws {
        let desks = try SystemJSON.decoder().decode(Desks.self, from: Data(contentsOf: Self.fixture("program-desk.json")))
        #expect(desks.states.count == 13)
        let lines = try desks.states.flatMap { try text($0, of: desks) }
        let file = Self.fixture("program-desk.txt")
        if ProcessInfo.processInfo.environment["UPDATE_DESK"] != nil {
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: file)
            return
        }
        let kept = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
        for (line, asItWas) in zip(lines, kept) { #expect(line == asItWas) }
        #expect(lines.count == kept.count)
    }

    /// The model the app would have that day, over a store with only what the state names.
    private func model(_ state: Desks.State, of desks: Desks) throws -> AppModel {
        let app = TestApp()
        app.store.save(ProfileRecord(desks.profile))
        app.store.save(try #require(desks.settings[state.settings]))
        app.store.save(try #require(desks.gyms[state.gym]))
        app.store.save(try state.blocks.map { try #require(desks.blocks[$0]) })
        app.store.save(desks.sessions.filter { $0.day < state.today })
        if let trip = state.trip {
            let away = LifeModePeriod(kind: .vacation, start: trip.start, end: trip.end, createdBy: .liftTrack, updatedAt: state.today.date())
            app.store.save(LifeModeRecord(away))
        }
        let model = app.model()
        model.recompute(on: state.today)
        return model
    }

    private func text(_ state: Desks.State, of desks: Desks) throws -> [String] {
        let model = try model(state, of: desks)
        let analysis = try #require(model.analysis)
        let current = state.shows != "upcoming"
        let mesocycle = try #require(state.shows == "reshaped" ? analysis.next?.mesocycle : current ? analysis.mesocycle : analysis.upcoming)
        let desk = DeskContent(mesocycle: mesocycle, current: current, model: model)
        var lines = ["# \(state.name), \(state.today)"]
        let heat = desk.heat.map { "\($0.room.id) \($0.minutes) min" } ?? "none"
        lines.append("lit \(desk.nowIndex.map(String.init) ?? "none") · \(desk.unit.symbol) · heat \(heat)")
        for week in desk.weeks {
            lines.append(
                "\(week.title) | \(isoDates(week.dates, in: mesocycle.block)) | \(week.state.isEmpty ? "-" : week.state) | load \(two(week.load))"
                    + (week.isNow ? " | now" : "") + (week.isDone ? " | done" : ""))
        }
        for day in desk.days {
            lines.append("\(day.name) | \(day.caption) | \(day.mobility ?? "-") | \(day.line) | next \(day.nextMinutes.map { "\($0) min" } ?? "-")")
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
        lines.append("order: " + desk.order.map { desk.row($0)?.exerciseID ?? "?" }.joined(separator: ", "))
        return lines + [""]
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

    /// A week's dates as days: on the desk they're in the phone's own language and order, which the file can't be.
    private func isoDates(_ dates: String, in block: TrainingBlock) -> String {
        for start in stride(from: block.start.adding(days: -7), to: block.end.adding(days: 30), by: 1) {
            for length in 0..<14 {
                let end = start.adding(days: length)
                let said =
                    "\(Format.day(start, style: .dateTime.day())) – \(Format.day(end, style: .dateTime.day().month(.abbreviated)))"
                if said == dates { return "\(start) – \(end)" }
            }
        }
        return dates
    }
}
