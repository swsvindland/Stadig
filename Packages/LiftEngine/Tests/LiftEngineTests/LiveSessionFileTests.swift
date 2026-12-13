import ExerciseLibrary
import Foundation
import SystemCore
import SystemRecords
import Testing

@testable import LiftEngine

/// What the sessions here are made of: a bench press, a leg curl with a drop set, and a mobility drill, started at
/// 17:30 Oslo time on `Fixture.start`.
enum EndingFixture {
    static let oslo = TimeZone(identifier: "Europe/Oslo") ?? .gmt
    static let environment = SessionEnvironment(
        catalog: Fixture.catalog, gym: Gym.preset(.fullGym, unit: .kg), trust: TrustState(experience: .experienced),
        phase: NutritionPhase.assumedMaintenance.effects, bodyweightKg: 80, history: [:], enduranceScore: 50, heartRateGuidedRest: false)

    static var start: Date { Fixture.start.date(timeZone: oslo).addingTimeInterval(17.5 * 3600) }

    static func set(_ kind: SetKind, _ kg: Double?, _ reps: Int, style: SetStyle? = nil, parts: [SetPart]? = nil) -> SetPrescription {
        SetPrescription(kind: kind, loadKg: kg, targetReps: reps, targetRIR: kind == .warmup ? 5 : 1, style: style, parts: parts)
    }

    static func plan(withDropSet: Bool = false) -> SessionPlan {
        let rest = RestPlan(target: 90, minimum: 0, heartRateGuided: false)
        var items = [
            PlannedItem(
                slotID: UUID(), block: .main, exerciseID: "barbell-bench-press", role: .main,
                sets: [set(.warmup, 40, 8), set(.working, 80, 8), set(.working, 80, 8)], repRange: RepRange(6, 10), rest: rest)
        ]
        if withDropSet {
            items.append(
                PlannedItem(
                    slotID: UUID(), block: .accessory, exerciseID: "seated-leg-curl", role: .accessory,
                    sets: [
                        set(.working, 45, 12),
                        set(.working, 45, 12, style: .dropSet, parts: [SetPart(loadKg: 35, reps: 8), SetPart(loadKg: 25, reps: 7)]),
                    ], repRange: RepRange(10, 15), rest: rest))
        }
        items.append(
            PlannedItem(
                slotID: UUID(), block: .cooldown, exerciseID: "couch-stretch", role: .mobility,
                sets: [set(.working, nil, 1), set(.working, nil, 1)], repRange: RepRange(1, 1),
                rest: RestPlan(target: 0, minimum: 0, heartRateGuided: false), seconds: 60))
        return SessionPlan(
            day: Fixture.start, title: "Upper A", mesocycleID: nil, dayID: nil, week: 1, deload: false, checkIn: false, assessment: false,
            minimumEffectiveDose: false, items: items, notes: [], quests: [])
    }

    static func session(withDropSet: Bool = false, start: Date = start) -> LiveSession {
        LiveSession(plan: plan(withDropSet: withDropSet), device: "Test", now: start)
    }

    /// The next `count` sets in order, each logged a minute after the last.
    static func logging(_ count: Int, in live: LiveSession) -> LiveSession {
        var live = live
        for n in 0..<count {
            guard let (i, s) = live.current else { break }
            let prescription = live.items[i].sets[s].prescription
            live.log(
                item: i, set: s, reps: prescription.targetReps, loadKg: prescription.loadKg ?? 20, rating: .orange,
                environment: environment, now: live.startedAt.addingTimeInterval(Double(n + 1) * 60))
        }
        return live
    }
}

@Suite("The live session's file")
struct LiveSessionFileTests {
    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "LiveSessionFileTests \(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func bytes(_ session: LiveSession) throws -> Data { try SystemJSON.encoder().encode(session) }

    @Test func aSessionWrittenReadsBackOpen() throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: LiveSessionFile.name)
        let live = EndingFixture.logging(2, in: EndingFixture.session())
        try LiveSessionFile.write(live, to: url)
        guard case .open(let read) = LiveSessionFile.read(url, now: live.updatedAt.addingTimeInterval(2 * 3600)) else {
            Issue.record("Expected an open session")
            return
        }
        // Compared as stored: the file keeps dates to the millisecond.
        #expect(try bytes(read) == bytes(live))
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }

    @Test func sixHoursOnItIsLeft() throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: LiveSessionFile.name)
        let live = EndingFixture.logging(2, in: EndingFixture.session())
        try LiveSessionFile.write(live, to: url)
        // As stored, the file's update time is to the millisecond.
        let stored = try SystemJSON.decoder().decode(LiveSession.self, from: Data(contentsOf: url))
        if case .left = LiveSessionFile.read(url, now: stored.updatedAt.addingTimeInterval(6 * 3600)) {
        } else {
            Issue.record("Expected a left session at exactly six hours")
        }
        if case .open = LiveSessionFile.read(url, now: stored.updatedAt.addingTimeInterval(6 * 3600 - 1)) {
        } else {
            Issue.record("Expected an open session a second short of six hours")
        }
        // Reading never removes the file: the caller does, before it saves the record.
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }

    @Test func noFileIsNothing() {
        let url = folder().appending(path: LiveSessionFile.name)
        #expect(LiveSessionFile.read(url, now: EndingFixture.start) == .nothing)
    }

    @Test func anUnreadableFileIsSetAside() throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appending(path: LiveSessionFile.name)
        let junk = Data(#"{"not": "a session"}"#.utf8)
        try junk.write(to: url)
        guard case .unreadable(let reason, let setAside) = LiveSessionFile.read(url, now: EndingFixture.start) else {
            Issue.record("Expected an unreadable file")
            return
        }
        #expect(setAside)
        #expect(!reason.isEmpty)
        #expect(try Data(contentsOf: dir.appending(path: LiveSessionFile.unreadableName)) == junk)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }

    @Test func anOlderAsideIsReplaced() throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let aside = dir.appending(path: LiveSessionFile.unreadableName)
        try Data("older".utf8).write(to: aside)
        let url = dir.appending(path: LiveSessionFile.name)
        let newer = Data("[1, 2]".utf8)
        try newer.write(to: url)
        guard case .unreadable(_, let setAside) = LiveSessionFile.read(url, now: EndingFixture.start) else {
            Issue.record("Expected an unreadable file")
            return
        }
        #expect(setAside)
        #expect(try Data(contentsOf: aside) == newer)
    }

    @Test func writingNilRemovesTheFile() throws {
        let dir = folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: LiveSessionFile.name)
        try LiveSessionFile.write(EndingFixture.session(), to: url)
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
        try LiveSessionFile.write(nil, to: url)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
        // Nothing there is fine too.
        try LiveSessionFile.write(nil, to: url)
    }

    @Test func aWriteMakesItsFolder() throws {
        let dir = folder().appending(path: "deeper", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir.deletingLastPathComponent()) }
        let url = dir.appending(path: LiveSessionFile.name)
        try LiveSessionFile.write(EndingFixture.session(), to: url)
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }
}
