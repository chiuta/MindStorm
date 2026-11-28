import Foundation

/// Scriitor WAV PCM 16-bit mono, 16 kHz; antetul se completează la închidere.
final class WavWriter {
    private let handle: FileHandle
    private var dataBytes: UInt32 = 0
    static let header = 44

    init?(url: URL) {
        FileManager.default.createFile(atPath: url.path, contents: Data(count: WavWriter.header))
        guard let h = try? FileHandle(forWritingTo: url) else { return nil }
        handle = h
        h.seekToEndOfFile()
    }

    func write(_ samples: [Float]) {
        var d = Data(capacity: samples.count * 2)
        for v in samples {
            let i = Int16(max(-1, min(1, v)) * 32767)
            d.append(UInt8(truncatingIfNeeded: i)); d.append(UInt8(truncatingIfNeeded: i >> 8))
        }
        handle.write(d)
        dataBytes += UInt32(d.count)
    }

    func close() {
        var h = Data()
        func le32(_ v: UInt32) { h.append(contentsOf: [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)]) }
        func le16(_ v: UInt16) { h.append(contentsOf: [UInt8(v & 0xFF), UInt8(v >> 8)]) }
        h.append(contentsOf: Array("RIFF".utf8)); le32(36 + dataBytes)
        h.append(contentsOf: Array("WAVE".utf8)); h.append(contentsOf: Array("fmt ".utf8)); le32(16)
        le16(1); le16(1); le32(16000); le32(32000); le16(2); le16(16)
        h.append(contentsOf: Array("data".utf8)); le32(dataBytes)
        handle.seek(toFileOffset: 0)
        handle.write(h)
        try? handle.close()
    }
}

/// Citește eșantioane dintr-un WAV 16-bit mono produs de `WavWriter`.
final class WavReader {
    private let handle: FileHandle
    let totalSamples: Int64

    init?(url: URL) {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        handle = h
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
        totalSamples = max(0, size - Int64(WavWriter.header)) / 2
        h.seek(toFileOffset: UInt64(WavWriter.header))
    }

    /// Până la `n` eșantioane ca float; gol la sfârșit.
    func read(_ n: Int) -> [Float] {
        let d = handle.readData(ofLength: n * 2)
        let count = d.count / 2
        var out = [Float](repeating: 0, count: count)
        d.withUnsafeBytes { raw in
            for i in 0..<count { out[i] = Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))) / 32768 }
        }
        return out
    }

    func close() { try? handle.close() }
}
