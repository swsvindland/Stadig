import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// What Stadig Lift takes from Stadig Macro's folder on Android, and the other way round. `TwoFoldersTests` has the two going back and forth.
struct SharedExchangeTests {
    private static let profile = "core/profile.json"
    private static let lifeModes = "core/life-modes.json"
    private static let summary = "apps/macroTrack/summary.json"
    private static let day: Int64 = 86_400_000

    private func envelope(_ payload: some Encodable, schema: Int = 1, by app: AppID = .macroTrack, at date: Date) throws -> Data {
        let json = try #require(String(data: SystemJSON.encoder().encode(payload), encoding: .utf8))
        return raw(json, schema: schema, by: app, at: "\(date.wholeMilliseconds)")
    }

    private func raw(_ payload: String, schema: Int = 1, by app: AppID = .macroTrack, at milliseconds: String) -> Data {
        Data(#"{"schemaVersion": \#(schema), "writtenBy": "\#(app.rawValue)", "writtenAt": \#(milliseconds), "payload": \#(payload)}"#.utf8)
    }

    private func macro(_ score: Double) -> AppSummary {
        AppSummary(app: .macroTrack, updated: t, stats: [StatReading(stat: .vitality, score: score, label: "Good", trend: .onPace, updated: t)])
    }

    private func profile(height: Double) -> SharedProfile { SharedProfile(heightCm: height, createdBy: .macroTrack, createdAt: t, updatedAt: t) }

    private func trip(_ id: Int, at updated: Date, note end: Int = 3, deleted: Bool = false) -> LifeModePeriod {
        LifeModePeriod(
            id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(id)") ?? UUID(), kind: .vacation, start: Day(t, timeZone: .gmt),
            end: Day(t, timeZone: .gmt).adding(days: end), createdBy: .macroTrack, updatedAt: updated, deletedAt: deleted ? updated : nil)
    }

    /// Each of the files the apps write, with something in it that can be read.
    private func good(_ path: String, at date: Date) throws -> Data {
        switch path {
        case Self.profile: try envelope(profile(height: 180), at: date)
        case Self.lifeModes: try envelope([trip(1, at: t)], schema: 2, at: date)
        case Self.summary: try envelope(macro(50), at: date)
        case "apps/macroTrack/scores.json": try envelope(ScoreHistory(app: .macroTrack), at: date)
        case "apps/macroTrack/nutrition.json":
            try envelope(NutritionSummary(phase: nil, maintenanceKcal: 2_400, days: [], updated: t), at: date)
        case "apps/liftTrack/summary.json": try envelope(AppSummary(app: .liftTrack, updated: t), schema: 2, by: .liftTrack, at: date)
        case "apps/liftTrack/scores.json": try envelope(ScoreHistory(app: .liftTrack), by: .liftTrack, at: date)
        default:
            try envelope(
                SystemCalendar(currentBlock: nil, deloads: [], checkIns: [], updated: t, publishedBy: .liftTrack), by: .liftTrack, at: date)
        }
    }

    /// The same file with nothing in it that's known, by a schema `newer` than its own.
    private func unknown(_ path: String, newer: Int = 0, at date: Date) throws -> Data {
        let schema = try #require(EnvelopeHeader.read(good(path, at: t))).schemaVersion
        return raw(#"{"nothing": "it knows"}"#, schema: schema + newer, at: "\(date.wholeMilliseconds)")
    }

    /// The files only `app` writes.
    private func own(_ app: AppID) -> [String] { SharedExchange.served(by: app).filter { $0 != Self.profile && $0 != Self.lifeModes } }

    /// Hands a file from one app to the other, from Macro to Lift unless it says, over the one that's there: what became of it, and what's
    /// there after.
    private func take(
        _ file: Data, at path: String, from app: AppID = .macroTrack, over here: Data? = nil, now: Date = t
    ) throws -> (taken: SharedExchange.Taken, after: Data?) {
        let files = temporarySharedFiles()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        if let here { try files.put(here, at: path) }
        let me: AppID = app == .macroTrack ? .liftTrack : .macroTrack
        let taken = try SharedExchange.take(file, at: path, from: app, into: files, by: me, now: now)
        return (taken, files.data(at: path))
    }

    @Test func eachAppServesItsOwnAndTheTwoTheyShare() {
        #expect(
            SharedExchange.served(by: .liftTrack) == [
                "core/profile.json", "core/life-modes.json", "core/calendar.json", "apps/liftTrack/summary.json", "apps/liftTrack/scores.json",
            ])
        #expect(
            SharedExchange.served(by: .macroTrack) == [
                "core/profile.json", "core/life-modes.json", "apps/macroTrack/nutrition.json", "apps/macroTrack/summary.json",
                "apps/macroTrack/scores.json",
            ])
        #expect(SharedExchange.served(by: .knowledge).isEmpty && SharedExchange.served(by: .hub).isEmpty)
    }

