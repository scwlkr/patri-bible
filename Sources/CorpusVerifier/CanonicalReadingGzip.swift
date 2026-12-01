import Foundation
import zlib

enum CanonicalReadingGzip {
    static func expand(_ compressed: Data, expectedBytes: Int) -> Data? {
        guard !compressed.isEmpty, expectedBytes > 0, expectedBytes < 64 * 1024 * 1024 else { return nil }
        var output = Data(count: expectedBytes + 1)
        let accepted = compressed.withUnsafeBytes { input in
            output.withUnsafeMutableBytes { destination in
                var stream = z_stream()
                stream.next_in = UnsafeMutablePointer(mutating: input.bindMemory(to: Bytef.self).baseAddress)
                stream.avail_in = uInt(compressed.count)
                stream.next_out = destination.bindMemory(to: Bytef.self).baseAddress
                stream.avail_out = uInt(destination.count)
                guard inflateInit2_(&stream, MAX_WBITS + 16, ZLIB_VERSION,
                                    Int32(MemoryLayout<z_stream>.size)) == Z_OK else { return false }
                defer { inflateEnd(&stream) }
                return inflate(&stream, Z_FINISH) == Z_STREAM_END
                    && stream.total_out == expectedBytes && stream.avail_in == 0
            }
        }
        guard accepted else { return nil }
        output.count = expectedBytes
        return output
    }
}
