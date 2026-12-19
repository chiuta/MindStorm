import Foundation

// Portul Swift al obiectelor Urls, Progress și AnkiExport din CmdExtra.kt (FindReplace e în VaultExtraText.swift, Emoji în VaultEmoji.swift).

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

/// Ajutoare comune ale comenzilor „în plus”, cu semantica Kotlin.
enum ExtraKit {
    /// `groupBy` din Kotlin: cheile (comparate pe unități UTF-16, nu prin echivalența canonică) în ordinea primei apariții,
    /// valorile în ordinea în care au fost întâlnite.
    static func group<T>(_ xs: [T], _ key: (T) -> String) -> [(key: String, items: [T])] {
        var idx: [[UInt16]: Int] = [:]
        var out: [(key: String, items: [T])] = []
        for x in xs {
            let k = key(x)
            let u = Array(k.utf16)
            if let i = idx[u] { out[i].items.append(x) } else { idx[u] = out.count; out.append((key: k, items: [x])) }
        }
        return out
    }
}

/// Adrese web din vault.
enum Urls {
    private static let url = jrx(#"https?://[^\s<>"'`\]\[(){}|\\^]+"#)
    private static let tail = jrx(#"[.,;:!?*_~'"»”’)]+$"#)

    struct Use {
        let url: String
        let path: String
    }

    /// `substringBefore(c)` pe unități UTF-16.
    private static func before(_ s: [UInt16], _ c: UInt16) -> [UInt16] {
        if let i = s.firstIndex(of: c) { return Array(s[..<i]) }
        return s
    }

    /// Gazda unei adrese: fără schemă, cale, parametri, port și „www.”, cu litere mici.
    static func host(_ u: String) -> String {
        var a = Array(u.utf16)
        var i = 0
        while i + 3 <= a.count {
            if a[i] == 58 && a[i + 1] == 47 && a[i + 2] == 47 { a = Array(a[(i + 3)...]); break }
            i += 1
        }
        a = before(before(before(before(a, 47), 63), 35), 58)
        let s = String(decoding: a, as: UTF16.self)
        return KU.lower(TaskKit.starts(s, "www.") ? TaskKit.sub(s, 4) : s)
    }

    /// Adresele dintr-un text, fără cele din blocurile de cod.
    static func inText(_ text: String) -> [String] {
        var out: [String] = []
        var fence = false
        for line in TaskKit.nl(text) {
            let t = TaskKit.trimStart(line)
            if TaskKit.starts(t, "```") || TaskKit.starts(t, "~~~") { fence.toggle(); continue }
            if fence { continue }
            for m in url.findAll(line) {
                let u = tail.replace(m.value, with: "")
                if host(u).utf16.contains(46) { out.append(u) }
            }
        }
        return out
    }

    static func all(_ v: Vault) -> [Use] {
        var out: [Use] = []
        for p in v.paths { for u in inText(v.text(p) ?? "") { out.append(Use(url: u, path: p)) } }
        return out
    }
}

/// Câte sarcini sunt făcute din cele care contează (cele anulate nu se numără).
enum Progress {
    struct P {
        let done: Int
        let total: Int
        init(_ done: Int, _ total: Int) { self.done = done; self.total = total }
        /// `Math.round(done * 100.0 / total)`: jumătățile în sus (valorile sunt pozitive).
        var pct: Int { total == 0 ? 0 : Int((Double(done) * 100.0 / Double(total)).rounded(.toNearestOrAwayFromZero)) }
    }

    static func bar(_ p: P, _ width: Int = 10) -> String {
        var full = 0
        if p.total != 0 {
            let x = Int((Double(p.done) * Double(width) / Double(p.total)).rounded(.toNearestOrAwayFromZero))
            full = min(max(x, 0), width)
        }
        return KU.rep("▰", full) + KU.rep("▱", width - full)
    }

    static func line(_ p: P) -> String { bar(p) + " " + String(p.done) + "/" + String(p.total) + " (" + String(p.pct) + "%)" }

    /// Sarcinile din liniile [from, to) ale textului.
    static func count(_ text: String, _ from: Int = 0, _ to: Int = Int(Int32.max)) -> P {
        var done = 0
        var total = 0
        var fence = false
        for (i, raw) in TaskKit.nl(text).enumerated() {
            let t = TaskKit.trimStart(raw)
            if TaskKit.starts(t, "```") || TaskKit.starts(t, "~~~") { fence.toggle(); continue }
            if fence || i < from || i >= to { continue }
            guard let x = TaskParse.parse("", i, raw, "") else { continue }
            if x.isCancelled { continue }
            total += 1
            if x.isDone { done += 1 }
        }
        return P(done, total)
    }

    private static let head = jrx(#"^(#{1,6})\s"#)

    /// Liniile secțiunii în care e linia `line`: de la cel mai apropiat titlu de deasupra până la următorul titlu de același nivel sau mai sus.
    static func section(_ text: String, _ line: Int) -> (Int, Int) {
        let lines = TaskKit.nl(text)
        var start = -1
        var lvl = 0
        var fence = false
        var i = 0
        while i <= min(line, lines.count - 1) {
            let t = TaskKit.trimStart(lines[i])
            if TaskKit.starts(t, "```") || TaskKit.starts(t, "~~~") { fence.toggle() }
            else if !fence, let h = head.find(lines[i]) { start = i; lvl = TaskKit.len(h.g[1]) }
            i += 1
        }
        if start < 0 { return (0, lines.count) }
        fence = false
        i = start + 1
        while i < lines.count {
            let t = TaskKit.trimStart(lines[i])
            if TaskKit.starts(t, "```") || TaskKit.starts(t, "~~~") { fence.toggle() }
            else if !fence, let h = head.find(lines[i]), TaskKit.len(h.g[1]) <= lvl { return (start, i) }
            i += 1
        }
        return (start, lines.count)
    }
}

/// Export pentru Anki: text separat prin tabulator, cu antete pe care Anki le înțelege.
enum AnkiExport {
    private static let bold = jrx(#"\*\*(.+?)\*\*"#)

    private static func cell(_ s: String) -> String {
        var e = KU.lit(s, "&", "&amp;")
        e = KU.lit(e, "<", "&lt;")
        e = KU.lit(e, ">", "&gt;")
        e = KU.lit(e, "\t", " ")
        e = bold.replace(e) { (h: TaskKit.Hit) -> String in "<b>" + h.g[1] + "</b>" }
        return KU.lit(e, "\n", "<br>")
    }

    static func tsv(_ cards: [Flash]) -> String {
        var sb = "#separator:tab\n#html:true\n#tags column:3\n"
        for c in cards { sb += cell(c.front) + "\t" + cell(c.back) + "\t" + KU.lit(c.deck, " ", "_") + "\n" }
        return sb
    }
}
