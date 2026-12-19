import XCTest
@testable import MindStorm

/// Oglinda lui app/src/test/java/tf/trom/mindstorm/EditTest.kt (17 teste) + verificarea listei de comenzi.
final class EditTests: XCTestCase {
    private let today = "2026-12-19"

    private func lines(_ s: String) -> [String] { s.components(separatedBy: "\n") }
    private func iso(_ d: String) -> [Int] { let w = DateX.isoWeek(d); return [w.0, w.1] }
    private func edit(_ o: Out) -> (text: String, s: Int, e: Int)? {
        if case .edit(let t, let s, let e) = o { return (t, s, e) }
        return nil
    }
    private func isFail(_ o: Out) -> Bool { if case .fail = o { return true }; return false }

    func testDateMath() {
        XCTAssertEqual(DateX.epochDay(1970, 1, 1), 0)
        let c = DateX.civil(DateX.epochDay(2026, 12, 19))
        XCTAssertEqual([c.y, c.m, c.d], [2026, 12, 19])
        XCTAssertEqual(DateX.weekday(today), 6)          // sâmbătă
        XCTAssertEqual(iso(today), [2026, 51])
        XCTAssertEqual(iso("2027-01-01"), [2026, 53])
        XCTAssertEqual(iso("2024-12-30"), [2025, 1])
        XCTAssertEqual(DateX.addMonths("2026-01-31", 1), "2026-02-28")
        XCTAssertEqual(DateX.addDays(today, 14), "2027-01-02")
        XCTAssertNil(DateX.parse("2026-02-30"))
        XCTAssertEqual(DateX.quarter(today), 4)
    }

    func testDateFormat() {
        XCTAssertEqual(DateX.format(today, "dddd, D MMMM YYYY"), "Saturday, 19 December 2026")
        XCTAssertEqual(DateX.format(today, "dddd, D MMMM YYYY", "00:00", "ro"), "sâmbătă, 19 decembrie 2026")
        XCTAssertEqual(DateX.format(today, "YYYY-[W]ww"), "2026-W51")
        XCTAssertEqual(DateX.format(today, "YYYY-[Q]Q"), "2026-Q4")
        XCTAssertEqual(DateX.format(today, "DD.MM.YY HH:mm", "09:05"), "19.12.26 09:05")
        XCTAssertEqual(DateX.format(today, "Do"), "19th")
        XCTAssertEqual(DateX.format(today, "h:mm A", "15:07"), "3:07 PM")
    }

    func testNaturalDates() {
        let n = { (p: String) -> String? in DateX.natural(p, self.today) }
        XCTAssertEqual(n("tomorrow"), "2026-12-20"); XCTAssertEqual(n("mâine"), "2026-12-20")
        XCTAssertEqual(n("yesterday"), "2026-12-18"); XCTAssertEqual(n("ieri"), "2026-12-18")
        XCTAssertEqual(n("next friday"), "2026-12-25"); XCTAssertEqual(n("vineri"), "2026-12-25")
        XCTAssertEqual(n("last monday"), "2026-12-14"); XCTAssertEqual(n("luni"), "2026-12-21")
        XCTAssertEqual(n("in 3 days"), "2026-12-22"); XCTAssertEqual(n("peste 2 zile"), "2026-12-21")
        XCTAssertEqual(n("+2w"), "2027-01-02"); XCTAssertEqual(n("-1w"), "2026-12-12")
        XCTAssertEqual(n("end of month"), "2026-12-31"); XCTAssertEqual(n("sfârșitul anului"), "2026-12-31")
        XCTAssertEqual(n("25.12.2026"), "2026-12-25"); XCTAssertEqual(n("1 week ago"), "2026-12-12")
        XCTAssertEqual(n("vineri viitoare"), "2026-12-25")
        XCTAssertNil(n("blah"))
    }

