import Foundation

// How a record's amounts by name (a food's vitamins and minerals, a dose's) are read back from the
// store. The compiler picks these over the general forms wherever it writes `init(from:)` for a type
// in this module with a `[String: Double]` in it, so a new record gets them too.
//
// A dictionary's own decoding asks for each value through a type it doesn't know, which was about two
// thirds of reading a food back, and opening Stadig Macro reads back every one. Asking for doubles by
// name reads the same JSON and throws the same errors.

private struct AmountName: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

extension KeyedDecodingContainer {
    func decode(_ type: [String: Double].Type, forKey key: Key) throws -> [String: Double] {
        let amounts = try nestedContainer(keyedBy: AmountName.self, forKey: key)
        let names = amounts.allKeys
        var result = [String: Double](minimumCapacity: names.count)
        for name in names { result[name.stringValue] = try amounts.decode(Double.self, forKey: name) }
        return result
    }

    func decodeIfPresent(_ type: [String: Double].Type, forKey key: Key) throws -> [String: Double]? {
        guard contains(key), try !decodeNil(forKey: key) else { return nil }
        return try decode(type, forKey: key)
    }
}
