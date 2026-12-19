import Foundation

// Portul Swift al Tables.kt: tabele GFM (detectare, aliniere, rânduri/coloane, sortare, CSV).
// Lățimile coloanelor se măsoară în unități UTF-16 ca în Kotlin; pozițiile (Ed) sunt în caractere.

/// Un tabel Markdown: antet + rânduri, aliniere pe coloană ('l', 'r', 'c' sau 'n'), liniile ocupate în text.
struct Tbl {
    var first: Int
    var last: Int
    var rows: [[String]]
    var align: [Character]
}

extension KU {
    private static let reFloat: RX = {
        let digits = "([0-9]+)"
        let hexDigits = "([0-9a-fA-F]+)"
        let exp = "[eE][+-]?" + digits
        let hexString = "(0[xX]" + hexDigits + "(\\.)?)|(0[xX]" + hexDigits + "?(\\.)" + hexDigits + ")"
        let number1 = "(" + digits + "(\\.)?(" + digits + "?)(" + exp + ")?)"
        let number2 = "(\\.(" + digits + ")(" + exp + ")?)"
        let number3 = "((" + hexString + ")[pP][+-]?" + digits + ")"
        let number = number1 + "|" + number2 + "|" + number3
        let fp = "^[\\x00-\\x20]*[+-]?(NaN|Infinity|((" + number + ")[fFdD]?))[\\x00-\\x20]*$"
        return RX(fp)
    }()

    /// Ca `String.toDoubleOrNull()` din Kotlin (aceeași sită: zecimal, hex cu p, NaN, Infinity, sufix f/d).
    static func toDouble(_ s: String) -> Double? {
        guard reFloat.full(s) != nil else { return nil }
        var u: [Character] = Array(s)
        while let f = u.first, f.unicodeScalars.first.map({ $0.value <= 0x20 }) ?? false { u.removeFirst() }
        while let l = u.last, l.unicodeScalars.first.map({ $0.value <= 0x20 }) ?? false { u.removeLast() }
        var str = String(u)
        var neg = false
        if str.hasPrefix("+") { str.removeFirst() } else if str.hasPrefix("-") { neg = true; str.removeFirst() }
        var v: Double
        if str == "NaN" { return Double.nan }
        if str == "Infinity" { v = Double.infinity } else {
            if let l = str.last, "fFdD".contains(l) { str.removeLast() }   // sufixul de tip (5f, 1.5d); sita garantează că nu e cifră hex
            guard let d = Double(str) else { return nil }
            v = d
        }
        if neg { v = -v }
        return v
    }

    /// Ca `Double.compareTo` din Kotlin/Java (ordine totală: NaN cel mai mare, -0.0 < 0.0).
    static func cmpDouble(_ x: Double, _ y: Double) -> Int {
        if x < y { return -1 }
        if x > y { return 1 }
        let a: Int64 = Int64(bitPattern: x.isNaN ? 0x7ff8000000000000 : x.bitPattern)
        let b: Int64 = Int64(bitPattern: y.isNaN ? 0x7ff8000000000000 : y.bitPattern)
        return a == b ? 0 : (a < b ? -1 : 1)
    }
}

