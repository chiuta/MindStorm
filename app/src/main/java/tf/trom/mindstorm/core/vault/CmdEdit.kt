package tf.trom.mindstorm.core.vault

/** Comenzile de editare: tabele, titluri, liste, formatare, apeluri, cuprins, note de subsol, linii, linter, fragmente, date. */
private val noParams: (Ctx) -> List<Param> = { emptyList() }

object CmdEdit {
    private fun ed(e: Ed?, miss: String = "@m_no_table"): Out = if (e == null) Out.Fail(miss) else Out.Edit(e.text, e.s, e.e)

    private fun cmd(l: MutableList<Cmd>, id: String, opt: String, params: (Ctx) -> List<Param>, run: (Ctx, Map<String, String>) -> Out) {
        l.add(Cmd(id, opt, true, params, run))
    }

    private fun wrapCmd(l: MutableList<Cmd>, id: String, a: String, b: String = a) {
        cmd(l, id, "format", noParams) { c, _ -> ed(Fmt.wrap(c.text, c.s, c.e, a, b)) }
    }

    /** Pune un bloc de text pe linii proprii, la linia cursorului. */
    private fun block(c: Ctx, ins: String): Ed {
        val ls = Fmt.lineStart(c.text, c.s)
        val le = Fmt.lineEnd(c.text, c.s)
        val blank = c.text.substring(ls, le).isBlank()
        return if (blank) Ed(c.text.substring(0, ls) + ins + c.text.substring(le), ls + ins.length, ls + ins.length)
        else Ed(c.text.substring(0, le) + "\n\n" + ins + c.text.substring(le), le + 2 + ins.length, le + 2 + ins.length)
    }

