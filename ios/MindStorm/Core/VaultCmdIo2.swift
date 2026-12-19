import Foundation

// Portul Swift al CmdIo.kt (2/2): `siteNames`, `site` (un site de pagini HTML dintr-un grup de note) și comenzile de export
// (OPML, HTML, site, prezentare, DOCX, EPUB, LaTeX, CSV, JSON, ICS, text, Markdown) plus compilarea unui manuscris.
// Ajutoarele comune (`share`, `page`, `scopePaths`, `ex`) sunt în VaultCmdIo.swift.

extension CmdIo {
    private static let reSpaces = RX(KU.WS + "+")

    /// Numele de fișier al fiecărei note într-un site: numele notei, cu dosarul în față dacă două note au același nume.
    static func siteNames(_ paths: [String]) -> [String: String] {
        var count: [TaskKit.K16: Int] = [:]
        for p in paths { count[TaskKit.K16(KU.lower(Md.baseName(p))), default: 0] += 1 }
        var out: [String: String] = [:]
        for p in paths {
            let base = Md.baseName(p)
            let n = (count[TaskKit.K16(KU.lower(base))] ?? 0) > 1 ? KU.lit(IX.removeSuffix(p, ".md"), "/", "-") : base
            out[p] = reSpaces.replace(n) { _ in "-" } + ".html"
        }
        return out
    }

    private static func link(_ names: [String: String], _ p: String) -> String {
        "<li><a href=\"" + Markup.escape(names[p]!) + "\">" + Markup.escape(Md.baseName(p)) + "</a></li>"
    }

    static func site(_ v: Vault, _ paths: [String], _ lang: String, _ title: String) -> [(String, Data)] {
        let names = siteNames(paths)
        let sub = Vault()
        for p in paths { sub.put(p, v.text(p) ?? "") }
        var out: [(String, Data)] = []
        for p in paths {
            let o = HtmlOut(sub, p, { names[$0] })
            let body = o.blocks(MdDoc.parse(Blocks.expand(v, v.text(p) ?? ""))) + o.footnotes()
            var bl: [String] = []
            var seen = Set<TaskKit.K16>()
            for b in sub.backlinks(p) where seen.insert(TaskKit.K16(b.from)).inserted && names[b.from] != nil { bl.append(b.from) }
            let back = bl.isEmpty ? "" : "<hr/><h4>Backlinks</h4><ul>" + bl.map { link(names, $0) }.joined() + "</ul>\n"
            out.append(Zip.text(names[p]!, page(Md.baseName(p), lang, "<p><a href=\"index.html\">↑ " + Markup.escape(title) + "</a></p>\n" + body + back)))
        }
        var dirs: [String] = []
        var byDir: [TaskKit.K16: [String]] = [:]
        for p in paths {
            let d = IX.beforeLast(p, "/", "")
            if byDir[TaskKit.K16(d)] == nil { dirs.append(d) }
            byDir[TaskKit.K16(d), default: []].append(p)
        }
        var list = "<h1>" + Markup.escape(title) + "</h1>\n"
        for d in dirs.sorted(by: { KA.cmp($0, $1) < 0 }) {
            if !d.isEmpty { list += "<h3>" + Markup.escape(d) + "</h3>\n" }
            list += "<ul>" + (byDir[TaskKit.K16(d)] ?? []).map { link(names, $0) }.joined() + "</ul>\n"
        }
        out.insert(Zip.text("index.html", page(title, lang, list)), at: 0)
        return out
    }

    /// Numele domeniului ales (implicit „Vault”), fără ghilimelele, barele (și, dacă `chars` îl are, diezul) de la capete.
    private static func scopeName(_ a: [String: String], _ chars: String = "\"/#") -> String {
        let s = arg(a, "scope")
        return OT.trimC(s.isEmpty ? "Vault" : s, chars)
    }

    private static func textOf(_ c: Ctx, _ p: String) -> String { p == c.path ? c.text : (c.vault.text(p) ?? "") }

    private static func exportOpml(_ c: Ctx, _ a: [String: String]) -> Out {
        let ps = scopePaths(c, a)
        if ps.isEmpty { return .msg("@m_no_notes") }
        let single = ps.count == 1 && c.path == ps[0] && arg(a, "scope").isEmpty
        let notes: [(String, String)] = ps.map { (Md.baseName($0), ex(c, textOf(c, $0))) }
        return share(single ? noteName(c) : scopeName(a), "opml", Opml.fromNotes(single ? noteName(c) : "Vault", notes, !single), "text/x-opml")
    }

