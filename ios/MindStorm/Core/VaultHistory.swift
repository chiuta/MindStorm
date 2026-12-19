import Foundation

// Portul Swift al History.kt: diferențe pe linii, versiuni, planuri de fișiere ascunse, istoricul versiunilor unei note.
// Șirurile se compară exact (pe unități UTF-16, ca în Kotlin), nu prin echivalența canonică din Swift.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

/// Diferența dintre două texte, pe linii.
enum LineDiff {
    /// ' ' = neschimbată, '-' = scoasă, '+' = adăugată.
    static func lines(_ a: String, _ b: String) -> [(Character, String)] {
        let x: [String] = a.isEmpty ? [] : TaskKit.nl(a)
        let y: [String] = b.isEmpty ? [] : TaskKit.nl(b)
        var p = 0
        while p < x.count && p < y.count && TaskKit.eq(x[p], y[p]) { p += 1 }
        var q = 0
        while q < x.count - p && q < y.count - p && TaskKit.eq(x[x.count - 1 - q], y[y.count - 1 - q]) { q += 1 }
        var out: [(Character, String)] = []
        var i = 0
        while i < p { out.append((" ", x[i])); i += 1 }
        out.append(contentsOf: middle(Array(x[p..<(x.count - q)]), Array(y[p..<(y.count - q)])))
        i = x.count - q
        while i < x.count { out.append((" ", x[i])); i += 1 }
        return out
    }

    private static func middle(_ a: [String], _ b: [String]) -> [(Character, String)] {
        if a.isEmpty { return b.map { (s: String) -> (Character, String) in ("+", s) } }
        if b.isEmpty { return a.map { (s: String) -> (Character, String) in ("-", s) } }
        let n = a.count
        let m = b.count
        if Int64(n) * Int64(m) > 2_000_000 {
            let minus: [(Character, String)] = a.map { (s: String) -> (Character, String) in ("-", s) }
            let plus: [(Character, String)] = b.map { (s: String) -> (Character, String) in ("+", s) }
            return minus + plus
        }
        // liniile se numerotează după conținutul exact, ca să se compare repede
        var ids: [[UInt16]: Int] = [:]
        func intern(_ s: String) -> Int {
            let k = Array(s.utf16)
            if let v = ids[k] { return v }
            let v = ids.count
            ids[k] = v
            return v
        }
        let ai: [Int] = a.map { intern($0) }
        let bi: [Int] = b.map { intern($0) }
        let w = m + 1
        var t = [Int](repeating: 0, count: (n + 1) * w)
        var i = n - 1
        while i >= 0 {
            var j = m - 1
            while j >= 0 {
                if ai[i] == bi[j] { t[i * w + j] = t[(i + 1) * w + j + 1] + 1 }
                else { t[i * w + j] = max(t[(i + 1) * w + j], t[i * w + j + 1]) }
                j -= 1
            }
            i -= 1
        }
        var out: [(Character, String)] = []
        i = 0
        var j = 0
        while i < n && j < m {
            if ai[i] == bi[j] { out.append((" ", a[i])); i += 1; j += 1 }
            else if t[(i + 1) * w + j] >= t[i * w + j + 1] { out.append(("-", a[i])); i += 1 }
            else { out.append(("+", b[j])); j += 1 }
        }
        while i < n { out.append(("-", a[i])); i += 1 }
        while j < m { out.append(("+", b[j])); j += 1 }
        return out
    }

    /// (linii adăugate, linii scoase).
    static func stat(_ d: [(Character, String)]) -> (Int, Int) {
        (d.filter { $0.0 == "+" }.count, d.filter { $0.0 == "-" }.count)
    }

    /// Păstrează liniile schimbate și `n` linii de context în jurul lor; golurile devin o linie „…” marcată cu '~'.
    static func context(_ d: [(Character, String)], _ n: Int = 2) -> [(Character, String)] {
        var keep = [Bool](repeating: false, count: d.count)
        var i = 0
        while i < d.count {
            if d[i].0 != " " {
                var k = max(0, i - n)
                let hi = min(d.count - 1, i + n)
                while k <= hi { keep[k] = true; k += 1 }
            }
            i += 1
        }
        var out: [(Character, String)] = []
        var gap = false
        i = 0
        while i < d.count {
            if keep[i] { out.append(d[i]); gap = false }
            else if !gap { out.append(("~", "…")); gap = true }
            i += 1
        }
        return out
    }
}

