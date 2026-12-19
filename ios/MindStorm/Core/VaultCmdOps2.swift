import Foundation

// Portul Swift al CmdOps.kt (2/3): extragere și mutare, îmbinare, operații pe notă, Zettelkasten, note-dosar și hărți de conținut.

extension CmdOps {
    /// Mută o bucată (secțiunea de la cursor sau selecția) la sfârșitul altei note; dacă nota nu există, o creează.
    static func moveTo(_ c: Ctx, _ a: [String: String], _ chunk: String, _ heading: String?, _ whole: (String) -> String) -> Out {
        let to = arg(a, "to")
        if to.isEmpty { return .fail("@m_no_target") }
        guard let me = c.path else { return .fail("?") }
        let tp = c.vault.resolve(to, from: me) ?? Names.free(c.vault, Names.folder(me), Names.file(to))
        if tp == me { return .fail("@m_no_target") }
        let part = OT.trimC(chunk, "\n")
        var nt = part + "\n"
        if let old = c.vault.text(tp) { nt = KU.trimEndWS(old) + "\n\n" + part + "\n" }
        let mode = leaveArg(a, "none")
        var target = Md.baseName(tp)
        if let h = heading, mode != "none" { target += "#" + h }
        let lv = Sections.leave(mode, target)
        return .put(write: [(tp, nt), (me, whole(lv))], msg: "@m_moved|" + Md.baseName(tp))
    }