    func testWrapAndToggle() {
        XCTAssertEqual(Fmt.wrap("a bold b", 2, 6, "**").text, "a **bold** b")
        XCTAssertEqual(Fmt.wrap("a **bold** b", 4, 8, "**").text, "a bold b")        // în afara semnelor
        XCTAssertEqual(Fmt.wrap("a **bold** b", 2, 10, "**").text, "a bold b")       // cu semnele selectate
        let e = Fmt.wrap("ab", 1, 1, "*")
        XCTAssertEqual(e.text, "a**b"); XCTAssertEqual(e.s, 2)
        XCTAssertEqual(Fmt.wrap("**x**", 0, 5, "*").text, "***x***")               // italic peste bold
        XCTAssertEqual(Fmt.setHeading("T", 0, 1, 1).text, "# T")
        XCTAssertEqual(Fmt.shiftHeading("# T", 0, 3, 1).text, "## T")
        XCTAssertEqual(Fmt.setHeading("### T", 0, 5, 0).text, "T")
    }

    func testLists() {
        XCTAssertEqual(Fmt.toggleList("a\nb", 0, 3, "bullet").text, "- a\n- b")
        XCTAssertEqual(Fmt.toggleList("- a\n- b", 0, 7, "bullet").text, "a\nb")
        XCTAssertEqual(Fmt.toggleList("- a\n- b", 0, 7, "number").text, "1. a\n2. b")
        XCTAssertEqual(Fmt.toggleList("a\n\nb", 0, 4, "check").text, "- [ ] a\n\n- [ ] b")
        XCTAssertEqual(Fmt.toggleQuote("a\nb", 0, 3).text, "> a\n> b")
        XCTAssertEqual(Fmt.toggleQuote("> a\n> b", 0, 7).text, "a\nb")
    }

    func testCalloutTocNumbers() {
        XCTAssertEqual(Fmt.callout("text", 0, 4, "tip", "Idee", "-").text, "> [!tip]- Idee\n> text")
        XCTAssertEqual(Fmt.unCallout("> [!tip]- Idee\n> text", 0, 21).text, "text")
        let t = "# Titlu\n\n## A\n\n### A1\n\n## B\n"
        let toc = Fmt.toc(t, 0, 3, "wiki")!
        XCTAssertTrue(toc.text.hasPrefix("<!-- toc -->\n- [[#A]]\n  - [[#A1]]\n- [[#B]]\n<!-- /toc -->\n"))
        let again = Fmt.toc(toc.text, 0, 2, "wiki")!                                // actualizează blocul existent
        XCTAssertTrue(again.text.contains("- [[#A]]\n- [[#B]]\n<!-- /toc -->") && !again.text.contains("A1]]"))
        XCTAssertEqual(lines(Fmt.toc("# T\n## A\n", 0, 3, "md")!.text)[1], "- [A](#a)")
        XCTAssertNil(Fmt.toc("fără titluri", 0))
        XCTAssertEqual(Fmt.numberHeadings(t), "# Titlu\n\n## 1 A\n\n### 1.1 A1\n\n## 2 B\n")
        XCTAssertEqual(Fmt.numberHeadings(Fmt.numberHeadings(t), true), t)
        XCTAssertEqual(Fmt.numberHeadings(Fmt.numberHeadings(t)), Fmt.numberHeadings(t))
    }

    func testFootnotes() {
        let e = Fmt.footnoteNew("Text aici.", 4, 4)
        XCTAssertEqual(e.text, "Text[^1] aici.\n\n[^1]: ")
        let e2 = Fmt.footnoteNew(e.text + "nota", 0, 0)
        XCTAssertTrue(e2.text.hasSuffix("[^1]: nota\n[^2]: "))
        let t = "A[^b] și B[^a].\n\n[^a]: Prima\n[^b]: A doua\n"
        XCTAssertEqual(Fmt.footnotesRenumber(t), "A[^1] și B[^2].\n\n[^1]: A doua\n[^2]: Prima\n")
        XCTAssertEqual(Fmt.inlineFootnotes("X^[nota] y."), "X[^1] y.\n\n[^1]: nota\n")
    }