/// Tabele GFM: detectare, aliniere frumoasă, rânduri/coloane, sortare, CSV.
enum Tables {
    private static let reSepCell = RX(#"^:?-+:?$"#)

    private static func isRow(_ l: String) -> Bool { l.contains("|") && !KU.isBlank(l) }

    private static func splitRow(_ l: String) -> [String] {
        var s: [Character] = Array(l.trimmed)
        if let f = s.first, f == "|" { s.removeFirst() }
        if let e = s.last, e == "|", !KU.endsWith(s, ["\\", "|"]) { s.removeLast() }
        var out: [String] = []
        var cur = ""
        var i = 0
        while i < s.count {
            if s[i] == "\\" && i + 1 < s.count && s[i + 1] == "|" { cur += "\\|"; i += 2; continue }
            if s[i] == "|" { out.append(cur.trimmed); cur = ""; i += 1; continue }
            cur.append(s[i])
            i += 1
        }
        out.append(cur.trimmed)
        return out
    }

    private static func isSep(_ l: String) -> Bool { isRow(l) && splitRow(l).allSatisfy { reSepCell.full($0) != nil } }

    private static func alignOf(_ c: String) -> Character {
        if c.hasPrefix(":") && c.hasSuffix(":") { return "c" }
        if c.hasSuffix(":") { return "r" }
        if c.hasPrefix(":") { return "l" }
        return "n"
    }

    /// Tabelul care conține linia dată (a doua linie trebuie să fie separatorul).
    static func at(_ text: String, _ line: Int) -> Tbl? {
        let ls: [String] = text.components(separatedBy: "\n")
        if line < 0 || line >= ls.count || !isRow(ls[line]) { return nil }
        var a = line
        while a > 0 && isRow(ls[a - 1]) { a -= 1 }
        var b = line
        while b + 1 < ls.count && isRow(ls[b + 1]) { b += 1 }
        if b - a < 1 || !isSep(ls[a + 1]) { return nil }
        let head = splitRow(ls[a])
        let n = head.count
        let sep = splitRow(ls[a + 1])
        var align = [Character](repeating: "n", count: n)
        var k = 0
        while k < min(n, sep.count) { align[k] = alignOf(sep[k]); k += 1 }
        var rows: [[String]] = [head]
        var i = a + 2
        while i <= b {
            var r = splitRow(ls[i])
            while r.count < n { r.append("") }
            rows.append(r.count > n ? Array(r[0..<n]) : r)
            i += 1
        }
        return Tbl(first: a, last: b, rows: rows, align: align)
    }

    private static func pad(_ s: String, _ w: Int, _ a: Character) -> String {
        let gap = w - s.utf16.count
        if gap <= 0 { return s }
        switch a {
        case "r": return String(repeating: " ", count: gap) + s
        case "c": return String(repeating: " ", count: gap / 2) + s + String(repeating: " ", count: gap - gap / 2)
        default: return s + String(repeating: " ", count: gap)
        }
    }

    private static func cell(_ r: [String], _ c: Int) -> String { c < r.count ? r[c] : "" }

    static func render(_ t: Tbl) -> [String] {
        let n = t.align.count
        var w = [Int](repeating: 3, count: n)
        for r in t.rows {
            var c = 0
            while c < n { w[c] = max(w[c], cell(r, c).utf16.count); c += 1 }
        }
        func line(_ r: [String]) -> String {
            var cells: [String] = []
            var c = 0
            while c < n { cells.append(pad(cell(r, c), w[c], t.align[c])); c += 1 }
            return "| " + cells.joined(separator: " | ") + " |"
        }
        var seps: [String] = []
        var c = 0
        while c < n {
            let d = w[c]
            switch t.align[c] {
            case "l": seps.append(":" + KU.rep("-", d - 1))
            case "r": seps.append(KU.rep("-", d - 1) + ":")
            case "c": seps.append(":" + KU.rep("-", d - 2) + ":")
            default: seps.append(KU.rep("-", d))
            }
            c += 1
        }
        var out: [String] = []
        if let h = t.rows.first { out.append(line(h)) }
        out.append("| " + seps.joined(separator: " | ") + " |")
        var i = 1
        while i < t.rows.count { out.append(line(t.rows[i])); i += 1 }
        return out
    }

    private static func lineOf(_ text: String, _ pos: Int) -> Int {
        let ch = Array(text)
        let end = min(max(pos, 0), ch.count)
        var n = 0
        var i = 0
        while i < end { if ch[i] == "\n" { n += 1 }; i += 1 }
        return n
    }

    /// Coloana în care se află cursorul (numărând barele | neprotejate înaintea lui).
    static func colAt(_ text: String, _ pos: Int) -> Int {
        let ch = Array(text)
        let ls = Fmt.lineStart(text, pos)
        let end = min(max(pos, ls), ch.count)
        var n = 0
        var i = ls
        while i < end {
            if ch[i] == "\\" { i += 2; continue }
            if ch[i] == "|" { n += 1 }
            i += 1
        }
        var k = ls
        while k < ch.count && ch[k].isWhitespace { k += 1 }
        let lead: Int = k < ch.count && ch[k] == "|" ? 1 : 0
        return max(0, n - lead)
    }

    private static func replaceTable(_ text: String, _ t: Tbl, _ cursorRow: Int) -> Ed {
        let ls: [String] = text.components(separatedBy: "\n")
        let lines = render(t)
        let first = min(max(t.first, 0), ls.count)
        let after = min(max(t.last + 1, first), ls.count)
        var all: [String] = Array(ls[0..<first])
        all.append(contentsOf: lines)
        all.append(contentsOf: ls[after...])
        let nt = all.joined(separator: "\n")
        let rowLine = t.first + (cursorRow == 0 ? 0 : cursorRow + 1)
        var pos = 0
        var k = 0
        while k < min(max(rowLine, 0), all.count) { pos += all[k].count + 1; k += 1 }
        pos += all[min(max(rowLine, 0), all.count - 1)].count
        return Ed(nt, pos, pos)
    }

    private static func rowIndex(_ t: Tbl, _ text: String, _ pos: Int) -> Int {
        let k = lineOf(text, pos) - t.first
        if k <= 1 { return 0 }
        return k - 1
    }

    static func format(_ text: String, _ pos: Int) -> Ed? {
        guard let t = at(text, lineOf(text, pos)) else { return nil }
        return replaceTable(text, t, rowIndex(t, text, pos))
    }

    static func addRow(_ text: String, _ pos: Int, _ below: Bool = true) -> Ed? {
        guard var t = at(text, lineOf(text, pos)) else { return nil }
        let r = rowIndex(t, text, pos)
        let blank = [String](repeating: "", count: t.align.count)
        let idx: Int = (r == 0 && lineOf(text, pos) - t.first <= 1) ? 1 : (below ? r + 1 : r)
        t.rows.insert(blank, at: min(max(idx, 1), t.rows.count))
        return replaceTable(text, t, min(max(idx, 1), t.rows.count - 1))
    }

    static func delRow(_ text: String, _ pos: Int) -> Ed? {
        guard var t = at(text, lineOf(text, pos)) else { return nil }
        let r = rowIndex(t, text, pos)
        if r == 0 || t.rows.count <= 2 { return nil }
        t.rows.remove(at: r)
        return replaceTable(text, t, min(r, t.rows.count - 1))
    }

    static func moveRow(_ text: String, _ pos: Int, _ dir: Int) -> Ed? {
        guard var t = at(text, lineOf(text, pos)) else { return nil }
        let r = rowIndex(t, text, pos)
        let to = r + dir
        if r == 0 || to < 1 || to >= t.rows.count { return nil }
        let row = t.rows.remove(at: r)
        t.rows.insert(row, at: to)
        return replaceTable(text, t, to)
    }

    static func addCol(_ text: String, _ pos: Int, _ right: Bool = true) -> Ed? {
        guard var t = at(text, lineOf(text, pos)) else { return nil }
        let c = min(max(colAt(text, pos), 0), t.align.count - 1)
        let at0: Int = right ? c + 1 : c
        for i in 0..<t.rows.count { t.rows[i].insert("", at: min(at0, t.rows[i].count)) }
        t.align.insert("n", at: min(at0, t.align.count))
        return replaceTable(text, t, rowIndex(t, text, pos))
    }

    static func delCol(_ text: String, _ pos: Int) -> Ed? {
        guard var t = at(text, lineOf(text, pos)) else { return nil }
        if t.align.count <= 1 { return nil }
        let c = min(max(colAt(text, pos), 0), t.align.count - 1)
        for i in 0..<t.rows.count where c < t.rows[i].count { t.rows[i].remove(at: c) }
        t.align.remove(at: c)
        return replaceTable(text, t, rowIndex(t, text, pos))
    }

    static func setAlign(_ text: String, _ pos: Int, _ a: Character) -> Ed? {
        guard var t = at(text, lineOf(text, pos)) else { return nil }
        t.align[min(max(colAt(text, pos), 0), t.align.count - 1)] = a
        return replaceTable(text, t, rowIndex(t, text, pos))
    }

    /// Sortează rândurile (fără antet) după coloana col (de la 0); numerele se compară ca numere.
    static func sort(_ text: String, _ pos: Int, _ col: Int, _ desc: Bool) -> Ed? {
        guard var t = at(text, lineOf(text, pos)) else { return nil }
        let c = min(max(col, 0), t.align.count - 1)
        let body: [[String]] = Array(t.rows[1...])
        var nums: [Double?] = []
        var numeric = true
        for r in body {
            let v = KU.toDouble(KU.lit(cell(r, c), ",", "."))
            nums.append(v)
            if v == nil && !cell(r, c).isEmpty { numeric = false }
        }
        let keys: [[[UInt16]]] = body.map { TextOps.natKey(cell($0, c)) }
        let idx: [Int] = Array(0..<body.count).sorted { i, j in
            let d: Int = numeric ? KU.cmpDouble(nums[i] ?? 0.0, nums[j] ?? 0.0) : TextOps.cmpKeys(keys[i], keys[j])
            return d != 0 ? d < 0 : i < j
        }
        var sorted: [[String]] = idx.map { body[$0] }
        if desc { sorted.reverse() }
        t.rows = [t.rows[0]] + sorted
        return replaceTable(text, t, 0)
    }

    static func empty(_ rows: Int, _ cols: Int) -> String {
        let c = min(max(cols, 1), 20)
        var t = Tbl(first: 0, last: 0, rows: [], align: [Character](repeating: "n", count: c))
        t.rows.append([String](repeating: "", count: c))
        var i = 0
        while i < min(max(rows, 1), 100) { t.rows.append([String](repeating: "", count: c)); i += 1 }
        return render(t).joined(separator: "\n") + "\n"
    }

    private static func csvSplit(_ line: String, _ d: Character) -> [String] {
        let a = Array(line)
        var out: [String] = []
        var cur = ""
        var q = false
        var i = 0
        while i < a.count {
            let ch = a[i]
            if q {
                if ch == "\"" && i + 1 < a.count && a[i + 1] == "\"" { cur.append("\""); i += 2; continue }
                if ch == "\"" { q = false; i += 1; continue }
                cur.append(ch)
            } else if ch == "\"" {
                q = true
            } else if ch == d {
                out.append(cur.trimmed)
                cur = ""
            } else {
                cur.append(ch)
            }
            i += 1
        }
        out.append(cur.trimmed)
        return out
    }

    /// CSV/TSV (delimitatorul se ghicește: tab, ; sau ,) → tabel Markdown.
    static func fromCsv(_ csv: String) -> String? {
        let ls: [String] = csv.components(separatedBy: "\n").map { KU.trimEnd($0, ["\r"]) }.filter { !KU.isBlank($0) }
        if ls.isEmpty { return nil }
        let head = Array(ls[0])
        var d: Character = "\t"
        var best = -1
        for c in ["\t", ";", ","] as [Character] {
            let k = head.filter { $0 == c }.count
            if k > best { best = k; d = c }
        }
        if best == 0 { return nil }
        let parsed: [[String]] = ls.map { csvSplit($0, d) }
        let n = parsed.map { $0.count }.max() ?? 1
        var t = Tbl(first: 0, last: 0, rows: [], align: [Character](repeating: "n", count: n))
        for var r in parsed {
            while r.count < n { r.append("") }
            t.rows.append(r.map { KU.lit($0, "|", "\\|") })
        }
        if t.rows.count == 1 { t.rows.append([String](repeating: "", count: n)) }
        return render(t).joined(separator: "\n") + "\n"
    }

    private static func csvQuote(_ s: String) -> String {
        let v = KU.lit(s, "\\|", "|")
        if v.contains(",") || v.contains("\"") || v.contains("\n") { return "\"" + KU.lit(v, "\"", "\"\"") + "\"" }
        return v
    }

    static func toCsv(_ text: String, _ pos: Int) -> String? {
        guard let t = at(text, lineOf(text, pos)) else { return nil }
        return t.rows.map { r in r.map { csvQuote($0) }.joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    static func transpose(_ text: String, _ pos: Int) -> Ed? {
        guard let t = at(text, lineOf(text, pos)) else { return nil }
        let n = t.align.count
        let m = t.rows.count
        var rows: [[String]] = []
        var c = 0
        while c < n {
            var col: [String] = []
            var r = 0
            while r < m { col.append(cell(t.rows[r], c)); r += 1 }
            rows.append(col)
            c += 1
        }
        let nt = Tbl(first: t.first, last: t.last, rows: rows, align: [Character](repeating: "n", count: m))
        return replaceTable(text, nt, 0)
    }

    // ---- rândul de totaluri (Tables.total din Kotlin) ----

    private static let reNumber = TaskKit.Rx(TaskKit.icu(#"^[-+]?\d+(?:[.,]\d+)?$"#))

    /// Numărul dintr-o celulă („1 250,5 lei" nu e număr; „12%" și „ 3,5 " sunt).
    private static func num(_ cell: String) -> Double? {
        var s = TaskKit.trim(cell)
        if TaskKit.ends(s, "%") { s = TaskKit.sub(s, 0, TaskKit.len(s) - 1) }
        s = KU.lit(KU.lit(TaskKit.trim(s), "\u{00A0}", " "), " ", "")
        return reNumber.entire(s) != nil ? KU.toDouble(KU.lit(s, ",", ".")) : nil
    }

    /// `Fields.show(Math.round(x * 1e6) / 1e6)` din Kotlin: întreg fără „.0”, altfel reprezentarea scurtă a lui Double (cel mult 6 zecimale).
    private static func fmtNum(_ x: Double) -> String {
        let d = Double(KA.mathRound(x * 1_000_000.0)) / 1_000_000.0
        if d == d.rounded(.down) && !d.isInfinite && abs(d) < 1e15 { return String(OT.toLong(d)) }
        let r = Double(KA.mathRound(d * 1_000_000.0)) / 1_000_000.0
        if r == r.rounded(.down) { return String(OT.toLong(r)) }
        return KA.dstr(r)
    }

    /// Adaugă (sau înlocuiește) rândul de totaluri: suma, media, minimul, maximul sau numărul de celule pline din fiecare coloană.
    static func total(_ text: String, _ pos: Int, _ op: String) -> Ed? {
        guard var t = at(text, lineOf(text, pos)) else { return nil }
        if t.rows.count < 2 { return nil }
        let sym: String
        switch op {
        case "avg": sym = "μ"
        case "min": sym = "min"
        case "max": sym = "max"
        case "count": sym = "n"
        default: sym = "Σ"
        }
        if t.rows.count > 2, let f = t.rows[t.rows.count - 1].first, TaskKit.eq(TaskKit.trim(f), sym) { t.rows.removeLast() }
        let body: [[String]] = Array(t.rows.dropFirst())
        var row = [String](repeating: "", count: t.align.count)
        row[0] = sym
        var c = 1
        while c < row.count {
            if op == "count" {
                row[c] = String(body.filter { (r: [String]) -> Bool in !TaskKit.isBlank(cell(r, c)) }.count)
                c += 1
                continue
            }
            let xs: [Double] = body.compactMap { (r: [String]) -> Double? in num(cell(r, c)) }
            if !xs.isEmpty {
                var v = xs[0]
                switch op {
                case "avg": v = xs.reduce(0.0, +) / Double(xs.count)
                case "min": for x in xs where x < v { v = x }
                case "max": for x in xs where x > v { v = x }
                default: v = xs.reduce(0.0, +)
                }
                row[c] = fmtNum(v)
            }
            c += 1
        }
        t.rows.append(row)
        return replaceTable(text, t, t.rows.count - 1)
    }
}