    /// Lift's own files among them: Macro has a copy of those, and hands out none of it.
    @Test func aPathTheOtherDoesntServeIsRefused() throws {
        let file = try envelope(macro(50), at: t)
        for path in ["apps/liftTrack/summary.json", "core/calendar.json", "core/other.json", "lift.sqlite", "../lift.sqlite", "/etc/hosts", ""] {
            let files = temporarySharedFiles()
            #expect(try SharedExchange.take(file, at: path, from: .macroTrack, into: files, by: .liftTrack, now: t) == .refused, "\(path)")
            #expect(files.allFiles().isEmpty, "\(path)")
        }
        #expect(try take(file, at: Self.summary).taken == .written)
    }

    /// Every file each app serves comes in where there was none, as it was written.
    @Test func everyServedFileIsTaken() throws {
        for (app, me) in [(AppID.liftTrack, AppID.macroTrack), (.macroTrack, .liftTrack)] {
            let theirs = temporarySharedFiles()
            let mine = temporarySharedFiles()
            defer { for files in [theirs, mine] { try? FileManager.default.removeItem(at: files.directory) } }
            func write<T>(_ value: T, _ key: SharedKey<T>) throws { try theirs.write(value, to: key, by: app, now: t, pastTheCopy: true) }
            try write(profile(height: 180), .profile)
            try write([trip(1, at: t)], .lifeModes)
            try write(AppSummary(app: app, updated: t), .summary(app))
            try write(ScoreHistory(app: app), .scores(app))
            if app == .liftTrack {
                try write(SystemCalendar(currentBlock: nil, deloads: [], checkIns: [], updated: t, publishedBy: app), .calendar)
            } else {
                try write(NutritionSummary(phase: nil, maintenanceKcal: nil, days: [], updated: t), .nutrition)
            }
            let served = theirs.allFiles()
            #expect(Set(served.keys) == Set(SharedExchange.served(by: app)))
            for (path, file) in served {
                #expect(try SharedExchange.take(file, at: path, from: app, into: mine, by: me, now: t) == .written, "\(path)")
            }
            #expect(mine.allFiles() == served)
        }
    }

    @Test func whatIsntAnEnvelopeIsRefused() throws {
        let here = try envelope(macro(50), at: t)
        for words in ["", "{", "[]", "{}", #"{"schemaVersion": 1}"#, #"{"schemaVersion": "one", "writtenAt": 0}"#, "\u{0}\u{1}"] {
            let result = try take(Data(words.utf8), at: Self.summary, over: here)
            #expect(result.taken == .refused && result.after == here, "\(words)")
        }
    }

    @Test func aDamagedPayloadNeverReplacesAGoodOne() throws {
        for path in SharedExchange.served(by: .macroTrack) {
            let here = try good(path, at: t)
            let damaged = try unknown(path, at: ms(t, 60_000))
            let result = try take(damaged, at: path, over: here)
            #expect(result.taken == .refused && result.after == here, "\(path)")
            #expect(try take(damaged, at: path).after == nil, "\(path), with none here")
        }
    }

