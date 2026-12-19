import Foundation

// Portul Swift al CmdIo.kt (1/2): ajutoare, importurile (din textul aflat în `Ctx.clip`) și reparațiile pentru note venite din alte aplicații.
// Exporturile, `site` și `siteNames` sunt în VaultCmdIo2.swift. Excepțiile pe care Kotlin le prinde în `Commands.run` devin `Out.fail`
// prin `caught`; textele se compară exact pe unități UTF-16 (`TaskKit.eq`), iar sortările sunt stabile (`KA.sorted`).

enum CmdIo {
    static let YN: [String] = ["no", "yes"]
    static let noParams: (Ctx) -> [Param] = { _ in [] }
    private static let reWs = RX(KU.WS + "+")

    /// Ca try/catch din `Commands.run`: orice excepție devine `Fail(mesajul)`. Verificarea notei deschise o face `Commands.run`;
    /// apelul direct al comenzii rulează corpul ca în Kotlin (de ex. `compile_draft` fără notă dă `@m_no_note`).
    static func caught(_ f: @escaping (Ctx, [String: String]) throws -> Out) -> (Ctx, [String: String]) -> Out {
        return { c, a in
            do { return try f(c, a) }
            catch let e as FormulaError { return .fail(e.message) }
            catch let e as KException { return .fail(e.message) }
            catch { return .fail("\(error)") }
        }
    }