    func testLinkConversion() {
        XCTAssertEqual(Fmt.wikiToMd("[[Nota|alias]] și [[Alta#Cap]]"), "[alias](Nota.md) și [Alta](Alta.md#Cap)")
        XCTAssertEqual(Fmt.wikiToMd("[[a b]]"), "[a b](a%20b.md)")
        XCTAssertEqual(Fmt.mdToWiki("[text](Nota.md) [Alta](Alta.md#Cap) [x](https://x.ro)"), "[[Nota|text]] [[Alta#Cap]] [x](https://x.ro)")
        XCTAssertEqual(Fmt.wikiToMd("`[[cod]]` [[x]]").replacingOccurrences(of: "[x](x.md)", with: "[[x]]"), "`[[cod]]` [[x]]")
        XCTAssertEqual(Fmt.linkUrls("vezi https://example.com/a și [gata](https://x.ro)"), "vezi [example.com](https://example.com/a) și [gata](https://x.ro)")
    }

    func testTables() {
        let raw = "| a | b |\n|--|--|\n| 1 | 22 |\n"
        let f = Tables.format(raw, 0)!
        XCTAssertEqual(f.text, "| a   | b   |\n| --- | --- |\n| 1   | 22  |\n")
        let add = Tables.addRow(f.text, 0)!
        XCTAssertEqual(lines(KU.trimEnd(add.text, ["\n"])).count, 4)
        let col = Tables.addCol(f.text, 2)!                                         // cursor în prima coloană
        XCTAssertTrue(col.text.hasPrefix("| a   |     | b   |"))
        let del = Tables.delCol(f.text, 2)!
        XCTAssertTrue(del.text.hasPrefix("| b   |"))
        let unsorted = "| n | v |\n|---|---|\n| b | 10 |\n| a | 2 |\n"
        XCTAssertTrue(lines(Tables.sort(unsorted, 0, 1, false)!.text)[2].contains("| a"))
        XCTAssertTrue(lines(Tables.sort(unsorted, 0, 1, true)!.text)[2].contains("| b"))
        XCTAssertEqual(Tables.fromCsv("x,y\n1,2\n"), "| x   | y   |\n| --- | --- |\n| 1   | 2   |\n")
        XCTAssertEqual(Tables.toCsv(Tables.fromCsv("x;y\n1;2")!, 0), "x,y\n1,2\n")
        XCTAssertNil(Tables.format("fără tabel", 0))
        let tr = Tables.transpose(f.text, 0)!
        XCTAssertTrue(tr.text.hasPrefix("| a   | 1   |"))
        XCTAssertTrue(Tables.empty(2, 2).hasPrefix("|     |     |\n| --- | --- |"))
        let right = Tables.setAlign(f.text, 0, "r")!
        XCTAssertTrue(lines(right.text)[1].hasPrefix("| --: |"))
    }

    func testLineTools() {
        XCTAssertEqual(TextOps.sortLines("B\na10\na2", 0, 8).text, "a2\na10\nB")
        XCTAssertEqual(TextOps.uniqueLines("a\nb\na", 0, 5).text, "a\nb")
        XCTAssertEqual(TextOps.reverseLines("a\nb\nc", 0, 5).text, "c\nb\na")
        XCTAssertEqual(TextOps.joinLines("a\nb\nc", 0, 5).text, "a b c")
        XCTAssertEqual(TextOps.splitSentences("Una. Doua!", 0, 10).text, "Una.\nDoua!")
        XCTAssertEqual(TextOps.duplicateLine("x", 0, 1).text, "x\nx")
        XCTAssertEqual(TextOps.deleteLine("a\nb\nc", 2, 2).text, "a\nc")
        XCTAssertEqual(TextOps.changeCase("abc def", 0, 3, "upper").text, "ABC def")
        XCTAssertEqual(TextOps.changeCase("hello world", 0, 11, "title").text, "Hello World")
        XCTAssertEqual(TextOps.changeCase("HELLO WORLD. NEXT ONE", 0, 21, "sentence").text, "Hello world. Next one")
        XCTAssertEqual(TextOps.changeCase("abc", 1, 1, "upper").text, "ABC")           // cuvântul de la cursor
        XCTAssertTrue(TextOps.natCmp("a2", "a10") < 0 && TextOps.natCmp("A", "a") == 0)
    }

