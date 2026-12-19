import Foundation

// Portul Swift al Analysis.kt, partea 3: statistici de text și obiective de scris. Lungimile (`chars`) sunt în unități UTF-16, ca `String.length`;
// clasa `\s` din expresii e cea din Java (doar ASCII), ca în restul portului.

/// Statistici de text: cuvinte, propoziții, timp de citit, lizibilitate aproximativă (Flesch).
enum TextStats {
    struct S {
        let words: Int
        let chars: Int
        let charsNoSpace: Int
        let sentences: Int
        let paragraphs: Int
        let lines: Int
        let unique: Int
        let syllables: Int
        let longest: Int
    }

    private static let wordRe = RX(#"[\p{L}\p{N}]+(?:['’\-][\p{L}\p{N}]+)*"#)
    private static let sentRe = RX(#"[^.!?…\n]*[\p{L}\p{N}][^.!?…\n]*[.!?…]*"#)
    private static let parRe = RX("\n" + KU.WS + "*\n")
    private static let vowels: Set<UInt16> = Set("aeiouyàáâãäåæèéêëìíîïòóôõöøùúûüýÿăąęőűаеёиоуыэюяіїєαεηιουωάέήίόύώաեէըիոօ".utf16)

    static func words(_ t: String) -> [String] { wordRe.all(t).map { $0[0] } }

    static func syllables(_ w: String, _ lang: String = "en") -> Int {
        let s = Array(KU.lower(w).utf16)
        var groups = 0
        var prev = false
        for ch in s {
            let v = vowels.contains(ch)
            if v && !prev { groups += 1 }
            prev = v
        }
        if lang == "en" && groups > 1 && s.count >= 2 && s[s.count - 1] == 0x65 && s[s.count - 2] != 0x6C && !vowels.contains(s[s.count - 2]) { groups -= 1 }
        return max(1, groups)
    }

    static func of(_ text: String, _ lang: String = "en") -> S {
        let ws = words(text)
        var syl = 0
        for w in ws { syl += syllables(w, lang) }
        var sentences = 0
        var longest = 0
        for m in sentRe.all(text) { sentences += 1; longest = max(longest, words(m[0]).count) }
        let units = Array(text.utf16)
        func nonBlank(_ a: Int, _ b: Int) -> Bool { a < b && units[a..<b].contains { !KA.isWs($0) } }
        var paragraphs = 0
        var last = 0
        for m in parRe.re.matches(in: text, range: NSRange(location: 0, length: units.count)) {
            if nonBlank(last, m.range.location) { paragraphs += 1 }
            last = m.range.location + m.range.length
        }
        if nonBlank(last, units.count) { paragraphs += 1 }
        let lines = text.isEmpty ? 0 : units.filter { $0 == 10 }.count + 1
        let unique = Set(ws.map { Array(KU.lower($0).utf16) }).count
        return S(words: ws.count, chars: units.count, charsNoSpace: units.filter { !KA.isWs($0) }.count, sentences: sentences,
                 paragraphs: paragraphs, lines: lines, unique: unique, syllables: syl, longest: longest)
    }

    static func reading(_ words: Int) -> Int { words == 0 ? 0 : max(1, KA.toInt((Double(words) / 200.0).rounded(.up))) }
    static func speaking(_ words: Int) -> Int { words == 0 ? 0 : max(1, KA.toInt((Double(words) / 130.0).rounded(.up))) }

    static func flesch(_ s: S) -> Double? {
        if s.words == 0 || s.sentences == 0 { return nil }
        return 206.835 - 1.015 * Double(s.words) / Double(s.sentences) - 84.6 * Double(s.syllables) / Double(s.words)
    }

    static func grade(_ s: S) -> Double? {
        if s.words == 0 || s.sentences == 0 { return nil }
        return 0.39 * Double(s.words) / Double(s.sentences) + 11.8 * Double(s.syllables) / Double(s.words) - 15.59
    }

    static func f1(_ x: Double) -> String { KA.dstr(Double(KA.mathRound(x * 10)) / 10.0) }
    static func pct(_ a: Int, _ b: Int) -> Int { b <= 0 ? 0 : KA.mathRound(Double(a) * 100.0 / Double(b)) }

    static func bar(_ n: Int, _ max: Int, _ width: Int = 20) -> String {
        if n <= 0 || max <= 0 { return "" }
        return String(repeating: "█", count: Swift.max(1, KA.mathRound(Double(n) * Double(width) / Double(max))))
    }
}

/// Obiective de scris: proprietatea `goal` (sau `word-goal`) a unei note, în cuvinte.
enum Goals {
    static func of(_ v: Vault, _ p: String) -> Int? {
        guard let props = v.info(p)?.props else { return nil }
        guard let x = props["goal"] ?? props["word-goal"] else { return nil }
        guard let d = KU.toDouble(KA.trim(KA.kstr(x))) else { return nil }
        return d > 0 ? KA.toInt(d) : nil
    }

    static func words(_ text: String) -> Int { TextStats.words(Md.body(text)).count }
}
