import BridgeSupport
import Foundation
import LiftEngine
import SystemCore
import SystemRecords

// What goes to Health Connect: a finished session as a workout, and a body fat from the tape. The handle keeps a list of what's to be saved and
// deleted, in the order it happened, and Kotlin works through it (`healthWritesJSON`). One that's done twice is the same record there, by its
// id, so a list whose answer was lost is simply worked through again.
//
// People close the app right after Finish, and Android ends one that nobody looks at. So what still waits is on disk too, each by its kind and
// its record's id and nothing more, and the next process makes the writes anew from the records.

extension LiftApp {
    /// What's to be saved to Health Connect and taken out of it.
    struct HealthWriting {
        enum Kind: String, CaseIterable {
            case saveSession, deleteSession, saveBodyFat, deleteBodyFat

            /// What the person has to allow for it.
            var permission: HealthKind { self == .saveSession || self == .deleteSession ? .saveWorkouts : .saveBodyFat }
            var isDeletion: Bool { self == .deleteSession || self == .deleteBodyFat }
        }

        static let fileName = "health-writes.json"

        /// One that waits, as it's on disk.
        struct Kept: Codable, Equatable {
            /// A `Kind`.
            var kind: String
            var id: String
        }

        struct Waiting {
            var kind: Kind
            var write: HealthWrite
            /// How often it has failed with nothing to explain it.
            var rounds = 0
        }

        /// One that fails in so many rounds is let go of: nothing behind it would ever get there. Health Connect being away, or asked too often,
        /// isn't one of those, or that would be what loses a deletion.
        static let mostRounds = 5

        private(set) var waiting: [Waiting] = []
        /// Whether a restore has put other records in the store since these were put on the list, or they're from before the app was closed
        /// (`followTheStore`).
        private(set) var isBehind = false
        /// The last number given out. It never goes back, or what became of one that's forgotten would be another's.
        private var last = 0

        /// Puts one at the end. A deletion has nothing but its id, which is written as Health Connect writes its own.
        mutating func add(_ kind: Kind, _ id: UUID, _ fill: (inout HealthWrite) -> Void = { _ in }) {
            last += 1
            var write = HealthWrite(number: last, kind: kind.rawValue, id: id.uuidString.lowercased(), version: 0)
            fill(&write)
            waiting.append(Waiting(kind: kind, write: write))
        }

        var kept: [Kept] { waiting.map { Kept(kind: $0.kind.rawValue, id: $0.write.id) } }

        /// Takes up what waited when the app was closed. It has only their ids, so it's behind the records until each is made anew from them.
        mutating func takeUp(_ kept: [Kept]) {
            for one in kept {
                guard let kind = Kind(rawValue: one.kind), let id = UUID(uuidString: one.id) else { continue }
                add(kind, id)
            }
            recordsChanged()
        }

        /// Keeps those that may still go, where that's known.
        mutating func keep(where allowed: (Kind) -> Bool) { waiting.removeAll { !allowed($0.kind) } }

        /// Takes what became of the ones that were tried: done, or refused, which stays so however often it's tried. The first that's neither
        /// has failed, and what's behind it waits. Returns the kind of one that has failed too often, which goes.
        mutating func settle(_ request: HealthWritesRequest) -> Kind? {
            let over = Set(request.done).union(request.refused)
            waiting.removeAll { over.contains($0.write.number) }
            guard let number = request.tried.first(where: { !over.contains($0) }),
                let index = waiting.firstIndex(where: { $0.write.number == number })
            else { return nil }
            waiting[index].rounds += 1
            return waiting[index].rounds < Self.mostRounds ? nil : waiting.remove(at: index).kind
        }

        func isDone(_ kind: Kind, _ request: HealthWritesRequest) -> Bool {
            waiting.contains { $0.kind == kind && request.done.contains($0.write.number) }
        }

        mutating func recordsChanged() { isBehind = !waiting.isEmpty }

        mutating func forget() { (waiting, isBehind) = ([], false) }
    }

