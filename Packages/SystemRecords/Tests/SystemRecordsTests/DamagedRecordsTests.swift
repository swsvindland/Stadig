import Foundation
import SystemRecords
import Testing

@testable import SQLiteStore

/// What a damaged or hand-edited backup can say about a record that no app has ever written: a schema version under the
/// first, or a date that isn't one. Each stopped the app, or kept it going for ever, wherever the record was read or next
/// written. Beside each, what there really is comes out as it always has.
@Suite("Damaged records")
struct DamagedRecordsTests {
    // MARK: Dates as they're written

    /// The first date past what whole milliseconds hold: 2^63 of them, some 292 million years on. The dates out here are
    /// two seconds apart.
    static let past = Date(timeIntervalSince1970: 9_223_372_036_854_775_808 / 1000)
    /// The last one they hold on the other side, 2^63 of them before 1970.
    static let first = Date(timeIntervalSince1970: -9_223_372_036_854_775_808 / 1000)

    private func written(_ dates: [Date]) throws -> String { String(decoding: try SystemJSON.encoder().encode(dates), as: UTF8.self) }

    private func read(_ text: String) throws -> [Date] { try SystemJSON.decoder().decode([Date].self, from: Data(text.utf8)) }

    /// From the first day of year 1 to the last of 9999, every month or so of it, on the millisecond and between two.
    @Test func everyRealDateIsWrittenAsItAlwaysWas() throws {
        var dates: [Date] = []
        for milliseconds in stride(from: Int64(-62_135_596_800_000), through: 253_402_300_799_999, by: 2_678_400_123) {
            let date = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
            for part in [0, 0.000_1, 0.000_4, 0.000_5, 0.000_6, 0.25, 0.999_9] { dates.append(date.addingTimeInterval(part)) }
        }
        #expect(dates.count > 800_000)
        let text = try written(dates)
        #expect(text == "[" + dates.map { "\(Int64(($0.timeIntervalSince1970 * 1000).rounded()))" }.joined(separator: ",") + "]")
        #expect(try written(read(text)) == text)
    }

