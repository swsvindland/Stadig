import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords
import Testing

@testable import LiftCore
@testable import SQLiteStore

extension LiftCoreSuites {
    /// What Stadig Lift saves to Health Connect: the list the handle keeps, and what Kotlin says became of it. What's written there, and how a
    /// second time is the same record, is `:health`'s, with tests on a device.
    @Suite("What's saved to Health Connect")
    struct HealthWritesTests: SheetSuite {
        typealias Phone = HealthTests.Phone
        typealias Live = LiveSessionTests
        typealias Tape = MeasurementTests
        typealias Records = RecordAnswerTests
        typealias LiftAppTests = LiftCoreSuites.LiftAppTests

        /// What there is to write, having `tried` some.
        @discardableResult
        static func ask(_ phone: Phone, tried: [Int] = [], done: [Int] = [], refused: [Int] = [], at millis: Int64 = now) throws -> [HealthWrite] {
            let request = HealthWritesRequest(tried: tried, done: done, refused: refused)
            let answer: HealthWrites = try decoded(
                phone.app.healthWritesJSON(requestJSON: BridgeJSON.string(request), nowMillis: millis, zoneID: Today.oslo))
            return answer.writes
        }

        static func kinds(_ writes: [HealthWrite]) -> [String] { writes.map(\.kind) }