    func testReflow() {
        XCTAssertEqual(TextOps.reflow("aaa\nbbb ccc", 8), "aaa bbb\nccc")
        XCTAssertEqual(TextOps.reflow("aaa\nbbb\nccc", nil), "aaa bbb ccc")
        XCTAssertEqual(TextOps.reflow("- aaa bbb ccc", 9), "- aaa bbb\n  ccc")
        XCTAssertEqual(TextOps.reflow("# Titlu lung care nu se rupe\n\n```\ncod   cod\n```", 10), "# Titlu lung care nu se rupe\n\n```\ncod   cod\n```")
        XCTAssertEqual(TextOps.reflow("> aaa bbb ccc", 9), "> aaa bbb\n> ccc")
    }

    func testTypography() {
        XCTAssertEqual(TextOps.typography("\"Salut\", zice el... și--gata", "ro"), "„Salut”, zice el… și–gata")
        XCTAssertEqual(TextOps.typography("\"Hi,\" it's `\"x\"` https://a.b/\"c", "en"), "“Hi,” it’s `\"x\"` https://a.b/\"c")
        XCTAssertEqual(TextOps.typography("“a” ‘b’ … –", "en", true), "\"a\" 'b' ... --")
    }

    func testLint() {
        XCTAssertEqual(TextOps.lint("# T\ntext  \n\n\n\n* a\n+ b\n\n1. x\n1. y\n7. z"), "# T\n\ntext\n\n- a\n- b\n\n1. x\n2. y\n3. z\n")
        XCTAssertEqual(TextOps.lint("---\ntitle: x\n---\n## H\ntext\n\n\n"), "---\ntitle: x\n---\n\n## H\n\ntext\n")
        XCTAssertEqual(TextOps.lint("```\n\n\nkeep  \n```"), "```\n\n\nkeep  \n```\n")
        XCTAssertEqual(TextOps.lint("a  \nb"), "a  \nb\n")
        XCTAssertEqual(TextOps.lint("---"), "---\n")
    }

    func testSnippets() {
        let (t, c) = Snip.expand("# {{title}}\n{{date}} {{date:+1d:DD/MM}} {{weekday}} {{time}}\n{{cursor}}fin {{selection}}{{nope}}", "Nota", today, "10:30", "en", "SEL")
        XCTAssertEqual(t, "# Nota\n2026-12-19 20/12 Saturday 10:30\nfin SEL{{nope}}")
        XCTAssertEqual(c, "# Nota\n2026-12-19 20/12 Saturday 10:30\n".count)
        XCTAssertEqual(Snip.expand("{{date:D MMM}}", "x", today).0, "19 Dec")
    }

