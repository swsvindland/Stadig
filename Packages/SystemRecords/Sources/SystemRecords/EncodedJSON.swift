import Foundation

/// JSON as `SystemJSON`'s encoder writes it, gone over byte by byte and written in its other form: a payload is stored compact, and
/// stands laid out in a backup. Reading it into values and encoding those (`JSONValue`) comes to the same bytes and takes twenty times
/// as long, which is seconds for a few years of records.
///
/// It takes only what the encoder writes, to the byte, and gives up on the whole value at the first thing that isn't. Giving up is nil:
/// the value goes the long way, and whatever's wrong with it is found there. It gives up on some things the encoder does write too,
/// since nothing hangs on them: names that aren't plain ASCII, numbers with an exponent, the rarer escapes, and what nests past `deepest`.
struct EncodedJSON {
    enum Form {
        /// Without a space or a line break, as payloads are stored.
        case compact
        /// A line for each value, two spaces further in at each level.
        case laidOut
    }

    /// Far past any record's. It's what stops a file made of brackets from using up the stack.
    static let deepest = 32

    private let bytes: UnsafeBufferPointer<UInt8>
    /// The form it's in. It's written in the other.
    private let form: Form
    private var index: Int
    private var written: [UInt8]
    /// Bytes past ASCII were copied, which may not be UTF-8.
    private var hasMore = false
    /// Where the value of the outermost object's `updatedAt` stands, when the walk began at no depth.
    private var stamp: Range<Int>?

    private init(_ bytes: UnsafeBufferPointer<UInt8>, at index: Int, _ form: Form, capacity: Int) {
        (self.bytes, self.index, self.form) = (bytes, index, form)
        written = []
        written.reserveCapacity(capacity)
    }

    /// A compact object or list laid out, each line after the first `depth` levels in.
    static func laidOut(_ compact: Data, depth: Int) -> [UInt8]? {
        compact.withUnsafeBytes { raw in
            var walk = EncodedJSON(raw.bindMemory(to: UInt8.self), at: 0, .compact, capacity: compact.count * 2 + 64)
            guard walk.container(depth, within: depth + deepest), walk.index == compact.count, walk.isText else { return nil }
            return walk.written
        }
    }

    /// The object or list that starts at `index`, laid out `depth` levels in, as it's stored, and where it ends.
    static func compact(_ bytes: UnsafeBufferPointer<UInt8>, at index: Int, depth: Int) -> (payload: Data, end: Int)? {
        var walk = EncodedJSON(bytes, at: index, .laidOut, capacity: 1_024)
        guard walk.container(depth, within: depth + deepest), walk.isText else { return nil }
        return (Data(walk.written), walk.index)
    }

    /// A compact record with `milliseconds` for its `updatedAt`, and the rest as it was: gone over as for a backup, since bytes the encoder
    /// didn't write could come out of it otherwise, or be no JSON. Nil too for one without an `updatedAt`.
    static func restamped(_ compact: Data, _ milliseconds: Int64) -> Data? {
        compact.withUnsafeBytes { raw in
            var walk = EncodedJSON(raw.bindMemory(to: UInt8.self), at: 0, .compact, capacity: compact.count * 2 + 64)
            guard walk.container(0, within: deepest), walk.index == compact.count, walk.isText, let stamp = walk.stamp else { return nil }
            var restamped = Data(capacity: compact.count + 20)
            restamped.append(contentsOf: raw[..<stamp.lowerBound])
            restamped.append(contentsOf: "\(milliseconds)".utf8)
            restamped.append(contentsOf: raw[stamp.upperBound...])
            return restamped
        }
    }

    /// Text that isn't UTF-8 is no JSON, and what's outside ASCII is only ever in texts.
    private var isText: Bool { !hasMore || String(validating: written, as: UTF8.self) != nil }

    // MARK: Values

    private var next: UInt8? { index < bytes.count ? bytes[index] : nil }

    private mutating func value(_ depth: Int, within deepest: Int) -> Bool {
        switch next {
        case UInt8(ascii: "\""): text() != nil
        case UInt8(ascii: "{"), UInt8(ascii: "["): container(depth, within: deepest)
        case UInt8(ascii: "t"): word("true")
        case UInt8(ascii: "f"): word("false")
        case UInt8(ascii: "n"): word("null")
        default: number()
        }
    }

    /// An object or a list, whose first line is `depth` levels in.
    private mutating func container(_ depth: Int, within deepest: Int) -> Bool {
        guard depth < deepest, let open = next, open == UInt8(ascii: "{") || open == UInt8(ascii: "[") else { return false }
        let isObject = open == UInt8(ascii: "{")
        let close = isObject ? UInt8(ascii: "}") : UInt8(ascii: "]")
        copy()
        if isEmpty(close) {
            // Laid out, there's an empty line in it.
            if form == .compact { written.append(UInt8(ascii: "\n")) } else { index += 1 }
            guard line(depth) else { return false }
            return take(close)
        }
        var last: Range<Int>?
        while true {
            guard line(depth + 1) else { return false }
            if isObject {
                // In order, so that no name is there twice and none is where the encoder wouldn't have it.
                guard let name = name(), last.map({ precedes($0, name) }) ?? true, colon() else { return false }
                last = name
            }
            let start = index
            guard value(depth + 1, within: deepest) else { return false }
            if depth == 0, let last, bytes[last].elementsEqual("updatedAt".utf8) { stamp = start..<index }
            if next == UInt8(ascii: ",") {
                copy()
                continue
            }
            return line(depth) && take(close)
        }
    }