    private static func exportEpub(_ c: Ctx, _ a: [String: String]) -> Out {
        let s = arg(a, "scope")
        var ps: [String] = []
        if s.isEmpty {
            ps = c.path.map { [$0] } ?? c.vault.paths
        } else if s == "links" {
            if let idx = c.path {
                var seen = Set<TaskKit.K16>()
                for l in Md.parse(c.text).links where !l.embed {
                    if let r = c.vault.resolve(l.target, from: idx), seen.insert(TaskKit.K16(r)).inserted { ps.append(r) }
                }
            }
        } else {
            ps = VQuery.scope(c.vault, s)
        }
        if ps.isEmpty { return .msg("@m_no_notes") }
        var title = arg(a, "title")
        if title.isEmpty { title = s.isEmpty || s == "links" ? noteName(c) : OT.trimC(s, "\"/#") }
        let ch: [Epub.Ch] = ps.map { Epub.Ch($0, Md.titleOf($0, textOf(c, $0)), ex(c, textOf(c, $0))) }
        return .share(name: Names.file(title) + ".epub", bytes: Epub.build(title, c.lang, arg(a, "author"), c.today, ch), mime: "application/epub+zip")
    }

    private static func exportCsv(_ c: Ctx, _ a: [String: String]) throws -> Out {
        let m: [String: String] = ["scope": arg(a, "scope"), "cols": arg(a, "cols"), "filter": arg(a, "filter"), "sort": arg(a, "sort")]
        let env = Env(c.vault, c.today, c.lang)
        var cols = try Views.cols(m)
        let paths: [String]
        do { paths = try Views.select(c.vault, m, env, Views.shown(cols)) }
        catch let e as FormulaError { return .fail("@m_bad_formula|" + Views.arg(e.message)) }
        if paths.isEmpty { return .msg("@m_no_notes") }
        if cols.isEmpty {
            var keys: [String] = []
            var seen = Set<TaskKit.K16>()
            for p in paths { for (k, _) in Fields.propList(c.vault, p) where seen.insert(TaskKit.K16(k)).inserted { keys.append(k) } }
            cols = try (["file.path"] + keys).map { try Views.parseCol($0) }
        }
        let dl = arg(a, "delim")
        let d: Character = dl == "semicolon" ? ";" : (dl == "tab" ? "\t" : ",")
        let head: [String] = cols.map { IX.starts($0.label, "@") ? c.tr($0.label) : $0.label }
        let rows: [[String]] = paths.map { p in cols.map { Fields.show(Views.cell($0, p, env)) } }
        let csv = "\u{FEFF}" + Csv.format([head] + rows, d)
        return .share(name: Names.file(scopeName(a)) + (d == "\t" ? ".tsv" : ".csv"), bytes: Data(csv.utf8), mime: d == "\t" ? "text/tab-separated-values" : "text/csv")
    }

    private static func exportIcs(_ c: Ctx, _ a: [String: String]) -> Out {
        let ps = VQuery.scope(c.vault, arg(a, "scope"))
        let dk = arg(a, "date").isEmpty ? "date" : arg(a, "date")
        let ek = arg(a, "end").isEmpty ? "end" : arg(a, "end")
        var events: [(String, String, String)] = []
        for p in ps {
            if c.vault.info(p) == nil { continue }
            let props = Fields.propList(c.vault, p)
            guard let sv = props.first(where: { TaskKit.eqIC($0.0, dk) }) else { continue }
            let s = KA.kstr(sv.1)
            if Iso.parse(s).0.isEmpty { continue }
            let e = props.first(where: { TaskKit.eqIC($0.0, ek) }).map { KA.kstr($0.1) } ?? ""
            events.append((Md.baseName(p), s, e))
        }
        var todos: [(String, String, Bool)] = []
        if yes(a, "tasks") {
            let inScope = Set(ps.map { TaskKit.K16($0) })
            for t in TaskParse.all(c.vault) where inScope.contains(TaskKit.K16(t.path)) {
                if let d = t.date { todos.append((t.desc, d, t.isDone)) }
            }
        }
        if events.isEmpty && todos.isEmpty { return .msg("@m_no_dates") }
        return .share(name: "calendar.ics", bytes: Data(Ics.build(events, todos, c.today, scopeName(a)).utf8), mime: "text/calendar")
    }

    private static func exportMarkdown(_ c: Ctx, _ a: [String: String]) -> Out {
        let ps = scopePaths(c, a)
        if ps.isEmpty { return .msg("@m_no_notes") }
        let keep = yes(a, "props")
        if ps.count == 1 { return share(Md.baseName(ps[0]), "md", Export.standard(ex(c, textOf(c, ps[0])), keep), "text/markdown") }
        return .share(name: "notes.zip", bytes: Zip.store(ps.map { Zip.text($0, Export.standard(ex(c, c.vault.text($0) ?? ""), keep)) }), mime: "application/zip")
    }