    func testProps() {
        XCTAssertEqual(Props.set("text", "status", "activ"), "---\nstatus: activ\n---\ntext")
        XCTAssertEqual(Props.set("---\na: 1\nstatus: nou\n---\ntext", "status", "gata"), "---\na: 1\nstatus: gata\n---\ntext")
        XCTAssertEqual(Props.set("---\na: 1\n---\ntext", "b", "2"), "---\na: 1\nb: 2\n---\ntext")
        XCTAssertEqual(Props.remove("---\na: 1\nb: 2\n---\ntext", "b"), "---\na: 1\n---\ntext")
        XCTAssertEqual(Props.remove("---\na: 1\ntags:\n  - x\n  - y\n---\ntext", "tags"), "---\na: 1\n---\ntext")
        XCTAssertEqual(Props.rename("---\na: 1\n---\n", "a", "name"), "---\nname: 1\n---\n")
        let t = Props.addItem("x", "tags", "alfa")
        XCTAssertEqual(t, "---\ntags: [alfa]\n---\nx")
        XCTAssertEqual(Props.addItem(t, "tags", "beta"), "---\ntags: [alfa, beta]\n---\nx")
        XCTAssertEqual(Props.addItem(t, "tags", "ALFA"), t)
        XCTAssertEqual(Props.removeItem(t, "tags", "alfa"), "x")
        XCTAssertEqual(Props.scalar("a: b"), "\"a: b\"")
        XCTAssertEqual(Props.scalar("2026-12-19"), "2026-12-19")
        XCTAssertEqual(Props.scalar("true story"), "true story")
        XCTAssertEqual(Props.scalar("true"), "true")
        XCTAssertEqual(Props.scalar("5"), "5")
    }

    func testHooksAndOptions() {
        let o = Options()
        XCTAssertEqual(Hooks.beforeSave("a.md", "text", "text", o, today), "text")
        o.set("modified", true); o.set("created", true)
        let n = Hooks.beforeSave("a.md", "text", nil, o, today)
        XCTAssertEqual(n, "---\ncreated: 2026-12-19\nmodified: 2026-12-19\n---\ntext")
        XCTAssertEqual(Hooks.beforeSave("a.md", "text", "text", Options(["modified": true]), today), "text")
        XCTAssertEqual(Hooks.beforeSave("a.canvas", "{}", nil, o, today), "{}")
        o.set("lint_save", true)
        XCTAssertEqual(Hooks.beforeSave("b.txt", "a  \n\n\nb", nil, o, today), "a  \n\n\nb")
        XCTAssertEqual(Hooks.beforeSave("c.md", "a  \n\n\nb", "x", Options(["lint_save": true]), today), "a\n\nb\n")
        let back = Options.load(o.dump())
        XCTAssertTrue(back.on("modified")); XCTAssertTrue(back.on("lint_save")); XCTAssertFalse(Options().on("modified")); XCTAssertTrue(Options().on("tables"))
    }

    func testCommandsRun() {
        let v = Vault()
        v.put("Snippets/Reuniune.md", "## Reuniune {{date}}\n- {{cursor}}\n")
        func ctx(_ t: String, _ s: Int, _ e: Int? = nil) -> Ctx {
            Ctx(vault: v, path: "N.md", text: t, s: s, e: e ?? s, today: today, time: "09:00", lang: "en", opts: Options())
        }
        XCTAssertTrue(Commands.all.count > 60)
        XCTAssertEqual(Commands.all.count, Set(Commands.all.map { $0.id }).count)
        let out = edit(Commands.run("bold", ctx("a b", 0, 1), [:]))
        XCTAssertEqual(out?.text, "**a** b")
        let tbl = edit(Commands.run("table_new", ctx("", 0), ["rows": "1", "cols": "2"]))
        XCTAssertEqual(tbl?.text, "|     |     |\n| --- | --- |\n|     |     |")
        let sn = edit(Commands.run("snippet", ctx("x", 1), ["name": "Reuniune"]))
        XCTAssertNotNil(sn)
        if let s = sn { XCTAssertEqual(String(Array(s.text).prefix(s.s)), "x## Reuniune 2026-12-19\n- ") }
        let dt = edit(Commands.run("date_insert", ctx("", 0), ["when": "tomorrow", "format": "DD.MM.YYYY"]))
        XCTAssertEqual(dt?.text, "20.12.2026")
        XCTAssertTrue(isFail(Commands.run("table_format", ctx("nimic", 0), [:])))
        XCTAssertTrue(isFail(Commands.run("nu_exista", ctx("", 0), [:])))
        let o = Options(["tables": false])
        XCTAssertFalse(Commands.available(o, hasNote: true).contains { $0.id == "table_format" })
        XCTAssertFalse(Commands.available(Options(), hasNote: false).contains { $0.needsNote })
        let csv = edit(Commands.run("table_from_csv", Ctx(vault: v, path: "N.md", text: "", s: 0, e: 0, today: today, opts: Options(), clip: "a,b\n1,2"), [:]))
        XCTAssertTrue(csv?.text.hasPrefix("| a   | b   |") ?? false)
    }

