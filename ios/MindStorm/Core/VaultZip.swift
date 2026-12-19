import Foundation

// Portul Swift al obiectului Zip din Office.kt: arhivă ZIP fără compresie (metoda „stored”), deterministă.
// `Zip` (cu `crc32(Data) -> UInt32`, CRC32 făcut de mână, și `build`) există deja în Bundle.swift; aici se adaugă
// `store` și `text`, cu aceiași octeți ca în Kotlin: dată/oră fixe (1980-01-01 00:00), indicatorul UTF-8 (0x0800) doar pentru nume non-ASCII.

extension Zip {
    private static func put16(_ d: inout [UInt8], _ v: Int) {
        d.append(UInt8(v & 0xFF))
        d.append(UInt8((v >> 8) & 0xFF))
    }

    private static func put32(_ d: inout [UInt8], _ v: UInt32) {
        put16(&d, Int(v & 0xFFFF))
        put16(&d, Int(v >> 16))
    }

    /// Intrările, în ordinea dată; același conținut → aceiași octeți.
    static func store(_ entries: [(String, Data)]) -> Data {
        var out: [UInt8] = []
        var central: [UInt8] = []
        for (name, data) in entries {
            let nb = Array(name.utf8)
            let crc: UInt32 = crc32(data)
            let flag: Int = nb.allSatisfy { $0 < 0x80 } ? 0 : 0x0800
            let off = UInt32(out.count)
            let size = UInt32(data.count)
            put32(&out, 0x04034b50); put16(&out, 20); put16(&out, flag); put16(&out, 0); put16(&out, 0); put16(&out, 0x21)
            put32(&out, crc); put32(&out, size); put32(&out, size); put16(&out, nb.count); put16(&out, 0)
            out.append(contentsOf: nb)
            out.append(contentsOf: data)
            put32(&central, 0x02014b50); put16(&central, 20); put16(&central, 20); put16(&central, flag)
            put16(&central, 0); put16(&central, 0); put16(&central, 0x21)
            put32(&central, crc); put32(&central, size); put32(&central, size); put16(&central, nb.count)
            put16(&central, 0); put16(&central, 0); put16(&central, 0); put16(&central, 0); put32(&central, 0); put32(&central, off)
            central.append(contentsOf: nb)
        }
        let start = UInt32(out.count)
        out.append(contentsOf: central)
        put32(&out, 0x06054b50); put16(&out, 0); put16(&out, 0); put16(&out, entries.count); put16(&out, entries.count)
        put32(&out, UInt32(central.count)); put32(&out, start); put16(&out, 0)
        return Data(out)
    }

    /// O intrare text (UTF-8).
    static func text(_ name: String, _ s: String) -> (String, Data) { (name, Data(s.utf8)) }
}
