import Foundation

// Portul Swift al Srs.kt (1/2): cartonașe cu repetiție spațiată — citirea cărților din text, pachete, coada zilei, programarea.
// Atenție la nume: clasele din Kotlin se numesc Flash și SrsSched.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

/// Programarea unei cărți: data scadenței, intervalul în zile și „ease” (procente).
struct SrsSched: Equatable { var due: String; var interval: Int; var ease: Int }

/// O carte de memorat. `line` = prima linie a grupului, `last` = linia cu comentariul de programare `<!--SR:!data,interval,ease-->`,
/// `idx` = numărul cărții în grup (`:::` și `??` dau două, fiecare cloze dă una).
struct Flash {
    var path: String
    var line: Int
    var last: Int
    var idx: Int
    var kind: String
    var front: String
    var back: String
    var sched: SrsSched?
    var deck: String
}

enum Srs {
    private static let cmt = jrx(#"\s*<!--SR:([^>]*?)-->\s*$"#)
    private static let dateRe = jrx(#"\d{4}-\d{2}-\d{2}"#)
    private static let clozeN = jrx(#"\{\{c(\d+)::(.+?)(?:::(.*?))?\}\}"#)
    private static let hi = jrx(#"==(.+?)=="#)
    private static let listMark = jrx(#"^\s*(?:[-*+]|\d+[.)])\s+"#)
    private static let field = jrx(#"[\[(][^\])\n]*::[^\])\n]*[\])]"#)

    static func entries(_ line: String) -> [SrsSched?] {
        guard let m = cmt.find(line) else { return [] }
        var out: [SrsSched?] = []
        for e in m.g[1].components(separatedBy: "!") where !e.isEmpty {
            let p = e.components(separatedBy: ",")
            if p.count == 3 && dateRe.entire(p[0]) != nil {
                out.append(SrsSched(due: p[0], interval: TaskKit.toIntOrNull(p[1]) ?? 0, ease: TaskKit.toIntOrNull(p[2]) ?? 250))
            } else {
                out.append(nil)
            }
        }
        return out
    }

    static func strip(_ line: String) -> String { cmt.replace(line, with: "") }

    private static func sched(_ a: [SrsSched?], _ k: Int) -> SrsSched? { k < a.count ? a[k] : nil }

    /// Numărul dintr-un `{{cN::…}}`; Kotlin ar fi aruncat NumberFormatException la depășirea Int, aici se saturează.
    private static func cnum(_ s: String) -> Int { TaskKit.toIntOrNull(s) ?? Int(Int32.max) }

    private static func isMark(_ s: String) -> Bool {
        let t = TaskKit.trim(s)
        return t == "?" || t == "??"
    }

    /// Cărțile dintr-un text. Liniile din front matter și din blocuri de cod sunt ignorate.
    static func parse(_ path: String, _ text: String, _ deck: String) -> [Flash] {
        let lines = TaskKit.nl(text)
        var used = [Bool](repeating: false, count: lines.count)
        var fence = false
        let fm = Md.frontmatter(text).1
        for i in 0..<lines.count {
            let t = TaskKit.trimStart(lines[i])
            if i < fm { used[i] = true }
            else if TaskKit.starts(t, "```") || TaskKit.starts(t, "~~~") { fence.toggle(); used[i] = true }
            else if fence { used[i] = true }
        }
        var out: [Flash] = []
        for i in 0..<lines.count {
            let m = TaskKit.trim(lines[i])
            if used[i] || (m != "?" && m != "??") || i == 0 || used[i - 1] || TaskKit.isBlank(lines[i - 1]) { continue }
            if i + 1 >= lines.count || TaskKit.isBlank(lines[i + 1]) || used[i + 1] { continue }
            var qs = i - 1
            while qs > 0 && !used[qs - 1] && !TaskKit.isBlank(lines[qs - 1]) { qs -= 1 }
            var ae = i + 1
            while ae + 1 < lines.count && !used[ae + 1] && !TaskKit.isBlank(lines[ae + 1]) && !isMark(lines[ae + 1]) { ae += 1 }
            let sch = entries(lines[ae])
            let q = lines[qs..<i].joined(separator: "\n")
            let a = (Array(lines[(i + 1)..<ae]) + [strip(lines[ae])]).joined(separator: "\n")
            for k in qs...ae { used[k] = true }
            out.append(Flash(path: path, line: qs, last: ae, idx: 0, kind: "multi", front: q, back: a, sched: sched(sch, 0), deck: deck))
            if m == "??" { out.append(Flash(path: path, line: qs, last: ae, idx: 1, kind: "multi", front: a, back: q, sched: sched(sch, 1), deck: deck)) }
        }
        for i in 0..<lines.count {
            if used[i] || TaskKit.isBlank(lines[i]) { continue }
            let sch = entries(lines[i])
            let l = strip(lines[i])
            let body = listMark.replace(l, with: "")
            if clozeN.has(l) {
                let ns: [Int] = Array(Set(clozeN.findAll(l).map { cnum($0.g[1]) })).sorted()
                for (k, n) in ns.enumerated() {
                    let front = clozeN.replace(body) { (m: TaskKit.Hit) -> String in
                        cnum(m.g[1]) == n ? "[" + (m.g[3].isEmpty ? "…" : m.g[3]) + "]" : m.g[2]
                    }
                    let back = clozeN.replace(body) { (m: TaskKit.Hit) -> String in
                        cnum(m.g[1]) == n ? "**" + m.g[2] + "**" : m.g[2]
                    }
                    out.append(Flash(path: path, line: i, last: i, idx: k, kind: "cloze", front: front, back: back, sched: sched(sch, k), deck: deck))
                }
                continue
            }
            let probe = field.replace(body, with: "")
            if probe.contains(":::") || probe.contains("::") {
                let rev = probe.contains(":::")
                let sep = rev ? ":::" : "::"
                let f = TaskKit.trim(probe.before(sep))
                let b = TaskKit.trim(probe.after(sep))
                if !f.isEmpty && !b.isEmpty {
                    out.append(Flash(path: path, line: i, last: i, idx: 0, kind: "single", front: f, back: b, sched: sched(sch, 0), deck: deck))
                    if rev { out.append(Flash(path: path, line: i, last: i, idx: 1, kind: "single", front: b, back: f, sched: sched(sch, 1), deck: deck)) }
                    continue
                }
            }
            if !TaskKit.starts(TaskKit.trimStart(l), "#") && hi.has(l) {
                let n = hi.findAll(body).count
                for k in 0..<n {
                    var j = 0
                    let front = hi.replace(body) { (m: TaskKit.Hit) -> String in
                        let cur = j
                        j += 1
                        return cur == k ? "[…]" : m.g[1]
                    }
                    j = 0
                    let back = hi.replace(body) { (m: TaskKit.Hit) -> String in
                        let cur = j
                        j += 1
                        return cur == k ? "**" + m.g[1] + "**" : m.g[1]
                    }
                    out.append(Flash(path: path, line: i, last: i, idx: k, kind: "cloze", front: front, back: back, sched: sched(sch, k), deck: deck))
                }
            }
        }
        return OT.sorted(out) { (a: Flash, b: Flash) -> Bool in a.line != b.line ? a.line < b.line : a.idx < b.idx }
    }

    /// Etichetele unei note în ordinea apariției (în Kotlin `tags` e un LinkedHashSet; în Swift `Set` nu păstrează ordinea).
    private static func orderedTags(_ text: String) -> [String] {
        let (props, start) = Md.frontmatter(text)
        let masked = Md.mask(text).lines
        var out: [String] = []
        func add(_ t: String) { if !out.contains(t) { out.append(t) } }
        var n = start
        while n < masked.count {
            let m = masked[n]
            if Md.head.full(m) == nil { for t in Md.tag.all(m) { add(t[1].removingSuffix("/")) } }
            n += 1
        }
        if let v = props["tags"] ?? props["tag"] {
            let list: [String]
            if case .l(let a) = v { list = a.map { $0.str } } else { list = v.str.components(separatedBy: CharacterSet(charactersIn: ", ")) }
            for t in list.map({ $0.trimmed.removingPrefix("#") }) where !t.isEmpty { add(t.removingSuffix("/")) }
        }
        return out
    }

    /// Pachetul unei note: cu eticheta `flashcards/nume` → „nume”; cu `flashcards` → primul dosar sau „default”; altfel nu are cărți.
    static func deckOf(_ v: Vault, _ path: String) -> String? {
        guard let info = v.info(path) else { return nil }
        var tags: [String] = orderedTags(v.text(path) ?? "").filter { info.tags.contains($0) }
        for t in info.tags.sorted() where !tags.contains(t) { tags.append(t) }
        if let t = tags.first(where: { TaskKit.starts($0, "flashcards/") }) { return t.removingPrefix("flashcards/") }
        if info.tags.contains("flashcards") {
            let d = path.contains("/") ? path.before("/") : ""
            return d.isEmpty ? "default" : d
        }
        return nil
    }

    /// Are nota eticheta `flashcards` (sau `flashcards/nume`)?
    static func tagged(_ text: String) -> Bool { Md.parse(text).tags.contains { $0 == "flashcards" || $0.hasPrefix("flashcards/") } }

    static func cards(_ v: Vault, _ deck: String = "") -> [Flash] {
        var out: [Flash] = []
        for p in v.paths {
            guard let d = deckOf(v, p) else { continue }
            if !deck.isEmpty && !TaskKit.eq(d, deck) { continue }
            out.append(contentsOf: parse(p, v.text(p) ?? "", d))
        }
        return out
    }

    static func decks(_ v: Vault) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for p in v.paths { if let d = deckOf(v, p), seen.insert(d).inserted { out.append(d) } }
        return out.sorted { TaskKit.cmp($0, $1) < 0 }
    }

    static func due(_ c: Flash, _ today: String) -> Bool {
        if let s = c.sched { return TaskKit.cmp(s.due, today) <= 0 }
        return false
    }

    /// Coada de azi: cărțile scadente (cele de reînvățat la sfârșit), apoi cele noi, cel mult `newLimit`.
    static func queue(_ all: [Flash], _ today: String, _ newLimit: Int) -> [Flash] {
        let dueL = OT.sorted(all.filter { due($0, today) }) { (a: Flash, b: Flash) -> Bool in
            let sa = a.sched!
            let sb = b.sched!
            var c = TaskKit.cmp(sa.due, sb.due)
            if c == 0 { c = TaskKit.cmpInt(sa.interval == 0 ? 1 : 0, sb.interval == 0 ? 1 : 0) }
            if c == 0 { c = TaskKit.cmp(a.path, b.path) }
            if c == 0 { c = TaskKit.cmpInt(a.line, b.line) }
            if c == 0 { c = TaskKit.cmpInt(a.idx, b.idx) }
            return c < 0
        }
        let newAll = OT.sorted(all.filter { $0.sched == nil }) { (a: Flash, b: Flash) -> Bool in
            var c = TaskKit.cmp(a.path, b.path)
            if c == 0 { c = TaskKit.cmpInt(a.line, b.line) }
            if c == 0 { c = TaskKit.cmpInt(a.idx, b.idx) }
            return c < 0
        }
        return dueL + Array(newAll.prefix(max(0, newLimit)))
    }

    /// `Math.round`: floor(x + 0.5).
    private static func rnd(_ d: Double) -> Int { Int((d + 0.5).rounded(.down)) }

    /// Programarea de după o notă: 0 = din nou, 1 = greu, 2 = bine, 3 = ușor.
    static func next(_ s: SrsSched?, _ grade: Int, _ today: String) -> SrsSched {
        let ease0 = s?.ease ?? 250
        let iv = s?.interval ?? 0
        let hard = max(1, rnd(Double(iv) * 1.2))
        let good = max(hard + 1, iv == 0 ? 1 : (iv == 1 ? 3 : rnd(Double(iv * ease0) / 100.0)))
        let easy = max(good + 1, iv == 0 ? 4 : rnd(Double(iv * ease0) / 100.0 * 1.3))
        var n = 0
        var e = 0
        switch grade {
        case 0: n = 0; e = max(130, ease0 - 20)
        case 1: n = hard; e = max(130, ease0 - 15)
        case 2: n = iv == 0 ? 1 : good; e = ease0
        default: n = easy; e = ease0 + 15
        }
        return SrsSched(due: Dates.shift(today, n), interval: n, ease: e)
    }

    static func setSched(_ text: String, _ c: Flash, _ count: Int, _ s: SrsSched) -> String {
        var lines = TaskKit.nl(text)
        var cur: [SrsSched?] = entries(lines[c.last])
        while cur.count < count || cur.count <= c.idx { cur.append(nil) }
        cur[c.idx] = s
        var body = ""
        for e in cur {
            if let x = e { body += "!" + x.due + "," + String(x.interval) + "," + String(x.ease) } else { body += "!new" }
        }
        lines[c.last] = strip(lines[c.last]) + " <!--SR:" + body + "-->"
        return lines.joined(separator: "\n")
    }

    static func resetAll(_ text: String) -> String { TaskKit.nl(text).map { strip($0) }.joined(separator: "\n") }

    static func hash(_ s: String) -> String {
        var h: UInt32 = 0x811C9DC5
        for u in s.utf16 { h = (h ^ UInt32(u)) &* 16777619 }
        var r = String(h, radix: 16)
        while r.count < 8 { r = "0" + r }
        return r
    }

    static func find(_ v: Vault, _ path: String, _ line: Int, _ idx: Int, _ h: String) -> Flash? {
        guard let d = deckOf(v, path) else { return nil }
        return parse(path, v.text(path) ?? "", d).first { $0.line == line && $0.idx == idx && TaskKit.eq(hash($0.front), h) }
    }

    static func args(_ c: Flash, _ deck: String, _ newN: String) -> [String: String] {
        ["path": c.path, "line": String(c.line), "idx": String(c.idx), "h": hash(c.front), "deck": deck, "newcards": newN]
    }
}
