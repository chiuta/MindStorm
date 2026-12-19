import XCTest
@testable import MindStorm

// Continuarea lui ExtraTests.swift: export Anki, adrese web, progres, totaluri în tabele, registrul comenzilor, apoi nuanțele portului Swift
// (șabloane de înlocuire, adrese, numere) cu valori luate dintr-o rulare Kotlin/Java (JDK 21) pe aceleași intrări.

func exShare(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> (name: String, bytes: Data, mime: String) {
    if case .share(let n, let b, let m) = o { return (n, b, m) }
    XCTFail("expected Share, got \(o)", file: file, line: line)
    return ("", Data(), "")
}

func exStr(_ d: Data) -> String { String(decoding: d, as: UTF8.self) }

extension ExtraTests {
    func testAnkiExport() {
        let v = Vault()
        v.put("Bio.md", "---\ntags: [flashcards/bio]\n---\nWhat is <ATP>?::Energy & **fuel**\nCapital of France:::Paris\n")
        v.put("Other.md", "---\ntags: [flashcards/other]\n---\nQ::A\n")
        let s = exShare(exRun(v, "srs_export", ["deck": "bio"]))
        XCTAssertEqual(s.name, "flashcards.txt")
        XCTAssertEqual(s.mime, "text/tab-separated-values")
        XCTAssertEqual(exStr(s.bytes), "#separator:tab\n#html:true\n#tags column:3\n" + "What is &lt;ATP&gt;?\tEnergy &amp; <b>fuel</b>\tbio\n"
                       + "Capital of France\tParis\tbio\n" + "Paris\tCapital of France\tbio\n")
        let all = exStr(exShare(exRun(v, "srs_export", ["deck": ""])).bytes)
        XCTAssertTrue(all.contains("Q\tA\tother\n") && all.contains("\tbio\n"), all)
        let card = Flash(path: "N.md", line: 0, last: 0, idx: 0, kind: "single", front: "q", back: "a", sched: nil, deck: "my deck")
        XCTAssertEqual(TaskKit.kLines(AnkiExport.tsv([card])).dropFirst(3).joined(separator: "\n"), "q\ta\tmy_deck\n")
        XCTAssertEqual(exFail(exRun(v, "srs_export", ["deck": "zzz"])), "@m_no_cards")
        XCTAssertEqual(exFail(exRun(Vault(), "srs_export", ["deck": ""])), "@m_no_cards")
        // cartonaș pe mai multe linii: rândurile devin <br>
        let m = Vault()
        m.put("M.md", "#flashcards/x\n\nLine one\nline two\n?\nAnswer\nmore\n")
        let t = exStr(exShare(exRun(m, "srs_export", ["deck": ""])).bytes)
        XCTAssertTrue(t.contains("Line one<br>line two\tAnswer<br>more\tx\n"), t)
    }

    func testUrlsReport() {
        let v = Vault()
        v.put("A.md", "See https://example.com/a, and (https://www.Example.com/b). Also https://example.com/a again.\n```\nhttps://code.example/x\n```\n")
        v.put("B.md", "[x](https://other.org/p?q=1) and http://localhost/skip https://example.com/a.")
        XCTAssertEqual(Urls.inText(v.text("A.md") ?? ""), ["https://example.com/a", "https://www.Example.com/b", "https://example.com/a"])
        XCTAssertEqual(Urls.host("https://www.Example.com:8080/b?x#y"), "example.com")
        let r = exShow(exRun(v, "urls_report"))
        XCTAssertEqual(exH(r.blocks[0]), "@t_urls_head|5|3|2")
        let t = exT(r.blocks[1])
        XCTAssertEqual(t.cols, ["@t_col_url", "@t_col_uses", "@t_col_note"])
        XCTAssertEqual(t.rows, [["https://example.com/a", "3", "A"], ["https://other.org/p?q=1", "1", "B"], ["https://www.Example.com/b", "1", "A"]])
        XCTAssertEqual(t.paths.map { $0 ?? "-" }, ["A.md", "B.md", "A.md"])
        XCTAssertEqual(exH(r.blocks[2]), "@t_urls_sites")
        XCTAssertEqual(exT(r.blocks[3]).rows, [["example.com", "4"], ["other.org", "1"]])
        XCTAssertEqual(exFail(exRun(Vault(), "urls_report")), "@m_urls_none")
    }

    private static let plan = "# Plan\n- [x] a\n- [ ] b\n- [-] c\n## Sub\n- [x] d\n- [ ] e\n- [ ] f\n"

    private func sec(_ t: String, _ line: Int) -> [Int] {
        let r = Progress.section(t, line)
        return [r.0, r.1]
    }

    func testProgress() {
        let plan = ExtraTests.plan
        let all = Progress.count(plan)
        XCTAssertEqual(all.done, 2)
        XCTAssertEqual(all.total, 5)
        XCTAssertEqual(all.pct, 40)
        XCTAssertEqual(Progress.line(all), "▰▰▰▰▱▱▱▱▱▱ 2/5 (40%)")
        XCTAssertEqual(Progress.line(Progress.P(0, 0)), "▱▱▱▱▱▱▱▱▱▱ 0/0 (0%)")
        XCTAssertEqual(sec(plan, 6), [4, 9])
        XCTAssertEqual(sec(plan, 2), [0, 9])
        XCTAssertEqual(sec("a\nb\nc", 1), [0, 3])
        XCTAssertEqual(sec("# A\nx\n## B\ny\n# C\nz", 3), [2, 4])
        XCTAssertEqual(Progress.count("```\n- [ ] x\n```\n- [x] y\n").total, 1)
        let ins = exEdit(exRun(Vault(), "progress_insert", ["part": "note"], path: "P.md", text: plan, s: 0))
        XCTAssertTrue(ins.text.hasPrefix("▰▰▰▰▱▱▱▱▱▱ 2/5 (40%)# Plan"))
        let at = exIdx(plan, "- [ ] e")
        let part = exEdit(exRun(Vault(), "progress_insert", ["part": "section"], path: "P.md", text: plan, s: at))
        let ch = Array(plan)
        XCTAssertEqual(part.text, String(ch[0..<at]) + "▰▰▰▱▱▱▱▱▱▱ 1/3 (33%)" + String(ch[at...]))
        XCTAssertEqual(exFail(exRun(Vault(), "progress_insert", ["part": "note"], path: "P.md", text: "none", s: 0)), "@m_not_task")
    }

    func testProgressReport() {
        let v = Vault()
        v.put("A.md", "- [x] a\n- [x] b\n- [ ] c\n- [ ] d\n")
        v.put("B.md", "- [x] only\n")
        v.put("C.md", "no tasks")
        let r = exShow(exRun(v, "progress_report"))
        XCTAssertEqual(exH(r.blocks[0]), "▰▰▰▰▰▰▱▱▱▱ 3/5 (60%)")
        let t = exT(r.blocks[1])
        XCTAssertEqual(t.cols, ["@t_col_note", "@t_col_done", "@t_col_total", "@t_col_pct", "@t_col_bar"])
        XCTAssertEqual(t.rows, [["A", "2", "4", "50%", "▰▰▰▰▰▱▱▱▱▱"], ["B", "1", "1", "100%", "▰▰▰▰▰▰▰▰▰▰"]])
        XCTAssertEqual(t.paths.map { $0 ?? "-" }, ["A.md", "B.md"])
        XCTAssertEqual(exFail(exRun(Vault(), "progress_report")), "@m_progress_none")
    }

    private static let table = "Intro\n\n| Item | Qty | Price |\n|---|---:|---:|\n| a | 2 | 1,5 |\n| b | 3 | 2.5 |\n| c | x | 10% |\n\nAfter\n"

    private func lastRow(_ t: String) -> [String] {
        let rows = TaskKit.nl(KU.trimEndWS(t)).filter { $0.hasPrefix("|") }
        return (rows.last ?? "").components(separatedBy: "|").map { $0.trimmed }.filter { !$0.isEmpty }
    }

    func testTableTotal() {
        let table = ExtraTests.table
        let pos = exIdx(table, "| Item")
        func total(_ op: String, _ text: String? = nil, _ s: Int? = nil) -> Out {
            exRun(Vault(), "table_total", ["op": op], path: "T.md", text: text ?? table, s: s ?? pos)
        }
        XCTAssertEqual(lastRow(exEdit(total("sum")).text), ["Σ", "5", "14"])
        XCTAssertEqual(lastRow(exEdit(total("avg")).text), ["μ", "2.5", "4.666667"])
        XCTAssertEqual(lastRow(exEdit(total("min")).text), ["min", "2", "1.5"])
        XCTAssertEqual(lastRow(exEdit(total("max")).text), ["max", "3", "10"])
        XCTAssertEqual(lastRow(exEdit(total("count")).text), ["n", "3", "3"])
        let once = exEdit(total("sum")).text
        XCTAssertTrue(once.hasSuffix("\n\nAfter\n"))
        // a doua oară înlocuiește rândul, nu adaugă altul
        let twice = exEdit(total("sum", once, exIdx(once, "| Item"))).text
        XCTAssertEqual(twice, once)
        XCTAssertEqual(twice.components(separatedBy: "\n").filter { $0.hasPrefix("| Σ") }.count, 1)
        XCTAssertEqual(exFail(total("sum", nil, 0)), "@m_no_table")
    }

    func testRegistry() {
        let ids = ["replace_note", "replace_preview", "replace_vault", "diff_notes", "srs_export", "emoji_replace", "emoji_insert", "urls_report",
                   "progress_insert", "progress_report", "table_total"]
        for id in ids { XCTAssertNotNil(Commands.find(id), id) }
        for o in ["replace", "note_diff", "srs_export", "emoji", "urls", "task_progress"] {
            XCTAssertNotNil(Opts.byId[o], o)
            XCTAssertTrue(Commands.all.contains { $0.opt == o }, o)
        }
        XCTAssertTrue(Commands.available(Options(["replace": false]), hasNote: true).allSatisfy { !$0.id.hasPrefix("replace_") })
        // CmdExtra e ultimul în registru; totalul de 295 din Kotlin nu se poate verifica aici (CmdViews și CmdIo nu sunt încă în baza Swift)
        XCTAssertEqual(Commands.all.suffix(11).map { $0.id }, ids)
        XCTAssertEqual(Opts.all.suffix(6).map { $0.id + "|" + $0.group }, ["replace|vault", "note_diff|analysis", "srs_export|learn", "emoji|edit", "urls|analysis", "task_progress|tasks"])
        XCTAssertTrue(Opts.all.suffix(6).allSatisfy { $0.on })
        XCTAssertEqual(Opts.all.count, 128)
    }

    /// Id, opțiune, „needsNote” și parametrii (cheie=implicit[alegeri]) ai celor 11 comenzi, în ordinea din Kotlin.
    func testCommandOrder() {
        var l: [Cmd] = []
        CmdExtra.add(&l)
        let v = Vault()
        v.put("A.md", "x")
        v.put("B.md", "y")
        v.put("Dir/C.md", "z")
        v.put("Cards.md", "---\ntags: [flashcards/bio]\n---\nQ::A\n")
        let ctx = exCtx(v, "A.md")
        func desc(_ c: Cmd) -> String {
            c.id + "|" + c.opt + "|" + (c.needsNote ? "1" : "0") + "|" + c.params(ctx).map { $0.key + "=" + $0.def + "[" + $0.choices.joined(separator: ",") + "]" }.joined(separator: ";")
        }
        let yn = "regex=no[no,yes];case=no[no,yes]"
        XCTAssertEqual(l.map(desc), [
            "replace_note|replace|1|find=[];replace=[];" + yn,
            "replace_preview|replace|0|find=[];replace=[];" + yn + ";folder=[]",
            "replace_vault|replace|0|find=[];replace=[];" + yn + ";folder=[]",
            "diff_notes|note_diff|1|other=[,B,Cards,Dir/C]",
            "srs_export|srs_export|0|deck=[,bio]",
            "emoji_replace|emoji|1|",
            "emoji_insert|emoji|1|name=[]",
            "urls_report|urls|0|",
            "progress_insert|task_progress|1|part=note[note,section]",
            "progress_report|task_progress|0|",
            "table_total|tables|1|op=sum[sum,avg,min,max,count]",
        ])
    }
}