    /// Of a backup's files, as Android restores them: each the apps know, with every kind of trouble there is.
    @Test func whatCantBeReadIsLeftInABackup() throws {
        let paths = Set(SharedExchange.served(by: .liftTrack) + SharedExchange.served(by: .macroTrack)).sorted()
        #expect(paths.count == 8)
        for path in paths {
            let schema = try #require(EnvelopeHeader.read(good(path, at: t))).schemaVersion
            let (whole, words) = (try good(path, at: t), Data("Bench 100 kg".utf8))
            for file in [words, Data(), Data(#"{"payload": {}}"#.utf8), try unknown(path, at: t), try unknown(path, newer: 1, at: t)] {
                var left: [SharedFileProblem] = []
                let readable = SharedExchange.readable([path: file, "core/other.json": words]) { left.append($0) }
                #expect(readable == ["core/other.json": words], "\(path)")
                #expect(left.count == 1, "\(path)")
                switch left.first {
                case .newerSchema(path, let onDisk, let known):
                    #expect(onDisk == schema + 1 && known == schema, "\(path)")
                    #expect(try file == unknown(path, newer: 1, at: t), "\(path)")
                case .unreadable(path, let kind): #expect(!kind.contains("Bench"), "\(path)")
                default: Issue.record("\(path) was said to be \(String(describing: left.first))")
                }
            }
            #expect(SharedExchange.readable([path: whole]) { _ in Issue.record("\(path) can be read") } == [path: whole])
        }
        // One of an older schema is read, and so it's restored.
        let older = [Self.lifeModes: try envelope([trip(1, at: t)], schema: 1, at: t)]
        #expect(SharedExchange.readable(older) { _ in } == older)
    }

    /// Version 1 of the life modes and of Lift's summary are read as they are, so one that can't be is damaged too.
    @Test(arguments: [(AppID.macroTrack, "core/life-modes.json"), (.liftTrack, "apps/liftTrack/summary.json")])
    func aDamagedOneOfAnOlderSchemaDoesntEither(app: AppID, path: String) throws {
        let here = try good(path, at: t)
        let result = try take(unknown(path, newer: -1, at: ms(t, 60_000)), at: path, from: app, over: here)
        #expect(result.taken == .refused && result.after == here)
    }

    /// Damaged here, the date it says is worth nothing: the good one comes in over one dated the same or later.
    @Test func aDamagedCopyHereGivesWay() throws {
        for (app, path) in SharedExchange.served(by: .macroTrack).map({ (AppID.macroTrack, $0) }) + own(.liftTrack).map({ (.liftTrack, $0) }) {
            let coming = try good(path, at: t)
            for later: Int64 in [-60_000, 0, 60_000, 2 * Self.day] {
                let result = try take(coming, at: path, from: app, over: unknown(path, at: ms(t, later)))
                #expect(result.taken == .written && result.after == coming, "\(path), \(later) ms later")
            }
        }
    }

    /// What a newer app than this wrote can't be read here either, and isn't damaged. Nothing this app knows replaces it, the profile
    /// included, and of two such files the later stands.
    @Test func aCopyOfANewerSchemaStays() throws {
        for path in SharedExchange.served(by: .macroTrack) {
            let here = try unknown(path, newer: 1, at: t)
            let known = try take(good(path, at: ms(t, 60_000)), at: path, over: here)
            #expect(known.taken == .older && known.after == here, "\(path)")
        }
        for path in own(.macroTrack) {
            let here = try unknown(path, newer: 1, at: t)
            #expect(try take(unknown(path, newer: 1, at: ms(t, -1)), at: path, over: here).taken == .older, "\(path)")
            #expect(try take(unknown(path, newer: 1, at: ms(t, 1)), at: path, over: here).taken == .written, "\(path)")
        }
    }

    /// Only Macro writes it, so there's nothing of Lift's to lose: it comes in, and can be read once Lift is updated.
    @Test func aNewerSummaryIsTakenAndReadsAsNothing() throws {
        let files = temporarySharedFiles()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        try files.put(envelope(macro(50), at: t), at: Self.summary)
        #expect(files.read(.summary(.macroTrack)) != nil)
        let newer = raw(#"{"something": "new"}"#, schema: 2, at: "\(ms(t, 1).wholeMilliseconds)")
        #expect(try SharedExchange.take(newer, at: Self.summary, from: .macroTrack, into: files, by: .liftTrack, now: t) == .written)
        #expect(files.data(at: Self.summary) == newer)
        #expect(files.read(.summary(.macroTrack)) == nil)
        // And an older app's doesn't come back over it.
        let older = try envelope(macro(60), at: ms(t, 2))
        #expect(try SharedExchange.take(older, at: Self.summary, from: .macroTrack, into: files, by: .liftTrack, now: t) == .older)
        #expect(files.data(at: Self.summary) == newer)
    }

    /// Both write these. Lift goes on with its own, which the newer Macro can read.
    @Test(arguments: [("core/profile.json", 2), ("core/life-modes.json", 3)])
    func aNewerProfileIsLeftWithItsOwner(path: String, schema: Int) throws {
        let newer = raw(#"{"something": "new"}"#, schema: schema, at: "\(ms(t, 60_000).wholeMilliseconds)")
        let here = path == Self.profile ? try envelope(profile(height: 180), at: t) : try envelope([trip(1, at: t)], schema: 2, at: t)
        let result = try take(newer, at: path, over: here)
        #expect(result.taken == .newerSchema && result.after == here)
        #expect(try take(newer, at: path).after == nil, "nor with none here")
    }

    /// The app that was updated first still hears of the other's changes: a schema this one can read is judged by its date.
    @Test func anOlderAppsFileStillComesIn() throws {
        let files = temporarySharedFiles()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        let path = "apps/liftTrack/summary.json"
        try files.put(envelope(AppSummary(app: .liftTrack, updated: t), schema: 2, by: .liftTrack, at: t), at: path)
        let older = try envelope(AppSummary(app: .liftTrack, updated: ms(t, 1)), schema: 1, by: .liftTrack, at: ms(t, 1))
        #expect(try SharedExchange.take(older, at: path, from: .liftTrack, into: files, by: .macroTrack, now: t) == .written)
        #expect(files.read(.summary(.liftTrack))?.updated == ms(t, 1))
    }

    @Test func anOlderFileStays() throws {
        for (path, here, coming) in [
            (Self.profile, try envelope(profile(height: 180), at: t), try envelope(profile(height: 170), at: ms(t, -1))),
            (Self.summary, try envelope(macro(50), at: t), try envelope(macro(60), at: ms(t, -1))),
        ] {
            let older = try take(coming, at: path, over: here)
            #expect(older.taken == .older && older.after == here, "\(path)")
            let later = try take(here, at: path, over: coming)
            #expect(later.taken == .written && later.after == here, "\(path)")
        }
        // A date no file can hold is the oldest there is.
        let here = try envelope(macro(50), at: t)
        for damaged in ["1e300", "9223372036854775807", "-1e300"] {
            let file = raw(try #require(String(data: SystemJSON.encoder().encode(macro(60)), encoding: .utf8)), at: damaged)
            #expect(try take(file, at: Self.summary, over: here).taken == .older, "\(damaged)")
            #expect(try take(here, at: Self.summary, over: file).taken == .written, "\(damaged)")
        }
    }

    @Test func theSameBytesWriteNothing() throws {
        let file = try envelope(macro(50), at: t)
        let files = temporarySharedFiles()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        try files.put(file, at: Self.summary)
        let written = try FileManager.default.attributesOfItem(atPath: files.directory.appending(path: Self.summary).path(percentEncoded: false))
        #expect(try SharedExchange.take(file, at: Self.summary, from: .macroTrack, into: files, by: .liftTrack, now: ms(t, 60_000)) == .same)
        let after = try FileManager.default.attributesOfItem(atPath: files.directory.appending(path: Self.summary).path(percentEncoded: false))
        #expect(written[.systemFileNumber] as? UInt64 == after[.systemFileNumber] as? UInt64, "the very file that was there")
    }

    /// Without it two folders could swap for ever.
    @Test func equalDatesEndTheSameInBothFolders() throws {
        for (path, one, other) in [
            (Self.profile, try envelope(profile(height: 180), at: t), try envelope(profile(height: 170), by: .liftTrack, at: t)),
            // The same periods in two envelopes, as when both have merged them.
            (Self.lifeModes, try envelope([trip(1, at: t)], schema: 2, at: t), try envelope([trip(1, at: t)], schema: 2, by: .liftTrack, at: t)),
            // Two edits of one trip in the same millisecond.
            (Self.lifeModes, try envelope([trip(1, at: t, note: 4)], schema: 2, at: t), try envelope([trip(1, at: t, note: 5)], schema: 2, at: t)),
        ] {
            let first = try take(one, at: path, over: other).after
            let second = try take(other, at: path, over: one).after
            #expect(first == second && (first == one || first == other), "\(path)")
        }
        // The same with the dates apart: whichever is the later decides in both.
        let one = try envelope([trip(1, at: t, note: 4)], schema: 2, at: ms(t, 7))
        let other = try envelope([trip(1, at: t, note: 5)], schema: 2, at: t)
        #expect(try take(one, at: Self.lifeModes, over: other).after == one)
        #expect(try take(other, at: Self.lifeModes, over: one).after == one)
    }

    /// By the file's date alone, a trip set in Macro would wait unseen behind anything Lift wrote later.
    @Test func anOlderLifeModesFileStillBringsItsPeriods() throws {
        let files = temporarySharedFiles()
        defer { try? FileManager.default.removeItem(at: files.directory) }
        try files.put(envelope([trip(1, at: t)], schema: 2, by: .liftTrack, at: ms(t, 60_000)), at: Self.lifeModes)
        let older = try envelope([trip(2, at: ms(t, -5))], schema: 2, at: ms(t, -5))
        #expect(try SharedExchange.take(older, at: Self.lifeModes, from: .macroTrack, into: files, by: .liftTrack, now: t) == .merged)
        let merged = try #require(files.envelope(.lifeModes))
        #expect(merged.payload == [trip(1, at: t), trip(2, at: ms(t, -5))])
        #expect(merged.writtenBy == .liftTrack && merged.writtenAt == ms(t, 60_001), "past both")
        // Nothing in it is new now.
        #expect(try SharedExchange.take(older, at: Self.lifeModes, from: .macroTrack, into: files, by: .liftTrack, now: t) == .older)

        // One with all that's here and more is taken as it is, whatever its date.
        let more = try envelope([trip(1, at: t), trip(2, at: ms(t, -5)), trip(3, at: t)], schema: 2, at: ms(t, -9))
        #expect(try SharedExchange.take(more, at: Self.lifeModes, from: .macroTrack, into: files, by: .liftTrack, now: t) == .written)
        #expect(files.data(at: Self.lifeModes) == more)

        // A merged file goes past one that came from a clock far ahead, too.
        let ahead = try envelope([trip(4, at: t)], schema: 2, at: ms(t, 400 * Self.day))
        #expect(try SharedExchange.take(ahead, at: Self.lifeModes, from: .macroTrack, into: files, by: .liftTrack, now: t) == .merged)
        #expect(files.envelope(.lifeModes)?.writtenAt == ms(t, 400 * Self.day + 1))
    }

    @Test func aTombstoneBeatsAnOlderCopy() throws {
        let deleted = try envelope([trip(1, at: ms(t, 10), deleted: true)], schema: 2, at: ms(t, 10))
        // Macro's file is the later, and has the trip as it was before Lift deleted it.
        let copy = try envelope([trip(1, at: t)], schema: 2, at: ms(t, 60_000))
        let result = try take(copy, at: Self.lifeModes, over: deleted)
        #expect(result.taken == .older && result.after == deleted)
        let other = try take(deleted, at: Self.lifeModes, over: copy)
        #expect(other.taken == .written && other.after == deleted)
    }

    /// Damaged life modes here are none: what comes takes their place whole.
    @Test func whatCantBeReadHereGivesWay() throws {
        let good = try envelope([trip(1, at: t)], schema: 2, at: t)
        for here in [raw(#"{"not": "a list"}"#, schema: 2, at: "\(ms(t, 60_000).wholeMilliseconds)"), Data("{".utf8)] {
            let result = try take(good, at: Self.lifeModes, over: here)
            #expect(result.taken == .written && result.after == good)
        }
    }

    @Test func aFileOverTheLimitIsRefused() throws {
        let file = try envelope(macro(50), at: t)
        let largest = file + Data(repeating: UInt8(ascii: " "), count: SharedExchange.largestFile - file.count)
        #expect(try take(largest, at: Self.summary).taken == .written)
        #expect(try take(largest + Data(" ".utf8), at: Self.summary).taken == .refused)
    }

    /// Macro wrote it with its clock years ahead, and was set up again with the clock right. Its news still comes in.
    @Test func aCopyFromAClockOnceAheadGivesWay() throws {
        let ahead = try envelope(macro(50), at: ms(t, 400 * Self.day))
        let result = try take(try envelope(macro(60), at: t), at: Self.summary, over: ahead)
        #expect(result.taken == .written && result.after != ahead)
        // Of two that can't be right, the later, as ever.
        let further = try envelope(macro(70), at: ms(t, 500 * Self.day))
        #expect(try take(further, at: Self.summary, over: ahead).taken == .written)
        #expect(try take(ahead, at: Self.summary, over: further).taken == .older)
        // An edit of the profile is stamped past the copy it changes, so there the date can't get stuck and decides alone.
        let profileAhead = try envelope(profile(height: 180), at: ms(t, 400 * Self.day))
        #expect(try take(try envelope(profile(height: 170), at: t), at: Self.profile, over: profileAhead).taken == .older)
    }

    /// So it is with every file that only one app writes.
    @Test func everyOwnersNewsGetsPastSuchACopy() throws {
        for app in [AppID.macroTrack, .liftTrack] {
            #expect(own(app).count == 3)
            for path in own(app) {
                let news = try good(path, at: t)
                let result = try take(news, at: path, from: app, over: good(path, at: ms(t, 400 * Self.day)))
                #expect(result.taken == .written && result.after == news, "\(path)")
            }
        }
    }

    @Test func aDayAheadIsStillADate() throws {
        let now = try envelope(macro(60), at: t)
        #expect(try take(now, at: Self.summary, over: try envelope(macro(50), at: ms(t, Self.day))).taken == .older, "a day to the millisecond")
        #expect(try take(now, at: Self.summary, over: try envelope(macro(50), at: ms(t, Self.day + 1))).taken == .written)
        // One that came from exactly a day ahead isn't past it either.
        let tomorrow = try envelope(macro(60), at: ms(t, Self.day))
        #expect(try take(tomorrow, at: Self.summary, over: try envelope(macro(50), at: ms(t, Self.day + 1))).taken == .written)
        #expect(
            try take(try envelope(macro(60), at: ms(t, Self.day + 1)), at: Self.summary, over: try envelope(macro(50), at: ms(t, Self.day + 2))).taken
                == .older)
    }

    /// The summary here came from the person's other phone today, and the Macro on this one hasn't been opened for three months.
    @Test func anOwnersOldFileNeverReplacesANewerCopy() throws {
        let here = try envelope(macro(50), at: t)
        let result = try take(try envelope(macro(60), at: ms(t, -90 * Self.day)), at: Self.summary, over: here)
        #expect(result.taken == .older && result.after == here)
    }
}
