import Foundation

// Portul Swift al Blocks.kt: identificatori de bloc și referințe `((id))`. Pozițiile (pos) sunt în caractere, ca în restul comenzilor.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

/// Identificatori de bloc (`^id` la sfârșitul unei linii) și referințe la blocuri `((id))`.
enum Blocks {
    private static let idRe = jrx(#"\s\^([A-Za-z0-9\-]+)\s*$"#)
    private static let refRe = jrx(#"\(\(([A-Za-z0-9\-]{2,})\)\)"#)
    private static let item = jrx(#"^\s*([-*+]|\d+[.)])\s"#)
    private static let spaces = jrx(#"\s+"#)

    static func idOf(_ line: String) -> String? { idRe.find(line)?.g[1] }

    /// Un id de 6 caractere (base 36) derivat din `seed`, care nu se află în `taken`.
    static func newId(_ seed: String, _ taken: Set<String>) -> String {
        var h: UInt32 = 0x811C9DC5
        for u in seed.utf16 { h = (h ^ UInt32(u)) &* 16777619 }
        var n: UInt32 = 0
        while true {
            let x = UInt64(h ^ (n &* 0x9E3779B1)) % 2176782336
            var id = String(x, radix: 36)
            while id.count < 6 { id = "0" + id }
            if !taken.contains(id) { return id }
            n += 1
        }
    }

    /// Toate id-urile de bloc din vault.
    static func all(_ v: Vault) -> Set<String> {
        var out = Set<String>()
        for p in v.paths {
            if let b = v.info(p)?.blocks { for k in b.keys { out.insert(k) } }
        }
        return out
    }

    /// Linia la care se pune id-ul pentru poziția `pos`: linia de listă, altfel ultima linie a paragrafului. Nil dacă pozițiile nu duc la un bloc.
    static func targetLine(_ text: String, _ pos: Int) -> Int? {
        let lines = TaskKit.nl(text)
        var off = 0
        var ln = lines.count - 1
        var i = 0
        while i < lines.count {
            if pos <= off + lines[i].count { ln = i; break }
            off += lines[i].count + 1
            i += 1
        }
        let fm = Md.frontmatter(text).1
        if ln < fm || TaskKit.isBlank(lines[ln]) { return nil }
        if item.has(lines[ln]) || TaskKit.starts(lines[ln], "#") { return ln }
        var e = ln
        while e + 1 < lines.count && !TaskKit.isBlank(lines[e + 1]) && !item.has(lines[e + 1]) && !TaskKit.starts(lines[e + 1], "#")
                && !TaskKit.starts(TaskKit.trimStart(lines[e + 1]), "```") { e += 1 }
        return e
    }

    /// (cale, text) al blocului cu id-ul dat, din prima notă care îl are.
    static func find(_ v: Vault, _ id: String) -> (String, String)? {
        for p in v.paths {
            if v.info(p)?.blocks[id] != nil { return (p, v.block(p, id) ?? "") }
        }
        return nil
    }

    /// Blocurile cu id care conțin toate cuvintele date: (cale, id, text).
    static func search(_ v: Vault, _ words: String, _ limit: Int = 20) -> [(String, String, String)] {
        let ws: [String] = spaces.split(TaskKit.lower(words)).filter { !$0.isEmpty }
        var out: [(String, String, String)] = []
        for p in v.paths {
            guard let b = v.info(p)?.blocks else { continue }
            let ids: [String] = b.keys.sorted { TaskKit.cmp($0, $1) < 0 }
            for id in ids {
                guard let t = v.block(p, id) else { continue }
                let low = TaskKit.lower(t)
                if ws.allSatisfy({ low.range(of: $0, options: .literal) != nil }) { out.append((p, id, t)) }
                if out.count >= limit { return out }
            }
        }
        return out
    }

    /// Referințele `((id))` dintr-un text (în afara codului).
    static func refs(_ text: String) -> [String] { refRe.findAll(Md.mask(text)).map { $0.g[1] } }

    /// Numărul de caractere din primele `u` unități UTF-16 ale lui `s`.
    private static func charOff(_ s: String, _ u: Int) -> Int {
        s.distance(from: s.startIndex, to: String.Index(utf16Offset: u, in: s))
    }

    /// Înlocuiește `((id))` cu textul blocului (pe o linie), pentru exporturi; referințele nerezolvate rămân.
    static func expand(_ v: Vault, _ text: String) -> String {
        if !text.contains("((") { return text }
        let masked = Md.mask(text)
        let ch = Array(text)
        var sb = ""
        var last = 0
        for m in refRe.findAll(masked) {
            guard let t = find(v, m.g[1])?.1 else { continue }
            sb += KU.sub(ch, last, charOff(masked, m.start)) + oneLine(t)
            last = charOff(masked, m.end)
        }
        return sb + KU.sub(ch, last, ch.count)
    }

    private static func oneLine(_ t: String) -> String {
        let parts: [String] = TaskKit.nl(t).map { item.replace(TaskKit.trim($0), with: "") }
        return TaskKit.trim(parts.joined(separator: " "))
    }

    /// Raportul de verificare: referințe fără țintă și id-uri folosite de două ori în aceeași notă.
    static func check(_ v: Vault) -> VReport {
        var broken: [RItem] = []
        var dup: [RItem] = []
        let ids = all(v)
        for p in v.paths {
            guard let txt = v.text(p) else { continue }
            var seenRefs = Set<String>()
            for r in refs(txt) where seenRefs.insert(r).inserted {
                if !ids.contains(r) { broken.append(RItem(text: "((" + r + "))", path: p, sub: Md.baseName(p))) }
            }
            var seen = Set<String>()
            for line in TaskKit.nl(txt) {
                if let id = idOf(line), !seen.insert(id).inserted { dup.append(RItem(text: "^" + id, path: p, sub: Md.baseName(p))) }
            }
        }
        var blocks: [RB] = []
        blocks.append(.h("@t_block_ids|\(ids.count)"))
        blocks.append(.h("@t_block_broken|\(broken.count)"))
        if !broken.isEmpty { blocks.append(.l(broken)) }
        blocks.append(.h("@t_block_dup|\(dup.count)"))
        if !dup.isEmpty { blocks.append(.l(dup)) }
        return VReport(title: "@c_block_check", blocks: blocks)
    }
}