    /// Primele 68 de comenzi trebuie să fie identice (ca număr, id-uri și ordine) cu cele din CmdEdit.kt.
    func testCommandListMatchesKotlin() {
        let kotlinIds: [String] = [
            "table_new", "table_format", "table_row_add", "table_row_del", "table_row_up", "table_row_down", "table_col_add", "table_col_del",
            "table_align", "table_sort", "table_transpose", "table_from_csv", "table_to_csv",
            "toc", "heads_number", "heads_unnumber", "fn_new", "fn_renumber", "fn_inline", "callout", "callout_remove",
            "bold", "italic", "strike", "highlight", "code", "comment", "math", "underline", "sub", "sup", "wikilink", "mdlink", "clear_format",
            "list_bullet", "list_number", "list_check", "quote", "heading", "heading_up", "heading_down", "codeblock", "rule",
            "lint", "typo", "typo_straight",
            "lines_sort", "lines_unique", "lines_reverse", "lines_join", "lines_split", "lines_dup", "lines_del", "lines_trim", "lines_blank",
            "case_upper", "case_lower", "case_title", "case_sentence", "wrap", "unwrap",
            "links_to_md", "links_to_wiki", "links_url",
            "snippet", "date_insert", "time_insert", "date_convert",
        ]
        XCTAssertEqual(kotlinIds.count, 68)
        let edit = Array(Commands.all.prefix(68))
        XCTAssertEqual(edit.count, 68)
        XCTAssertEqual(edit.map { $0.id }, kotlinIds)
        XCTAssertTrue(edit.allSatisfy { Opts.byId[$0.opt] != nil && $0.needsNote })
    }
}

/// Cazuri neacoperite de EditTest.kt (valorile așteptate vin din citirea codului Kotlin) și particularitățile Swift:
/// poziții în caractere, selecții invalide, majuscule/minuscule ca în Java.
final class EditExtraTests: XCTestCase {
    private func run(_ id: String, _ t: String, _ s: Int, _ e: Int, _ args: [String: String] = [:], time: String = "09:30") -> Out {
        let c = Ctx(vault: Vault(), path: "n.md", text: t, s: s, e: e, today: "2026-12-19", time: time, lang: "en", opts: Options())
        return Commands.run(id, c, args)
    }
    private func edit(_ o: Out) -> (text: String, s: Int, e: Int)? {
        if case .edit(let t, let s, let e) = o { return (t, s, e) }
        return nil
    }

