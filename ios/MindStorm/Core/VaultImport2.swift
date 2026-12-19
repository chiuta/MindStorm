import Foundation

// Portul Swift al Import.kt (2/4): Csv, TodoTxt. Textul se parcurge pe scalari Unicode: „\r\n” nu e un singur caracter ca în Swift.

enum Csv {
    private static let reCellNl = RX(KU.WS + "*\n" + KU.WS + "*")
    private static let reColon = RX(#"[:\n]"#)
    private static let reSplit = RX(#"[,;]"#)

    static func detect(_ text: String) -> Character {
        guard let first = IX.lines(text).first(where: { !KA.blank($0) }) else { return "," }
        var best: Character = ","
        var bestN = -1
        for d: Character in [",", ";", "\t", "|"] {
            let dv = d.unicodeScalars.first!.value
            let n = first.unicodeScalars.filter { $0.value == dv }.count
            if n > bestN { best = d; bestN = n }
        }
        return bestN > 0 ? best : ","
    }

    static func parse(_ text: String, _ delim: Character? = nil) -> [[String]] {
        let d: UInt32 = (delim ?? detect(text)).unicodeScalars.first!.value
        var rows: [[String]] = []
        var row: [String] = []
        var cell = String.UnicodeScalarView()
        var q = false
        var t = Array(text.unicodeScalars)
        if t.first?.value == 0xFEFF { t.removeFirst() }
        func endCell() { row.append(String(cell)); cell = String.UnicodeScalarView() }
        func endRow() {
            endCell()
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }
        var i = 0
        while i < t.count {
            let u = t[i]
            let c = u.value
            if q {
                if c == 34 {
                    if i + 1 < t.count && t[i + 1].value == 34 { cell.append(u); i += 1 } else { q = false }
                } else { cell.append(u) }
            } else if c == 34 && cell.isEmpty { q = true }
            else if c == d { endCell() }
            else if c == 13 { if i + 1 < t.count && t[i + 1].value == 10 { i += 1 }; endRow() }
            else if c == 10 { endRow() }
            else { cell.append(u) }
            i += 1
        }
        if !cell.isEmpty || !row.isEmpty { endRow() }
        return rows
    }

    static func quote(_ s: String, _ delim: Character = ",") -> String {
        let dv = delim.unicodeScalars.first!.value
        if s.unicodeScalars.contains(where: { $0.value == 34 || $0.value == dv || $0.value == 10 || $0.value == 13 }) {
            return "\"" + KU.lit(s, "\"", "\"\"") + "\""
        }
        return s
    }

    static func format(_ rows: [[String]], _ delim: Character = ",") -> String {
        rows.map { r in r.map { quote($0, delim) }.joined(separator: String(delim)) + "\r\n" }.joined()
    }

    /// `notes`: câte o notă pe rând (prima coloană sau [titleCol] = titlul); `table`: un tabel Markdown într-o singură notă.
    static func `import`(_ text: String, _ mode: String, _ titleCol: String, _ bodyCol: String, _ name: String) -> [INote] {
        let rows = parse(text)
        if rows.count < 2 { return [] }
        let head = rows[0].map { KA.trim($0) }
        if mode == "table" {
            func cell(_ s: String) -> String { KA.trim(reCellNl.replace(KU.lit(s, "|", "\\|")) { _ in " " }) }
            var b = "# " + name + "\n\n| " + head.map { cell($0) }.joined(separator: " | ") + " |\n|" + String(repeating: " --- |", count: head.count) + "\n"
            for r in rows.dropFirst() { b += "| " + head.indices.map { cell($0 < r.count ? r[$0] : "") }.joined(separator: " | ") + " |\n" }
            return [INote(name, b)]
        }
        var ti = head.firstIndex { OT.eqi($0, titleCol) } ?? -1
        if ti < 0 { ti = 0 }
        let bodyNames: Set<String> = ["body", "content", "text", "notes", "description"]
        let bi = KA.blank(bodyCol) ? (head.firstIndex { bodyNames.contains(KU.lower($0)) } ?? -1) : (head.firstIndex { OT.eqi($0, bodyCol) } ?? -1)
        var out: [INote] = []
        for (n, r) in rows.dropFirst().enumerated() {
            var title = KA.trim(ti < r.count ? r[ti] : "")
            if title.isEmpty { title = "Row " + String(n + 1) }
            var props: [(String, String)] = []
            for c in head.indices {
                if c == ti || c == bi { continue }
                let v = KA.trim(c < r.count ? r[c] : "")
                if v.isEmpty || head[c].isEmpty { continue }
                let k = KA.trim(reColon.replace(head[c]) { _ in " " })
                if KU.lower(k) == "tags" {
                    props.append((k, Props.list(IX.split(v, reSplit).map { KU.lit(KA.trim($0), " ", "-") }.filter { !$0.isEmpty })))
                } else { props.append((k, Props.scalar(KU.lit(v, "\n", " ")))) }
            }
            var body = "# " + title + "\n"
            if bi >= 0 && bi < r.count && !KA.blank(r[bi]) { body += "\n" + KA.trim(r[bi]) + "\n" }
            out.append(INote(title, body, props))
        }
        return out
    }
}

/// todo.txt → sarcini în sintaxa cu emoji a modului Vault.
enum TodoTxt {
    private static let reDate = RX("^([0-9]{4}-[0-9]{2}-[0-9]{2})" + KU.WS + "+")
    private static let rePri = RX("^\\(([A-Z])\\)" + KU.WS + "+")
    private static let reWs = RX(KU.WS + "+")
    private static let reKV = RX("^([A-Za-z]+):(" + KU.NWS + "+)$")
    private static let reRec = RX(#"^(\+?)([0-9]+)([dwmy])$"#)

    static func convert(_ text: String) -> [String] {
        var out: [String] = []
        for raw in IX.splitLF(text) {
            var l = KA.trim(raw)
            if l.isEmpty { continue }
            var done = false
            var pri = "", doneDate = "", created = ""
            if IX.starts(l, "x ") {
                done = true
                l = KA.trim(IX.sub16(l, 2))
                if let m = reDate.first(l) { doneDate = m[1]; l = IX.sub16(l, m[0].utf16.count) }
            }
            if let m = rePri.first(l) { pri = m[1]; l = IX.sub16(l, m[0].utf16.count) }
            if let m = reDate.first(l) { created = m[1]; l = IX.sub16(l, m[0].utf16.count) }
            var due = "", start = "", rec = ""
            var words: [String] = []
            for w in IX.split(l, reWs) {
                let kv = reKV.first(w)
                if let k = kv, k[1] == "due" { due = k[2] }
                else if let k = kv, k[1] == "t" { start = k[2] }
                else if let k = kv, k[1] == "rec" { rec = k[2] }
                else if IX.starts(w, "+") && w.utf16.count > 1 { words.append("#" + IX.sub16(w, 1)) }
                else if IX.starts(w, "@") && w.utf16.count > 1 { words.append("#" + IX.sub16(w, 1)) }
                else { words.append(w) }
            }
            var b = (done ? "- [x] " : "- [ ] ") + words.joined(separator: " ")
            switch pri {
            case "A": b += " ⏫"
            case "B": b += " 🔼"
            case "C", "": break
            case "D": b += " 🔽"
            default: b += " ⏬"
            }
            if !rec.isEmpty, let m = reRec.first(rec) {
                b += " 🔁 every " + (m[2] == "1" ? "" : m[2] + " ")
                let u = m[3] == "d" ? "day" : (m[3] == "w" ? "week" : (m[3] == "m" ? "month" : "year"))
                b += m[2] == "1" ? u : u + "s"
            }
            if !created.isEmpty { b += " ➕ " + created }
            if !start.isEmpty { b += " 🛫 " + start }
            if !due.isEmpty { b += " 📅 " + due }
            if done && !doneDate.isEmpty { b += " ✅ " + doneDate }
            out.append(b)
        }
        return out
    }
}
