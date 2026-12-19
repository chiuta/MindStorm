import XCTest
@testable import MindStorm

// Oglinda lui app/src/test/java/tf/trom/mindstorm/ExtraTest.kt (felia 7 din Kotlin): înlocuire în note și în vault, compararea a două note,
// export Anki, emoji, adrese web, progresul sarcinilor, totaluri în tabele. Testele sunt pe două fișiere (ExtraTests, ExtraTests2).
// Pozițiile sunt în Character: un emoji e un singur Character (în Kotlin „🎉”.length = 2), deci cursorul după un emoji e cu 1 mai mic decât în Kotlin.

let exToday = "2026-12-19"

func exCtx(_ v: Vault, _ path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil) -> Ctx {
    Ctx(vault: v, path: path, text: text ?? (path.flatMap { v.text($0) } ?? ""), s: s, e: e ?? s, today: exToday, time: "10:00", lang: "en", opts: Options())
}

func exRun(_ v: Vault, _ id: String, _ args: [String: String] = [:], path: String? = nil, text: String? = nil, s: Int = 0, e: Int? = nil) -> Out {
    Commands.find(id)!.run(exCtx(v, path, text: text, s: s, e: e), args)
}

func exEdit(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> (text: String, s: Int, e: Int) {
    if case .edit(let t, let s, let e) = o { return (t, s, e) }
    XCTFail("expected Edit, got \(o)", file: file, line: line)
    return ("", -1, -1)
}

/// Textul mesajului dacă rezultatul e Fail.
func exFail(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> String {
    if case .fail(let t) = o { return t }
    XCTFail("expected Fail, got \(o)", file: file, line: line)
    return ""
}

func exPut(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> (write: [(String, String)], msg: String?) {
    if case .put(let w, _, _, _, let m, _) = o { return (w, m) }
    XCTFail("expected Put, got \(o)", file: file, line: line)
    return ([], nil)
}

func exShow(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> VReport {
    if case .show(let r) = o { return r }
    XCTFail("expected Show, got \(o)", file: file, line: line)
    return VReport(title: "", blocks: [])
}

func exH(_ b: RB) -> String? { if case .h(let t) = b { return t }; return nil }
func exL(_ b: RB) -> [RItem] { if case .l(let i) = b { return i }; XCTFail("expected a list block"); return [] }
func exT(_ b: RB) -> (cols: [String], rows: [[String]], paths: [String?]) {
    if case .t(let c, let r, let p) = b { return (c, r, p) }
    XCTFail("expected a table block")
    return ([], [], [])
}

func exRp(_ find: String, _ with: String, regex: String = "no", cs: String = "no", folder: String = "") -> [String: String] {
    ["find": find, "replace": with, "regex": regex, "case": cs, "folder": folder]
}

/// `FindReplace.apply` cu rezultatul așteptat (text, număr).
func exApplyEq(_ text: String, _ rx: NSRegularExpression, _ with: String, _ literal: Bool, _ want: String, _ n: Int, file: StaticString = #filePath, line: UInt = #line) {
    do {
        let r = try FindReplace.apply(text, rx, with, literal)
        XCTAssertEqual(r.0, want, file: file, line: line)
        XCTAssertEqual(r.1, n, file: file, line: line)
    } catch { XCTFail("Bad pattern", file: file, line: line) }
}

/// Poziția (în caractere) a primei apariții a lui `needle` în `t`.
func exIdx(_ t: String, _ needle: String) -> Int { KU.indexOf(Array(t), Array(needle)) }

final class ExtraTests: XCTestCase {
    func testEmojiTable() {
        let (t, n) = Emoji.replace("Hi :smile: and :+1: and :nope: at 10:30:45")
        XCTAssertEqual(t, "Hi 😄 and 👍 and :nope: at 10:30:45")
        XCTAssertEqual(n, 2)
        let a = Emoji.replace("`:smile:` :smile:")
        XCTAssertEqual(a.0, "`:smile:` 😄")
        XCTAssertEqual(a.1, 1)
        let b = Emoji.replace("```\n:smile:\n```\n:tada:")
        XCTAssertEqual(b.0, "```\n:smile:\n```\n🎉")
        XCTAssertEqual(b.1, 1)
        let c = Emoji.replace("a `b :smile:")
        XCTAssertEqual(c.0, "a `b 😄")
        XCTAssertEqual(c.1, 1)
        XCTAssertEqual(Emoji.table["warning"], "⚠\u{FE0F}")
        XCTAssertEqual(Emoji.find("up").first, "upside_down_face")
        XCTAssertTrue(Set(Emoji.find("up")).isSuperset(of: ["thumbsup", "point_up", "arrow_up"]))
        XCTAssertTrue(Emoji.find("  ").isEmpty)
        XCTAssertEqual(Emoji.table.count, Set(Emoji.keys).count)
        for (k, v) in Emoji.entries { XCTAssertTrue(!v.isEmpty && k == KU.lower(k), k) }
        // tabelul e copia celui din Kotlin: 206 intrări în aceeași ordine (amprentă FNV-1a calculată pe tabelul Kotlin)
        XCTAssertEqual(Emoji.entries.count, 206)
        XCTAssertEqual(Emoji.keys.first, "smile")
        XCTAssertEqual(Emoji.keys.last, "hospital")
        XCTAssertEqual(Emoji.entries.filter { $0.1.unicodeScalars.contains("\u{FE0F}") }.count, 23)
        var h: UInt64 = 0xcbf29ce484222325
        for (k, v) in Emoji.entries { for byte in Array((k + "=" + v + "\n").utf8) { h = (h ^ UInt64(byte)) &* 0x100000001b3 } }
        XCTAssertEqual(h, 0x7cc29f173fe0f045)
    }

    func testEmojiCommands() {
        let v = Vault()
        XCTAssertEqual(exEdit(exRun(v, "emoji_replace", path: "N.md", text: "a :tada: b :unknown: c")).text, "a 🎉 b :unknown: c")
        XCTAssertEqual(exFail(exRun(v, "emoji_replace", path: "N.md", text: "plain")), "@m_nothing_changed")
        let sel = exEdit(exRun(v, "emoji_replace", path: "N.md", text: ":a: :tada: :tada:", s: 0, e: 10))
        XCTAssertEqual(sel.text, ":a: 🎉 :tada:")
        XCTAssertEqual(sel.s, 0)
        XCTAssertEqual(sel.e, 1 + 4)   // Kotlin: "🎉".length + 4
        let ins = exEdit(exRun(v, "emoji_insert", ["name": ":TADA:"], path: "N.md", text: "xy", s: 1))
        XCTAssertEqual(ins.text, "x🎉y")
        XCTAssertEqual(ins.s, 1 + 1)   // Kotlin: 1 + "🎉".length
        XCTAssertEqual(exEdit(exRun(v, "emoji_insert", ["name": "partying"], path: "N.md", text: "xy", s: 1)).text, "x🥳y")
        XCTAssertEqual(exFail(exRun(v, "emoji_insert", ["name": "zzzzzz"], path: "N.md", text: "xy", s: 1)), "@m_no_find")
        // emoji cu U+FE0F: tot un singur Character
        let w = exEdit(exRun(v, "emoji_insert", ["name": "warning"], path: "N.md", text: "xy", s: 1))
        XCTAssertEqual(w.text, "x⚠\u{FE0F}y")
        XCTAssertEqual(w.s, 2)
    }

    func testFindReplaceCore() throws {
        let lit = try FindReplace.regex("a.b", false, false)
        exApplyEq("a.b axb A.B", lit, "X", true, "X axb X", 2)
        exApplyEq("a.b axb A.B", try FindReplace.regex("a.b", false, true), "X", true, "X axb A.B", 1)
        exApplyEq("10-20 and 3-4", try FindReplace.regex(#"(\d+)-(\d+)"#, true, true), "$2-$1", false, "20-10 and 4-3", 2)
        exApplyEq("price", try FindReplace.regex("price", false, true), "$5", true, "$5", 1)
        exApplyEq("same", try FindReplace.regex("zzz", false, true), "q", true, "same", 0)
        var bad = 0
        do { _ = try FindReplace.regex("(", true, true) } catch is FindReplace.Bad { bad += 1 }
        do { _ = try FindReplace.regex("", false, true) } catch is FindReplace.Bad { bad += 1 }
        do { _ = try FindReplace.apply("a", try FindReplace.regex("a", true, true), "$9", false) } catch is FindReplace.Bad { bad += 1 }
        XCTAssertEqual(bad, 3)
        XCTAssertEqual(FindReplace.excerpt("x\n  foo bar  \ny", try FindReplace.regex("bar", false, true)), "foo bar")
        XCTAssertTrue(FindReplace.excerpt(String(repeating: "a", count: 200) + " b", try FindReplace.regex("b", false, true)).hasSuffix("…"))
    }

    func testReplaceInNote() {
        let v = Vault()
        let e = exEdit(exRun(v, "replace_note", exRp("foo", "baz"), path: "N.md", text: "foo Foo bar", s: 3))
        XCTAssertEqual(e.text, "baz baz bar")
        XCTAssertEqual(e.s, 3)
        XCTAssertEqual(exEdit(exRun(v, "replace_note", exRp("foo", "baz", cs: "yes"), path: "N.md", text: "foo Foo bar")).text, "baz Foo bar")
        let sel = exEdit(exRun(v, "replace_note", exRp("b", "X"), path: "N.md", text: "aaa bbb aaa", s: 4, e: 7))
        XCTAssertEqual(sel.text, "aaa XXX aaa")
        XCTAssertEqual(sel.s, 4)
        XCTAssertEqual(sel.e, 7)
        XCTAssertEqual(exFail(exRun(v, "replace_note", exRp("zzz", "q"), path: "N.md", text: "abc")), "@m_nothing_changed")
        XCTAssertEqual(exFail(exRun(v, "replace_note", exRp("", "q"), path: "N.md", text: "abc")), "@m_no_find")
        XCTAssertEqual(exFail(exRun(v, "replace_note", exRp("(", "q", regex: "yes"), path: "N.md", text: "abc")), "@m_bad_pattern")
        XCTAssertEqual(exFail(exRun(v, "replace_note", exRp("a", "$9", regex: "yes"), path: "N.md", text: "abc")), "@m_bad_pattern")
        XCTAssertEqual(exEdit(exRun(v, "replace_note", exRp(#"\s+"#, "-", regex: "yes"), path: "N.md", text: "a  \t b")).text, "a-b")
        XCTAssertEqual(exEdit(exRun(v, "replace_note", exRp("abc", ""), path: "N.md", text: "abc")).text, "")
    }

    func testReplaceInVault() {
        let v = Vault()
        v.put("A.md", "foo bar foo")
        v.put("B.md", "none")
        v.put("C/D.md", "Foo")
        let p = exPut(exRun(v, "replace_vault", exRp("foo", "baz")))
        XCTAssertEqual(p.write.sorted { $0.0 < $1.0 }.map { $0.0 + "=" + $0.1 }, ["A.md=baz bar baz", "C/D.md=baz"])
        XCTAssertEqual(p.msg, "@m_replaced|3|2")
        let q = exPut(exRun(v, "replace_vault", exRp("foo", "baz", folder: "C")))
        XCTAssertEqual(q.write.map { $0.0 + "=" + $0.1 }, ["C/D.md=baz"])
        XCTAssertEqual(q.msg, "@m_replaced|1|1")
        XCTAssertEqual(exFail(exRun(v, "replace_vault", exRp("foo", "baz", folder: "Nope"))), "@m_nothing_changed")
        XCTAssertEqual(exFail(exRun(v, "replace_vault", exRp("foo", "foo", cs: "yes"))), "@m_nothing_changed")
        let pre = exShow(exRun(v, "replace_preview", exRp("foo", "baz")))
        XCTAssertEqual(pre.title, "@c_replace_preview")
        XCTAssertEqual(exH(pre.blocks[0]), "@t_replace_found|3|2")
        let apply = exL(pre.blocks[1])
        XCTAssertEqual(apply.count, 1)
        XCTAssertEqual(apply[0].act?.cmd, "replace_vault")
        XCTAssertEqual(apply[0].act?.args, exRp("foo", "baz"))
        let rows = exL(pre.blocks[2])
        XCTAssertEqual(rows.map { $0.text }, ["A", "C/D"])
        XCTAssertEqual(rows[0].sub, "2× foo bar foo")
        XCTAssertEqual(rows[0].path, "A.md")
        XCTAssertEqual(exFail(exRun(v, "replace_preview", exRp("(", "x", regex: "yes"))), "@m_bad_pattern")
        // un tipar care ar bloca motorul se oprește (limita de 2 secunde)
        v.put("Big.md", String(repeating: "a", count: 40) + "!")
        let t0 = Date()
        let o = exRun(v, "replace_vault", exRp("(a+)+$", "x", regex: "yes"))
        let took = Date().timeIntervalSince(t0)
        XCTAssertTrue(took < 15, "took \(took) s")
        switch o {
        case .fail, .put: break
        default: XCTFail("expected Fail or Put, got \(o)")
        }
    }

    func testDiffNotes() {
        let v = Vault()
        v.put("A.md", "one\ntwo\nthree")
        v.put("B.md", "one\n2\nthree\nfour")
        v.put("C.md", "one\ntwo\nthree")
        let r = exShow(exRun(v, "diff_notes", ["other": "B"], path: "A.md"))
        XCTAssertEqual(r.title, "@c_diff_notes")
        XCTAssertEqual(exH(r.blocks[0]), "@t_diff_head|B|2|1")
        guard case .diff(let d) = r.blocks[1] else { return XCTFail("expected a diff block") }
        XCTAssertTrue(d.contains { $0.0 == "-" && $0.1 == "two" })
        XCTAssertTrue(d.contains { $0.0 == "+" && $0.1 == "2" })
        XCTAssertTrue(d.contains { $0.0 == "+" && $0.1 == "four" })
        let same = exShow(exRun(v, "diff_notes", ["other": "C"], path: "A.md"))
        XCTAssertEqual(same.blocks.count, 1)
        XCTAssertEqual(exH(same.blocks[0]), "@t_diff_same")
        XCTAssertEqual(exFail(exRun(v, "diff_notes", ["other": "Nope"], path: "A.md")), "@m_no_note")
        // se acceptă și calea întreagă
        if case .show = exRun(v, "diff_notes", ["other": "B.md"], path: "A.md") {} else { XCTFail("expected Show") }
        // textul din editor (nesalvat) e cel comparat
        let live = exShow(exRun(v, "diff_notes", ["other": "C"], path: "A.md", text: "one\nTWO\nthree"))
        XCTAssertEqual(exH(live.blocks[0]), "@t_diff_head|C|1|1")
    }
}