    // ---- extragere și mutare ----
    static func addExtract(_ l: inout [Cmd]) {
        ncmd(&l, "extract_selection", "note_extract", { _ in [Param(key: "title"), Param(key: "leave", def: "link", choices: leaveChoices)] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let me = c.path else { return .fail("?") }
            if c.s == c.e { return .fail("@m_no_selection") }
            let ch = Array(c.text)
            let sel = KU.sub(ch, c.s, c.e)
            let given = arg(a, "title")
            let name = Names.file(given.isEmpty ? titleOf(sel) : given)
            let p = Names.free(c.vault, Names.folder(me), name)
            let nt = KU.sub(ch, 0, c.s) + Sections.leave(leaveArg(a, "link"), Md.baseName(p)) + KU.sub(ch, c.e, ch.count)
            return .put(write: [(p, OT.trimC(sel, "\n") + "\n"), (me, nt)], msg: "@m_extracted|" + Md.baseName(p))
        }
        ncmd(&l, "extract_heading", "note_extract", { _ in [Param(key: "leave", def: "link", choices: leaveChoices)] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let me = c.path else { return .fail("?") }
            guard let i = Sections.at(c.text, Sections.lineOf(c.text, c.s)), let r = Sections.range(c.text, i) else { return .fail("@m_no_heading") }
            let h = Md.parse(c.text).headings[i]
            let lines = c.text.lines
            let p = Names.free(c.vault, Names.folder(me), Names.file(h.text))
            let lv = Sections.leave(leaveArg(a, "link"), Md.baseName(p))
            let head = OT.slice(lines, 0, r.0)
            let tail = OT.slice(lines, r.1, lines.count)
            let rest = head + (lv.isEmpty ? [] : [lv]) + tail
            let sec = Sections.promote(OT.slice(lines, r.0, r.1)).joined(separator: "\n")
            return .put(write: [(p, KU.trimEndWS(sec) + "\n"), (me, rest.joined(separator: "\n"))], msg: "@m_extracted|" + Md.baseName(p))
        }
        ncmd(&l, "move_heading", "note_extract", { _ in [Param(key: "to"), Param(key: "leave", def: "none", choices: leaveChoices)] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let i = Sections.at(c.text, Sections.lineOf(c.text, c.s)), let r = Sections.range(c.text, i) else { return .fail("@m_no_heading") }
            let h = Md.parse(c.text).headings[i]
            let lines = c.text.lines
            let chunk = OT.slice(lines, r.0, r.1).joined(separator: "\n")
            return moveTo(c, a, chunk, h.text) { (lv: String) -> String in
                let head = OT.slice(lines, 0, r.0)
                let tail = OT.slice(lines, r.1, lines.count)
                return (head + (lv.isEmpty ? [] : [lv]) + tail).joined(separator: "\n")
            }
        }
        ncmd(&l, "move_selection", "note_extract", { _ in [Param(key: "to"), Param(key: "leave", def: "none", choices: leaveChoices)] }) { (c: Ctx, a: [String: String]) -> Out in
            if c.s == c.e { return .fail("@m_no_selection") }
            let ch = Array(c.text)
            return moveTo(c, a, KU.sub(ch, c.s, c.e), nil) { (lv: String) -> String in KU.sub(ch, 0, c.s) + lv + KU.sub(ch, c.e, ch.count) }
        }
    }

    // ---- îmbinare ----
    static func addMerge(_ l: inout [Cmd]) {
        ncmd(&l, "note_merge", "note_merge", { _ in [Param(key: "into"), Param(key: "heading", def: "yes", choices: yesNo)] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let src = c.path else { return .fail("?") }
            let tp = c.vault.resolve(arg(a, "into"), from: src)
            guard !arg(a, "into").isEmpty, let tgt = tp, tgt != src else { return .fail("@m_no_target") }
            let body = OT.trimC(Md.body(c.text), "\n")
            let add = (arg(a, "heading") == "no" ? "" : "## " + title(c) + "\n\n") + body
            var merged = KU.trimEndWS(c.vault.text(tgt) ?? "") + "\n\n" + OT.trimC(add, "\n") + "\n"
            for al in Props.items(c.text, "aliases") { merged = Props.addItem(merged, "aliases", al) }
            merged = Links.strip(merged, c.vault.linkNames(src))
            var w = OMap()
            for (p, t) in c.vault.retarget(src, tgt) where p != tgt { w[p] = t }
            w[tgt] = merged
            return .put(write: w.pairs, delete: [src], open: tgt, msg: "@m_merged|" + Md.baseName(tgt))
        }
        gcmd(&l, "merge_notes", "note_merge", { _ in [Param(key: "scope"), Param(key: "into"), Param(key: "delete", def: "no", choices: yesNo)] }) { (c: Ctx, a: [String: String]) -> Out in
            let ps = VQuery.scope(c.vault, arg(a, "scope"))
            let name = Names.file(arg(a, "into"))
            if arg(a, "scope").isEmpty || arg(a, "into").isEmpty || ps.isEmpty { return .fail("@m_no_target") }
            let np = Names.free(c.vault, "", name)
            var srcNames = Set<String>()
            for p in ps { srcNames.formUnion(c.vault.linkNames(p)) }
            var sb = "# " + Md.baseName(np) + "\n"
            for p in ps { sb += "\n## " + Md.baseName(p) + "\n\n" + OT.trimC(Md.body(c.vault.text(p) ?? ""), "\n") + "\n" }
            let del = arg(a, "delete") == "yes"
            let merged = del ? Links.strip(sb, srcNames) : sb
            var writes = OMap()
            if del {
                let shadow = Vault()
                for p in c.vault.paths { shadow.put(p, c.vault.text(p) ?? "") }
                shadow.put(np, merged)
                for p in ps {
                    for (q, t) in shadow.retarget(p, np) { shadow.put(q, t); writes[q] = t }
                    shadow.remove(p)
                }
                for p in ps { writes[p] = nil }
            }
            writes[np] = merged
            return .put(write: writes.pairs, delete: del ? ps : [], open: np, msg: "@m_merged|" + Md.baseName(np))
        }
    }

    // ---- operații pe notă și Zettelkasten ----
    private static func stamp(_ c: Ctx) -> String {
        KU.lit(c.today, "-", "") + KU.lit(c.time, ":", "")
    }

    static func addNoteOps(_ l: inout [Cmd]) {
        ncmd(&l, "note_duplicate", "note_ops", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let p = Names.free(c.vault, Names.folder(c.path ?? ""), title(c) + " copy")
            return .put(write: [(p, c.text)], open: p, msg: "@m_created|" + Md.baseName(p))
        }
        ncmd(&l, "note_move", "note_ops", { (c: Ctx) -> [Param] in [Param(key: "folder", def: Names.folder(c.path ?? ""))] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let me = c.path else { return .fail("?") }
            let np = Names.path(arg(a, "folder"), title(c))
            if np == me { return .msg("@m_nothing_changed") }
            if c.vault.paths.contains(where: { KU.lower($0) == KU.lower(np) }) { return .fail("@m_exists") }
            return .put(rename: [(me, np)], open: np, msg: "@m_moved|" + np)
        }
        ncmd(&l, "note_delete_clean", "note_ops", { _ in [Param(key: "confirm", def: "no", choices: yesNo)] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let src = c.path else { return .fail("?") }
            if arg(a, "confirm") != "yes" { return .fail("@m_confirm") }
            let names = c.vault.linkNames(src)
            var w = OMap()
            for p in c.vault.paths {
                if p == src { continue }
                guard let t = c.vault.text(p) else { continue }
                let n = Links.strip(t, names)
                if n != t { w[p] = n }
            }
            return .put(write: w.pairs, delete: [src], msg: "@m_deleted|" + title(c))
        }
        gcmd(&l, "note_random", "note_ops", { _ in [Param(key: "scope")] }) { (c: Ctx, a: [String: String]) -> Out in
            let ps = VQuery.scope(c.vault, arg(a, "scope"))
            if ps.isEmpty { return .fail("@m_no_notes") }
            var seed: Int32 = 0
            var i: Int32 = 0
            for u in (c.today + c.time).utf16 {
                i = i &+ 1
                seed = seed &+ Int32(u) &* i
            }
            let m = Int(seed) % ps.count
            return .put(open: ps[m < 0 ? m + ps.count : m])
        }

        // ---- Zettelkasten ----
        gcmd(&l, "zettel_new", "zettel", { _ in [Param(key: "title"), Param(key: "folder")] }) { (c: Ctx, a: [String: String]) -> Out in
            let name = Names.file(arg(a, "title"))
            let p = c.vault.zettelPath(stamp(c), name, folder: arg(a, "folder"))
            if arg(a, "title").isEmpty { return .fail("@m_no_title") }
            if c.vault.text(p) != nil { return .fail("@m_exists") }
            return .put(write: [(p, "# " + name + "\n\n")], open: p, msg: "@m_created|" + Md.baseName(p))
        }
        ncmd(&l, "zettel_id", "zettel", noParams) { (c: Ctx, _: [String: String]) -> Out in
            guard let me = c.path else { return .fail("?") }
            let n = title(c)
            if RX("^[0-9]{12} ").test(n) { return .fail("@m_has_id") }
            let np = c.vault.zettelPath(stamp(c), n, folder: Names.folder(me))
            if c.vault.text(np) != nil { return .fail("@m_exists") }
            return .put(rename: [(me, np)], open: np, msg: "@m_moved|" + np)
        }
    }

    // ---- note-dosar și hărți de conținut ----
    static func addFolders(_ l: inout [Cmd]) {
        gcmd(&l, "folder_note", "folder_notes", { (c: Ctx) -> [Param] in [Param(key: "folder", def: Names.folder(c.path ?? ""))] }) { (c: Ctx, a: [String: String]) -> Out in
            let f = OT.trimC(arg(a, "folder"), "/")
            let name = f.isEmpty ? "Index" : f.afterLast("/")
            let p = Names.path(f, name)
            let body = folderBody(c.vault, f, p)
            return .put(write: [(p, managed(c.vault.text(p), name, "index", body))], open: p, msg: "@m_created|" + name)
        }
        gcmd(&l, "moc_tag", "folder_notes", { _ in [Param(key: "tag"), Param(key: "title")] }) { (c: Ctx, a: [String: String]) -> Out in
            let t = TagOps.norm(arg(a, "tag"))
            if t.isEmpty { return .fail("@m_no_tag") }
            let given = arg(a, "title")
            let name = Names.file(given.isEmpty ? "MOC " + KU.lit(t, "/", " ") : given)
            let p = Names.path("", name)
            let ps = OT.sortedBy(c.vault.withTag(t).filter { $0 != p }) { KU.lower(Md.baseName($0)) }
            let body = ps.map { linkLine(c.vault, $0) }.joined(separator: "\n")
            return .put(write: [(p, managed(c.vault.text(p), name, "moc", body))], open: p, msg: "@m_created|" + name)
        }
        ncmd(&l, "insert_index", "folder_notes", { _ in [Param(key: "scope"), Param(key: "style", def: "list", choices: ["list", "embed", "table"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let ps = VQuery.scope(c.vault, arg(a, "scope")).filter { $0 != c.path }
            let st = arg(a, "style").isEmpty ? "list" : arg(a, "style")
            let body: String
            switch st {
            case "embed":
                body = ps.map { "![[" + AutoLink.target(c.vault, $0) + "]]" }.joined(separator: "\n\n")
            case "table":
                let rows = ps.map { "| [[" + AutoLink.target(c.vault, $0) + "]] | " + String(c.vault.words($0)) + " |" }
                body = "| Note | Words |\n| --- | --- |\n" + rows.joined(separator: "\n")
            default:
                body = ps.map { linkLine(c.vault, $0) }.joined(separator: "\n")
            }
            if ps.isEmpty { return .fail("@m_no_notes") }
            let e = Fmt.insert(c.text, c.s, c.e, body)
            return .edit(e.text, e.s, e.e)
        }
    }
}
