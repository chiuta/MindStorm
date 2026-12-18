import Foundation

// Portul Swift al CmdEdit.kt: comenzile de editare (tabele, titluri, liste, formatare, apeluri, cuprins, note de subsol,
// linii, linter, fragmente, date). Comenzile se adaugă cu instrucțiuni separate, în aceeași ordine ca în Kotlin.

enum CmdEdit {
    private static let noParams: (Ctx) -> [Param] = { _ in [] }

    private static func ed(_ e: Ed?, _ miss: String = "@m_no_table") -> Out {
        guard let x = e else { return .fail(miss) }
        return edited(x.text, x.s, x.e)
    }

    /// Rezultat de editare cu pozițiile limitate la text (în Swift „\r” urmat de „\n” e un singur caracter, deci aritmetica poate depăși cu 1).
    private static func edited(_ t: String, _ s: Int, _ e: Int) -> Out {
        let n = t.count
        return .edit(t, min(max(s, 0), n), min(max(e, 0), n))
    }

    /// Ca `toIntOrNull()` din Kotlin: număr în intervalul Int32, altfel nil.
    private static func int(_ s: String?) -> Int? {
        guard let t = s, let v = Int32(t) else { return nil }
        return Int(v)
    }

    private static func cmd(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    private static func wrapCmd(_ l: inout [Cmd], _ id: String, _ a: String, _ b: String? = nil) {
        cmd(&l, id, "format", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.wrap(c.text, c.s, c.e, a, b)) }
    }

    /// Pune un bloc de text pe linii proprii, la linia cursorului.
    private static func block(_ c: Ctx, _ ins: String) -> Ed {
        let ch = Array(c.text)
        let ls = Fmt.lineStart(c.text, c.s)
        let le = Fmt.lineEnd(c.text, c.s)
        if KU.isBlank(KU.sub(ch, ls, le)) {
            return Ed(KU.sub(ch, 0, ls) + ins + KU.sub(ch, le, ch.count), ls + ins.count, ls + ins.count)
        }
        return Ed(KU.sub(ch, 0, le) + "\n\n" + ins + KU.sub(ch, le, ch.count), le + 2 + ins.count, le + 2 + ins.count)
    }

    private static func atEnd(_ c: Ctx, _ t: String) -> Out {
        let p = min(c.s, t.count)
        return edited(t, p, p)
    }

    private static func selection(_ c: Ctx) -> String { KU.sub(Array(c.text), c.s, c.e) }

    /// Aplică `f` pe selecție, sau pe tot textul dacă nu există selecție.
    private static func scope(_ c: Ctx, _ f: (String) -> String) -> Out {
        if c.s == c.e { return atEnd(c, f(c.text)) }
        let ch = Array(c.text)
        let r = f(KU.sub(ch, c.s, c.e))
        return edited(KU.sub(ch, 0, c.s) + r + KU.sub(ch, c.e, ch.count), c.s, c.s + r.count)
    }

    static func add(_ l: inout [Cmd]) {
        addTables(&l)
        addStructure(&l)
        addFormat(&l)
        addLists(&l)
        addLines(&l)
        addLinks(&l)
        addInsert(&l)
    }

