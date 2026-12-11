#if !canImport(Darwin)
import CZlib
import Foundation

/// Raw DEFLATE (RFC 1951) through the platform's zlib, the format Apple's `NSData.compressed(using: .zlib)`
/// writes and reads, so a message packed on either side unpacks on the other. Foundation on Android has
/// no NSData compression.
enum LinkZlib {
    /// Most a message may inflate to: what the link sends is tens of kilobytes, and this keeps a bad
    /// one from filling the memory.
    private static let inflatedLimit = 64 * 1024 * 1024
    private static let chunk = 64 * 1024

    static func packed(_ data: Data) -> Data? {
        var stream = z_stream()
        guard
            deflateInit2_(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
                == Z_OK
        else { return nil }
        defer { deflateEnd(&stream) }
        return run(&stream, over: data) { CZlib.deflate(&$0, Z_FINISH) }
    }

    static func unpacked(_ data: Data) -> Data? {
        var stream = z_stream()
        guard inflateInit2_(&stream, -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else { return nil }
        defer { inflateEnd(&stream) }
        return run(&stream, over: data) { CZlib.inflate(&$0, Z_NO_FLUSH) }
    }

    /// Feeds `data` through `step` until zlib says the stream ended; nil when it's malformed or too big.
    private static func run(_ stream: inout z_stream, over data: Data, step: (inout z_stream) -> Int32) -> Data? {
        var output = Data()
        var buffer = [UInt8](repeating: 0, count: chunk)
        var input = [UInt8](data)
        let inputCount = input.count
        return input.withUnsafeMutableBufferPointer { source -> Data? in
            stream.next_in = source.baseAddress
            stream.avail_in = uInt(inputCount)
            while true {
                let (status, produced) = buffer.withUnsafeMutableBufferPointer { sink -> (Int32, Int) in
                    stream.next_out = sink.baseAddress
                    stream.avail_out = uInt(chunk)
                    let status = step(&stream)
                    return (status, chunk - Int(stream.avail_out))
                }
                output.append(contentsOf: buffer[0..<produced])
                if output.count > inflatedLimit { return nil }
                if status == Z_STREAM_END { return output }
                // Z_BUF_ERROR here is a stream cut short: no input left and nothing more to write.
                if status != Z_OK { return nil }
            }
        }
    }
}
#endif