    static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) throws -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: caught(run)))
    }

    static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) throws -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: caught(run)))
    }

    static func arg(_ a: [String: String], _ k: String) -> String { KA.trim(a[k] ?? "") }
    static func yes(_ a: [String: String], _ k: String) -> Bool { arg(a, k) == "yes" }
    static func noteName(_ c: Ctx) -> String { c.path.map { Md.baseName($0) } ?? "Vault" }

    /// Textul unui export: referințele de bloc `((id))` devin textul blocului, ca documentul să se citească de sine stătător.
    static func ex(_ c: Ctx, _ t: String) -> String { Blocks.expand(c.vault, t) }

    static func withClip(_ c: Ctx, _ f: (String) throws -> Out) rethrows -> Out {
        if KA.blank(c.clip) { return .fail("@m_no_clip") }
        return try f(c.clip)
    }

    /// Scrie notele importate în dosarul dat, cu nume libere (fără suprascriere).
    static func place(_ c: Ctx, _ folder: String, _ notes: [INote]) -> Out {
        if notes.isEmpty { return .fail("@m_import_none") }
        var taken: [String] = []
        var w: [(String, String)] = []
        for n in notes {
            let p = Names.free(c.vault, n.folder ?? OT.trimC(KA.trim(folder), "/"), Names.file(n.title), taken)
            taken.append(p)
            w.append((p, n.text()))
        }
        return .put(write: w, open: w.count == 1 ? w[0].0 : nil, msg: "@m_imported|\(w.count)")
    }

    /// Adaugă linii la sfârșitul unei note (o creează dacă lipsește).
    static func append(_ c: Ctx, _ target: String, _ lines: [String]) -> Out {
        if lines.isEmpty { return .fail("@m_import_none") }
        let name = Names.file(target.isEmpty ? "Todo" : target)
        let p = c.vault.resolve(name) ?? Names.path("", name)
        let head: String
        if let old = c.vault.text(p) { head = OT.trimC(old, "\n", start: false) + "\n" } else { head = "# " + name + "\n\n" }
        return .put(write: [(p, head + lines.joined(separator: "\n") + "\n")], open: p, msg: "@m_imported|\(lines.count)")
    }

    static func scopePaths(_ c: Ctx, _ a: [String: String]) -> [String] {
        let s = arg(a, "scope")
        if s.isEmpty { return c.path.map { [$0] } ?? c.vault.paths }
        return VQuery.scope(c.vault, s)
    }

    static func fixText(_ c: Ctx, _ a: [String: String], _ f: (String) -> String) -> Out {
        var w: [(String, String)] = []
        for p in VQuery.scope(c.vault, arg(a, "scope")) {
            guard let t = c.vault.text(p) else { continue }
            let n = f(t)
            if !TaskKit.eq(n, t) { w.append((p, n)) }
        }
        return w.isEmpty ? .msg("@m_nothing_changed") : .put(write: w, msg: "@m_fixed|\(w.count)")
    }

    static func fixPlan(_ p: Fix.Plan) -> Out {
        if p.rename.isEmpty && p.write.isEmpty { return .msg("@m_nothing_changed") }
        return .put(write: p.write, rename: p.rename, msg: "@m_fixed|\(max(p.write.count, p.rename.count))")
    }

    static func share(_ name: String, _ ext: String, _ text: String, _ mime: String) -> Out {
        .share(name: Names.file(name) + "." + ext, bytes: Data(text.utf8), mime: mime)
    }

    static func page(_ title: String, _ lang: String, _ body: String) -> String {
        "<!doctype html>\n<html lang=\"" + Markup.escape(lang) + "\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>"
            + Markup.escape(title) + "</title><style>" + Css.PAGE + "</style></head><body>\n<article>\n" + body + "</article>\n</body></html>\n"
    }

    private static func htmlSource(_ h: String) -> (String, String, String) {
        let r = Markup.parse(h, true)
        var src = r.all("link").first { $0.attr("rel") == "canonical" }?.attr("href") ?? ""
        if src.isEmpty { src = r.all("meta").first { $0.attr("property") == "og:url" }?.attr("content") ?? "" }
        let author = r.all("meta").first { $0.attr("name") == "author" }?.attr("content") ?? ""
        return (HtmlMd.title(h), src, author)
    }

    private static func sameList(_ x: [String], _ y: [String]) -> Bool {
        x.count == y.count && zip(x, y).allSatisfy { TaskKit.eq($0, $1) }
    }

    static func add(_ l: inout [Cmd]) {
        addImports(&l)
        addFixes(&l)
        addExports(&l)
    }

    // ---------------- importuri ----------------

    private static func importHtml(_ c: Ctx, _ a: [String: String], _ h: String) -> Out {
        let (t0, src, author) = htmlSource(h)
        var title = arg(a, "name")
        if title.isEmpty { title = t0 }
        if title.isEmpty { title = "Clipping" }
        let md = KA.trim(HtmlMd.convert(h))
        var props: [(String, String)] = []
        if !src.isEmpty { props.append(("source", Props.scalar(src))) }
        if !author.isEmpty { props.append(("author", Props.scalar(author))) }
        props.append(("imported", c.today))
        return place(c, arg(a, "folder"), [INote(title, (IX.starts(md, "# ") ? "" : "# " + title + "\n\n") + md, props)])
    }

    private static func importIcs(_ c: Ctx, _ a: [String: String], _ text: String) -> Out {
        let items = Ics.parse(text)
        switch arg(a, "mode") {
        case "list":
            let ev: [IcsItem] = KA.sorted(items.filter { $0.kind == "event" }) { x, y in
                let d = KA.cmp(x.date, y.date)
                return d != 0 ? d : KA.cmp(x.time, y.time)
            }
            if ev.isEmpty { return .fail("@m_import_none") }
            func cell(_ s: String) -> String { KU.lit(KU.lit(s, "|", "\\|"), "\n", " ") }
            var b = "| " + c.tr("@t_col_date") + " | " + c.tr("@t_col_time") + " | " + c.tr("@t_col_event") + " | " + c.tr("@t_col_place") + " |\n| --- | --- | --- | --- |\n"
            for e in ev {
                let span = !e.endDate.isEmpty && !TaskKit.eq(e.endDate, e.date) ? " → " + e.endDate : ""
                b += "| " + e.date + span + " | " + e.time + " | " + cell(e.summary) + " | " + cell(e.place) + " |\n"
            }
            let name = Names.file(arg(a, "target").isEmpty ? "Calendar" : arg(a, "target"))
            let p = Names.free(c.vault, arg(a, "folder"), name)
            return .put(write: [(p, "# " + name + "\n\n" + b)], open: p, msg: "@m_imported|\(ev.count)")
        case "tasks":
            let lines: [String] = items.filter { $0.kind == "todo" && !$0.summary.isEmpty }.map {
                "- [" + ($0.status.uppercased() == "COMPLETED" ? "x" : " ") + "] " + $0.summary + (!$0.date.isEmpty ? " 📅 " + $0.date : "")
            }
            return append(c, arg(a, "target").isEmpty ? "Todo" : arg(a, "target"), lines)
        default:
            let notes: [INote] = items.filter { $0.kind == "event" }.map { e in
                var props: [(String, String)] = [("date", e.date.isEmpty ? c.today : e.date)]
                if !e.time.isEmpty { props.append(("time", e.time)) }
                if !e.endDate.isEmpty && !TaskKit.eq(e.endDate, e.date) { props.append(("end", e.endDate)) }
                if !e.place.isEmpty { props.append(("location", Props.scalar(e.place))) }
                if !e.rrule.isEmpty { props.append(("repeat", Props.scalar(e.rrule))) }
                let desc = KA.blank(e.desc) ? "" : "\n" + KA.trim(e.desc) + "\n"
                return INote(KA.trim(e.date + " " + e.summary), "# " + e.summary + "\n" + desc, props)
            }
            return place(c, arg(a, "folder"), notes)
        }
    }

    private static func importBookmarks(_ c: Ctx, _ a: [String: String], _ h: String) -> Out {
        let ms = Bookmarks.parse(h)
        if ms.isEmpty { return .fail("@m_import_none") }
        if arg(a, "mode") == "notes" {
            let notes: [INote] = ms.map { m in
                var props: [(String, String)] = [("url", Props.scalar(m.url))]
                if !m.added.isEmpty { props.append(("added", m.added)) }
                if !m.folder.isEmpty { props.append(("tags", Props.list(m.folder.map { reWs.replace(KA.trim($0)) { _ in "-" } }.filter { !$0.isEmpty }))) }
                return INote(m.title, "# " + m.title + "\n\n<" + m.url + ">\n", props)
            }
            return place(c, arg(a, "folder"), notes)
        }
        var b = "# Bookmarks\n\n"
        var last: [String]? = nil
        for m in ms {
            if last == nil || !sameList(m.folder, last!) {
                if !m.folder.isEmpty { b += "\n## " + m.folder.joined(separator: " / ") + "\n\n" }
                last = m.folder
            }
            b += "- [" + KU.lit(m.title, "]", "\\]") + "](" + KU.lit(KU.lit(m.url, " ", "%20"), ")", "%29") + ")\n"
        }
        return place(c, arg(a, "folder"), [INote("Bookmarks", b)])
    }

    private static func importDayOne(_ c: Ctx, _ j: String) -> Out {
        let days = DayOne.parse(j)
        if days.isEmpty { return .fail("@m_import_none") }
        let w: [(String, String)] = days.map { (d: String, t: String) -> (String, String) in
            let p = Periodic.path(.day, d)
            if let old = c.vault.text(p) { return (p, OT.trimC(old, "\n", start: false) + "\n\n---\n\n" + t + "\n") }
            return (p, t + "\n")
        }
        return .put(write: w, msg: "@m_imported|\(w.count)")
    }

    private static func addImports(_ l: inout [Cmd]) {
        glob(&l, "import_enex", "imp_enex", { _ in [Param(key: "folder", def: "Evernote")] }) { c, a in
            withClip(c) { place(c, arg(a, "folder"), Enex.parse($0)) }
        }
        glob(&l, "import_opml", "imp_opml", { _ in [Param(key: "folder", def: "Outlines"), Param(key: "mode", def: "list", choices: ["list", "headings", "notes"])] }) { c, a in
            withClip(c) { place(c, arg(a, "folder"), OpmlIn.parse($0, arg(a, "mode"))) }
        }
        glob(&l, "import_csv", "imp_csv", { _ in
            [Param(key: "folder", def: "Imported"), Param(key: "mode", def: "notes", choices: ["notes", "table"]), Param(key: "title"), Param(key: "body"), Param(key: "name", def: "Table")]
        }) { c, a in
            withClip(c) { place(c, arg(a, "folder"), Csv.import($0, arg(a, "mode"), arg(a, "title"), arg(a, "body"), arg(a, "name").isEmpty ? "Table" : arg(a, "name"))) }
        }
        glob(&l, "import_html", "imp_html", { _ in [Param(key: "folder", def: "Clippings"), Param(key: "name")] }) { c, a in
            withClip(c) { importHtml(c, a, $0) }
        }
        glob(&l, "import_keep", "imp_keep", { _ in [Param(key: "folder", def: "Keep"), Param(key: "trashed", def: "no", choices: YN)] }) { c, a in
            withClip(c) { place(c, arg(a, "folder"), Keep.parse($0, yes(a, "trashed"))) }
        }
        glob(&l, "import_todotxt", "imp_todotxt", { _ in [Param(key: "target", def: "Todo")] }) { c, a in
            withClip(c) { append(c, arg(a, "target"), TodoTxt.convert($0)) }
        }
        glob(&l, "import_ics", "imp_ics", { _ in
            [Param(key: "folder", def: "Events"), Param(key: "mode", def: "notes", choices: ["notes", "list", "tasks"]), Param(key: "target", def: "Calendar")]
        }) { c, a in
            withClip(c) { importIcs(c, a, $0) }
        }
        glob(&l, "import_vcard", "imp_vcard", { _ in [Param(key: "folder", def: "People")] }) { c, a in
            withClip(c) { place(c, arg(a, "folder"), VCardIn.parse($0)) }
        }
        glob(&l, "import_bookmarks", "imp_bookmarks", { _ in [Param(key: "folder", def: "Bookmarks"), Param(key: "mode", def: "list", choices: ["list", "notes"])] }) { c, a in
            withClip(c) { importBookmarks(c, a, $0) }
        }
        glob(&l, "import_dayone", "imp_dayone", noParams) { c, _ in
            withClip(c) { importDayOne(c, $0) }
        }
    }

    // ---------------- reparații pentru note aduse din alte aplicații ----------------

    private static func fixLogseq(_ c: Ctx, _ a: [String: String]) -> Out {
        var taken = Set<TaskKit.K16>()
        var ren: [(String, String)] = []
        var wr: [(String, String)] = []
        let ps = VQuery.scope(c.vault, arg(a, "scope"))
        let inScope = Set(ps.map { TaskKit.K16($0) })
        for p in c.vault.paths where !inScope.contains(TaskKit.K16(p)) { taken.insert(TaskKit.K16(KU.lower(p))) }
        for p in ps.sorted(by: { KA.cmp($0, $1) < 0 }) {
            var np = Fix.logseqPath(p)
            if !TaskKit.eq(np, p) && taken.contains(TaskKit.K16(KU.lower(np))) {
                let b = IX.removeSuffix(np, ".md")
                var i = 2
                while taken.contains(TaskKit.K16(KU.lower(b + " " + String(i) + ".md"))) { i += 1 }
                np = b + " " + String(i) + ".md"
            }
            taken.insert(TaskKit.K16(KU.lower(np)))
            guard let t = c.vault.text(p) else { continue }
            let n = Fix.logseq(t, yes(a, "dates"))
            if !TaskKit.eq(np, p) { ren.append((p, np)) }
            if !TaskKit.eq(n, t) { wr.append((np, n)) }
        }
        return fixPlan(Fix.Plan(ren, wr))
    }

    private static func addFixes(_ l: inout [Cmd]) {
        let scope: (Ctx) -> [Param] = { _ in [Param(key: "scope")] }
        let scopeDates: (Ctx) -> [Param] = { _ in [Param(key: "scope"), Param(key: "dates", def: "yes", choices: YN.reversed())] }
        glob(&l, "fix_notion", "fix_notion", scope) { c, a in fixPlan(Fix.notion(c.vault, VQuery.scope(c.vault, arg(a, "scope")))) }
        glob(&l, "fix_roam", "fix_roam", scopeDates) { c, a in fixText(c, a) { Fix.roam($0, yes(a, "dates")) } }
        glob(&l, "fix_logseq", "fix_logseq", scopeDates) { c, a in fixLogseq(c, a) }
        glob(&l, "fix_joplin", "fix_joplin", scope) { c, a in fixPlan(Fix.joplin(c.vault, VQuery.scope(c.vault, arg(a, "scope")))) }
        glob(&l, "fix_bear", "fix_bear", scope) { c, a in fixText(c, a) { Fix.bear($0) } }
        glob(&l, "fix_zettlr", "fix_zettlr", scope) { c, a in fixPlan(Fix.zettlr(c.vault, VQuery.scope(c.vault, arg(a, "scope")))) }
        glob(&l, "fix_foam", "fix_foam", scope) { c, a in fixText(c, a) { KA.has($0, "[//begin]:") ? Fix.foam($0) : $0 } }
    }
}