    private func isEmpty(_ close: UInt8) -> Bool {
        switch form {
        case .compact: next == close
        case .laidOut: index + 1 < bytes.count && bytes[index] == UInt8(ascii: "\n") && bytes[index + 1] == UInt8(ascii: "\n")
        }
    }

    /// A text with its quotes, and where it stands between them. Only the escapes that people's own words bring are taken.
    private mutating func text() -> Range<Int>? {
        let start = index
        guard next == UInt8(ascii: "\"") else { return nil }
        index += 1
        while let byte = next {
            switch byte {
            case UInt8(ascii: "\""):
                index += 1
                written.append(contentsOf: UnsafeBufferPointer(rebasing: bytes[start..<index]))
                return start + 1..<index - 1
            case UInt8(ascii: "\\"):
                index += 1
                switch next {
                case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "n"), UInt8(ascii: "r"), UInt8(ascii: "t"): break
                default: return nil
                }
            case ..<0x20: return nil
            case 0x80...: hasMore = true
            default: break
            }
            index += 1
        }
        return nil
    }

    /// An object's name for a value, when it's one whose place the encoder and this agree on.
    private mutating func name() -> Range<Int>? {
        guard let name = text() else { return nil }
        for byte in bytes[name] where byte >= 0x80 || byte == UInt8(ascii: "\\") { return nil }
        return name
    }

    private func precedes(_ a: Range<Int>, _ b: Range<Int>) -> Bool {
        UnsafeBufferPointer(rebasing: bytes[a]).lexicographicallyPrecedes(UnsafeBufferPointer(rebasing: bytes[b]))
    }

    private mutating func number() -> Bool {
        let start = index
        if next == UInt8(ascii: "-") { index += 1 }
        let first = index
        digits()
        let whole = index - first
        // No sign on a nought, no nought ahead of a digit, and nothing that might not fit 64 bits.
        guard whole > 0, whole < 19, bytes[first] != UInt8(ascii: "0") || whole == 1 else { return false }
        if next == UInt8(ascii: ".") {
            index += 1
            digits()
            // As short as it can be: 0.50 and 0.1000000000000000055 come back as others, and 2.0 as 2.
            let number = String(decoding: UnsafeBufferPointer(rebasing: bytes[start..<index]), as: UTF8.self)
            guard bytes[index - 1] != UInt8(ascii: "0"), let value = Double(number), value.description == number else { return false }
        } else if whole == 1, first > start, bytes[first] == UInt8(ascii: "0") {
            return false
        }
        // What comes after it says whether it went on: an exponent isn't a comma, a line or a bracket.
        written.append(contentsOf: UnsafeBufferPointer(rebasing: bytes[start..<index]))
        return true
    }

    private mutating func digits() {
        while let byte = next, byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") { index += 1 }
    }

    private mutating func word(_ word: StaticString) -> Bool {
        let count = word.utf8CodeUnitCount
        guard index + count <= bytes.count else { return false }
        for place in 0..<count where bytes[index + place] != word.utf8Start[place] { return false }
        written.append(contentsOf: UnsafeBufferPointer(start: word.utf8Start, count: count))
        index += count
        return true
    }

    // MARK: Between them

    /// The byte here goes over as it is.
    private mutating func copy() {
        written.append(bytes[index])
        index += 1
    }

    private mutating func take(_ byte: UInt8) -> Bool {
        guard next == byte else { return false }
        copy()
        return true
    }

    /// A new line `depth` levels in: read, or written.
    private mutating func line(_ depth: Int) -> Bool {
        switch form {
        case .compact:
            written.append(UInt8(ascii: "\n"))
            written.append(contentsOf: repeatElement(UInt8(ascii: " "), count: depth * 2))
        case .laidOut:
            guard next == UInt8(ascii: "\n") else { return false }
            index += 1
            for _ in 0..<depth * 2 {
                guard next == UInt8(ascii: " ") else { return false }
                index += 1
            }
        }
        return true
    }

    /// What's between a name and its value: a colon, with a space on either side when it's laid out.
    private mutating func colon() -> Bool {
        switch form {
        case .compact:
            guard next == UInt8(ascii: ":") else { return false }
            index += 1
            written.append(contentsOf: [UInt8(ascii: " "), UInt8(ascii: ":"), UInt8(ascii: " ")])
        case .laidOut:
            guard index + 3 <= bytes.count, bytes[index] == UInt8(ascii: " "), bytes[index + 1] == UInt8(ascii: ":"),
                bytes[index + 2] == UInt8(ascii: " ")
            else { return false }
            index += 3
            written.append(UInt8(ascii: ":"))
        }
        return true
    }
}