    private static func compileDraft(_ c: Ctx, _ a: [String: String]) -> Out {
        guard let idx = c.path else { return .fail("@m_no_note") }
        c.vault.put(idx, c.text)
        let (order, text) = Export.compile(c.vault, idx, yes(a, "titles"), TaskKit.toIntOrNull(arg(a, "shift")) ?? 0, arg(a, "sep"), c.today)
        if order.isEmpty { return .msg("@m_no_links") }
        let p = Names.free(c.vault, arg(a, "folder"), Names.file(Md.baseName(idx)))
        return .put(write: [(p, text)], open: p, msg: "@m_compiled|\(order.count)")
    }

    // ---------------- exporturi ----------------

    static func addExports(_ l: inout [Cmd]) {
        let scope: (Ctx) -> [Param] = { _ in [Param(key: "scope")] }
        glob(&l, "export_opml", "exp_opml", scope) { c, a in exportOpml(c, a) }
        note(&l, "export_html", "exp_html", noParams) { c, _ in
            let o = HtmlOut(c.vault, c.path, { _ in nil })
            let body = o.blocks(MdDoc.parse(ex(c, c.text))) + o.footnotes()
            return share(noteName(c), "html", page(noteName(c), c.lang, body), "text/html")
        }
        glob(&l, "export_site", "exp_site", scope) { c, a in
            let ps = VQuery.scope(c.vault, arg(a, "scope"))
            if ps.isEmpty { return .msg("@m_no_notes") }
            return .share(name: "site.zip", bytes: Zip.store(site(c.vault, ps, c.lang, scopeName(a, "\"/"))), mime: "application/zip")
        }
        note(&l, "export_slides", "exp_slides", noParams) { c, _ in
            share(noteName(c) + " slides", "html", Slides.html(ex(c, c.text), c.vault, c.path, noteName(c), c.lang), "text/html")
        }
        note(&l, "export_docx", "exp_docx", noParams) { c, _ in
            .share(name: Names.file(noteName(c)) + ".docx", bytes: Docx.build(ex(c, c.text), noteName(c), c.lang), mime: "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
        }
        glob(&l, "export_epub", "exp_epub", { _ in [Param(key: "scope"), Param(key: "title"), Param(key: "author")] }) { c, a in exportEpub(c, a) }
        note(&l, "export_latex", "exp_latex", noParams) { c, _ in
            share(noteName(c), "tex", Latex.document(ex(c, c.text), noteName(c), c.lang), "application/x-tex")
        }
        glob(&l, "export_csv", "exp_csv", { _ in
            [Param(key: "scope"), Param(key: "cols"), Param(key: "filter"), Param(key: "sort"), Param(key: "delim", def: "comma", choices: ["comma", "semicolon", "tab"])]
        }) { c, a in try exportCsv(c, a) }
        glob(&l, "export_json", "exp_json", { _ in [Param(key: "scope"), Param(key: "text", def: "yes", choices: YN.reversed())] }) { c, a in
            let ps = VQuery.scope(c.vault, arg(a, "scope"))
            if ps.isEmpty { return .msg("@m_no_notes") }
            return share(scopeName(a), "json", Export.json(c.vault, ps, yes(a, "text")), "application/json")
        }
        glob(&l, "export_ics", "exp_ics", { _ in
            [Param(key: "scope"), Param(key: "date", def: "date"), Param(key: "end", def: "end"), Param(key: "tasks", def: "yes", choices: YN.reversed())]
        }) { c, a in exportIcs(c, a) }
        note(&l, "export_txt", "exp_txt", noParams) { c, _ in share(noteName(c), "txt", VText.render(ex(c, c.text)), "text/plain") }
        glob(&l, "export_markdown", "exp_markdown", { _ in [Param(key: "scope"), Param(key: "props", def: "yes", choices: YN.reversed())] }) { c, a in
            exportMarkdown(c, a)
        }
        note(&l, "compile_draft", "compile", { _ in
            [Param(key: "titles", def: "yes", choices: YN.reversed()), Param(key: "shift", def: "0", choices: ["0", "1", "2", "3"]),
             Param(key: "sep", def: "rule", choices: ["none", "rule", "pagebreak"]), Param(key: "folder", def: "Compiled")]
        }) { c, a in compileDraft(c, a) }
    }
}
