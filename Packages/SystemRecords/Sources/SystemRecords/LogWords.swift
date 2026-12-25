import Foundation

/// What a log may keep of an error. Swift describes one about coding by quoting the value it stopped at, and what's stored here is what
/// someone weighs, eats and lifts. Its kind and its place are what a fault is found by, and neither is theirs.
public enum LogWords {
    /// The error's kind, and for one about coding its place in the JSON: "typeMismatch(Double) at sets[3].load".
    ///
    /// A place is the names the code gives its fields and the numbers of a list. A dictionary's key is "*": it can be a food's name,
    /// or something a person typed.
    public static func of(_ error: any Error) -> String {
        switch error {
        case DecodingError.typeMismatch(let type, let context): "typeMismatch(\(type))" + place(context.codingPath)
        case DecodingError.valueNotFound(let type, let context): "valueNotFound(\(type))" + place(context.codingPath)
        case DecodingError.keyNotFound(let key, let context): "keyNotFound" + place(context.codingPath + [key])
        case DecodingError.dataCorrupted(let context): "dataCorrupted" + place(context.codingPath)
        case EncodingError.invalidValue(let value, let context): "invalidValue(\(type(of: value)))" + place(context.codingPath)
        // Written here, of kinds of record, schemas, paths and SQLite's own words.
        case let error as SystemStoreError: String(describing: error)
        // Its description can hold anything, a file's name and folder among it.
        default: "\((error as NSError).domain) \((error as NSError).code)"
        }
    }

    private static func place(_ path: [any CodingKey]) -> String {
        var place = ""
        for key in path {
            if let index = index(key) {
                place += "[\(index)]"
            } else {
                place += (place.isEmpty ? "" : ".") + (isField(key) ? key.stringValue : "*")
            }
        }
        return place.isEmpty ? "" : " at \(place)"
    }

    /// The number of a list's item, which its key calls "Index 3". No dictionary's key is one: a number's is "3", and words have none.
    private static func index(_ key: any CodingKey) -> Int? {
        key.intValue.flatMap { key.stringValue == "Index \($0)" ? $0 : nil }
    }

    /// Whether the key is a field the code names: a case of its type's `CodingKeys`. A dictionary's is made from what was read.
    /// It goes by Swift's reflection metadata, which no build of ours takes out (`-disable-reflection-metadata`): without it every field
    /// would be "*" too.
    private static func isField(_ key: any CodingKey) -> Bool {
        let mirror = Mirror(reflecting: key)
        return mirror.displayStyle == .enum && mirror.children.isEmpty
    }
}