        /// Upper A, on the Monday at noon, with one set in it, finished ten minutes later.
        static func finished(in folder: URL, _ before: (Phone) throws -> Void = { _ in }) throws -> (phone: Phone, id: UUID) {
            let (app, start) = try Live.started(in: folder)
            let phone = Phone(app)
            try before(phone)
            _ = try Live.send(app, Live.request("log", set: try Live.logger(start).setID), at: Live.at(10))
            let id = try #require(start.live?.id)
            _ = try Live.finish(app, id, at: Live.at(600))
            return (phone, try #require(UUID(uuidString: id)))
        }

        /// The sample lifter's phone, connected, and its newest sessions.
        static func sample() throws -> (phone: Phone, sessions: [SessionRecord]) {
            let phone = Phone(try PlanScreenTests.seeded())
            // The sample's own settings have it off.
            try phone.ask("saves", on: true)
            return (phone, try #require(phone.app.read).sessions.sorted { $0.start > $1.start })
        }

        // MARK: Sessions

        @Test func aFinishedSessionIsToBeSaved() throws {
            try DataTests.inAFolder { folder in
                let (phone, id) = try Self.finished(in: folder) { try $0.ask(at: Live.at(0)) }
                let record = try #require(try Live.records(phone.app).first)
                let write = HealthWrite(
                    number: 1, kind: "saveSession", id: id.uuidString.lowercased(), version: 2, fromMillis: record.start.wholeMilliseconds,
                    toMillis: record.end.wholeMilliseconds, fromOffsetSeconds: 7200, toOffsetSeconds: 7200, title: "Upper A")
                #expect(try Self.ask(phone, at: Live.at(601)) == [write] && record.start < record.end)
                // The answer was lost: the same again.
                #expect(try Self.ask(phone, at: Live.at(602)) == [write])
                #expect(try Self.ask(phone, tried: [1], done: [1], at: Live.at(603)).isEmpty)
                // Finish sent again finds it finished, and saves nothing more.
                _ = try Live.finish(phone.app, id.uuidString, at: Live.at(700))
                #expect(try Self.ask(phone, at: Live.at(701)).isEmpty)
            }
        }

        @Test func notWithTheSwitchOff() throws {
            try DataTests.inAFolder { folder in
                let (phone, id) = try Self.finished(in: folder) { try $0.ask("saves", on: false, at: Live.at(0)) }
                #expect(try Self.ask(phone, at: Live.at(601)).isEmpty)
                // Turned on afterwards, it's for the next one.
                try phone.ask("saves", on: true, at: Live.at(602))
                #expect(try Self.ask(phone, at: Live.at(603)).isEmpty)
                // What's there already goes, as on iOS.
                try phone.ask("saves", on: false, at: Live.at(604))
                #expect(try Records.ask(phone.app, "delete", "session", id, at: Live.at(605)).done)
                #expect(try Self.kinds(Self.ask(phone, at: Live.at(606))) == ["deleteSession"])
            }
        }

        /// Turned off while one still waits: the person has said no before it went.
        @Test func theSwitchTurnedOffHoldsWhatWaits() throws {
            try DataTests.inAFolder { folder in
                let (phone, _) = try Self.finished(in: folder) { try $0.ask(at: Live.at(0)) }
                try phone.ask("saves", on: false, at: Live.at(601))
                #expect(try Self.ask(phone, at: Live.at(602)).isEmpty)
            }
        }

        /// Turned on before anybody had asked what there is to save: what ended while it was off isn't for that.
        @Test func theSwitchTurnedOnIsForTheNextSession() throws {
            try DataTests.inAFolder { folder in
                let (phone, _) = try Self.finished(in: folder) { try $0.ask("saves", on: false, at: Live.at(0)) }
                try phone.ask("saves", on: true, at: Live.at(601))
                #expect(try Self.ask(phone, at: Live.at(602)).isEmpty)
            }
        }

        @Test func notWithoutThePermission() throws {
            for granted: [HealthStanding.Kind] in [[], [.weight, .saveBodyFat]] {
                try DataTests.inAFolder { folder in
                    let (phone, _) = try Self.finished(in: folder) { try $0.ask(granted: granted, at: Live.at(0)) }
                    #expect(try Self.ask(phone, at: Live.at(601)).isEmpty)
                }
            }
        }

        /// A session left open for hours is closed by the first read, before Kotlin has said what the person chose.
        @Test func aLeftSessionWaitsForTheChoice() throws {
            for saves in [true, false] {
                try DataTests.inAFolder { folder in
                    let (app, start) = try Live.started(in: folder)
                    _ = try Live.send(app, Live.request("log", set: try Live.logger(start).setID), at: Live.at(300))
                    let late = Live.at(10 + 7 * 3600)
                    let phone = Phone(try Live.openApp(folder))
                    #expect(try Self.ask(phone, at: late).isEmpty)
                    #expect(try Live.records(phone.app).count == 1)
                    try phone.ask("saves", on: saves, at: late + 1000)
                    #expect(try Self.kinds(Self.ask(phone, at: late + 2000)) == (saves ? ["saveSession"] : []))
                }
            }
        }

        @Test func aDeletedSessionLeaves() throws {
            let (phone, sessions) = try Self.sample()
            let id = try #require(sessions.first).id
            #expect(try Records.ask(phone.app, "delete", "session", id).done)
            #expect(try Self.ask(phone) == [HealthWrite(number: 1, kind: "deleteSession", id: id.uuidString.lowercased(), version: 0)])
            // Deleted already, and asked again: once is enough.
            #expect(try Records.ask(phone.app, "delete", "session", id).done)
            #expect(try Self.ask(phone).count == 1)
        }

        @Test func anUndoSavesItAgain() throws {
            let (phone, sessions) = try Self.sample()
            let session = try #require(sessions.first)
            #expect(try Records.ask(phone.app, "delete", "session", session.id).done)
            #expect(try Records.ask(phone.app, "undo", "session", session.id, at: Self.now + 1000).done)
            let writes = try Self.ask(phone)
            #expect(Self.kinds(writes) == ["deleteSession", "saveSession"] && writes.map(\.number) == [1, 2])
            #expect(writes.last?.fromMillis == session.start.wholeMilliseconds && writes.last?.title == session.title)
            // Put back already, and asked again: once is enough.
            #expect(try Records.ask(phone.app, "undo", "session", session.id, at: Self.now + 2000).done)
            #expect(try Self.ask(phone).count == 2)
        }

        @Test func severalDeletedAndOneUndoSavesThemAll() throws {
            let (phone, sessions) = try Self.sample()
            let ids = sessions.prefix(3).map(\.id)
            for id in ids { #expect(try Records.ask(phone.app, "delete", "session", id).done) }
            for id in ids { #expect(try Records.ask(phone.app, "undo", "session", id, at: Self.now + 1000).done) }
            let writes = try Self.ask(phone)
            #expect(Self.kinds(writes) == Array(repeating: "deleteSession", count: 3) + Array(repeating: "saveSession", count: 3))
            #expect(writes.suffix(3).map(\.id) == ids.map { $0.uuidString.lowercased() })
        }

        /// From an iPhone's backup, say: this app never saved it there, so there's nothing to delete, and an Undo doesn't put it there.
        @Test(arguments: ["iPhone", "Watch", "Apple Watch"]) func anotherDevicesSessionStaysOut(_ device: String) throws {
            var session = try Today.session(14, "Upper A")
            session.device = device
            let phone = Phone(try Today.setUp { try $0.save([session]) })
            try phone.ask()
            #expect(try Records.ask(phone.app, "delete", "session", session.id).done)
            #expect(try Records.ask(phone.app, "undo", "session", session.id, at: Self.now + 1000).done)
            #expect(try Self.ask(phone).isEmpty && Live.records(phone.app).map(\.id) == [session.id])
        }

        /// Finished, and not in the store: it's still running, and goes to Health Connect with the finish that works.
        @Test func aFinishThatIsntKeptIsntSavedThere() throws {
            try DataTests.inAFolder { folder in
                let (app, start) = try Live.started(in: folder)
                let phone = Phone(app)
                try phone.ask(at: Live.at(0))
                _ = try Live.send(app, Live.request("log", set: try Live.logger(start).setID), at: Live.at(10))
                let id = try #require(start.live?.id)
                app.database.nextCommitFailure = .database(code: 13, message: "disk full")
                #expect(throws: LiftCoreError.self) { try Live.finish(app, id, at: Live.at(600)) }
                #expect(try Self.ask(phone, at: Live.at(601)).isEmpty)
                _ = try Live.finish(app, id, at: Live.at(602))
                #expect(try Self.kinds(Self.ask(phone, at: Live.at(603))) == ["saveSession"])
            }
        }

        /// The session is over once it's in the store, and nobody finishes it again: what fails after that doesn't keep it out.
        @Test func aFinishWhoseAnswerFailsIsSavedThere() throws {
            try DataTests.inAFolder { folder in
                let (app, start) = try Live.started(in: folder)
                let phone = Phone(app)
                try phone.ask(at: Live.at(0))
                _ = try Live.send(app, Live.request("log", set: try Live.logger(start).setID), at: Live.at(10))
                app.beforeRead = { .storage("gone") }
                DataTests.expectStorage { _ = try Live.finish(app, try #require(start.live?.id), at: Live.at(600)) }
                app.beforeRead = nil
                #expect(try Self.kinds(Self.ask(phone, at: Live.at(601))) == ["saveSession"])
            }
        }

        /// Health Connect refuses one of no length, and one that ends before it began.
        @Test func aSessionWithoutALengthIsntWritten() throws {
            for seconds in [0.0, -60] {
                let start = Self.date(Self.now - 7_200_000)
                var session = try Today.session(14, "Upper A")
                (session.start, session.end, session.device) = (start, start.addingTimeInterval(seconds), LiftApp.deviceName)
                let phone = Phone(try Today.setUp { try $0.save([session]) })
                try phone.ask()
                #expect(try Records.ask(phone.app, "delete", "session", session.id).done)
                #expect(try Records.ask(phone.app, "undo", "session", session.id, at: Self.now + 1000).done)
                #expect(try Self.kinds(Self.ask(phone)) == ["deleteSession"], "\(seconds)")
            }
        }

        /// The night the clocks went back all over Europe, from half past eleven to half past one in Greenwich's time. By the session's own
        /// zone, and the phone's for one from before it was kept.
        @Test func theZonesOffsetOnEachSideOfTheChange() throws {
            let start = try #require(try? Date("2026-10-24T23:30:00Z", strategy: .iso8601))
            for (zone, offsets) in [("Europe/London", [3600, 0]), (nil, [7200, 3600])] {
                var session = try Today.session(14, "Night shift")
                (session.start, session.end, session.timeZoneID) = (start, start.addingTimeInterval(7200), zone)
                session.device = LiftApp.deviceName
                let phone = Phone(try Today.setUp { try $0.save([session]) })
                try phone.ask()
                #expect(try Records.ask(phone.app, "delete", "session", session.id).done)
                #expect(try Records.ask(phone.app, "undo", "session", session.id, at: Self.now + 1000).done)
                let write = try #require(try Self.ask(phone).last)
                #expect([write.fromOffsetSeconds, write.toOffsetSeconds] == offsets, "\(zone ?? "none")")
            }
        }

        // MARK: Body fat

        /// A check-in of today with this body fat, saved from its sheet.
        static func checkIn(_ phone: Phone, _ text: String, over id: UUID? = nil, at millis: Int64 = now) throws -> UUID {
            let opened = try Tape.open(phone.app, id)
            let typed = try Tape.typed(phone.app, text, "bodyFatPercent", opened.draft, at: millis)
            try Tape.save(phone.app, typed.draft, at: millis)
            return try #require(UUID(uuidString: opened.draft.id))
        }

        @Test func aBodyFatIsSaved() throws {
            let phone = Phone(try Today.setUp())
            try phone.ask()
            let id = try Self.checkIn(phone, "17.5")
            let write = try #require(try Self.ask(phone).first)
            #expect(write.kind == "saveBodyFat" && write.id == id.uuidString.lowercased() && write.percent == 17.5)
            #expect(write.fromMillis == Self.now && write.toMillis == nil && write.fromOffsetSeconds == 3600 && write.title == nil)
        }

        /// The switch is about sessions. What's typed on the tape goes whenever Health Connect is used, as on iOS.
        @Test func aBodyFatGoesWithTheSwitchOff() throws {
            let phone = Phone(try Today.setUp())
            try phone.ask("saves", on: false)
            _ = try Self.checkIn(phone, "17.5")
            #expect(try Self.kinds(Self.ask(phone)) == ["saveBodyFat"])
        }

        @Test func aLaterOneTakesItsPlaceThoughTheClockWasSetBack() throws {
            let phone = Phone(try Today.setUp())
            try phone.ask()
            let id = try Self.checkIn(phone, "17.5")
            _ = try Self.checkIn(phone, "16", over: id, at: Self.now - 3_600_000)
            let writes = try Self.ask(phone)
            #expect(writes.map(\.percent) == [17.5, 16] && writes[0].id == writes[1].id && writes[1].version > writes[0].version)
        }

        @Test func anEmptiedBodyFatIsDeleted() throws {
            let phone = Phone(try Tape.kept())
            try phone.ask()
            _ = try Self.checkIn(phone, "", over: Tape.id)
            #expect(try Self.ask(phone) == [HealthWrite(number: 1, kind: "deleteBodyFat", id: Tape.id.uuidString.lowercased(), version: 0)])
        }

        @Test func aDeletedCheckInTakesItsBodyFat() throws {
            let phone = Phone(try Tape.kept())
            try phone.ask()
            #expect(try Records.ask(phone.app, "delete", "measurement", Tape.id).done)
            #expect(try Records.ask(phone.app, "undo", "measurement", Tape.id, at: Self.now + 1000).done)
            let writes = try Self.ask(phone)
            #expect(Self.kinds(writes) == ["deleteBodyFat", "saveBodyFat"])
            // Noon of its own day, and past the version it had.
            #expect(writes.last?.fromMillis == (try Today.decemberAt(10)) && (writes.last?.version ?? 0) >= Self.now + 1000)
            #expect(try Records.ask(phone.app, "undo", "measurement", Tape.id, at: Self.now + 2000).done)
            #expect(try Self.ask(phone).count == 2, "it was back already")
        }

        /// It would go on counting for as long as it was the last that was read.
        @Test func aDeletedBodyFatIsReadAgain() throws {
            let phone = Phone(try Tape.kept())
            try phone.read { $0.bodyFat = HealthSample(atMillis: Self.now, value: 17) }
            #expect(try Records.ask(phone.app, "delete", "measurement", Tape.id).done)
            #expect(try Self.ask(phone, tried: [1]).count == 1 && phone.ask().read == nil, "it's there still")
            #expect(try Self.ask(phone, tried: [1], done: [1]).isEmpty)
            #expect(try phone.ask(at: Self.now + 1000).read != nil)
        }

        @Test func aCheckInWithoutBodyFatWritesNothing() throws {
            let phone = Phone(try Today.setUp())
            try phone.ask()
            let typed = try Tape.typed(phone.app, "84", "waistCm", try Tape.open(phone.app).draft)
            try Tape.save(phone.app, typed.draft)
            let id = try #require(UUID(uuidString: typed.draft.id))
            #expect(try Tape.stored(phone.app).contains { $0.id == id })
            #expect(try Records.ask(phone.app, "delete", "measurement", id).done)
            #expect(try Self.ask(phone).isEmpty)
        }

        // MARK: Before it's known, and while it isn't there

        /// Finished before the app had looked at all. The look that says the switch is off can't tell of Health Connect, and the choice stands
        /// all the same.
        @Test func aNoCountsThoughHealthConnectSaidNothing() throws {
            for no in ["saves", "disconnect"] {
                try DataTests.inAFolder { folder in
                    let (phone, _) = try Self.finished(in: folder)
                    try phone.ask(no, on: no == "saves" ? false : nil, granted: nil, at: Live.at(601))
                    try phone.ask(no == "saves" ? "saves" : "asked", on: no == "saves" ? true : nil, at: Live.at(602))
                    #expect(try Self.ask(phone, at: Live.at(603)).isEmpty, "\(no)")
                }
            }
        }

        /// Health Connect is missing for a moment while it's updated. What waits is there afterwards, and what came up meanwhile.
        @Test func theListIsKeptWhileHealthConnectIsMissing() throws {
            try DataTests.inAFolder { folder in
                let (phone, id) = try Self.finished(in: folder) { try $0.ask(at: Live.at(0)) }
                try phone.ask(availability: "missing", granted: nil, at: Live.at(601))
                #expect(try Self.ask(phone, at: Live.at(602)).isEmpty, "there's nothing to write to")
                #expect(try Records.ask(phone.app, "delete", "session", id, at: Live.at(603)).done)
                // It can't be told next, and then it's back.
                try phone.ask(granted: nil, at: Live.at(604))
                try phone.ask(at: Live.at(605))
                #expect(try Self.kinds(Self.ask(phone, at: Live.at(606))) == ["saveSession", "deleteSession"])
            }
        }

        /// What's a no counts meanwhile too, and so does a phone that can't have it, and a permission that's gone when it's back.
        @Test func aNoWhileItsMissingEmptiesTheList() throws {
            let noes: [(String, (Phone) throws -> Void)] = [
                ("switch", { try $0.ask("saves", on: false, availability: "missing", granted: nil, at: Live.at(602)) }),
                ("disconnect", { try $0.ask("disconnect", availability: "missing", granted: nil, at: Live.at(602)) }),
                ("unavailable", { try $0.ask(availability: "unavailable", granted: nil, at: Live.at(602)) }),
                ("permission", { try $0.ask(granted: [.weight], at: Live.at(602)) }),
            ]
            for (name, no) in noes {
                try DataTests.inAFolder { folder in
                    let (phone, _) = try Self.finished(in: folder) { try $0.ask(at: Live.at(0)) }
                    try phone.ask(availability: "missing", granted: nil, at: Live.at(601))
                    try no(phone)
                    #expect(try Self.ask(phone, at: Live.at(603)).isEmpty, "\(name)")
                    try phone.ask("asked", at: Live.at(604))
                    #expect(try Self.ask(phone, at: Live.at(605)).isEmpty, "\(name)")
                }
            }
        }

        // MARK: What becomes of them

        @Test func writesComeInOrderUntilTheyreDone() throws {
            let (phone, sessions) = try Self.sample()
            for session in sessions.prefix(4) { #expect(try Records.ask(phone.app, "delete", "session", session.id).done) }
            #expect(try Self.ask(phone).map(\.number) == [1, 2, 3, 4])
            // The second is refused, and the third had to wait.
            #expect(try Self.ask(phone, tried: [1, 2, 3, 4], done: [1], refused: [2]).map(\.number) == [3, 4])
            let another = sessions[4]
            #expect(try Records.ask(phone.app, "delete", "session", another.id).done)
            #expect(try Self.ask(phone).map(\.number) == [3, 4, 5])
            #expect(try Self.ask(phone, tried: [3, 4, 5], done: [3, 4, 5]).isEmpty)
        }

        /// One that Health Connect can never do just now would keep all behind it out.
        @Test func oneThatAlwaysWaitsIsLetGoOf() throws {
            let (phone, sessions) = try Self.sample()
            for session in sessions.prefix(2) { #expect(try Records.ask(phone.app, "delete", "session", session.id).done) }
            for _ in 0..<4 {
                #expect(try Self.ask(phone, tried: [1, 2]).map(\.number) == [1, 2])
                // Asked without having tried, as on a return: that's no round.
                #expect(try Self.ask(phone).map(\.number) == [1, 2])
            }
            #expect(try Self.ask(phone, tried: [1, 2]).map(\.number) == [2])
            #expect(try Self.ask(phone, tried: [2]).map(\.number) == [2], "it has its own five")
        }

        // MARK: Letting go of them

        @Test func aDisconnectForgetsTheWrites() throws {
            let (phone, sessions) = try Self.sample()
            #expect(try Records.ask(phone.app, "delete", "session", try #require(sessions.first).id).done)
            try phone.ask("disconnect")
            #expect(try Self.ask(phone).isEmpty)
            #expect(try Records.ask(phone.app, "delete", "session", sessions[1].id).done)
            #expect(try Self.ask(phone).isEmpty)
            try phone.ask("asked")
            #expect(try Self.ask(phone).isEmpty, "what was done meanwhile isn't Health Connect's")
        }

        @Test func aRestoreForgetsTheWrites() throws {
            try DataTests.inAFolder { folder in
                let (phone, _) = try Self.finished(in: folder) { try $0.ask(at: Live.at(0)) }
                try DataTests.restore(phone.app)
                #expect(try Self.ask(phone, at: DataTests.october).isEmpty)
            }
        }

        @Test func anEraseForgetsTheWrites() throws {
            let (phone, sessions) = try Self.sample()
            #expect(try Records.ask(phone.app, "delete", "session", try #require(sessions.first).id).done)
            _ = try phone.app.debugErase(nowMillis: Self.now, zoneID: Today.oslo)
            #expect(try Self.ask(phone).isEmpty)
            // An answer about the ones before isn't about the next, which has a number of its own.
            _ = try LiftAppTests.finish(phone.app, nowMillis: Self.now)
            _ = try Self.checkIn(phone, "17.5")
            #expect(try Self.ask(phone, tried: [1], done: [1]).map(\.number) == [2])
        }
    }
}
