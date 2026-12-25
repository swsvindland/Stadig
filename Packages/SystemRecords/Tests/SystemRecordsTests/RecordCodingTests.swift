import Foundation
import SystemRecords
import Testing

@Suite("RecordCoding")
struct RecordCodingTests {
    @Test func migratesStepByStep() throws {
        let id = UUID()
        let payload = try v1Payload(id: id, title: "Squat", reps: 5, updatedAt: t)
        let lift = try RecordCoding.decode(Lift.self, payload: payload, schemaVersion: 1, decoder: SystemJSON.decoder())
        #expect(lift == Lift(id: id, name: "Squat", reps: 5, notes: "", updatedAt: t))
    }

    @Test func refusesANewerSchema() throws {
        let payload = try SystemJSON.encoder().encode(Lift(name: "Squat", updatedAt: t))
        #expect(throws: SystemStoreError.newerRecordSchema(kind: Lift.kind, stored: 3, known: 2)) {
            try RecordCoding.decode(Lift.self, payload: payload, schemaVersion: 3, decoder: SystemJSON.decoder())
        }
    }

    /// The error quotes what it couldn't read, which is what the log is for, except of a kind that is private.
    @Test func aPrivateRecordIsLoggedByItsIDAlone() {
        let id = UUID()
        let error = DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not a weight: 82.5"))
        let words = RecordCoding.words(Weight.self, id, error)
        #expect(words.hasPrefix("weight \(id): ") && words.contains("82.5"))
        #expect(RecordCoding.words(SecretWeight.self, id, error) == "secretWeight \(id)")
    }
}