    // --- tabele
    private static func addTables(_ l: inout [Cmd]) {
        cmd(&l, "table_new", "tables", { _ in [Param(key: "rows", def: "2"), Param(key: "cols", def: "3")] }) { (c: Ctx, a: [String: String]) -> Out in
            let tbl = KU.trimEnd(Tables.empty(int(a["rows"]) ?? 2, int(a["cols"]) ?? 3), ["\n"])
            let e = block(c, tbl)
            return edited(e.text, e.s, e.e)
        }
        cmd(&l, "table_format", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Tables.format(c.text, c.s)) }
        cmd(&l, "table_row_add", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Tables.addRow(c.text, c.s, true)) }
        cmd(&l, "table_row_del", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Tables.delRow(c.text, c.s)) }
        cmd(&l, "table_row_up", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Tables.moveRow(c.text, c.s, -1)) }
        cmd(&l, "table_row_down", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Tables.moveRow(c.text, c.s, 1)) }
        cmd(&l, "table_col_add", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Tables.addCol(c.text, c.s, true)) }
        cmd(&l, "table_col_del", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Tables.delCol(c.text, c.s)) }
        cmd(&l, "table_align", "tables", { _ in [Param(key: "align", def: "l", choices: ["l", "c", "r", "n"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let al: Character = (a["align"] ?? "l").first ?? "l"
            return ed(Tables.setAlign(c.text, c.s, al))
        }
        cmd(&l, "table_sort", "tables", { _ in [Param(key: "col", def: "1"), Param(key: "order", def: "asc", choices: ["asc", "desc"])] }) { (c: Ctx, a: [String: String]) -> Out in
            ed(Tables.sort(c.text, c.s, (int(a["col"]) ?? 1) - 1, a["order"] == "desc"))
        }
        cmd(&l, "table_transpose", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Tables.transpose(c.text, c.s)) }
        cmd(&l, "table_from_csv", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let src: String = c.s != c.e ? selection(c) : c.clip
            guard let t = Tables.fromCsv(src) else { return .fail("@m_no_csv") }
            let body = KU.trimEnd(t, ["\n"])
            if c.s != c.e {
                let ch = Array(c.text)
                return edited(KU.sub(ch, 0, c.s) + body + KU.sub(ch, c.e, ch.count), c.s, c.s + body.count)
            }
            let e = block(c, body)
            return edited(e.text, e.s, e.e)
        }
        cmd(&l, "table_to_csv", "tables", noParams) { (c: Ctx, _: [String: String]) -> Out in
            guard let s = Tables.toCsv(c.text, c.s) else { return .fail("@m_no_table") }
            return .clip(s, "@m_copied")
        }
    }

    // --- cuprins, numerotare, note de subsol, apeluri
    private static func addStructure(_ l: inout [Cmd]) {
        cmd(&l, "toc", "toc", { _ in [Param(key: "levels", def: "3"), Param(key: "style", def: "wiki", choices: ["wiki", "md"])] }) { (c: Ctx, a: [String: String]) -> Out in
            ed(Fmt.toc(c.text, c.s, int(a["levels"]) ?? 3, a["style"] ?? "wiki"), "@m_no_headings")
        }
        cmd(&l, "heads_number", "numhead", noParams) { (c: Ctx, _: [String: String]) -> Out in atEnd(c, Fmt.numberHeadings(c.text)) }
        cmd(&l, "heads_unnumber", "numhead", noParams) { (c: Ctx, _: [String: String]) -> Out in atEnd(c, Fmt.numberHeadings(c.text, true)) }
        cmd(&l, "fn_new", "footnotes", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.footnoteNew(c.text, c.s, c.e)) }
        cmd(&l, "fn_renumber", "footnotes", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let t = Fmt.footnotesRenumber(c.text)
            return edited(t, t.count, t.count)
        }
        cmd(&l, "fn_inline", "footnotes", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let t = Fmt.inlineFootnotes(c.text)
            return edited(t, t.count, t.count)
        }
        cmd(&l, "callout", "callouts", { _ in [Param(key: "type", def: "note", choices: Fmt.calloutTypes), Param(key: "title", def: ""), Param(key: "fold", def: "", choices: ["", "+", "-"])] }) { (c: Ctx, a: [String: String]) -> Out in
            ed(Fmt.callout(c.text, c.s, c.e, a["type"] ?? "note", a["title"] ?? "", a["fold"] ?? ""))
        }
        cmd(&l, "callout_remove", "callouts", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.unCallout(c.text, c.s, c.e)) }
    }

    // --- formatare
    private static func addFormat(_ l: inout [Cmd]) {
        wrapCmd(&l, "bold", "**")
        wrapCmd(&l, "italic", "*")
        wrapCmd(&l, "strike", "~~")
        wrapCmd(&l, "highlight", "==")
        wrapCmd(&l, "code", "`")
        wrapCmd(&l, "comment", "%%")
        wrapCmd(&l, "math", "$")
        wrapCmd(&l, "underline", "<u>", "</u>")
        wrapCmd(&l, "sub", "<sub>", "</sub>")
        wrapCmd(&l, "sup", "<sup>", "</sup>")
        wrapCmd(&l, "wikilink", "[[", "]]")
        cmd(&l, "mdlink", "format", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let ch = Array(c.text)
            let ins = "[" + KU.sub(ch, c.s, c.e) + "]()"
            let nt = KU.sub(ch, 0, c.s) + ins + KU.sub(ch, c.e, ch.count)
            let pos = c.s + ins.count - 1
            return edited(nt, pos, pos)
        }
        cmd(&l, "clear_format", "format", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.clearFormat(c.text, c.s, c.e)) }
    }

    // --- liste, citate, titluri, cod, linter, ghilimele
    private static func addLists(_ l: inout [Cmd]) {
        cmd(&l, "list_bullet", "lists", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.toggleList(c.text, c.s, c.e, "bullet")) }
        cmd(&l, "list_number", "lists", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.toggleList(c.text, c.s, c.e, "number")) }
        cmd(&l, "list_check", "lists", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.toggleList(c.text, c.s, c.e, "check")) }
        cmd(&l, "quote", "lists", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.toggleQuote(c.text, c.s, c.e)) }
        cmd(&l, "heading", "lists", { _ in [Param(key: "level", def: "2", choices: ["0", "1", "2", "3", "4", "5", "6"])] }) { (c: Ctx, a: [String: String]) -> Out in
            ed(Fmt.setHeading(c.text, c.s, c.e, int(a["level"]) ?? 2))
        }
        cmd(&l, "heading_up", "lists", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.shiftHeading(c.text, c.s, c.e, -1)) }
        cmd(&l, "heading_down", "lists", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.shiftHeading(c.text, c.s, c.e, 1)) }
        cmd(&l, "codeblock", "lists", { _ in [Param(key: "lang", def: "")] }) { (c: Ctx, a: [String: String]) -> Out in ed(Fmt.codeBlock(c.text, c.s, c.e, a["lang"] ?? "")) }
        cmd(&l, "rule", "lists", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(Fmt.horizontalRule(c.text, c.s)) }

        // --- linter, ghilimele
        cmd(&l, "lint", "linter", noParams) { (c: Ctx, _: [String: String]) -> Out in atEnd(c, TextOps.lint(c.text)) }
        cmd(&l, "typo", "smart_typo", noParams) { (c: Ctx, _: [String: String]) -> Out in atEnd(c, TextOps.typography(c.text, c.lang)) }
        cmd(&l, "typo_straight", "smart_typo", noParams) { (c: Ctx, _: [String: String]) -> Out in atEnd(c, TextOps.typography(c.text, c.lang, true)) }
    }

    // --- linii și litere
    private static func addLines(_ l: inout [Cmd]) {
        cmd(&l, "lines_sort", "lines", { _ in [Param(key: "order", def: "asc", choices: ["asc", "desc"])] }) { (c: Ctx, a: [String: String]) -> Out in
            ed(TextOps.sortLines(c.text, c.s, c.e, a["order"] == "desc"))
        }
        cmd(&l, "lines_unique", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.uniqueLines(c.text, c.s, c.e)) }
        cmd(&l, "lines_reverse", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.reverseLines(c.text, c.s, c.e)) }
        cmd(&l, "lines_join", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.joinLines(c.text, c.s, c.e)) }
        cmd(&l, "lines_split", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.splitSentences(c.text, c.s, c.e)) }
        cmd(&l, "lines_dup", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.duplicateLine(c.text, c.s, c.e)) }
        cmd(&l, "lines_del", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.deleteLine(c.text, c.s, c.e)) }
        cmd(&l, "lines_trim", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.trimLines(c.text, c.s, c.e)) }
        cmd(&l, "lines_blank", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.removeBlank(c.text, c.s, c.e)) }
        cmd(&l, "case_upper", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.changeCase(c.text, c.s, c.e, "upper")) }
        cmd(&l, "case_lower", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.changeCase(c.text, c.s, c.e, "lower")) }
        cmd(&l, "case_title", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.changeCase(c.text, c.s, c.e, "title")) }
        cmd(&l, "case_sentence", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in ed(TextOps.changeCase(c.text, c.s, c.e, "sentence")) }
        cmd(&l, "wrap", "lines", { _ in [Param(key: "width", def: "80")] }) { (c: Ctx, a: [String: String]) -> Out in
            let w = min(max(int(a["width"]) ?? 80, 20), 400)
            return reflowCmd(c, w)
        }
        cmd(&l, "unwrap", "lines", noParams) { (c: Ctx, _: [String: String]) -> Out in reflowCmd(c, nil) }
    }

    private static func reflowCmd(_ c: Ctx, _ w: Int?) -> Out {
        if c.s == c.e {
            return edited(TextOps.reflow(c.text, w), 0, 0)
        }
        let ch = Array(c.text)
        let (x, y) = Fmt.block(c.text, c.s, c.e)
        let r = TextOps.reflow(KU.sub(ch, x, y), w)
        return edited(KU.sub(ch, 0, x) + r + KU.sub(ch, y, ch.count), x, x + r.count)
    }

    // --- legături
    private static func addLinks(_ l: inout [Cmd]) {
        cmd(&l, "links_to_md", "convert_links", noParams) { (c: Ctx, _: [String: String]) -> Out in scope(c) { Fmt.wikiToMd($0) } }
        cmd(&l, "links_to_wiki", "convert_links", noParams) { (c: Ctx, _: [String: String]) -> Out in scope(c) { Fmt.mdToWiki($0) } }
        cmd(&l, "links_url", "convert_links", noParams) { (c: Ctx, _: [String: String]) -> Out in scope(c) { Fmt.linkUrls($0) } }
    }

    // --- fragmente și date
    private static func isSnippetPath(_ p: String) -> Bool { p.hasPrefix("Snippets/") || p.hasPrefix("Templates/") }

    private static func addInsert(_ l: inout [Cmd]) {
        cmd(&l, "snippet", "snippets", { (c: Ctx) -> [Param] in
            let names: [String] = c.vault.paths.filter { isSnippetPath($0) }.map { Md.baseName($0) }
            return [Param(key: "name", def: names.first ?? "", choices: names)]
        }) { (c: Ctx, a: [String: String]) -> Out in
            let want: String? = a["name"]
            let p: String? = c.vault.paths.first { isSnippetPath($0) && Md.baseName($0) == want }
            guard let path = p, let tpl = c.vault.text(path) else { return .fail("@m_no_snippet") }
            let ch = Array(c.text)
            let (body, cur) = Snip.expand(Md.body(tpl), Md.baseName(c.path ?? ""), c.today, c.time, c.lang, KU.sub(ch, c.s, c.e), c.clip)
            let nt = KU.sub(ch, 0, c.s) + body + KU.sub(ch, c.e, ch.count)
            let pos = c.s + (cur ?? body.count)
            return edited(nt, pos, pos)
        }
        cmd(&l, "date_insert", "dates", { _ in [Param(key: "when", def: "today"), Param(key: "format", def: "YYYY-MM-DD")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let d = DateX.natural(a["when"] ?? "today", c.today) else { return .fail("@m_bad_date") }
            let s = DateX.format(d, a["format"] ?? "YYYY-MM-DD", c.time, c.lang)
            let e = Fmt.insert(c.text, c.s, c.e, s)
            return edited(e.text, e.s, e.e)
        }
        cmd(&l, "time_insert", "dates", { _ in [Param(key: "format", def: "HH:mm")] }) { (c: Ctx, a: [String: String]) -> Out in
            let e = Fmt.insert(c.text, c.s, c.e, DateX.format(c.today, a["format"] ?? "HH:mm", c.time, c.lang))
            return edited(e.text, e.s, e.e)
        }
        cmd(&l, "date_convert", "dates", { _ in [Param(key: "format", def: "YYYY-MM-DD")] }) { (c: Ctx, a: [String: String]) -> Out in
            let phrase: String = c.s != c.e ? selection(c) : ""
            guard let d = DateX.natural(phrase, c.today) else { return .fail("@m_bad_date") }
            let s = DateX.format(d, a["format"] ?? "YYYY-MM-DD", c.time, c.lang)
            let ch = Array(c.text)
            return edited(KU.sub(ch, 0, c.s) + s + KU.sub(ch, c.e, ch.count), c.s, c.s + s.count)
        }
    }
}
