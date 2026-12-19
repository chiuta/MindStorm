import Foundation

// ---- Interogări (limbaj propriu, ca în Query.kt) -------------------------------------------------

struct QueryResult { var kind: String; var columns: [String]; var rows: [[String]]; var paths: [String] }
struct QueryError: Error { var message: String }

enum VQuery {
    static let cond = RX(#"^(.+?)\s*(<=|>=|!=|=|<|>|\bcontains\b)\s*(.+)$"#, [.caseInsensitive])
    static let kw = RX(#"\s(from|where|sort|limit)\s"#, [.caseInsensitive])

    static func run(_ v: Vault, _ q: String) throws -> QueryResult {
        let words = RX(#"\s+"#).replace(q.trimmed) { _ in " " }
        let kind = words.before(" ").lowercased()
        guard ["list", "table", "tasks"].contains(kind) else { throw QueryError(message: "list | table | tasks") }
        let rest = words.after(" ", "")
        func cut(_ k: String) -> String? {
            let hay = rest + " "
            guard let m = RX("(?:^|\\s)" + k + "\\s", [.caseInsensitive]).first(hay) else { return nil }
            let r = hay.range(of: m[0])!
            let value = String(hay[r.upperBound...])
            let shifted = " " + value
            if let nm = kw.first(shifted), let nr = shifted.range(of: nm[0]) {
                let idx = shifted.distance(from: shifted.startIndex, to: nr.lowerBound)
                return String(value.prefix(max(idx, 0))).trimmed
            }
            return value.trimmed
        }
        var cols: [String] = []
        if kind == "table" {
            let shifted = " " + rest + " "
            var head = shifted
            if let nm = kw.first(shifted), let nr = shifted.range(of: nm[0]) { head = String(shifted[..<nr.lowerBound]) }
            cols = head.components(separatedBy: ",").map { $0.trimmed }.filter { !$0.isEmpty }
        }
        let from = cut("from"), whereC = cut("where"), sort = cut("sort")
        let limit = cut("limit").flatMap { Int($0) }

        var paths = v.paths
        if let f = from { paths = fromFilter(v, f) }
        if let w = whereC { paths = paths.filter { evalWhere(v, $0, w) } }
        if let s = sort {
            let f = s.before(" ").trimmed
            let desc = s.lowercased().hasSuffix(" desc")
            paths.sort { a, b in
                let c = cmp(field(v, a, f), field(v, b, f))
                return desc ? c > 0 : c < 0
            }
        }
        if let l = limit { paths = Array(paths.prefix(l)) }

        if kind == "tasks" {
            var rows: [[String]] = [], pp: [String] = []
            for p in paths {
                for t in v.info(p)!.tasks {
                    if let w = whereC, w.lowercased().trimmed == "not done", t.done { continue }
                    rows.append([(t.done ? "[x] " : "[ ] ") + t.text, v.title(p)]); pp.append(p)
                }
            }
            return QueryResult(kind: "tasks", columns: ["task", "file"], rows: rows, paths: pp)
        }
        if kind == "list" { return QueryResult(kind: "list", columns: ["file"], rows: paths.map { [v.title($0)] }, paths: paths) }
        let use = cols.isEmpty ? ["file.name"] : cols
        return QueryResult(kind: "table", columns: use, rows: paths.map { p in use.map { fieldStr(v, p, $0) } }, paths: paths)
    }

    /// Notele alese de o expresie: gol = toate; `#etichetă`, `dosar` sau `"dosar"`, `[[Notă]]`;
    /// urmată, dacă vrei, de `where <condiție>` (aceleași condiții ca în interogări).
    static func scope(_ v: Vault, _ expr: String) -> [String] {
        let re = RX("^(.*?)(?:" + KU.WS + "+where" + KU.WS + "+(.+))?$", [.caseInsensitive])
        guard let m = re.full(" " + expr.trimmed) else { return v.paths }
        let from = m[1].trimmed
        let whereC = m[2].trimmed
        var paths = v.paths
        if !from.isEmpty {
            let quoted = from.hasPrefix("#") || from.hasPrefix("[[") || from.hasPrefix("\"")
            paths = fromFilter(v, quoted ? from : "\"" + OT.trimC(from, "/") + "\"")
        }
        if !whereC.isEmpty { paths = paths.filter { evalWhere(v, $0, whereC) } }
        return paths
    }

    static func fromFilter(_ v: Vault, _ f: String) -> [String] {
        let s = f.trimmed
        if s.hasPrefix("#") { return v.withTag(s) }
        if s.hasPrefix("[[") {
            guard let t = v.resolve(s.removingPrefix("[[").removingSuffix("]]")) else { return [] }
            var seen: [String] = []
            for b in v.backlinks(t) where !seen.contains(b.from) { seen.append(b.from) }
            return seen
        }
        if s.hasPrefix("\"") {
            let d = OT.trimC(OT.trimC(s, "\""), "/")
            return v.paths.filter { $0.hasPrefix(d + "/") }
        }
        return v.paths
    }

    static func evalWhere(_ v: Vault, _ p: String, _ w: String) -> Bool {
        if w.lowercased().trimmed == "not done" { return true }
        let ors = RX(#"\s+or\s+"#, [.caseInsensitive]).replace(w) { _ in "\u{1}" }.components(separatedBy: "\u{1}")
        return ors.contains { o in
            RX(#"\s+and\s+"#, [.caseInsensitive]).replace(o) { _ in "\u{1}" }.components(separatedBy: "\u{1}").allSatisfy { evalCond(v, p, $0.trimmed) }
        }
    }

    static func evalCond(_ v: Vault, _ p: String, _ c: String) -> Bool {
        if c.lowercased().hasPrefix("not ") { return !evalCond(v, p, String(c.dropFirst(4))) }
        guard let m = cond.full(c) else { return field(v, p, c) != nil }
        let left = field(v, p, m[1].trimmed)
        let right = m[3].trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        let op = m[2].lowercased()
        if op == "contains" {
            guard let l = left else { return false }
            if case .l(let a) = l { return a.contains { $0.str.lowercased() == right.lowercased() } }
            return l.str.range(of: right, options: .caseInsensitive) != nil
        }
        guard let l = left else { return op == "!=" && !right.isEmpty }
        let d = cmp(l, .s(right))
        switch op {
        case "=": return d == 0
        case "!=": return d != 0
        case "<": return d < 0
        case ">": return d > 0
        case "<=": return d <= 0
        default: return d >= 0
        }
    }

    static func cmp(_ a: PV?, _ b: PV?) -> Int {
        if a == nil && b == nil { return 0 }
        guard let a = a else { return 1 }
        guard let b = b else { return -1 }
        if let x = Double(a.str), let y = Double(b.str) { return x < y ? -1 : (x > y ? 1 : 0) }
        let x = a.str.lowercased(), y = b.str.lowercased()
        return x < y ? -1 : (x > y ? 1 : 0)
    }

    static func field(_ v: Vault, _ p: String, _ f: String) -> PV? {
        switch f {
        case "file.name": return .s(Md.baseName(p))
        case "file.path": return .s(p)
        case "file.folder": return .s(p.beforeLast("/", ""))
        case "file.tags": return v.info(p).map { .l($0.tagOrder.map { PV.s($0) }) }
        case "file.links": return .l(v.outgoing(p).map { PV.s($0.target) })
        case "file.words": return .n(Double(v.words(p)))
        case "done": return nil
        default: return Fields.get(v, p, f).pv
        }
    }

    static func fieldStr(_ v: Vault, _ p: String, _ f: String) -> String { field(v, p, f)?.str ?? "" }
}

// ---- VCanvas (JSON VCanvas 1.0) ---------------------------------------------------------------

struct CNode: Equatable {
    var id: String, type: String
    var x = 0, y = 0, w = 250, h = 60
    var text = "", file = "", url = "", label = "", color = ""
}
struct CEdge: Equatable { var id: String, from: String, to: String, label = "", color = "" }
struct VCanvas: Equatable { var nodes: [CNode]; var edges: [CEdge] }

enum CanvasIo {
    static func parse(_ json: String) -> VCanvas? {
        guard let d = json.data(using: .utf8), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        let nodes: [CNode] = ((o["nodes"] as? [[String: Any]]) ?? []).compactMap { n in
            guard let id = n["id"] as? String, let type = n["type"] as? String else { return nil }
            return CNode(id: id, type: type, x: n["x"] as? Int ?? 0, y: n["y"] as? Int ?? 0, w: n["width"] as? Int ?? 250, h: n["height"] as? Int ?? 60,
                         text: n["text"] as? String ?? "", file: n["file"] as? String ?? "", url: n["url"] as? String ?? "",
                         label: n["label"] as? String ?? "", color: n["color"] as? String ?? "")
        }
        let edges: [CEdge] = ((o["edges"] as? [[String: Any]]) ?? []).compactMap { e in
            guard let id = e["id"] as? String, let f = e["fromNode"] as? String, let t = e["toNode"] as? String else { return nil }
            return CEdge(id: id, from: f, to: t, label: e["label"] as? String ?? "", color: e["color"] as? String ?? "")
        }
        return VCanvas(nodes: nodes, edges: edges)
    }

    static func write(_ c: VCanvas) -> String {
        let nodes: [[String: Any]] = c.nodes.map { n in
            var d: [String: Any] = ["id": n.id, "type": n.type, "x": n.x, "y": n.y, "width": n.w, "height": n.h]
            if !n.text.isEmpty { d["text"] = n.text }
            if !n.file.isEmpty { d["file"] = n.file }
            if !n.url.isEmpty { d["url"] = n.url }
            if !n.label.isEmpty { d["label"] = n.label }
            if !n.color.isEmpty { d["color"] = n.color }
            return d
        }
        let edges: [[String: Any]] = c.edges.map { e in
            var d: [String: Any] = ["id": e.id, "fromNode": e.from, "toNode": e.to]
            if !e.label.isEmpty { d["label"] = e.label }
            if !e.color.isEmpty { d["color"] = e.color }
            return d
        }
        let o: [String: Any] = ["nodes": nodes, "edges": edges]
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys]) else { return "{}" }
        return String(data: d, encoding: .utf8) ?? "{}"
    }

    static func fromGraph(_ g: VGraph, center: String) -> VCanvas {
        var ids: [String: String] = [:]
        for (i, p) in g.nodes.enumerated() { ids[p] = "n\(i)" }
        var nodes = [CNode(id: ids[center] ?? "n0", type: "file", x: 0, y: 0, w: 320, h: 80, file: center)]
        for (i, p) in g.nodes.filter({ $0 != center }).enumerated() { nodes.append(CNode(id: ids[p] ?? "x", type: "file", x: 420, y: i * 120, w: 320, h: 80, file: p)) }
        let edges = g.edges.enumerated().compactMap { (i, e) -> CEdge? in
            guard let a = ids[e.from], let b = ids[e.to] else { return nil }
            return CEdge(id: "e\(i)", from: a, to: b)
        }
        return VCanvas(nodes: nodes, edges: edges)
    }
}

// ---- Kanban ---------------------------------------------------------------------------------------

struct Column: Equatable { var name: String; var cards: [String] }

enum Kanban {
    static func parse(_ text: String) -> [Column] {
        var cols: [Column] = []
        var name: String? = nil
        var cards: [String] = []
        for l in Md.body(text).lines {
            if let h = RX(#"^##\s+(.*)$"#).full(l.trimmed) {
                if let n = name { cols.append(Column(name: n, cards: cards)) }
                name = h[1].trimmed; cards = []; continue
            }
            if let c = RX(#"^[-*+]\s+(?:\[.\]\s+)?(.*)$"#).full(l.trimmed), name != nil { cards.append(c[1].trimmed) }
        }
        if let n = name { cols.append(Column(name: n, cards: cards)) }
        return cols
    }

    static func write(_ cols: [Column], title: String = "Board") -> String {
        "---\nkanban-plugin: board\n---\n\n# \(title)\n\n" + cols.map { c in "## \(c.name)\n\n" + c.cards.map { "- [ ] \($0)\n" }.joined() }.joined(separator: "\n")
    }

    static func isBoard(_ text: String) -> Bool { Md.frontmatter(text).0["kanban-plugin"] != nil }

    static let template = "---\nkanban-plugin: board\n---\n\n## To do\n\n## Doing\n\n## Done\n"

    /// Pune coloanele înapoi în text: păstrează proprietățile și tot ce e înainte de prima secțiune `## `.
    static func rewrite(_ text: String, _ cols: [Column]) -> String {
        let lines = text.lines
        let start = Md.frontmatter(text).1
        let idx = (start..<max(lines.count, start)).first { lines[$0].trimmed.hasPrefix("## ") } ?? lines.count
        let head = lines[0..<idx].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return head + "\n\n" + cols.map { c in "## \(c.name)\n\n" + c.cards.map { "- [ ] \($0)\n" }.joined() }.joined(separator: "\n")
    }

    static func move(_ cols: [Column], from: Int, card: Int, to: Int, at: Int = Int.max) -> [Column] {
        guard cols.indices.contains(from), cols.indices.contains(to), cols[from].cards.indices.contains(card) else { return cols }
        let item = cols[from].cards[card]
        return cols.enumerated().map { (i, c) in
            var l = c.cards
            if i == from { l.remove(at: card) }
            if i == to { l.insert(item, at: min(max(at, 0), l.count)) }
            return Column(name: c.name, cards: l)
        }
    }
}

// ---- Outliner -------------------------------------------------------------------------------------

struct VBlock: Equatable {
    var text: String
    var depth: Int
    var id: String? = nil
    var marker: String? { ["TODO", "DOING", "DONE", "LATER", "NOW", "WAIT", "CANCELED"].first { text.hasPrefix($0 + " ") } }
}

enum Outline {
    static func parse(_ text: String) -> [VBlock] {
        Md.body(text).lines.compactMap { l in
            guard let m = RX(#"^(\s*)[-*+]\s+(.*)$"#).full(l.replacingOccurrences(of: "\t", with: "  ")) else { return nil }
            let raw = m[2]
            let id = RX(#"\sid:: ([A-Za-z0-9\-]+)\s*$"#).first(raw)?[1] ?? RX(#"\s\^([A-Za-z0-9\-]+)\s*$"#).first(raw)?[1]
            let clean = RX(#"\s(id:: |\^)[A-Za-z0-9\-]+\s*$"#).replace(raw) { _ in "" }
            return VBlock(text: clean, depth: m[1].count / 2, id: id)
        }
    }

    static func write(_ b: [VBlock]) -> String {
        b.map { String(repeating: "  ", count: $0.depth) + "- " + $0.text + ($0.id.map { " ^" + $0 } ?? "") }.joined(separator: "\n") + "\n"
    }

    private static func end(_ b: [VBlock], _ k: Int) -> Int { var e = k + 1; while e < b.count && b[e].depth > b[k].depth { e += 1 }; return e }

    private static func shift(_ b: [VBlock], _ i: Int, _ d: Int) -> [VBlock] {
        let e = end(b, i)
        return b.enumerated().map { (j, x) in var y = x; if j >= i && j < e { y.depth += d }; return y }
    }

    static func indent(_ b: [VBlock], _ i: Int) -> [VBlock] {
        if i <= 0 || i >= b.count || b[i].depth > b[i - 1].depth { return b }
        return shift(b, i, 1)
    }

    static func outdent(_ b: [VBlock], _ i: Int) -> [VBlock] { !b.indices.contains(i) || b[i].depth == 0 ? b : shift(b, i, -1) }

    static func move(_ b: [VBlock], _ i: Int, _ dir: Int) -> [VBlock] {
        guard b.indices.contains(i) else { return b }
        let e = end(b, i)
        let me = Array(b[i..<e])
        if dir < 0 {
            var p = i - 1
            while p >= 0 && b[p].depth > b[i].depth { p -= 1 }
            if p < 0 || b[p].depth < b[i].depth { return b }
            return Array(b[0..<p]) + me + Array(b[p..<i]) + Array(b[e...])
        }
        if e >= b.count || b[e].depth < b[i].depth { return b }
        let ne = end(b, e)
        return Array(b[0..<i]) + Array(b[e..<ne]) + me + Array(b[ne...])
    }

    static func cycle(_ m: String?) -> String? {
        switch m { case nil: return "TODO"; case "TODO"?: return "DOING"; case "DOING"?: return "DONE"; default: return nil }
    }
}

/// Operații pe liniile unui text cu liste (pentru butoanele editorului): fiecare întoarce (text nou, linia nouă).
enum LineOps {
    private static func depth(_ l: String) -> Int {
        var d = 0
        for c in l { if c == " " { d += 1 } else if c == "\t" { d += 2 } else { break } }
        return d
    }

    private static func end(_ l: [String], _ i: Int) -> Int {
        var e = i + 1
        while e < l.count && !l[e].trimmed.isEmpty && depth(l[e]) > depth(l[i]) { e += 1 }
        return e
    }

    static func indent(_ text: String, _ line: Int) -> (String, Int) {
        let l = text.lines
        if line <= 0 || line >= l.count || l[line].trimmed.isEmpty || l[line - 1].trimmed.isEmpty { return (text, line) }
        let e = end(l, line)
        return (l.enumerated().map { (j, x) in j >= line && j < e ? "  " + x : x }.joined(separator: "\n"), line)
    }

    static func outdent(_ text: String, _ line: Int) -> (String, Int) {
        let l = text.lines
        if !l.indices.contains(line) || depth(l[line]) == 0 { return (text, line) }
        let e = end(l, line)
        return (l.enumerated().map { (j, x) -> String in
            guard j >= line && j < e else { return x }
            if x.hasPrefix("  ") { return String(x.dropFirst(2)) }
            if x.hasPrefix("\t") { return String(x.dropFirst()) }
            return x
        }.joined(separator: "\n"), line)
    }

    static func move(_ text: String, _ line: Int, _ dir: Int) -> (String, Int) {
        let l = text.lines
        if !l.indices.contains(line) || l[line].trimmed.isEmpty { return (text, line) }
        let e = end(l, line)
        let me = Array(l[line..<e])
        if dir < 0 {
            var p = line - 1
            while p >= 0 && !l[p].trimmed.isEmpty && depth(l[p]) > depth(l[line]) { p -= 1 }
            if p < 0 || l[p].trimmed.isEmpty || depth(l[p]) < depth(l[line]) { return (text, line) }
            return ((Array(l[0..<p]) + me + Array(l[p..<line]) + Array(l[e...])).joined(separator: "\n"), p)
        }
        if e >= l.count || l[e].trimmed.isEmpty || depth(l[e]) < depth(l[line]) { return (text, line) }
        let ne = end(l, e)
        return ((Array(l[0..<line]) + Array(l[e..<ne]) + me + Array(l[ne...])).joined(separator: "\n"), line + (ne - e))
    }

    /// Nimic -> TODO -> DOING -> DONE -> nimic, pe o linie de listă.
    static func cycleTodo(_ text: String, _ line: Int) -> (String, Int) {
        var l = text.lines
        if !l.indices.contains(line) { return (text, line) }
        if let m = RX(#"^(\s*(?:[-*+]\s+)?)(TODO|DOING|DONE) (.*)$"#).full(l[line]) {
            let next = Outline.cycle(m[2])
            l[line] = m[1] + (next.map { $0 + " " } ?? "") + m[3]
        } else if let b = RX(#"^(\s*[-*+]\s+)(.*)$"#).full(l[line]) {
            l[line] = b[1] + "TODO " + b[2]
        } else {
            l[line] = "- TODO " + l[line].trimmingCharacters(in: .whitespaces)
        }
        return (l.joined(separator: "\n"), line)
    }

    /// Numărul liniei (de la 0) în care se află poziția [cursor] (în caractere).
    static func lineAt(_ text: String, _ cursor: Int) -> Int {
        text.prefix(max(0, min(cursor, text.count))).filter { $0 == "\n" }.count
    }

    static func offsetOf(_ text: String, _ line: Int) -> Int {
        var off = 0
        let l = text.lines
        for j in 0..<max(0, min(line, l.count)) { off += l[j].count + 1 }
        return min(off, text.count)
    }
}

// ---- Flashcards + SM-2 ----------------------------------------------------------------------------

struct VCard: Equatable { var path: String; var front: String; var back: String }
struct Sched: Equatable { var interval: Int; var ease: Double; var reps: Int }

enum Cards {
    static func extract(_ path: String, _ text: String) -> [VCard] {
        var out: [VCard] = []
        let cloze = RX(#"\{\{c\d+::([^}]+)\}\}"#)
        for l in Md.mask(Md.body(text)).lines {
            let line = l.trimmed.removingPrefix("- ").trimmed
            if line.contains("::") && !line.hasPrefix("id::") && !cloze.test(line) && !line.contains("[[") {
                let q = line.before("::"), a = line.after("::")
                if !q.trimmed.isEmpty && !a.trimmed.isEmpty { out.append(VCard(path: path, front: q.trimmed, back: a.trimmed)) }
            }
            for m in cloze.all(line) {
                let front = line.replacingOccurrences(of: m[0], with: "[…]")
                out.append(VCard(path: path, front: cloze.replace(front) { $0[1] }, back: m[1]))
            }
        }
        return out
    }

    static func review(_ s: Sched, _ q: Int) -> Sched {
        if q < 3 { return Sched(interval: 1, ease: s.ease, reps: 0) }
        let d = Double(5 - q)
        let ease = max(s.ease + 0.1 - d * (0.08 + d * 0.02), 1.3)
        let interval = s.reps == 0 ? 1 : (s.reps == 1 ? 6 : Int((Double(s.interval) * ease).rounded()))
        return Sched(interval: interval, ease: ease, reps: s.reps + 1)
    }
}

// ---- Sesiune -> notă de ședință ---------------------------------------------------------------------

enum MeetingNote {
    static func path(_ s: Session, folder: String = "Meetings") -> String {
        let t = s.title.isEmpty ? "Meeting" : s.title
        let safe = RX(#"[\\/:*?"<>|#^\[\]]"#).replace(t) { _ in " " }.trimmed
        return folder.removingSuffix("/") + "/" + Util.isoDate(s.createdAt) + " " + safe + ".md"
    }

    static func render(_ s: Session) -> String {
        var sb = "---\ntype: meeting\ndate: \(Util.isoDate(s.createdAt))\n"
        if !s.place.isEmpty { sb += "place: \(s.place)\n" }
        if !s.participants.isEmpty { sb += "participants: [" + s.participants.map { "\"[[\($0.name)]]\"" }.joined(separator: ", ") + "]\n" }
        sb += "lang: \(s.lang)\ntags: [meeting]\n---\n\n# \(s.title.isEmpty ? "Meeting" : s.title)\n\n"
        let dec = s.notes.filter { $0.kind == .decision }
        let act = s.notes.filter { $0.kind == .action }
        if !dec.isEmpty { sb += "## Decisions\n\n"; for n in dec { sb += "- \(n.text)\n" }; sb += "\n" }
        if !act.isEmpty {
            sb += "## Actions\n\n"
            for n in act { sb += "- [ ] \(n.text)"; if let nm = s.speakerName(n.speakerId) { sb += " [[\(nm)]]" }; sb += "\n" }
            sb += "\n"
        }
        let imp = s.notes.filter { $0.importance != .none && $0.kind == .note }.sorted { $0.importance.rank < $1.importance.rank }
        if !imp.isEmpty { sb += "## Key ideas\n\n"; for n in imp { sb += "- \(n.text) #\(n.importance.rawValue)\n" }; sb += "\n" }
        sb += "## Notes\n\n"
        for n in s.notes.sorted(by: { $0.atMs < $1.atMs }) {
            sb += "- \(Util.clock(n.atMs)) "
            if let nm = s.speakerName(n.speakerId) { sb += "**\(nm):** " }
            sb += n.text + "\n"
        }
        return sb
    }
}

// ---- HTML -------------------------------------------------------------------------------------------

enum VHtml {
    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func inline(_ s: String, _ v: Vault?, _ from: String?) -> String {
        var t = esc(s)
        t = RX("`([^`]+)`").replace(t) { "<code>\($0[1])</code>" }
        t = RX(#"\*\*([^*]+)\*\*"#).replace(t) { "<strong>\($0[1])</strong>" }
        t = RX(#"(?<![*\w])\*([^*\n]+)\*(?![*\w])"#).replace(t) { "<em>\($0[1])</em>" }
        t = RX("~~([^~]+)~~").replace(t) { "<del>\($0[1])</del>" }
        t = RX("==([^=]+)==").replace(t) { "<mark>\($0[1])</mark>" }
        t = RX("%%.*?%%").replace(t) { _ in "" }
        t = RX(#"\[\[([^\]|#^]*)(?:[#^][^\]|]*)?(?:\|([^\]]*))?\]\]"#).replace(t) { g in
            let target = g[1].trimmed
            let label = g[2].isEmpty ? target : g[2]
            let ok = v == nil || v!.resolve(target, from: from) != nil
            if target.isEmpty { return label }
            return "<a class=\"\(ok ? "wl" : "wl missing")\" href=\"\(esc(target.replacingOccurrences(of: " ", with: "-"))).html\">\(label)</a>"
        }
        t = RX(#"\[([^\]]+)\]\((https?://[^)\s]+)\)"#).replace(t) { "<a href=\"\($0[2])\">\($0[1])</a>" }
        t = Md.tag.replace(t) { "<span class=\"tag\">#\($0[1])</span>" }
        return t
    }

    static func render(_ text: String, _ v: Vault? = nil, _ path: String? = nil) -> String {
        var out = ""
        var inList = false, inCode = false, callout = false
        func closeList() { if inList { out += "</ul>\n"; inList = false } }
        func closeCallout() { if callout { out += "</div>\n"; callout = false } }
        for l in Md.body(text).lines {
            if l.trimmingCharacters(in: .whitespaces).hasPrefix("```") { closeList(); out += inCode ? "</pre>\n" : "<pre>"; inCode.toggle(); continue }
            if inCode { out += esc(l) + "\n"; continue }
            if let cm = RX(#"^>\s*\[!(\w+)\][+-]?\s*(.*)$"#).full(l) {
                closeList(); closeCallout(); callout = true
                out += "<div class=\"callout \(esc(cm[1].lowercased()))\"><strong>\(inline(cm[2].isEmpty ? cm[1] : cm[2], v, path))</strong>\n"; continue
            }
            if callout && l.hasPrefix(">") { out += "<p>" + inline(String(l.dropFirst()).trimmed, v, path) + "</p>\n"; continue }
            closeCallout()
            if let h = RX(#"^(#{1,6})\s+(.*)$"#).full(l) {
                closeList(); out += "<h\(h[1].count)>" + inline(h[2], v, path) + "</h\(h[1].count)>\n"
            } else if let t = RX(#"^\s*[-*+]\s+\[(.)\]\s+(.*)$"#).full(l) {
                if !inList { out += "<ul>\n"; inList = true }
                out += "<li class=\"task\"><input type=\"checkbox\" disabled" + (t[1] != " " ? " checked" : "") + "> " + inline(t[2], v, path) + "</li>\n"
            } else if let li = RX(#"^\s*[-*+]\s+(.*)$"#).full(l) {
                if !inList { out += "<ul>\n"; inList = true }
                out += "<li>" + inline(li[1], v, path) + "</li>\n"
            } else if l.trimmed.isEmpty { closeList() }
            else if l.trimmed == "---" { closeList(); out += "<hr>\n" }
            else { closeList(); out += "<p>" + inline(l, v, path) + "</p>\n" }
        }
        closeList(); closeCallout()
        if inCode { out += "</pre>\n" }
        return out
    }

    static func site(_ v: Vault) -> [String: String] {
        var pages: [String: String] = [:]
        let css = "<style>body{font:16px/1.6 system-ui;max-width:42rem;margin:2rem auto;padding:0 1rem}.wl{color:#5e35b1}.missing{color:#b00020}.tag{color:#00796b}.callout{border-left:4px solid #5e35b1;padding:.2rem 1rem;background:#f3effa}pre{background:#f5f5f5;padding:.8rem;overflow:auto}</style>"
        func fn(_ p: String) -> String { esc(Md.baseName(p).replacingOccurrences(of: " ", with: "-")) + ".html" }
        for p in v.paths {
            var seen: [String] = []
            for b in v.backlinks(p) where !seen.contains(b.from) { seen.append(b.from) }
            let back = seen.isEmpty ? "" : "<hr><h4>Backlinks</h4><ul>" + seen.map { "<li><a href=\"\(fn($0))\">\(esc(Md.baseName($0)))</a></li>" }.joined() + "</ul>"
            pages[fn(p)] = "<!doctype html><meta charset=utf-8><title>\(esc(Md.baseName(p)))</title>\(css)" + render(v.text(p) ?? "", v, p) + back
        }
        pages["index.html"] = "<!doctype html><meta charset=utf-8><title>Vault</title>\(css)<h1>Vault</h1><ul>" + v.paths.map { "<li><a href=\"\(fn($0))\">\(esc(Md.baseName($0)))</a></li>" }.joined() + "</ul>"
        return pages
    }
}

// ---- Stocare pe disc --------------------------------------------------------------------------------

enum VaultStore {
    static func load(_ dir: URL) -> Vault {
        let v = Vault()
        let root = dir.standardizedFileURL.resolvingSymlinksInPath()
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: []) else { return v }
        for case let u as URL in en where u.pathExtension.lowercased() == "md" {
            let full = u.resolvingSymlinksInPath().path
            guard full.hasPrefix(root.path + "/"), let t = try? String(contentsOf: u, encoding: .utf8) else { continue }
            let rel = String(full.dropFirst(root.path.count + 1))
            // fișierele care încep cu „.” se ignoră (`.obsidian/…`), cu excepția istoricului `.history…`
            if rel.hasPrefix(".") && !rel.hasPrefix(".history") { continue }
            v.put(rel, t)
        }
        return v
    }

    /// Refuză căile care ies din vault.
    static func safe(_ dir: URL, _ path: String) -> URL? {
        if path.hasPrefix("/") || path.components(separatedBy: "/").contains("..") { return nil }
        let f = dir.appendingPathComponent(path).standardizedFileURL
        return f.path.hasPrefix(dir.standardizedFileURL.path + "/") ? f : nil
    }

    @discardableResult
    static func save(_ dir: URL, _ path: String, _ text: String) -> Bool {
        guard let f = safe(dir, path) else { return false }
        try? FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? text.write(to: f, atomically: true, encoding: .utf8)) != nil
    }

    static func delete(_ dir: URL, _ path: String) { if let f = safe(dir, path) { try? FileManager.default.removeItem(at: f) } }
}
