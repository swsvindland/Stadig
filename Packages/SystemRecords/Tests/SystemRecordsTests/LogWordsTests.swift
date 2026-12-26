import Foundation
import SystemCore
import Testing

@testable import SystemRecords

/// A log keeps an error's kind and its place, and nothing a person entered.
struct LogWordsTests {
    private struct Meal: Codable {
        var name: String
        var at: Date
        var foods: [Food]
        var amounts: [String: Double] = [:]
        var byNumber: [Int: Double] = [:]
    }

    private struct Food: Codable {
        var name: String
        var kcal: Double
        var stat: StatKind?
    }

    /// What the log would say of `json` read as a meal.
    private func words(_ json: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> String {
        let error = try #require(throws: (any Error).self, sourceLocation: sourceLocation) {
            try SystemJSON.decoder().decode(Meal.self, from: Data(json.utf8))
        }
        return LogWords.of(error)
    }

    private func meal(foods: String = "[]", amounts: String = "{}", byNumber: String = "{}") -> String {
        #"{"name": "Late supper", "at": 0, "foods": \#(foods), "amounts": \#(amounts), "byNumber": \#(byNumber)}"#
    }

    @Test func aValueOfTheWrongTypeIsNamedByItsPlace() throws {
        #expect(
            try words(meal(foods: #"[{"name": "Stew", "kcal": 412}, {"name": "Rye", "kcal": "about 180"}]"#))
                == "typeMismatch(Double) at foods[1].kcal")
    }

    @Test func aValueThatIsntThereIsNamedByItsPlace() throws {
        #expect(try words(meal(foods: #"[{"name": "Stew"}]"#)) == "keyNotFound at foods[0].kcal")
        #expect(try words(meal(foods: #"[{"name": "Stew", "kcal": null}]"#)).hasSuffix(" at foods[0].kcal"))
        #expect(try words("{}") == "keyNotFound at name")
    }

    /// Swift's own words for this one are "Cannot initialize StatKind from invalid String value" and the value.
    @Test func aChoiceTheCodeDoesntKnowIsntQuoted() throws {
        #expect(try words(meal(foods: #"[{"name": "Stew", "kcal": 412, "stat": "my knee"}]"#)) == "dataCorrupted at foods[0].stat")
    }

    @Test func whatIsntJSONIsSaidWithNoPlace() throws {
        #expect(try words("Late supper, 412 kcal") == "dataCorrupted")
    }

    @Test func aDictionarysKeyIsLeftOut() throws {
        #expect(try words(meal(amounts: #"{"grandma's stew": "a lot"}"#)) == "typeMismatch(Double) at amounts.*")
        #expect(try words(meal(byNumber: #"{"412": "a lot"}"#)) == "typeMismatch(Double) at byNumber.*")
        // Words that read like a list's item are words all the same.
        #expect(try words(meal(amounts: #"{"Index 3": "a lot"}"#)) == "typeMismatch(Double) at amounts.*")
    }

    @Test func aValueThatCantBeWrittenIsntQuoted() throws {
        func words(_ meal: Meal) throws -> String {
            LogWords.of(try #require(throws: (any Error).self) { try SystemJSON.encoder().encode(meal) })
        }
        let foods = [Food(name: "Stew", kcal: 412), Food(name: "Rye", kcal: -.infinity)]
        #expect(try words(Meal(name: "Supper", at: .distantPast, foods: foods)) == "invalidValue(Double) at foods[1].kcal")
        #expect(try words(Meal(name: "Supper", at: .distantPast, foods: [], amounts: ["my stew": .nan])) == "invalidValue(Double) at amounts.*")
    }

    @Test func theStoresOwnErrorsKeepTheirWords() {
        let newer = SystemStoreError.newerRecordSchema(kind: "food", stored: 3, known: 2)
        #expect(LogWords.of(newer) == String(describing: newer))
    }

    @Test func anythingElseIsItsKindAlone() {
        struct Refused: Error { var name: String }
        let file = NSError(
            domain: NSCocoaErrorDomain, code: 513,
            userInfo: [NSFilePathErrorKey: "/Users/kari/supper.json", NSLocalizedDescriptionKey: "supper.json"])
        #expect(LogWords.of(file) == "\(NSCocoaErrorDomain) 513")
        let refused = LogWords.of(Refused(name: "Late supper"))
        #expect(refused.contains("Refused") && !refused.contains("supper"))
    }
}
