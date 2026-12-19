import Foundation

// Portul Swift al CmdNav.kt: blocuri, captură rapidă, semne de carte, căutări salvate, harta minții.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

enum CmdNav {
    private static let noParams: (Ctx) -> [Param] = { _ in [] }
    private static let YESNO: [String] = ["no", "yes"]
    private static let BOOKMARKS = "Bookmarks.md"
    private static let SEARCHES = "Searches.md"
    private static let searchLine = jrx(#"^\s*[-*+]\s+(.+?)\s+::\s+(.+)$"#)
    private static let bookmarkLine = jrx(#"^\s*[-*+]\s+\[\[([^\]|#]+)"#)

    private static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    private static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: run))
    }

    private static func arg(_ a: [String: String], _ k: String) -> String { TaskKit.trim(a[k] ?? "") }

    /// Numele după care se leagă o notă: scurt dacă e unic, altfel calea fără .md.
    private static func linkName(_ v: Vault, _ path: String) -> String {
        let b = Md.baseName(path)
        return v.linkNames(path).contains(b) ? b : path.removingSuffix(".md")
    }

    private static func appendLine(_ old: String?, _ header: String, _ line: String) -> String {
        OT.trimC(old ?? header, "\n", start: false, end: true) + "\n" + line + "\n"
    }

    private static func savedSearches(_ v: Vault) -> [(String, String)] {
        var out: [(String, String)] = []
        for ln in TaskKit.nl(v.text(SEARCHES) ?? "") {
            if let m = searchLine.find(ln) { out.append((m.g[1], TaskKit.trim(m.g[2]))) }
        }
        return out
    }

    private static func hits(_ v: Vault, _ query: String, _ title: String) -> VReport {
        let h = v.search(query)
        if h.isEmpty { return VReport(title: title, blocks: [.h("@m_no_notes")]) }
        let items: [RItem] = h.map { (x: VHit) -> RItem in RItem(text: x.path.removingSuffix(".md"), path: x.path, sub: x.snippet) }
        return VReport(title: title, blocks: [.h("@t_search_hits|\(h.count)"), .l(items)])
    }

    /// Titlul unei note: primul H1 sau numele fișierului.
    private static func mapTitle(_ path: String, _ text: String) -> String {
        Md.parse(text).headings.first(where: { (h: VHeading) -> Bool in h.level == 1 })?.text ?? Md.baseName(path)
    }

    /// Poziția (în caractere) la care începe linia `ln`.
    private static func lineStart(_ chars: [Character], _ ln: Int) -> Int {
        var seen = 0
        var i = 0
        while i < chars.count && seen < ln {
            if chars[i] == "\n" || chars[i] == "\r\n" { seen += 1 }
            i += 1
        }
        return i
    }

    static func add(_ l: inout [Cmd]) {
        addBlocks(&l)
        addCapture(&l)
        addSearches(&l)
        addMap(&l)
    }

    private static func addBlocks(_ l: inout [Cmd]) {
        note(&l, "block_id", "block_id", noParams) { (c: Ctx, _: [String: String]) -> Out in
            guard let ln = Blocks.targetLine(c.text, c.s) else { return .fail("@m_block_none") }
            let lines = TaskKit.nl(c.text)
            if let existing = Blocks.idOf(lines[ln]) {
                return .clip("[[" + linkName(c.vault, c.path ?? "") + "#^" + existing + "]]", "@m_block_copied")
            }
            let taken = Blocks.all(c.vault).union(lines.compactMap { (s: String) -> String? in Blocks.idOf(s) })
            let id = Blocks.newId((c.path ?? "") + "\n" + lines[ln], taken)
            let chars = Array(c.text)
            let at = lineStart(chars, ln) + TaskKit.trimEnd(lines[ln]).count
            let t = KU.sub(chars, 0, at) + " ^" + id + KU.sub(chars, at, chars.count)
            let sh = at <= c.s ? id.count + 2 : 0
            return .edit(t, c.s + sh, c.e + sh)
        }

        note(&l, "block_link", "block_link", { (_: Ctx) -> [Param] in
            [Param(key: "find"), Param(key: "style", def: "link", choices: ["link", "ref"])]
        }) { (c: Ctx, a: [String: String]) -> Out in
            let q = arg(a, "find")
            if q.isEmpty { return .fail("@m_no_find") }
            guard let hit = Blocks.search(c.vault, q, 1).first else { return .fail("@m_no_notes") }
            let ins = arg(a, "style") == "ref" ? "((" + hit.1 + "))" : "[[" + linkName(c.vault, hit.0) + "#^" + hit.1 + "]]"
            let chars = Array(c.text)
            let t = KU.sub(chars, 0, c.s) + ins + KU.sub(chars, c.e, chars.count)
            return .edit(t, c.s + ins.count, c.s + ins.count)
        }

        glob(&l, "block_check", "block_check", noParams) { (c: Ctx, _: [String: String]) -> Out in .show(Blocks.check(c.vault)) }
    }

    private static func addCapture(_ l: inout [Cmd]) {
        // ---- captură rapidă ----
        glob(&l, "capture", "capture", { (_: Ctx) -> [Param] in
            [Param(key: "thought"), Param(key: "to", def: "inbox", choices: ["inbox", "daily"]), Param(key: "task", def: "no", choices: YESNO)]
        }) { (c: Ctx, a: [String: String]) -> Out in
            let txt = KU.lit(arg(a, "thought"), "\n", " ")
            if txt.isEmpty { return .fail("@m_no_find") }
            let line = "- " + (arg(a, "task") == "yes" ? "[ ] " : "") + c.time + " " + txt
            var p = "Inbox.md"
            var t = ""
            if arg(a, "to") == "daily" {
                let (dp, nt) = Periodic.ensure(c.vault, PKind.day, c.today, c.time, c.lang)
                p = dp
                t = appendLine(nt ?? c.vault.text(dp), "", line)
            } else {
                t = appendLine(c.vault.text("Inbox.md"), "# Inbox\n", line)
            }
            return .put(write: [(p, t)], msg: "@m_captured|" + p.removingSuffix(".md"))
        }

        // ---- semne de carte ----
        note(&l, "bookmark_add", "bookmarks", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let name = linkName(c.vault, c.path ?? "")
            let old = c.vault.text(BOOKMARKS)
            if let o = old, TaskKit.nl(o).contains(where: { (s: String) -> Bool in TaskKit.eq(TaskKit.trim(s), "- [[" + name + "]]") }) {
                return .fail("@m_nothing_changed")
            }
            return .put(write: [(BOOKMARKS, appendLine(old, "# Bookmarks\n", "- [[" + name + "]]"))], msg: "@m_bookmarked")
        }
        note(&l, "bookmark_remove", "bookmarks", noParams) { (c: Ctx, _: [String: String]) -> Out in
            guard let old = c.vault.text(BOOKMARKS) else { return .fail("@m_nothing_changed") }
            let name = linkName(c.vault, c.path ?? "")
            let all = TaskKit.nl(old)
            let kept = all.filter { (s: String) -> Bool in !TaskKit.eq(TaskKit.trim(s), "- [[" + name + "]]") }
            if kept.count == all.count { return .fail("@m_nothing_changed") }
            return .put(write: [(BOOKMARKS, kept.joined(separator: "\n"))], msg: "@m_bookmark_removed")
        }
        glob(&l, "bookmarks", "bookmarks", noParams) { (c: Ctx, _: [String: String]) -> Out in
            var items: [RItem] = []
            for ln in TaskKit.nl(c.vault.text(BOOKMARKS) ?? "") {
                guard let m = bookmarkLine.find(ln) else { continue }
                let n = TaskKit.trim(m.g[1])
                let p = c.vault.resolve(n)
                items.append(RItem(text: n, path: p, sub: p == nil ? "@t_missing" : ""))
            }
            return .show(VReport(title: "@c_bookmarks", blocks: items.isEmpty ? [.h("@t_bookmarks_none")] : [.l(items)]))
        }
    }

    private static func addSearches(_ l: inout [Cmd]) {
        glob(&l, "search_save", "searches", { (_: Ctx) -> [Param] in [Param(key: "name"), Param(key: "terms")] }) { (c: Ctx, a: [String: String]) -> Out in
            let name = arg(a, "name")
            let q = arg(a, "terms")
            if name.isEmpty || q.isEmpty { return .fail("@m_no_find") }
            let line = "- " + name + " :: " + q
            var lines = TaskKit.nl(OT.trimC(c.vault.text(SEARCHES) ?? "# Searches\n", "\n", start: false, end: true))
            var out = ""
            if let i = lines.firstIndex(where: { (s: String) -> Bool in searchLine.find(s).map { (m: TaskKit.Hit) -> Bool in TaskKit.eq(m.g[1], name) } ?? false }) {
                lines[i] = line
                out = lines.joined(separator: "\n") + "\n"
            } else {
                out = lines.joined(separator: "\n") + "\n" + line + "\n"
            }
            return .put(write: [(SEARCHES, out)], msg: "@m_search_saved|" + name)
        }
        glob(&l, "searches", "searches", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let s = savedSearches(c.vault)
            let items: [RItem] = s.map { (x: (String, String)) -> RItem in RItem(text: x.0, path: nil, sub: x.1, act: Act(cmd: "act_search_run", args: ["terms": x.1])) }
            return .show(VReport(title: "@c_searches", blocks: s.isEmpty ? [.h("@t_searches_none")] : [.l(items)]))
        }
        glob(&l, "search_run", "searches", { (c: Ctx) -> [Param] in
            [Param(key: "terms"), Param(key: "name", def: "", choices: [""] + savedSearches(c.vault).map { (x: (String, String)) -> String in x.0 })]
        }) { (c: Ctx, a: [String: String]) -> Out in
            var q = arg(a, "terms")
            if q.isEmpty { q = savedSearches(c.vault).first(where: { (x: (String, String)) -> Bool in TaskKit.eq(x.0, arg(a, "name")) })?.1 ?? "" }
            if q.isEmpty { return .fail("@m_no_find") }
            return .show(hits(c.vault, q, "@c_search_run"))
        }
        glob(&l, "search_delete", "searches", { (c: Ctx) -> [Param] in
            [Param(key: "name", def: "", choices: savedSearches(c.vault).map { (x: (String, String)) -> String in x.0 })]
        }) { (c: Ctx, a: [String: String]) -> Out in
            let lines = TaskKit.nl(c.vault.text(SEARCHES) ?? "")
            let kept = lines.filter { (s: String) -> Bool in
                guard let m = searchLine.find(s) else { return true }
                return !TaskKit.eq(m.g[1], arg(a, "name"))
            }
            if kept.count == lines.count { return .fail("@m_nothing_changed") }
            return .put(write: [(SEARCHES, kept.joined(separator: "\n"))], msg: "@m_search_deleted")
        }
        l.append(Cmd(id: "act_search_run", opt: "searches", needsNote: false, params: noParams, run: { (c: Ctx, a: [String: String]) -> Out in
            .show(hits(c.vault, arg(a, "terms"), "@c_search_run"))
        }))
    }

    private static func addMap(_ l: inout [Cmd]) {
        note(&l, "mindmap", "mindmap", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let t = MindMap.tree(c.text, mapTitle(c.path ?? "", c.text))
            return .show(VReport(title: "@c_mindmap", blocks: t.children.isEmpty ? [.h("@t_nothing_here")] : [.mono(MindMap.render(t))]))
        }
        note(&l, "mindmap_canvas", "mindmap", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let t = MindMap.tree(c.text, mapTitle(c.path ?? "", c.text))
            if t.children.isEmpty { return .fail("@m_nothing_changed") }
            return .share(name: Md.baseName(c.path ?? "") + ".canvas", bytes: Data(CanvasIo.write(MindMap.canvas(t)).utf8), mime: "application/json")
        }
    }
}
