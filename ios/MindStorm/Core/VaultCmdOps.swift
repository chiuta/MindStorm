import Foundation

// Portul Swift al CmdOps.kt (1/3): comenzile care lucrează pe tot vault-ul — etichete, separarea și îmbinarea notelor, dosare,
// proprietăți în masă, redenumiri, legături automate. Aici: ajutoarele comune, etichetele, panoul de etichete și separarea notei.
// Ordinea comenzilor e cea din Kotlin; `add` le adună din funcțiile de pe cele trei fișiere.

enum CmdOps {
    static let noParams: (Ctx) -> [Param] = { _ in [] }
    static let leaveChoices: [String] = ["link", "embed", "none"]
    static let yesNo: [String] = ["no", "yes"]

    static func ncmd(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    static func gcmd(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: run))
    }

    /// Scrie notele schimbate; dacă nu s-a schimbat nimic, spune asta.
    static func done(_ w: OMap, _ msg: String) -> Out {
        if w.isEmpty { return .msg("@m_nothing_changed") }
        return .put(write: w.pairs, msg: msg)
    }

    static func arg(_ a: [String: String], _ k: String) -> String { (a[k] ?? "").trimmed }

    /// Valoarea `leave` (sau `def` dacă lipsește).
    static func leaveArg(_ a: [String: String], _ def: String) -> String {
        let v = arg(a, "leave")
        return v.isEmpty ? def : v
    }

    /// Textul nou al notei deschise, cu cursorul mutat cu cât s-a schimbat lungimea (proprietățile sunt înaintea cursorului).
    static func edited(_ c: Ctx, _ nt: String) -> Out {
        if nt == c.text { return .msg("@m_nothing_changed") }
        let d = nt.count - c.text.count
        let n = nt.count
        return .edit(nt, min(max(c.s + d, 0), n), min(max(c.e + d, 0), n))
    }

    static func title(_ c: Ctx) -> String { Md.baseName(c.path ?? "") }

    private static let leadRe = RX("^(#{1,6}" + KU.WS + "+|[-*+]" + KU.WS + "+(\\[.\\]" + KU.WS + "+)?|>" + KU.WS + "*|[0-9]+[.)]" + KU.WS + "+)")
    private static let wikiRe = RX(#"\[\[([^\]|]*)(\|([^\]]*))?\]\]"#)
    private static let marksRe = RX("[*_`~=]+")

    /// Primul rând al unui text, fără semne de formatare, ca titlu de notă.
    static func titleOf(_ s: String) -> String {
        let line = s.lines.first(where: { !KU.isBlank($0) }) ?? ""
        let a = leadRe.replace(line.trimmed) { _ in "" }
        let b = wikiRe.replace(a) { g in g[3].isEmpty ? g[1] : g[3] }
        let c = marksRe.replace(b) { _ in "" }
        return Names.file(String(c.prefix(60)))
    }

    static func titleCase(_ n: String) -> String {
        var parts: [String] = []
        for w in n.components(separatedBy: " ") {
            let lw = KU.lower(w)
            guard let f = lw.unicodeScalars.first, f.value < 0x10000 else { parts.append(lw); continue }
            var rest = String.UnicodeScalarView()
            rest.append(contentsOf: lw.unicodeScalars.dropFirst())
            parts.append(String(f).uppercased() + String(rest))
        }
        return parts.joined(separator: " ")
    }

    /// Blocul gestionat de aplicație dintr-o notă (între marcajele `%% nume:start %%` și `%% nume:end %%`).
    static func managed(_ existing: String?, _ head: String, _ name: String, _ body: String) -> String {
        let a = "%% " + name + ":start %%"
        let b = "%% " + name + ":end %%"
        let block = a + "\n" + body + "\n" + b
        guard let ex = existing else { return "# " + head + "\n\n" + block + "\n" }
        let ch = Array(ex)
        let i = KU.indexOf(ch, Array(a))
        let j = KU.indexOf(ch, Array(b))
        if i >= 0 && j > i { return KU.sub(ch, 0, i) + block + KU.sub(ch, j + b.count, ch.count) }
        return KU.trimEndWS(ex) + "\n\n" + block + "\n"
    }

    static func linkLine(_ v: Vault, _ p: String) -> String { "- [[" + AutoLink.target(v, p) + "]]" }

    static func folderBody(_ v: Vault, _ folder: String, _ me: String) -> String {
        let all = v.paths
        let kids = OT.sortedBy(all.filter { Names.folder($0) == folder && $0 != me }) { KU.lower(Md.baseName($0)) }
        let prefix = folder.isEmpty ? "" : folder + "/"
        var subs: [String] = []
        for p in all where p.hasPrefix(prefix) && Names.folder(p) != folder {
            let s = p.removingPrefix(prefix).before("/")
            if !subs.contains(s) { subs.append(s) }
        }
        subs = OT.sortedBy(subs) { KU.lower($0) }
        var out: [String] = kids.map { linkLine(v, $0) }
        for s in subs {
            let fn = prefix + s + "/" + s + ".md"
            let tg = AutoLink.target(v, fn)
            if v.text(fn) == nil { out.append("- 📁 " + s) }
            else if tg == s { out.append("- 📁 [[" + s + "]]") }
            else { out.append("- 📁 [[" + tg + "|" + s + "]]") }
        }
        return out.joined(separator: "\n")
    }

    static func propOne(_ x: PV) -> String {
        switch x {
        case .n(let d): return d == d.rounded(.down) && !d.isInfinite ? String(OT.toLong(d)) : String(d)
        case .b(let b): return b ? "true" : "false"
        case .s(let s): return s
        case .l(let a): return "[" + a.map { propOne($0) }.joined(separator: ", ") + "]"
        }
    }

    static func propStrings(_ x: PV?) -> [String] {
        guard let v = x else { return [] }
        if case .l(let a) = v { return a.map { propOne($0) } }
        return [propOne(v)]
    }

    static func yamlValue(_ v: String) -> String { v.trimmed.hasPrefix("[") ? v.trimmed : Props.scalar(v) }

    /// Redenumiri pentru `scope` după `f` (nume vechi, cale → nume nou); sare peste ce ar lovi o cale existentă. Întoarce (perechi, sărite).
    static func renames(_ c: Ctx, _ scope: [String], _ f: (String, String) -> String?) -> ([(String, String)], Int) {
        var count: [String: Int] = [:]
        for p in c.vault.paths { count[KU.lower(p), default: 0] += 1 }
        var out: [(String, String)] = []
        var skipped = 0
        for p in scope {
            let old = Md.baseName(p)
            guard let raw = f(old, p) else { continue }
            let nn = Names.file(raw)
            if nn == old { continue }
            let np = Names.path(Names.folder(p), nn)
            let lp = KU.lower(p)
            let ln = KU.lower(np)
            let me = ln == lp ? 1 : 0
            if (count[ln] ?? 0) - me > 0 { skipped += 1; continue }
            count[lp] = (count[lp] ?? 1) - 1
            count[ln] = (count[ln] ?? 0) + 1
            out.append((p, np))
        }
        return (out, skipped)
    }

    static func renamed(_ r: ([(String, String)], Int)) -> Out {
        if r.0.isEmpty && r.1 == 0 { return .msg("@m_nothing_changed") }
        return .put(rename: r.0, msg: "@m_renamed|" + String(r.0.count) + "|" + String(r.1))
    }

    static func add(_ l: inout [Cmd]) {
        addTags(&l)
        addPane(&l)
        addSplit(&l)
        addExtract(&l)
        addMerge(&l)
        addNoteOps(&l)
        addFolders(&l)
        addProps(&l)
        addPropsView(&l)
        addRenames(&l)
        addHeadings(&l)
        addAutoLink(&l)
    }

    // ---- etichete ----
    private static func addTags(_ l: inout [Cmd]) {
        gcmd(&l, "tag_rename", "tag_ops", { _ in [Param(key: "from"), Param(key: "to")] }) { (c: Ctx, a: [String: String]) -> Out in
            let f = TagOps.norm(arg(a, "from"))
            if f.isEmpty { return .fail("@m_no_tag") }
            let w = TagOps.renameAll(c.vault, c.vault.paths, f, arg(a, "to"))
            return done(w, "@m_tags_changed|" + String(w.count))
        }
        gcmd(&l, "tag_remove", "tag_ops", { _ in [Param(key: "tag")] }) { (c: Ctx, a: [String: String]) -> Out in
            let f = TagOps.norm(arg(a, "tag"))
            if f.isEmpty { return .fail("@m_no_tag") }
            let w = TagOps.renameAll(c.vault, c.vault.paths, f, "")
            return done(w, "@m_tags_changed|" + String(w.count))
        }
        gcmd(&l, "tag_merge", "tag_ops", { _ in [Param(key: "tags"), Param(key: "into")] }) { (c: Ctx, a: [String: String]) -> Out in
            let from = arg(a, "tags").components(separatedBy: CharacterSet(charactersIn: ", ")).map { TagOps.norm($0) }.filter { !$0.isEmpty }
            let into = TagOps.norm(arg(a, "into"))
            if from.isEmpty || into.isEmpty { return .fail("@m_no_tag") }
            var w = OMap()
            for p in c.vault.paths {
                guard let t0 = c.vault.text(p) else { continue }
                var t = t0
                for f in from { t = TagOps.rename(t, f, into) }
                if t != t0 { w[p] = t }
            }
            return done(w, "@m_tags_changed|" + String(w.count))
        }
        gcmd(&l, "tag_add", "tag_ops", { _ in [Param(key: "tag"), Param(key: "scope")] }) { (c: Ctx, a: [String: String]) -> Out in
            let t = TagOps.norm(arg(a, "tag"))
            if t.isEmpty { return .fail("@m_no_tag") }
            var w = OMap()
            for p in VQuery.scope(c.vault, arg(a, "scope")) {
                guard let x = c.vault.text(p) else { continue }
                let y = TagOps.add(x, t)
                if x != y { w[p] = y }
            }
            return done(w, "@m_tags_changed|" + String(w.count))
        }
        ncmd(&l, "tag_add_note", "tag_ops", { _ in [Param(key: "tag")] }) { (c: Ctx, a: [String: String]) -> Out in
            let t = TagOps.norm(arg(a, "tag"))
            if t.isEmpty { return .fail("@m_no_tag") }
            return edited(c, TagOps.add(c.text, t))
        }
    }

    // ---- panou de etichete ----
    private static func addPane(_ l: inout [Cmd]) {
        gcmd(&l, "tags_report", "tag_pane", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let counts = c.vault.tagCounts()
            let keys = OT.sortedBy(Array(counts.keys)) { $0 }
            var items: [RItem] = []
            for k in keys {
                let depth = k.filter { $0 == "/" }.count
                items.append(RItem(text: KU.rep("\u{2003}", depth) + "#" + k.afterLast("/"), sub: String(counts[k] ?? 0), act: Act(cmd: "tag_notes", args: ["tag": k])))
            }
            return .show(VReport(title: "@c_tags_report", blocks: [.h("@t_tags_n|" + String(counts.count)), .l(items)]))
        }
        gcmd(&l, "tag_notes", "tag_pane", { _ in [Param(key: "tag")] }) { (c: Ctx, a: [String: String]) -> Out in
            let t = TagOps.norm(arg(a, "tag"))
            let ps = c.vault.withTag(t)
            let list: RB = ps.isEmpty ? .h("@t_nothing_here") : .l(ps.map { RItem(text: Md.baseName($0), path: $0, sub: Names.folder($0)) })
            return .show(VReport(title: "@c_tag_notes", blocks: [.h("#" + t), list]))
        }
        gcmd(&l, "tag_cloud", "tag_pane", noParams) { (c: Ctx, _: [String: String]) -> Out in
            var entries: [(String, Int)] = []
            for (k, n) in c.vault.tagCounts() { entries.append((k, n)) }
            let sorted = OT.sorted(entries) { $0.1 != $1.1 ? $0.1 > $1.1 : OT.less($0.0, $1.0) }
            let top = Array(sorted.prefix(100))
            let mx = top.map { $0.1 }.max() ?? 1
            var rows: [[String]] = []
            for (k, n) in top {
                let w = Int((Double(n) * 20.0 / Double(mx) + 0.5).rounded(.down))
                rows.append(["#" + k, String(n), KU.rep("█", max(1, w))])
            }
            return .show(VReport(title: "@c_tag_cloud", blocks: [.t(cols: ["@t_col_tag", "@t_col_notes", "@t_col_bar"], rows: rows, paths: [])]))
        }
    }

    // ---- separarea notei ----
    private static func addSplit(_ l: inout [Cmd]) {
        ncmd(&l, "split_headings", "note_split", { _ in [Param(key: "level", def: "2"), Param(key: "leave", def: "link", choices: leaveChoices)] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let me = c.path else { return .fail("?") }
            let lvl = min(max(OT.int(arg(a, "level")) ?? 2, 1), 6)
            let mode = leaveArg(a, "link")
            let hs = Md.parse(c.text).headings
            let lines = c.text.lines
            var secs: [(Int, (Int, Int))] = []
            for i in hs.indices where hs[i].level == lvl {
                if let r = Sections.range(c.text, i) { secs.append((i, r)) }
            }
            if secs.isEmpty { return .fail("@m_no_headings") }
            let folder = Names.folder(me)
            var writes: [(String, String)] = []
            var taken: [String] = []
            var out: [String] = []
            var pos = 0
            for (i, r) in secs {
                out.append(contentsOf: OT.slice(lines, pos, r.0))
                let p = Names.free(c.vault, folder, Names.file(hs[i].text), taken)
                taken.append(p)
                let sec = Sections.promote(OT.slice(lines, r.0, r.1)).joined(separator: "\n")
                writes.append((p, KU.trimEndWS(sec) + "\n"))
                let lv = Sections.leave(mode, Md.baseName(p))
                if !lv.isEmpty { out.append(lv) }
                pos = r.1
            }
            out.append(contentsOf: OT.slice(lines, pos, lines.count))
            writes.append((me, out.joined(separator: "\n")))
            return .put(write: writes, msg: "@m_split|" + String(secs.count))
        }
    }
}