    @Test func aFewDatesByTheirText() throws {
        let seconds = [-62_135_596_800, -86_400.001, -1.000_6, -0.001, 0, 0.000_4, 1_781_000_000.123_4, 1_781_000_000.123_6, 253_402_300_799.999]
        #expect(
            try written(seconds.map { Date(timeIntervalSince1970: $0) })
                == "[-62135596800000,-86400001,-1001,-1,0,0,1781000000123,1781000000124,253402300799999]")
    }

    /// The last ones there's room for are written as they were, and nothing past them changes how.
    @Test func theLastDatesThereIsRoomForAreWrittenAsTheyWere() throws {
        #expect(try written([before(Self.past, 1), before(Self.past, 2)]) == "[9223372036854773760,9223372036854771712]")
        #expect(
            try written([Self.first, after(Self.first, 1), after(Self.first, 2)])
                == "[-9223372036854775808,-9223372036854773760,-9223372036854771712]")
    }

    @Test(arguments: [
        (past, "9223372036854773760"), (after(past, 1), "9223372036854773760"), (Date(timeIntervalSince1970: 1e297), "9223372036854773760"),
        (Date(timeIntervalSince1970: .infinity), "9223372036854773760"), (before(first, 1), "-9223372036854775808"),
        (Date(timeIntervalSince1970: -1e297), "-9223372036854775808"),
    ]) func aDatePastThemIsWrittenAsTheFurthestThatReadsBackTheSame(date: Date, text: String) throws {
        #expect(try written([date]) == "[\(text)]")
        #expect(try written(read("[\(text)]")) == "[\(text)]")
    }

    // MARK: Stamps

    @Test(arguments: damagedDates) func aVersionWithADamagedStampIsTheOldest(date: Date) {
        #expect(version(at: date).updatedAt == Date(timeIntervalSince1970: 0))
        for real in [before(Self.past, 2), after(Self.first, 1)] { #expect(version(at: real).updatedAt == real) }
    }

    /// The last stamp there is has no millisecond after it, so what's stamped past it is stamped the same, which a save and a
    /// delete both get by on.
    @Test func aStampPastTheLastIsTheLast() {
        let last = before(Self.past, 2)
        #expect(RecordRules.changeStamp(now: t, after: last) == last)
        #expect(RecordRules.deletionStamp(now: t, after: version(at: last)) == last)
        #expect(RecordRules.save(version(at: last), over: version(at: last), knownSchema: 1) == .write)
        #expect(RecordRules.changeStamp(now: t, after: after(Self.first, 1)) == t)
    }

    @Test(arguments: damagedDates) func aDamagedStampLosesToAnyRealOne(date: Date) {
        let damaged = version(at: date, payload: #"{"z":1}"#)
        for real in [version(at: t), version(at: t, deleted: true)] {
            #expect(RecordRules.newest([damaged, real]) == real && RecordRules.newest([real, damaged]) == real)
            #expect(!RecordRules.importReplaces(damaged, over: real) && RecordRules.importReplaces(real, over: damaged))
            #expect(RecordRules.save(real, over: damaged, knownSchema: 1) == .write)
            #expect(RecordRules.save(damaged, over: real, knownSchema: 1) == .olderThanStored)
        }
        #expect(RecordRules.importReplaces(damaged, over: nil))
        #expect(RecordRules.changeStamp(now: t, after: date) == t)
        #expect(RecordRules.changeStamp(now: date, after: t) == ms(t, 1))
        #expect(RecordRules.deletionStamp(now: t, after: damaged) == t)
    }

    // MARK: In a database

    /// A backup of one lift for each stamp, as text: a stamp like these can't be written by the app.
    private func backup(_ copies: (name: String, stamp: String)..., id: UUID, schema: Int = 2) -> Data {
        let records = copies.map { copy in
            #"{"kind":"lift","uuid":"\#(id)","updatedAt":\#(copy.stamp),"schemaVersion":\#(schema),"deleted":false,"#
                + #""payload":{"id":"\#(id)","name":"\#(copy.name)","notes":"","reps":5,"updatedAt":\#(copy.stamp)}}"#
        }
        return Data(
            #"{"format":"system-backup","formatVersion":1,"app":"liftTrack","created":0,"records":[\#(records.joined(separator: ","))]}"#.utf8)
    }

    private func name(_ database: RecordDatabase, _ id: UUID) throws -> String? { try database.get(Lift.self, id: id)?.name }

    @Test(arguments: ["1e300", "-1e300", "9223372036854775808", "9223372036854773760", "-9223372036854775808"])
    func aDamagedCopyIsRestoredAndNeverReplacesARealOne(stamp: String) throws {
        let id = UUID()
        let damaged = backup(("Damaged", stamp), id: id)
        let real = backup(("Real", "1000"), id: id)
        let database = try RecordDatabase.inMemory()
        #expect(try database.importBackup(damaged, app: .liftTrack).records == 1)
        #expect(try name(database, id) == "Damaged")
        #expect(try database.importBackup(real, app: .liftTrack).records == 1)
        #expect(try name(database, id) == "Real")
        #expect(try database.importBackup(damaged, app: .liftTrack).records == 0)
        #expect(try name(database, id) == "Real")
    }

    @Test(arguments: ["1e300", "-1e300", "9223372036854773760"]) func theNextSaveAndTheNextDeleteBeatADamagedCopy(stamp: String) throws {
        let id = UUID()
        let database = try RecordDatabase.inMemory()
        try database.importBackup(backup(("Damaged", stamp), id: id), app: .liftTrack)
        var lift = try #require(try database.get(Lift.self, id: id))
        lift.name = "Changed"
        lift.updatedAt = t
        #expect(try database.save([lift]) == [id: .written])
        #expect(try database.get(Lift.self, id: id) == lift)

        let other = try RecordDatabase.inMemory()
        try other.importBackup(backup(("Damaged", stamp), id: id), app: .liftTrack)
        try other.delete(Lift.self, ids: [id], now: t)
        #expect(try other.all(Lift.self).isEmpty && other.deletedIDs(Lift.self) == [id])
        #expect(try BackupFile(data: other.exportBackup(app: .liftTrack, created: t)).records.map(\.updatedAt) == [t])
    }

    /// It's read with the stamp its row has, so whatever picks the newer of two records agrees. Saved again as it was read, it's
    /// stored, and everything else about it stays.
    @Test func aDamagedCopySavedAsItIsIsKept() throws {
        let id = UUID()
        let database = try RecordDatabase.inMemory()
        try database.importBackup(backup(("Damaged", "1e300"), id: id), app: .liftTrack)
        let lift = try #require(try database.get(Lift.self, id: id))
        #expect(lift == Lift(id: id, name: "Damaged", updatedAt: Date(timeIntervalSince1970: 0)))
        #expect(try database.save([lift]) == [id: .written])
        #expect(try database.get(Lift.self, id: id) == lift)
        var unread = lift
        unread.updatedAt = Date(timeIntervalSince1970: 1e297)
        #expect(try database.save([unread]) == [id: .written] && database.get(Lift.self, id: id) == lift)
        let new = Lift(name: "New", updatedAt: unread.updatedAt)
        #expect(try database.insert([new]).stored.map(\.updatedAt) == [Date(timeIntervalSince1970: 0)])
    }

    @Test func twoDamagedCopiesSettleTheSameInEitherOrder() throws {
        let id = UUID()
        let (one, two) = (backup(("One", "1e300"), id: id), backup(("Two", "-1e300"), id: id))
        var kept: [Data] = []
        for order in [[one, two], [two, one], [two, one, two]] {
            let database = try RecordDatabase.inMemory()
            for data in order { try database.importBackup(data, app: .liftTrack) }
            kept.append(try database.exportBackup(app: .liftTrack, created: t))
        }
        #expect(Set(kept).count == 1)
        // The row's stamp is written as the oldest, and the payload as it came.
        let record = try #require(try BackupFile(data: kept[0]).records.first)
        #expect(record.updatedAt == Date(timeIntervalSince1970: 0))
        #expect(String(decoding: record.payload, as: UTF8.self).contains("e+300"))
    }

    // MARK: A date inside a record

    /// A record with a date of its own beside its stamp, as settings have the day they were first set.
    private struct Dated: StoredRecord, Equatable {
        static let kind = "dated"
        static let schemaVersion = 1
        var id = UUID()
        var made: Date
        var updatedAt: Date
    }

    @Test(arguments: [("1e300", 9_223_372_036_854_773_760), ("-1e300", Int64.min)])
    func aRecordWithADamagedDateIsReadAndSavedAgain(made: String, written: Int64) throws {
        let id = UUID()
        let backup = Data(
            (#"{"format":"system-backup","formatVersion":1,"app":"liftTrack","created":0,"records":[{"kind":"dated","uuid":"\#(id)","#
                + #""updatedAt":1000,"schemaVersion":1,"deleted":false,"payload":{"id":"\#(id)","made":\#(made),"updatedAt":1000}}]}"#).utf8)
        let database = try RecordDatabase.inMemory()
        try database.importBackup(backup, app: .liftTrack)
        var dated = try #require(try database.get(Dated.self, id: id))
        #expect(dated.made.timeIntervalSince1970 == Double(made)! / 1000)
        for stamp in [t, ms(t, 1)] {
            dated.updatedAt = stamp
            #expect(try database.save([dated]) == [id: .written])
            dated = try #require(try database.get(Dated.self, id: id))
            #expect(dated.made.wholeMilliseconds == written && dated.updatedAt == stamp)
        }
    }

    // MARK: Schema versions

    /// Every schema there's been is migrated as it was, and one under the first as the first is.
    @Test(.timeLimit(.minutes(1)), arguments: [1, 0, -1, -9_007_199_254_740_991, .min]) func aSchemaUnderTheFirstIsTheFirst(schema: Int) throws {
        let id = UUID()
        let old = try v1Payload(id: id, title: "Squat", reps: 5, updatedAt: t)
        let lift = try RecordCoding.decode(Lift.self, payload: old, schemaVersion: schema, decoder: SystemJSON.decoder())
        #expect(lift == Lift(id: id, name: "Squat", reps: 5, notes: "", updatedAt: t))
        // A type with no older shape has nothing to migrate.
        let weight = Weight(kilos: 80, updatedAt: t)
        let payload = try SystemJSON.encoder().encode(weight)
        #expect(try RecordCoding.decode(Weight.self, payload: payload, schemaVersion: schema, decoder: SystemJSON.decoder()) == weight)
    }

    @Test func theStepsAreEachVersionFromTheStoredOneUp() {
        for current in 1...6 {
            for stored in 1...current { #expect(Array(RecordCoding.steps(from: stored, to: current)) == Array(stored..<current)) }
            for stored in [0, -1, .min] { #expect(RecordCoding.steps(from: stored, to: current) == 1..<current) }
            #expect(RecordCoding.steps(from: .max, to: current).isEmpty)
        }
    }

    /// Restored, read, and in the next backup as it came.
    @Test(.timeLimit(.minutes(1))) func aRecordUnderTheFirstSchemaIsReadAndKept() throws {
        let id = UUID()
        let payload = String(decoding: try v1Payload(id: id, title: "Squat", reps: 5, updatedAt: t), as: UTF8.self)
        let backup = Data(
            (#"{"format":"system-backup","formatVersion":1,"app":"liftTrack","created":0,"records":[{"kind":"lift","uuid":"\#(id)","#
                + #""updatedAt":1781000000000,"schemaVersion":-1000000000,"deleted":false,"payload":\#(payload)}]}"#).utf8)
        let database = try RecordDatabase.inMemory()
        try database.importBackup(backup, app: .liftTrack)
        #expect(try database.all(Lift.self) == [Lift(id: id, name: "Squat", reps: 5, notes: "", updatedAt: t)])
        #expect(try BackupFile(data: database.exportBackup(app: .liftTrack, created: t)).records.map(\.schemaVersion) == [-1_000_000_000])
    }
}

/// `date`, `steps` of the smallest there is later: far from now, that's seconds.
func after(_ date: Date, _ steps: Int) -> Date {
    Date(timeIntervalSinceReferenceDate: (0..<steps).reduce(date.timeIntervalSinceReferenceDate) { seconds, _ in seconds.nextUp })
}

/// `date`, `steps` of the smallest there is earlier.
func before(_ date: Date, _ steps: Int) -> Date {
    Date(timeIntervalSinceReferenceDate: (0..<steps).reduce(date.timeIntervalSinceReferenceDate) { seconds, _ in seconds.nextDown })
}

/// Dates whole milliseconds have no room for, the nearest first, and then the two that one of them was written as.
let damagedDates = [
    DamagedRecordsTests.past, after(DamagedRecordsTests.past, 1), before(DamagedRecordsTests.first, 1), Date(timeIntervalSince1970: 1e297),
    Date(timeIntervalSince1970: -1e297), Date(timeIntervalSince1970: .infinity), Date(timeIntervalSince1970: .nan),
    before(DamagedRecordsTests.past, 1), DamagedRecordsTests.first,
]
