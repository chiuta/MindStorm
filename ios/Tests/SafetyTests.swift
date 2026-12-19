import XCTest
@testable import MindStorm

// Oglinda primei părți din app/src/test/java/tf/trom/mindstorm/SafetyTest.kt: fișiere ascunse, diferențe, istoric de versiuni.
// Criptarea, blocurile și registrul sunt în SafetyTests2.swift. Comenzile rulează prin Commands.find(id).run, ca în testele Kotlin.

let sfToday = "2026-12-19"

func sfCtx(_ v: Vault, _ path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil, time: String = "10:00") -> Ctx {
    Ctx(vault: v, path: path, text: text ?? (path.flatMap { v.text($0) } ?? ""), s: s, e: e ?? s, today: sfToday, time: time, lang: "en", opts: Options())
}

func sfRun(_ v: Vault, _ id: String, _ args: [String: String] = [:], path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil, time: String = "10:00") -> Out {
    Commands.find(id)!.run(sfCtx(v, path, text: text, s: s, e: e, time: time), args)
}

struct SfPut {
    var write: [(String, String)] = []
    var delete: [String] = []
    var rename: [(String, String)] = []
    var open: String? = nil
    var msg: String? = nil
    var then: Act? = nil
}

func sfPut(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> SfPut {
    if case .put(let w, let d, let r, let op, let m, let th) = o { return SfPut(write: w, delete: d, rename: r, open: op, msg: m, then: th) }
    XCTFail("got \(o)", file: file, line: line)
    return SfPut()
}

func sfEdit(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> (text: String, s: Int, e: Int) {
    if case .edit(let t, let s, let e) = o { return (t, s, e) }
    XCTFail("got \(o)", file: file, line: line)
    return ("", -1, -1)
}

/// Textul mesajului dacă rezultatul e Fail.
func sfFail(_ o: Out) -> String? { if case .fail(let t) = o { return t }; return nil }

func sfShow(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> VReport {
    if case .show(let r) = o { return r }
    XCTFail("got \(o)", file: file, line: line)
    return VReport(title: "", blocks: [])
}

/// Liniile unei diferențe, ca „semn|text”.
func sfD(_ d: [(Character, String)]) -> [String] { d.map { String($0.0) + "|" + $0.1 } }

final class SafetyTests: XCTestCase {
    // ---------------------------------------------------------------- fișiere ascunse

    func testHiddenFiles() {
        let v = Vault()
        v.put("A.md", "a")
        v.put(".history/A/2026-12-19T10-00.md", "old")
        XCTAssertEqual(v.paths, ["A.md"])
        XCTAssertEqual(v.size, 1)
        XCTAssertEqual(v.text(".history/A/2026-12-19T10-00.md"), "old")
        XCTAssertEqual(v.hidden(), [".history/A/2026-12-19T10-00.md"])
        XCTAssertTrue(v.hidden("x").isEmpty)
        XCTAssertNil(v.info(".history/A/2026-12-19T10-00.md"))
        v.remove(".history/A/2026-12-19T10-00.md")
        XCTAssertTrue(v.hidden().isEmpty)
        // salvarea nu atinge fișierele ascunse (linter, proprietăți automate)
        let o = Options(["lint_save": true, "modified": true, "created": true])
        XCTAssertEqual(Hooks.beforeSave(".history/A/z.md", "x  y", nil, o, sfToday), "x  y")
    }

    func testStoreKeepsHistory() {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: d) }
        XCTAssertTrue(VaultStore.save(d, "A.md", "one"))
        XCTAssertTrue(VaultStore.save(d, ".history/A/2026-12-19T10-00.md", "zero"))
        XCTAssertTrue(VaultStore.save(d, ".obsidian/x.md", "ignored"))
        let v = VaultStore.load(d)
        XCTAssertEqual(v.paths, ["A.md"])
        XCTAssertEqual(v.text(".history/A/2026-12-19T10-00.md"), "zero")
        XCTAssertNil(v.text(".obsidian/x.md"))
        VaultStore.delete(d, ".history/A/2026-12-19T10-00.md")
        XCTAssertTrue(VaultStore.load(d).hidden().isEmpty)
    }

    // ---------------------------------------------------------------- diferențe

    func testLineDiff() {
        let d = LineDiff.lines("a\nb\nc\nd", "a\nB\nc\nd\ne")
        XCTAssertEqual(sfD(d), [" |a", "-|b", "+|B", " |c", " |d", "+|e"])
        let st = LineDiff.stat(d)
        XCTAssertEqual(st.0, 2)
        XCTAssertEqual(st.1, 1)
        XCTAssertEqual(sfD(LineDiff.lines("", "x").filter { $0.0 != " " }), ["+|x"])
        XCTAssertTrue(LineDiff.lines("same", "same").filter { $0.0 != " " }.isEmpty)
        let long = (1...30).map { "l\($0)" }.joined(separator: "\n")
        let c = LineDiff.context(LineDiff.lines(long, long.replacingOccurrences(of: "l15", with: "X")), 1)
        XCTAssertEqual(sfD(c), ["~|…", " |l14", "-|l15", "+|X", " |l16", "~|…"])
        // mutări: diferența se poate aplica înapoi
        let a = "1\n2\n3\n4\n5"
        let b = "5\n1\n2\n3\n4"
        let dd = LineDiff.lines(a, b)
        XCTAssertEqual(dd.filter { $0.0 != "+" }.map { $0.1 }.joined(separator: "\n"), a)
        XCTAssertEqual(dd.filter { $0.0 != "-" }.map { $0.1 }.joined(separator: "\n"), b)
    }

    // ---------------------------------------------------------------- istoric

    func testHistorySnapshots() {
        let v = Vault()
        v.put("A.md", "two")
        History.onSave(v, "A.md", "one", "two", sfToday, "10:00").apply(v)
        XCTAssertEqual(v.hidden(), [".history/A/2026-12-19T10-00.md"])
        XCTAssertEqual(v.text(".history/A/2026-12-19T10-00.md"), "one")
        // în aceeași rafală (≤5 minute) nu se mai face alt instantaneu
        XCTAssertTrue(History.onSave(v, "A.md", "two", "three", sfToday, "10:03").isEmpty)
        // după pauză, starea veche se păstrează
        History.onSave(v, "A.md", "three", "four", sfToday, "10:09").apply(v)
        let vs = History.versions(v, "A.md")
        XCTAssertEqual(vs.map { $0.stamp }, ["2026-12-19T10-09", "2026-12-19T10-00"])
        XCTAssertEqual(vs[0].time, "10:09")
        XCTAssertEqual(v.text(vs[0].file), "three")
        // același text ca ultimul instantaneu: nimic
        XCTAssertTrue(History.onSave(v, "A.md", "three", "five", sfToday, "10:30").isEmpty)
        // note noi, goale sau fără schimbare
        XCTAssertTrue(History.onSave(v, "B.md", nil, "x", sfToday, "10:30").isEmpty)
        XCTAssertTrue(History.onSave(v, "B.md", "x", "x", sfToday, "10:30").isEmpty)
        XCTAssertTrue(History.onSave(v, "B.md", " ", "x", sfToday, "10:30").isEmpty)
        XCTAssertTrue(History.onSave(v, ".history/A/z.md", "x", "y", sfToday, "10:30").isEmpty)
        // etichetă
        let f = History.file("A.md", "2026-12-19T10-10", "Draft v1!")
        XCTAssertEqual(f, ".history/A/2026-12-19T10-10~draft-v1.md")
        v.put(f, "labelled")
        let vs2 = History.versions(v, "A.md")
        XCTAssertEqual(vs2[0].label, "draft-v1")
        XCTAssertEqual(History.notePath(f), "A.md")
        XCTAssertNil(History.notePath("x/y.md"))
        // note în subdosare nu se amestecă
        v.put(".history/A/B/2026-12-19T09-00.md", "sub")
        XCTAssertEqual(History.versions(v, "A.md").count, 3)
        XCTAssertEqual(History.versions(v, "A/B.md").count, 1)
    }

    func testHistoryPrune() {
        func ver(_ d: String, _ t: String, _ label: String? = nil) -> Version { Version(file: ".history/A/\(d)T\(t).md", stamp: "\(d)T\(t)", label: label) }
        let vs = [
            ver("2026-12-18", "10-00"), ver("2026-12-18", "11-00"), ver("2026-12-19", "09-00"),
            ver("2026-11-19", "10-00"), ver("2026-11-19", "12-00"), ver("2026-11-19", "13-00", "keep"),
        ]
        let del = History.prune(vs, keep: 60)
        // luna trecută: doar cea mai nouă dintre cele fără etichetă; eticheta rămâne
        XCTAssertEqual(Set(del), [".history/A/2026-11-19T10-00.md"])
        XCTAssertEqual(History.prune((1...5).map { ver("2026-12-19", "0\($0)-00") }, keep: 2).count, 3)
        XCTAssertTrue(History.prune([]).isEmpty)
    }

    func testHistoryDeleteRenameAndRecovery() {
        let v = Vault()
        v.put("B.md", "keep me")
        let p = History.onDelete(v, "B.md", sfToday, "11:00")
        XCTAssertEqual(p.write.count, 1)
        XCTAssertEqual(p.write[0].0, ".history/B/2026-12-19T11-00~deleted.md")
        XCTAssertEqual(p.write[0].1, "keep me")
        p.apply(v)
        v.remove("B.md")
        XCTAssertEqual(History.deleted(v).map { $0.0 }, ["B.md"])
        // reapelul nu dublează
        v.put("B.md", "keep me")
        XCTAssertTrue(History.onDelete(v, "B.md", sfToday, "11:01").isEmpty)
        v.remove("B.md")
        // recuperare prin comandă
        let r = sfPut(sfRun(v, "act_hist_undelete", ["path": "B.md"]))
        XCTAssertEqual(r.write.count, 1)
        XCTAssertEqual(r.write[0].0, "B.md")
        XCTAssertEqual(r.write[0].1, "keep me")
        XCTAssertEqual(r.open, "B.md")
        v.put("B.md", "keep me")
        XCTAssertTrue(History.deleted(v).isEmpty)
        XCTAssertNotNil(sfFail(sfRun(v, "act_hist_undelete", ["path": "B.md"])))

        // mutarea notei mută și istoricul
        v.put("A.md", "now")
        History.onSave(v, "A.md", "was", "now", sfToday, "10:00").apply(v)
        History.onRename(v, "A.md", "Sub/A2.md").apply(v)
        XCTAssertTrue(History.versions(v, "A.md").isEmpty)
        XCTAssertEqual(History.versions(v, "Sub/A2.md").map { v.text($0.file) }, ["was"])
        XCTAssertTrue(History.onRename(v, "Nope.md", "X.md").isEmpty)
    }

    func testHistoryCommands() {
        let v = Vault()
        v.put("A.md", "line1\nline2")
        History.onSave(v, "A.md", "line1\nold", "line1\nline2", sfToday, "09:00").apply(v)
        // listă
        let rep = sfShow(sfRun(v, "hist_list", path: "A.md"))
        guard case .l(let items) = rep.blocks[1] else { return XCTFail("lista de versiuni") }
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].act?.cmd, "act_hist_diff")
        XCTAssertEqual(items[0].sub, "@t_hist_delta|1|1")
        if case .h = History.report(v, "Z.md", "").blocks[0] {} else { XCTFail("raportul gol începe cu un titlu") }
        // diferență
        let diff = sfShow(sfRun(v, "act_hist_diff", items[0].act!.args, path: "A.md"))
        guard case .diff(let dl) = diff.blocks[0] else { return XCTFail("blocul de diferență") }
        XCTAssertTrue(sfD(dl).contains("-|old") && sfD(dl).contains("+|line2"))
        guard case .l(let ri) = diff.blocks[1], let restoreAct = ri[0].act else { return XCTFail("acțiunea de restaurare") }
        XCTAssertEqual(restoreAct.cmd, "act_hist_restore")
        // restaurare: textul curent se păstrează întâi
        let r = sfPut(sfRun(v, "act_hist_restore", restoreAct.args, path: "A.md", time: "10:30"))
        XCTAssertEqual(r.write.count, 2)
        XCTAssertEqual(r.write[0].0, ".history/A/2026-12-19T10-30~before-restore.md")
        XCTAssertEqual(r.write[0].1, "line1\nline2")
        XCTAssertEqual(r.write[1].0, "A.md")
        XCTAssertEqual(r.write[1].1, "line1\nold")
        // restaurare prin comandă cu parametru
        let ps = Commands.find("hist_restore")!.params(sfCtx(v, "A.md"))
        XCTAssertEqual(ps[0].choices.count, 1)
        XCTAssertEqual(ps[0].def, "2026-12-19T09-00")
        let last = sfPut(sfRun(v, "hist_restore", ["version": "2026-12-19T09-00"], path: "A.md")).write.last
        XCTAssertEqual(last?.0, "A.md")
        XCTAssertEqual(last?.1, "line1\nold")
        XCTAssertNotNil(sfFail(sfRun(v, "hist_restore", ["version": "nope"], path: "A.md")))
        // instantaneu manual
        let s = sfPut(sfRun(v, "hist_snapshot", ["label": "Before big edit"], path: "A.md", time: "10:15"))
        XCTAssertEqual(s.write[0].0, ".history/A/2026-12-19T10-15~before-big-edit.md")
        XCTAssertEqual(s.write[0].1, "line1\nline2")
        XCTAssertEqual(sfPut(sfRun(v, "hist_snapshot", path: "A.md", time: "10:15")).write[0].0, ".history/A/2026-12-19T10-15~manual.md")
        // ștergerea istoricului cere confirmare
        XCTAssertNotNil(sfFail(sfRun(v, "hist_clear", path: "A.md")))
        XCTAssertEqual(sfPut(sfRun(v, "hist_clear", ["confirm": "yes"], path: "A.md")).delete.count, 1)
        // note șterse
        if case .h = sfShow(sfRun(v, "hist_deleted")).blocks[0] {} else { XCTFail("nicio notă ștearsă") }
    }
}