    /// What there is to save to Health Connect and to delete there, in order, less what the request (a `HealthWritesRequest`) says is done or
    /// refused, as `BridgeJSON` of `HealthWrites`. None before a look has told how things stand, or while Health Connect is missing: what
    /// comes up until then is held.
    public func healthWritesJSON(requestJSON: String, nowMillis: Int64, zoneID: String) throws(LiftCoreError) -> String {
        let moment = try Moment(nowMillis: nowMillis, zoneID: zoneID)
        let request: HealthWritesRequest = try Self.decode(requestJSON)
        try restoreLive(moment)
        // The body fat that was read last can be the one that's gone, and would go on counting: it's read again at the next look, as iOS does.
        if health.writing.isDone(.deleteBodyFat, request) { health.lastRead = nil }
        if let kind = health.writing.settle(request) {
            Self.log.error("Health Connect couldn't in \(HealthWriting.mostRounds) rounds, let go of: \(kind.rawValue, privacy: .public)")
        }
        try judgeWrites(moment)
        keepWaiting()
        return BridgeJSON.string(HealthWrites(writes: health.knowsAllowed ? health.writing.waiting.map(\.write) : []))
    }

    /// Lets go of what may not go, by what's known: the person's choice and the switch from the first look on, and the permissions where a look
    /// could tell. It's done before a list is given out, and before a look changes any of it: what came up while the switch was off isn't for
    /// when it's on again.
    func judgeWrites(_ moment: Moment) throws(LiftCoreError) {
        guard health.knowsChoice, !health.writing.waiting.isEmpty else { return }
        let state = try current(moment)
        if health.writing.isBehind { followTheStore(state, moment) }
        let saves = health.choice.savesNow(synced: state.settings.saveToHealth)
        let (isUsed, allowed) = (!health.choice.isDisconnected, health.knowsAllowed ? health.allowed : nil)
        health.writing.keep { isUsed && (allowed?.contains($0.permission) ?? true) && ($0 != .saveSession || saves) }
        keepWaiting()
    }

    /// Takes up what waited when the app was closed, on this handle's first call. If it can't be read, Health Connect alone goes without.
    func takeUpWaiting() {
        guard keptWaiting == nil else { return }
        keptWaiting = []
        guard let waitingURL, FileManager.default.fileExists(atPath: waitingURL.path(percentEncoded: false)) else { return }
        do {
            let kept = try JSONDecoder().decode([HealthWriting.Kept].self, from: Data(contentsOf: waitingURL))
            keptWaiting = kept
            health.writing.takeUp(kept)
        } catch {
            Self.log.error("Couldn't read what waited for Health Connect: \(LogWords.of(error), privacy: .public)")
        }
    }

    /// Writes down what waits, where that has changed. If it can't be, what waits is lost only if the app is closed before it's done.
    func keepWaiting() {
        let kept = health.writing.kept
        guard let waitingURL, let known = keptWaiting, kept != known else { return }
        do {
            if !kept.isEmpty {
                try JSONEncoder().encode(kept).write(to: waitingURL, options: .atomic)
            } else if FileManager.default.fileExists(atPath: waitingURL.path(percentEncoded: false)) {
                try FileManager.default.removeItem(at: waitingURL)
            }
            keptWaiting = kept
        } catch {
            Self.log.error("Couldn't write down what waits for Health Connect: \(LogWords.of(error), privacy: .public)")
        }
    }

    /// After a restore or a launch, what waits is still to be done, but by the records there are now: one that's there is saved as it is, and
    /// one that isn't is deleted. Each has a new number, since what becomes of the old one isn't this one's, and what was done twice is done once.
    private func followTheStore(_ state: ReadState, _ moment: Moment) {
        let before = health.writing.waiting
        health.writing.forget()
        var followed: Set<UUID> = []
        for waiting in before {
            guard let id = UUID(uuidString: waiting.write.id), followed.insert(id).inserted else { continue }
            let isDeleted = before.contains { $0.write.id == waiting.write.id && $0.kind.isDeletion }
            if waiting.kind.permission == .saveWorkouts {
                let session = state.sessions.first { $0.id == id }
                if isDeleted || session == nil { health.writing.add(.deleteSession, id) }
                if let session { saveToHealth(session, moment) }
            } else {
                let measurement = state.measurements.first { $0.id == id }
                let hasFat = (measurement?.bodyFatPercent ?? 0) > 0
                if isDeleted || !hasFat { health.writing.add(.deleteBodyFat, id) }
                if let measurement, hasFat {
                    let stamp = copies[MeasurementRecord.kind]?[id] ?? moment.now
                    saveToHealth(MeasurementRecord(measurement, updatedAt: stamp), was: nil, moment)
                }
            }
        }
    }

