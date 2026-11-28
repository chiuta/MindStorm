import Foundation

enum Util {
    static func newId() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(12))
    }

    /// Fără diacritice, litere mici — pentru comparații (la fel ca Util.fold din versiunea Android).
    static func fold(_ s: String) -> String {
        let d = s.decomposedStringWithCanonicalMapping
        var out = String.UnicodeScalarView()
        for u in d.unicodeScalars where u.properties.generalCategory != .nonspacingMark { out.append(u) }
        return String(out).lowercased()
    }

    private static func isLetterOrNumber(_ u: Unicode.Scalar) -> Bool {
        switch u.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber: return true
        default: return false
        }
    }

    /// Un cuvânt „curat" pentru potrivirea comenzilor: fără diacritice și fără punctuație.
    static func foldWord(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in fold(s).unicodeScalars where isLetterOrNumber(u) { out.append(u) }
        return String(out)
    }

    static func slug(_ s: String) -> String {
        var out = ""
        var lastDash = true
        for u in fold(s).unicodeScalars {
            if (u.value >= 97 && u.value <= 122) || (u.value >= 48 && u.value <= 57) {
                out.unicodeScalars.append(u)
                lastDash = false
            } else if !lastDash {
                out.append("-")
                lastDash = true
            }
        }
        var r = String(out.prefix(48))
        while r.hasSuffix("-") { r.removeLast() }
        while r.hasPrefix("-") { r.removeFirst() }
        return r.isEmpty ? "session" : r
    }

    /// 75 000 ms -> "01:15"; peste o oră "1:02:03".
    static func clock(_ ms: Int64) -> String {
        let t = max(0, ms) / 1000
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", Int(h), Int(m), Int(s)) : String(format: "%02d:%02d", Int(m), Int(s))
    }

    private static func formatter(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_US_POSIX")
        d.dateFormat = f
        return d
    }

    static func isoDate(_ ms: Int64) -> String { formatter("yyyy-MM-dd").string(from: Date(timeIntervalSince1970: Double(ms) / 1000)) }

    static func isoDateTime(_ ms: Int64) -> String {
        formatter("yyyy-MM-dd'T'HH:mm:ssXXX").string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }

    static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    static func cleanName(_ s: String) -> String {
        let parts = s.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { $0.isWhitespace })
        return String(parts.joined(separator: " ").prefix(80))
    }

    /// Împarte „Ana, Bogdan; Cezar" în nume curate, fără duplicate.
    static func splitNames(_ s: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for p in s.split(whereSeparator: { ",;\n".contains($0) }) {
            let n = cleanName(String(p))
            if !n.isEmpty, seen.insert(fold(n)).inserted { out.append(n) }
        }
        return out
    }
}
