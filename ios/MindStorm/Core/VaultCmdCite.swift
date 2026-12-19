import Foundation

// Portul Swift al CmdCite.kt: bibliografie — surse din BibTeX, citări `[@cheie]`, listă de referințe în patru stiluri, export `.bib`, verificări.

private func jrx(_ p: String) -> TaskKit.Rx { TaskKit.Rx(TaskKit.icu(p)) }

enum CmdCite {
    private static let YESNO: [String] = ["no", "yes"]
    private static let noParams: (Ctx) -> [Param] = { _ in [] }
    private static let blanks = jrx(#"\s+"#)
    private static let badName: Set<UInt16> = Set<UInt16>(["\\", "/", ":", "*", "?", "\"", "<", ">", "|"].map { (s: String) -> UInt16 in s.utf16.first! })

    private static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    private static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: run))
    }

    private static func arg(_ a: [String: String], _ k: String) -> String { TaskKit.trim(a[k] ?? "") }

    /// Numele de fișier al unei chei: `\ / : * ? " < > |` devin `_`.
    private static func fileName(_ key: String) -> String {
        String(decoding: key.utf16.map { (u: UInt16) -> UInt16 in badName.contains(u) ? 95 : u }, as: UTF16.self)
    }

    private static func contains(_ hay: String, _ w: String) -> Bool { w.isEmpty || hay.range(of: w, options: .literal) != nil }

    static func add(_ l: inout [Cmd]) {
        addImport(&l)
        addCite(&l)
        addLists(&l)
    }

    private static func addImport(_ l: inout [Cmd]) {
        glob(&l, "bib_import", "bib_import", { (_: Ctx) -> [Param] in [Param(key: "folder", def: "Sources")] }) { (c: Ctx, a: [String: String]) -> Out in
            if TaskKit.isBlank(c.clip) { return .fail("@m_no_clip") }
            let es = Bib.parse(c.clip)
            if es.isEmpty { return .fail("@m_import_none") }
            var have = Set<String>(Bib.sources(c.vault).keys)
            let folder = OT.trimC(arg(a, "folder"), "/")
            var w: [(String, String)] = []
            var skipped = 0
            for e in es {
                let p = (folder.isEmpty ? "" : folder + "/") + fileName(e.key) + ".md"
                if have.contains(e.key) || c.vault.text(p) != nil || w.contains(where: { (x: (String, String)) -> Bool in TaskKit.eq(x.0, p) }) {
                    skipped += 1
                    continue
                }
                have.insert(e.key)
                w.append((p, Bib.note(e)))
            }
            return .put(write: w, msg: "@m_bib_imported|\(w.count)|\(skipped)")
        }
    }

    private static func addCite(_ l: inout [Cmd]) {
        note(&l, "bib_cite", "bib_cite", { (_: Ctx) -> [Param] in
            [Param(key: "find"), Param(key: "mode", def: "pandoc", choices: ["pandoc", "intext"]), Param(key: "style", def: "apa", choices: Bib.styles)]
        }) { (c: Ctx, a: [String: String]) -> Out in
            let words: [String] = blanks.split(TaskKit.lower(arg(a, "find"))).filter { !$0.isEmpty }
            if words.isEmpty { return .fail("@m_no_find") }
            let es: [BibEntry] = OT.sorted(Bib.sources(c.vault).values.map { (x: (String, BibEntry)) -> BibEntry in x.1 }) { (p: BibEntry, q: BibEntry) -> Bool in TaskKit.cmp(p.key, q.key) < 0 }
            var found: BibEntry? = nil
            for e in es {
                let hay = TaskKit.lower(e.key + " " + e.f("author") + " " + e.f("title") + " " + e.f("year"))
                if words.allSatisfy({ (w: String) -> Bool in contains(hay, w) }) { found = e; break }
            }
            guard let hit = found else { return .fail("@m_bib_nomatch") }
            let st = arg(a, "style")
            let ins: String = arg(a, "mode") == "intext" ? Bib.inText(hit, st.isEmpty ? "apa" : st, 0) : "[@" + hit.key + "]"
            let chars = Array(c.text)
            let t = KU.sub(chars, 0, c.s) + ins + KU.sub(chars, c.e, chars.count)
            let pos = c.s + ins.count
            return .edit(t, pos, pos)
        }
    }

    private static func addLists(_ l: inout [Cmd]) {
        glob(&l, "bib_list", "bib_list", noParams) { (c: Ctx, _: [String: String]) -> Out in .show(Bib.listReport(c.vault)) }

        note(&l, "bib_bibliography", "bib_bibliography", { (_: Ctx) -> [Param] in
            [Param(key: "style", def: "apa", choices: Bib.styles), Param(key: "title", def: "References"), Param(key: "render", def: "no", choices: YESNO)]
        }) { (c: Ctx, a: [String: String]) -> Out in
            let st = arg(a, "style")
            let style = st.isEmpty ? "apa" : st
            if Bib.cited(c.text).isEmpty { return .fail("@m_bib_nocite") }
            let ti = arg(a, "title")
            let (t, missing) = Bib.apply(c.vault, c.text, style, ti.isEmpty ? "References" : ti, arg(a, "render") == "yes")
            if TaskKit.eq(t, c.text) { return .fail(missing.isEmpty ? "@m_nothing_changed" : "@m_bib_nomatch") }
            return .edit(t, min(c.s, t.count), min(c.e, t.count))
        }

        glob(&l, "bib_export", "bib_export", { (_: Ctx) -> [Param] in [Param(key: "scope", def: "all", choices: ["all", "cited"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let src = Bib.sources(c.vault)
            var es: [BibEntry] = []
            if arg(a, "scope") == "cited" && c.path != nil {
                for k in Bib.cited(c.text) { if let x = src[k] { es.append(x.1) } }
            } else {
                es = src.values.map { (x: (String, BibEntry)) -> BibEntry in x.1 }
            }
            if es.isEmpty { return .fail("@m_bib_none") }
            return .share(name: "library.bib", bytes: Data(Bib.toBib(es).utf8), mime: "application/x-bibtex")
        }

        glob(&l, "bib_check", "bib_check", noParams) { (c: Ctx, _: [String: String]) -> Out in .show(Bib.check(c.vault)) }
    }
}