/// O versiune păstrată a unei note: `file` = calea fișierului ascuns, `stamp` = `2026-12-19T00-28`, `label` = etichetă (nu se curăță automat).
struct Version {
    var file: String
    var stamp: String
    var label: String?
    var date: String { stamp.before("T") }
    var time: String { KU.lit(stamp.after("T"), "-", ":") }
}

/// Scrieri și ștergeri de fișiere ascunse; platforma le aplică pe disc și în `Vault`.
struct Plan {
    var write: [(String, String)] = []
    var delete: [String] = []
    var isEmpty: Bool { write.isEmpty && delete.isEmpty }
    func apply(_ v: Vault) {
        for (p, t) in write { v.put(p, t) }
        for p in delete { v.remove(p) }
    }
}

/// Istoricul versiunilor, în fișiere ascunse `.history/<cale fără .md>/<stamp>[~etichetă].md`.
/// Se păstrează starea de DINAINTE de o salvare (nu se face instantaneu mai des de câteva minute),
/// iar la ștergerea unei note se păstrează ultima ei variantă.
enum History {
    static let ROOT = ".history/"
    private static let stampRe = jrx(#"^\d{4}-\d{2}-\d{2}T\d{2}-\d{2}$"#)
    private static let slugRe = jrx(#"[^\p{L}\p{N}]+"#)

    static func dir(_ path: String) -> String { ROOT + path.removingSuffix(".md") + "/" }
    static func stamp(_ today: String, _ time: String) -> String { today + "T" + KU.lit(TaskKit.take(time, 5), ":", "-") }
    static func slug(_ label: String) -> String {
        let s = slugRe.replace(TaskKit.lower(TaskKit.trim(label)), with: "-")
        return TaskKit.take(OT.trimC(s, "-"), 30)
    }

    static func file(_ path: String, _ stamp: String, _ label: String? = nil) -> String {
        let s: String = label.map { slug($0) } ?? ""
        let tilde: String = s.isEmpty ? "" : "~" + s
        return dir(path) + stamp + tilde + ".md"
    }

    /// Nota căreia îi aparține un fișier de istoric.
    static func notePath(_ file: String) -> String? {
        if !TaskKit.starts(file, ROOT) { return nil }
        let rest = file.removingPrefix(ROOT)
        guard let i = Array(rest.utf16).lastIndex(of: 47), i > 0 else { return nil }
        return TaskKit.sub(rest, 0, i) + ".md"
    }

    /// Versiunile unei note, cele mai noi întâi (fără versiunea curentă).
    static func versions(_ v: Vault, _ path: String) -> [Version] {
        let d = dir(path)
        var out: [Version] = []
        for f in v.hidden(d) {
            let rest = f.removingPrefix(d)
            if rest.contains("/") { continue }
            let name = rest.removingSuffix(".md")
            let st = name.before("~")
            if stampRe.entire(st) == nil { continue }
            let lab = name.after("~", "")
            out.append(Version(file: f, stamp: st, label: lab.isEmpty ? nil : lab))
        }
        return OT.sorted(out) { (a: Version, b: Version) -> Bool in
            let c = TaskKit.cmp(a.stamp, b.stamp)
            if c != 0 { return c > 0 }
            return TaskKit.cmp(a.file, b.file) > 0
        }
    }

    private static func minutes(_ st: String) -> Int {
        let t = st.after("T")
        return (TaskKit.toIntOrNull(t.before("-")) ?? 0) * 60 + (TaskKit.toIntOrNull(t.after("-")) ?? 0)
    }

    private static func near(_ a: String, _ b: String, _ window: Int) -> Bool {
        TaskKit.eq(a.before("T"), b.before("T")) && abs(minutes(a) - minutes(b)) <= window
    }

    /// Ce se păstrează la salvarea unei note: starea veche, dacă s-a schimbat și nu e prea aproape de ultimul instantaneu.
    static func onSave(_ v: Vault, _ path: String, _ old: String?, _ new: String, _ today: String, _ time: String, window: Int = 5, keep: Int = 60) -> Plan {
        guard path.hasSuffix(".md"), !TaskKit.starts(path, "."), let old = old, !TaskKit.eq(old, new), !TaskKit.isBlank(old) else { return Plan() }
        let vs = versions(v, path)
        // text criptat în plus: versiunile vechi ar conține textul în clar, deci se șterg
        if Crypt.count(new) > Crypt.count(old) { return Plan(delete: vs.map { $0.file }) }
        let last = vs.first
        if let l = last, let t = v.text(l.file), TaskKit.eq(t, old) { return Plan() }
        let st = stamp(today, time)
        if let l = last, l.label == nil, near(l.stamp, st, window) { return Plan() }
        let f = file(path, st)
        var all: [Version] = []
        var seen = Set<String>()
        for x in vs + [Version(file: f, stamp: st, label: nil)] where seen.insert(x.file).inserted { all.append(x) }
        return Plan(write: [(f, old)], delete: prune(all, keep: keep))
    }

    /// Versiunea finală a unei note care urmează să fie ștearsă.
    static func onDelete(_ v: Vault, _ path: String, _ today: String, _ time: String) -> Plan {
        guard let t = v.text(path) else { return Plan() }
        if !path.hasSuffix(".md") || TaskKit.starts(path, ".") || t.isEmpty { return Plan() }
        if let last = versions(v, path).first, last.label == "deleted", let lt = v.text(last.file), TaskKit.eq(lt, t) { return Plan() }
        return Plan(write: [(file(path, stamp(today, time), "deleted"), t)])
    }

    /// Istoricul se mută odată cu nota.
    static func onRename(_ v: Vault, _ old: String, _ new: String) -> Plan {
        let vs = versions(v, old)
        if vs.isEmpty || TaskKit.eq(old, new) { return Plan() }
        let w: [(String, String)] = vs.map { (x: Version) -> (String, String) in (dir(new) + x.file.removingPrefix(dir(old)), v.text(x.file) ?? "") }
        return Plan(write: w, delete: vs.map { $0.file })
    }

    /// Fișierele de șters: cele fără etichetă peste cele mai noi `keep`, iar cele mai vechi de 7 zile câte una pe zi.
    static func prune(_ vs: [Version], keep: Int = 60) -> [String] {
        let unl = OT.sorted(vs.filter { $0.label == nil }) { (a: Version, b: Version) -> Bool in TaskKit.cmp(a.stamp, b.stamp) > 0 }
        if unl.isEmpty { return [] }
        var del: [String] = []
        let cutoff = Dates.shift(unl[0].date, -7)
        var seen = Set<String>()
        var kept: [Version] = []
        for x in unl {
            if TaskKit.cmp(x.date, cutoff) < 0 && !seen.insert(x.date).inserted { del.append(x.file) } else { kept.append(x) }
        }
        for x in kept.dropFirst(max(0, keep)) { del.append(x.file) }
        return del
    }

    /// Notele care nu mai există dar au istoric, cu ultima lor versiune; cele mai recente întâi.
    static func deleted(_ v: Vault) -> [(String, Version)] {
        var seen: [String] = []
        var set = Set<String>()
        for f in v.hidden(ROOT) {
            if let p = notePath(f), v.text(p) == nil, set.insert(p).inserted { seen.append(p) }
        }
        var res: [(String, Version)] = []
        for p in seen { if let x = versions(v, p).first { res.append((p, x)) } }
        return OT.sorted(res) { (a: (String, Version), b: (String, Version)) -> Bool in TaskKit.cmp(a.1.stamp, b.1.stamp) > 0 }
    }

    /// Raportul cu versiunile unei note și cât diferă fiecare de varianta curentă.
    static func report(_ v: Vault, _ path: String, _ current: String) -> VReport {
        let vs = versions(v, path)
        if vs.isEmpty { return VReport(title: "@c_hist_list", blocks: [.h("@t_hist_none")]) }
        var items: [RItem] = []
        for x in vs {
            let (a, r) = LineDiff.stat(LineDiff.lines(v.text(x.file) ?? "", current))
            let lab: String = x.label.map { " · " + $0 } ?? ""
            let act = Act(cmd: "act_hist_diff", args: ["path": path, "file": x.file])
            items.append(RItem(text: x.date + " " + x.time + lab, path: nil, sub: "@t_hist_delta|\(a)|\(r)", act: act))
        }
        return VReport(title: "@c_hist_list", blocks: [.h("@t_hist_versions|\(vs.count)"), .l(items)])
    }
}