    func testFmtAndTablePathsNotInKotlinTests() {
        XCTAssertEqual(Fmt.clearFormat("**b** *i* `c` ==h== ~~s~~ %%c%% 2 * 3", 0, 0).text, "b i c h s c 2 * 3")
        let cb = Fmt.codeBlock("a\nb", 0, 3, "swift")
        XCTAssertEqual(cb.text, "```swift\na\nb\n```")
        XCTAssertEqual([cb.s, cb.e], [9, 12])
        XCTAssertEqual(Fmt.horizontalRule("a\nb", 0).text, "a\n\n---\n\nb")
        XCTAssertEqual(Fmt.callout("a\n> b\n\nc", 0, 8, "warning").text, "> [!warning]\n> a\n> b\n> c")
        XCTAssertEqual(Fmt.shiftHeading("###### x\n# y\nplain\n  ## z", 0, 24, -1).text, "##### x\ny\nplain\n# z")
        XCTAssertEqual(Fmt.toggleList("a\n- b\n1. c", 0, 10, "bullet").text, "- a\n- b\n- c")
        let tb = "| a |\n| --- |\n| 1 |\n| 2 |\n"
        XCTAssertEqual(Tables.moveRow(tb, 20, -1)?.text, "| a   |\n| --- |\n| 2   |\n| 1   |\n")
        XCTAssertEqual(Tables.delRow(tb, 20)?.text, "| a   |\n| --- |\n| 1   |\n")
        XCTAssertEqual(Tables.addRow(tb, 20, false)?.text, "| a   |\n| --- |\n| 1   |\n|     |\n| 2   |\n")
        XCTAssertEqual(Tables.setAlign("| a | b |\n| --- | --- |\n| 1 | 2 |\n", 6, "c")?.text, "| a   |  b  |\n| --- | :-: |\n| 1   |  2  |\n")
        XCTAssertEqual(TextOps.lint("1. a\n   1. b\n   1. c\n1. d\n\ntext\n3. x\n4. y\n"), "1. a\n   1. b\n   2. c\n2. d\n\ntext\n3. x\n4. y\n")
    }

    func testCommandsNotInKotlinTests() {
        XCTAssertEqual(edit(run("time_insert", "ab", 1, 1))?.text, "a09:30b")
        let dc = edit(run("date_convert", "x mâine y", 2, 7))
        XCTAssertEqual(dc?.text, "x 2026-12-20 y"); XCTAssertEqual(dc?.e, 12)
        let ln = edit(run("links_to_md", "[[a]] and [[b]]", 0, 5))
        XCTAssertEqual(ln?.text, "[a](a.md) and [[b]]"); XCTAssertEqual(ln?.e, 9)
        let ml = edit(run("mdlink", "a word b", 2, 6))
        XCTAssertEqual(ml?.text, "a [word]() b"); XCTAssertEqual(ml?.s, 9)
        XCTAssertEqual(edit(run("unwrap", "x\n\naaa\nbbb\n\ny", 3, 10))?.text, "x\n\naaa bbb\n\ny")
        XCTAssertEqual(edit(run("wrap", "aaa bbb\nccc ddd eee", 0, 0, ["width": "20"]))?.text, "aaa bbb ccc ddd eee")
    }

    func testCharacterOffsetsAndBadSelection() {
        // pozițiile sunt în caractere Swift: emoji și secvențe ZWJ contează câte 1
        let e = Fmt.wrap("😀 bold x", 2, 6, "**")
        XCTAssertEqual(e.text, "😀 **bold** x"); XCTAssertEqual([e.s, e.e], [4, 8])
        XCTAssertEqual(Fmt.wrap("👨‍👩‍👧 bold", 2, 6, "**").text, "👨‍👩‍👧 **bold**")
        // selecție în afara textului, sau fără notă deschisă: Fail, nu prăbușire
        if case .fail = run("bold", "abc", 2, 9) {} else { XCTFail("selecție invalidă") }
        let noNote = Ctx(vault: Vault(), path: nil, text: "a", s: 0, e: 0, today: "2026-12-19", opts: Options())
        if case .fail = Commands.run("bold", noNote, [:]) {} else { XCTFail("fără notă") }
        // aceeași semantică Java pentru minuscule (sigma final) și majuscule (corespondență simplă)
        XCTAssertEqual(TextOps.changeCase("ΟΔΟΣ ΣΑΣ", 0, 8, "lower").text, "\u{03BF}\u{03B4}\u{03BF}\u{03C2} \u{03C3}\u{03B1}\u{03C2}")
        XCTAssertEqual(TextOps.changeCase("straße", 0, 6, "upper").text, "STRASSE")
        XCTAssertEqual(TextOps.changeCase("ßa", 0, 2, "title").text, "ßa")
    }
}