    fun add(l: MutableList<Cmd>) {
        // --- tabele
        cmd(l, "table_new", "tables", { listOf(Param("rows", "2"), Param("cols", "3")) }) { c, a ->
            val e = block(c, Tables.empty(a["rows"]?.toIntOrNull() ?: 2, a["cols"]?.toIntOrNull() ?: 3).trimEnd('\n'))
            Out.Edit(e.text, e.s, e.e)
        }
        cmd(l, "table_format", "tables", noParams) { c, _ -> ed(Tables.format(c.text, c.s)) }
        cmd(l, "table_row_add", "tables", noParams) { c, _ -> ed(Tables.addRow(c.text, c.s, true)) }
        cmd(l, "table_row_del", "tables", noParams) { c, _ -> ed(Tables.delRow(c.text, c.s)) }
        cmd(l, "table_row_up", "tables", noParams) { c, _ -> ed(Tables.moveRow(c.text, c.s, -1)) }
        cmd(l, "table_row_down", "tables", noParams) { c, _ -> ed(Tables.moveRow(c.text, c.s, 1)) }
        cmd(l, "table_col_add", "tables", noParams) { c, _ -> ed(Tables.addCol(c.text, c.s, true)) }
        cmd(l, "table_col_del", "tables", noParams) { c, _ -> ed(Tables.delCol(c.text, c.s)) }
        cmd(l, "table_align", "tables", { listOf(Param("align", "l", listOf("l", "c", "r", "n"))) }) { c, a -> ed(Tables.setAlign(c.text, c.s, (a["align"] ?: "l").firstOrNull() ?: 'l')) }
        cmd(l, "table_sort", "tables", { listOf(Param("col", "1"), Param("order", "asc", listOf("asc", "desc"))) }) { c, a ->
            ed(Tables.sort(c.text, c.s, (a["col"]?.toIntOrNull() ?: 1) - 1, a["order"] == "desc"))
        }
        cmd(l, "table_transpose", "tables", noParams) { c, _ -> ed(Tables.transpose(c.text, c.s)) }
        cmd(l, "table_from_csv", "tables", noParams) { c, _ ->
            val src = if (c.s != c.e) c.text.substring(c.s, c.e) else c.clip
            val t = Tables.fromCsv(src)
            if (t == null) Out.Fail("@m_no_csv") else if (c.s != c.e) {
                val nt = c.text.substring(0, c.s) + t.trimEnd('\n') + c.text.substring(c.e)
                Out.Edit(nt, c.s, c.s + t.trimEnd('\n').length)
            } else { val e = block(c, t.trimEnd('\n')); Out.Edit(e.text, e.s, e.e) }
        }
        cmd(l, "table_to_csv", "tables", noParams) { c, _ -> val s = Tables.toCsv(c.text, c.s); if (s == null) Out.Fail("@m_no_table") else Out.Clip(s, "@m_copied") }

        // --- cuprins, numerotare, note de subsol, apeluri
        cmd(l, "toc", "toc", { listOf(Param("levels", "3"), Param("style", "wiki", listOf("wiki", "md"))) }) { c, a ->
            ed(Fmt.toc(c.text, c.s, a["levels"]?.toIntOrNull() ?: 3, a["style"] ?: "wiki"), "@m_no_headings")
        }
        cmd(l, "heads_number", "numhead", noParams) { c, _ -> val t = Fmt.numberHeadings(c.text); Out.Edit(t, c.s.coerceAtMost(t.length), c.s.coerceAtMost(t.length)) }
        cmd(l, "heads_unnumber", "numhead", noParams) { c, _ -> val t = Fmt.numberHeadings(c.text, true); Out.Edit(t, c.s.coerceAtMost(t.length), c.s.coerceAtMost(t.length)) }
        cmd(l, "fn_new", "footnotes", noParams) { c, _ -> ed(Fmt.footnoteNew(c.text, c.s, c.e)) }
        cmd(l, "fn_renumber", "footnotes", noParams) { c, _ -> val t = Fmt.footnotesRenumber(c.text); Out.Edit(t, t.length, t.length) }
        cmd(l, "fn_inline", "footnotes", noParams) { c, _ -> val t = Fmt.inlineFootnotes(c.text); Out.Edit(t, t.length, t.length) }
        cmd(l, "callout", "callouts", { listOf(Param("type", "note", Fmt.calloutTypes), Param("title", ""), Param("fold", "", listOf("", "+", "-"))) }) { c, a ->
            ed(Fmt.callout(c.text, c.s, c.e, a["type"] ?: "note", a["title"] ?: "", a["fold"] ?: ""))
        }
        cmd(l, "callout_remove", "callouts", noParams) { c, _ -> ed(Fmt.unCallout(c.text, c.s, c.e)) }

        // --- formatare
        wrapCmd(l, "bold", "**"); wrapCmd(l, "italic", "*"); wrapCmd(l, "strike", "~~"); wrapCmd(l, "highlight", "==")
        wrapCmd(l, "code", "`"); wrapCmd(l, "comment", "%%"); wrapCmd(l, "math", "$")
        wrapCmd(l, "underline", "<u>", "</u>"); wrapCmd(l, "sub", "<sub>", "</sub>"); wrapCmd(l, "sup", "<sup>", "</sup>")
        wrapCmd(l, "wikilink", "[[", "]]")
        cmd(l, "mdlink", "format", noParams) { c, _ ->
            val sel = c.text.substring(c.s, c.e)
            val ins = "[" + sel + "]()"
            val nt = c.text.substring(0, c.s) + ins + c.text.substring(c.e)
            val pos = c.s + ins.length - 1
            Out.Edit(nt, pos, pos)
        }
        cmd(l, "clear_format", "format", noParams) { c, _ -> ed(Fmt.clearFormat(c.text, c.s, c.e)) }

        // --- liste, citate, titluri, cod
        cmd(l, "list_bullet", "lists", noParams) { c, _ -> ed(Fmt.toggleList(c.text, c.s, c.e, "bullet")) }
        cmd(l, "list_number", "lists", noParams) { c, _ -> ed(Fmt.toggleList(c.text, c.s, c.e, "number")) }
        cmd(l, "list_check", "lists", noParams) { c, _ -> ed(Fmt.toggleList(c.text, c.s, c.e, "check")) }
        cmd(l, "quote", "lists", noParams) { c, _ -> ed(Fmt.toggleQuote(c.text, c.s, c.e)) }
        cmd(l, "heading", "lists", { listOf(Param("level", "2", listOf("0", "1", "2", "3", "4", "5", "6"))) }) { c, a -> ed(Fmt.setHeading(c.text, c.s, c.e, a["level"]?.toIntOrNull() ?: 2)) }
        cmd(l, "heading_up", "lists", noParams) { c, _ -> ed(Fmt.shiftHeading(c.text, c.s, c.e, -1)) }
        cmd(l, "heading_down", "lists", noParams) { c, _ -> ed(Fmt.shiftHeading(c.text, c.s, c.e, 1)) }
        cmd(l, "codeblock", "lists", { listOf(Param("lang", "")) }) { c, a -> ed(Fmt.codeBlock(c.text, c.s, c.e, a["lang"] ?: "")) }
        cmd(l, "rule", "lists", noParams) { c, _ -> ed(Fmt.horizontalRule(c.text, c.s)) }

        // --- linter, ghilimele
        cmd(l, "lint", "linter", noParams) { c, _ -> val t = TextOps.lint(c.text); Out.Edit(t, c.s.coerceAtMost(t.length), c.s.coerceAtMost(t.length)) }
        cmd(l, "typo", "smart_typo", noParams) { c, _ -> val t = TextOps.typography(c.text, c.lang); Out.Edit(t, c.s.coerceAtMost(t.length), c.s.coerceAtMost(t.length)) }
        cmd(l, "typo_straight", "smart_typo", noParams) { c, _ -> val t = TextOps.typography(c.text, c.lang, true); Out.Edit(t, c.s.coerceAtMost(t.length), c.s.coerceAtMost(t.length)) }

        // --- linii și litere
        cmd(l, "lines_sort", "lines", { listOf(Param("order", "asc", listOf("asc", "desc"))) }) { c, a -> ed(TextOps.sortLines(c.text, c.s, c.e, a["order"] == "desc")) }
        cmd(l, "lines_unique", "lines", noParams) { c, _ -> ed(TextOps.uniqueLines(c.text, c.s, c.e)) }
        cmd(l, "lines_reverse", "lines", noParams) { c, _ -> ed(TextOps.reverseLines(c.text, c.s, c.e)) }
        cmd(l, "lines_join", "lines", noParams) { c, _ -> ed(TextOps.joinLines(c.text, c.s, c.e)) }
        cmd(l, "lines_split", "lines", noParams) { c, _ -> ed(TextOps.splitSentences(c.text, c.s, c.e)) }
        cmd(l, "lines_dup", "lines", noParams) { c, _ -> ed(TextOps.duplicateLine(c.text, c.s, c.e)) }
        cmd(l, "lines_del", "lines", noParams) { c, _ -> ed(TextOps.deleteLine(c.text, c.s, c.e)) }
        cmd(l, "lines_trim", "lines", noParams) { c, _ -> ed(TextOps.trimLines(c.text, c.s, c.e)) }
        cmd(l, "lines_blank", "lines", noParams) { c, _ -> ed(TextOps.removeBlank(c.text, c.s, c.e)) }
        cmd(l, "case_upper", "lines", noParams) { c, _ -> ed(TextOps.changeCase(c.text, c.s, c.e, "upper")) }
        cmd(l, "case_lower", "lines", noParams) { c, _ -> ed(TextOps.changeCase(c.text, c.s, c.e, "lower")) }
        cmd(l, "case_title", "lines", noParams) { c, _ -> ed(TextOps.changeCase(c.text, c.s, c.e, "title")) }
        cmd(l, "case_sentence", "lines", noParams) { c, _ -> ed(TextOps.changeCase(c.text, c.s, c.e, "sentence")) }
        cmd(l, "wrap", "lines", { listOf(Param("width", "80")) }) { c, a ->
            val w = (a["width"]?.toIntOrNull() ?: 80).coerceIn(20, 400)
            if (c.s == c.e) { val t = TextOps.reflow(c.text, w); Out.Edit(t, 0, 0) } else {
                val (x, y) = Fmt.block(c.text, c.s, c.e)
                val r = TextOps.reflow(c.text.substring(x, y), w)
                Out.Edit(c.text.substring(0, x) + r + c.text.substring(y), x, x + r.length)
            }
        }
        cmd(l, "unwrap", "lines", noParams) { c, _ ->
            if (c.s == c.e) { val t = TextOps.reflow(c.text, null); Out.Edit(t, 0, 0) } else {
                val (x, y) = Fmt.block(c.text, c.s, c.e)
                val r = TextOps.reflow(c.text.substring(x, y), null)
                Out.Edit(c.text.substring(0, x) + r + c.text.substring(y), x, x + r.length)
            }
        }

        // --- legături
        fun scope(c: Ctx, f: (String) -> String): Out {
            if (c.s == c.e) { val t = f(c.text); return Out.Edit(t, c.s.coerceAtMost(t.length), c.s.coerceAtMost(t.length)) }
            val r = f(c.text.substring(c.s, c.e))
            return Out.Edit(c.text.substring(0, c.s) + r + c.text.substring(c.e), c.s, c.s + r.length)
        }
        cmd(l, "links_to_md", "convert_links", noParams) { c, _ -> scope(c) { Fmt.wikiToMd(it) } }
        cmd(l, "links_to_wiki", "convert_links", noParams) { c, _ -> scope(c) { Fmt.mdToWiki(it) } }
        cmd(l, "links_url", "convert_links", noParams) { c, _ -> scope(c) { Fmt.linkUrls(it) } }

        // --- fragmente și date
        cmd(l, "snippet", "snippets", { c ->
            val names = c.vault.paths.filter { it.startsWith("Snippets/") || it.startsWith("Templates/") }.map { Md.baseName(it) }
            listOf(Param("name", names.firstOrNull() ?: "", names))
        }) { c, a ->
            val p = c.vault.paths.firstOrNull { (it.startsWith("Snippets/") || it.startsWith("Templates/")) && Md.baseName(it) == a["name"] }
            val tpl = if (p == null) null else c.vault.text(p)
            if (tpl == null) Out.Fail("@m_no_snippet") else {
                val (body, cur) = Snip.expand(Md.body(tpl), Md.baseName(c.path ?: ""), c.today, c.time, c.lang, c.text.substring(c.s, c.e), c.clip)
                val nt = c.text.substring(0, c.s) + body + c.text.substring(c.e)
                val pos = c.s + (cur ?: body.length)
                Out.Edit(nt, pos, pos)
            }
        }
        cmd(l, "date_insert", "dates", { listOf(Param("when", "today"), Param("format", "YYYY-MM-DD")) }) { c, a ->
            val d = DateX.natural(a["when"] ?: "today", c.today)
            if (d == null) Out.Fail("@m_bad_date") else {
                val s = DateX.format(d, a["format"] ?: "YYYY-MM-DD", c.time, c.lang)
                val e = Fmt.insert(c.text, c.s, c.e, s)
                Out.Edit(e.text, e.s, e.e)
            }
        }
        cmd(l, "time_insert", "dates", { listOf(Param("format", "HH:mm")) }) { c, a ->
            val e = Fmt.insert(c.text, c.s, c.e, DateX.format(c.today, a["format"] ?: "HH:mm", c.time, c.lang))
            Out.Edit(e.text, e.s, e.e)
        }
        cmd(l, "date_convert", "dates", { listOf(Param("format", "YYYY-MM-DD")) }) { c, a ->
            val phrase = if (c.s != c.e) c.text.substring(c.s, c.e) else ""
            val d = DateX.natural(phrase, c.today)
            if (d == null) Out.Fail("@m_bad_date") else {
                val s = DateX.format(d, a["format"] ?: "YYYY-MM-DD", c.time, c.lang)
                Out.Edit(c.text.substring(0, c.s) + s + c.text.substring(c.e), c.s, c.s + s.length)
            }
        }
    }
}
