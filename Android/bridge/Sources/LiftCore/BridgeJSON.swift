import Foundation

/// Screen state as it crosses to Kotlin: JSON of LiftCore's internal `Codable` values, which Kotlin decodes
/// strictly into its own mirror of them. Keys are sorted, so the same state always gives the same bytes. A
/// nil optional is left out, and Kotlin reads a missing key as null.
enum BridgeJSON {
    /// One line, for the bridge.
    static func string(_ value: some Encodable) -> String {
        encode(value, formatting: [.sortedKeys])
    }

    /// Indented, for the golden files in `Android/bridge/Contract` that both sides' tests read.
    static func pretty(_ value: some Encodable) -> String {
        encode(value, formatting: [.sortedKeys, .prettyPrinted])
    }

    /// The screens hold strings, whole numbers, finite loads and flags, so encoding can't fail: a failure is a
    /// type someone gave a value JSON can't hold (an infinite load), a programmer error.
    private static func encode(_ value: some Encodable, formatting: JSONEncoder.OutputFormatting) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = formatting
        let data: Data
        do {
            data = try encoder.encode(value)
        } catch {
            preconditionFailure("Screen state that JSON can't hold: \(error)")
        }
        return String(decoding: data, as: UTF8.self)
    }
}