    /// Puts a finished session on the list, as iOS's `keep` saves it. One without a length isn't a workout there.
    func saveToHealth(_ record: SessionRecord, _ moment: Moment) {
        let (from, to) = (record.start.wholeMilliseconds, record.end.wholeMilliseconds)
        guard HealthWorkouts.saves(record, on: true, byWatch: false), from < to else { return }
        let zone = record.timeZoneID.flatMap(TimeZone.init(identifier:)) ?? moment.zone
        health.writing.add(.saveSession, record.id) {
            // As on iOS, where the first version is one a watch has saved.
            $0.version = 2
            ($0.fromMillis, $0.toMillis) = (from, to)
            ($0.fromOffsetSeconds, $0.toOffsetSeconds) = (zone.secondsFromGMT(for: record.start), zone.secondsFromGMT(for: record.end))
            $0.title = record.title
        }
    }

    /// Puts a check-in's body fat on the list, or that it's gone where there `was` one.
    func saveToHealth(_ record: MeasurementRecord, was: Double?, _ moment: Moment) {
        guard let percent = record.measurements.bodyFatPercent, percent > 0 else {
            if was != nil { health.writing.add(.deleteBodyFat, record.id) }
            return
        }
        let time = HealthMath.sampleTime(record.measurements.day, now: moment.now, calendar: moment.calendar)
        health.writing.add(.saveBodyFat, record.id) {
            // The record's stamp, which goes up with each change though the phone's clock is set back. Health Connect says yes to a version
            // that's no higher than the one it has, and changes nothing.
            $0.version = record.updatedAt.wholeMilliseconds
            $0.fromMillis = time.wholeMilliseconds
            $0.fromOffsetSeconds = moment.zone.secondsFromGMT(for: time)
            $0.percent = percent
        }
    }

    /// What a delete made here, or its Undo, is to Health Connect: `before` is what there was. One asked for again has changed nothing. A
    /// session that a backup brought from an iPhone or a watch was never saved there by this app, so an Undo doesn't either.
    func tellHealth(_ action: RecordAction, _ keys: [RecordKey], before: ReadState, _ moment: Moment) {
        // There can be thousands of them, so what there was is gone through once.
        var waiting = Set(keys)
        let sessions = Dictionary(before.sessions.map { ($0.id, $0) }) { first, _ in first }
        let measurements = Dictionary(before.measurements.map { ($0.id, $0) }) { first, _ in first }
        for key in keys where waiting.remove(key) != nil {
            let (session, measurement) = (sessions[key.id], measurements[key.id])
            switch (action, key.kind) {
            case (.delete, .session): if session?.isFromAPhoneLikeThis == true { health.writing.add(.deleteSession, key.id) }
            case (.delete, .measurement): if measurement?.bodyFatPercent != nil { health.writing.add(.deleteBodyFat, key.id) }
            case (.undo, .session):
                if session == nil, let record = stored(SessionRecord.self, key.id), record.isFromAPhoneLikeThis { saveToHealth(record, moment) }
            case (.undo, .measurement):
                if measurement == nil, let record = stored(MeasurementRecord.self, key.id) { saveToHealth(record, was: nil, moment) }
            case (_, .activity), (_, .photo): break
            }
        }
        keepWaiting()
    }

    /// The record as it is now. One that can't be read has been put back all the same, and only Health Connect goes without.
    private func stored<Record: StoredRecord>(_ type: Record.Type, _ id: UUID) -> Record? {
        do {
            return try database.get(type, id: id)
        } catch {
            Self.log.error("Couldn't read a record for Health Connect: \(LogWords.of(error), privacy: .public)")
            return nil
        }
    }
}
