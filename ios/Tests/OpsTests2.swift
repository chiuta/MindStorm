import XCTest
@testable import MindStorm

// Oglinda lui OpsTest.kt (2/3): separare și extragere, îmbinare, operații pe notă, Zettelkasten, note-dosar. Ajutoarele sunt în OpsTests.swift.
final class OpsTests2: XCTestCase {
    func testSplitAndExtract() {
        let v = Vault()
        let t = "---\ntags: [x]\n---\nIntro\n\n## One\nbody one\n### Sub\nsub text\n\n## Two\nbody two\n"
        v.put("Dir/Main.md", t)
        opsApply(v, opsRun(v, "split_headings", ["level": "2", "leave": "link"], path: "Dir/Main.md"))
        XCTAssertEqual("---\ntags: [x]\n---\nIntro\n\n[[One]]\n[[Two]]\n", v.text("Dir/Main.md"))
        XCTAssertEqual("# One\nbody one\n## Sub\nsub text\n", v.text("Dir/One.md"))
        XCTAssertEqual("# Two\nbody two\n", v.text("Dir/Two.md"))
        let v2 = Vault(); v2.put("M.md", "## A\nx\n## A\ny\n")
        opsApply(v2, opsRun(v2, "split_headings", ["level": "2", "leave": "embed"], path: "M.md"))
        XCTAssertEqual("![[A]]\n![[A 2]]\n", v2.text("M.md"))
        XCTAssertTrue(opsFail(opsRun(v2, "split_headings", ["level": "5"], path: "M.md")))

        let v3 = Vault()
        let t3 = "start\nPick this text now\nend\n"
        v3.put("S.md", t3)
        let s0 = opsIdx(t3, "Pick"), e0 = opsIdx(t3, " now")
        opsApply(v3, opsRun(v3, "extract_selection", ["leave": "link"], path: "S.md", text: t3, s: s0, e: e0))
        XCTAssertEqual("start\n[[Pick this text]] now\nend\n", v3.text("S.md"))
        XCTAssertEqual("Pick this text\n", v3.text("Pick this text.md"))
        XCTAssertTrue(opsFail(opsRun(v3, "extract_selection", [:], path: "S.md", text: t3, s: 3, e: 3)))

        let v4 = Vault()
        let t4 = "# Top\n\n## Part\ntext part\n\n## Rest\nrest\n"
        v4.put("P.md", t4)
        opsApply(v4, opsRun(v4, "extract_heading", ["leave": "embed"], path: "P.md", text: t4, s: opsIdx(t4, "text part")))
        XCTAssertEqual("# Top\n\n![[Part]]\n## Rest\nrest\n", v4.text("P.md"))
        XCTAssertEqual("# Part\ntext part\n", v4.text("Part.md"))

        let v5 = Vault()
        let t5 = "## A\naaa\n## B\nbbb\n"
        v5.put("S.md", t5); v5.put("T.md", "target\n")
        opsApply(v5, opsRun(v5, "move_heading", ["to": "T", "leave": "link"], path: "S.md", text: t5, s: opsIdx(t5, "aaa")))
        XCTAssertEqual("[[T#A]]\n## B\nbbb\n", v5.text("S.md"))
        XCTAssertEqual("target\n\n## A\naaa\n", v5.text("T.md"))
        opsApply(v5, opsRun(v5, "move_selection", ["to": "New one"], path: "S.md", text: v5.text("S.md"), s: 0, e: 7))
        XCTAssertEqual("\n## B\nbbb\n", v5.text("S.md"))
        XCTAssertEqual("[[T#A]]\n", v5.text("New one.md"))
        XCTAssertTrue(opsFail(opsRun(v5, "move_heading", ["to": "S"], path: "S.md", text: "## B\nx\n", s: 0)))
    }

    func testMergeNotes() {
        let v = Vault()
        v.put("Keep.md", "# Keep\nkeep body\n")
        v.put("Gone.md", "---\naliases: [Old name]\n---\n# Gone\ngone body links [[Gone]] and [[Keep]]\n")
        v.put("Ref1.md", "see [[Gone]] and [[Gone#Gone|x]] and [[Gone|shown]] ![[Gone]]\n")
        v.put("Ref2.md", "nothing\n")
        let o = opsRun(v, "note_merge", ["into": "Keep", "heading": "yes"], path: "Gone.md")
        opsApply(v, o)
        XCTAssertNil(v.text("Gone.md"))
        let k = v.text("Keep.md")!
        XCTAssertTrue(k.contains("## Gone\n\n# Gone\ngone body links Gone and [[Keep]]"))
        XCTAssertTrue(k.contains("aliases: [Old name]"))
        XCTAssertEqual("see [[Keep|Gone]] and [[Keep#Gone|x]] and [[Keep|shown]] ![[Keep]]\n", v.text("Ref1.md"))
        XCTAssertEqual("nothing\n", v.text("Ref2.md"))
        XCTAssertEqual("Keep.md", opsPut(o)?.open)
        XCTAssertTrue(opsFail(opsRun(v, "note_merge", ["into": "Nope"], path: "Keep.md")))
        XCTAssertTrue(opsFail(opsRun(v, "note_merge", ["into": "Keep"], path: "Keep.md")))
    }

    func testMergeScope() {
        let v = Vault()
        v.put("Notes/A.md", "alpha text\n"); v.put("Notes/B.md", "beta text links [[A]]\n"); v.put("Other.md", "uses [[A]] and [[B]]\n")
        opsApply(v, opsRun(v, "merge_notes", ["scope": "Notes", "into": "All", "delete": "yes"]))
        XCTAssertNil(v.text("Notes/A.md")); XCTAssertNil(v.text("Notes/B.md"))
        XCTAssertEqual("# All\n\n## A\n\nalpha text\n\n## B\n\nbeta text links A\n", v.text("All.md"))
        XCTAssertEqual("uses [[All|A]] and [[All|B]]\n", v.text("Other.md"))
        let v2 = Vault(); v2.put("F/A.md", "a\n"); v2.put("F/B.md", "b\n")
        opsApply(v2, opsRun(v2, "merge_notes", ["scope": "F", "into": "M"]))
        XCTAssertEqual(Set(["F/A.md", "F/B.md", "M.md"]), Set(v2.paths))
    }

    func testNoteOps() {
        let v = Vault()
        v.put("A/Note.md", "body [[Other]]\n"); v.put("Other.md", "link [[Note]] and [[A/Note|n]] and ![[Note]]\n")
        opsApply(v, opsRun(v, "note_duplicate", path: "A/Note.md"))
        XCTAssertEqual("body [[Other]]\n", v.text("A/Note copy.md"))
        opsApply(v, opsRun(v, "note_move", ["folder": "Z"], path: "A/Note.md"))
        XCTAssertEqual("body [[Other]]\n", v.text("Z/Note.md"))
        XCTAssertEqual("link [[Note]] and [[Z/Note|n]] and ![[Note]]\n", v.text("Other.md"))
        XCTAssertTrue(opsMsg(opsRun(v, "note_move", ["folder": "Z"], path: "Z/Note.md")))
        v.put("Z2/Note.md", "z\n")
        XCTAssertTrue(opsFail(opsRun(v, "note_move", ["folder": "Z2"], path: "Z/Note.md")))
        XCTAssertTrue(opsFail(opsRun(v, "note_delete_clean", ["confirm": "no"], path: "Z/Note.md")))
        v.remove("Z2/Note.md")
        opsApply(v, opsRun(v, "note_delete_clean", ["confirm": "yes"], path: "Z/Note.md"))
        XCTAssertNil(v.text("Z/Note.md"))
        XCTAssertEqual("link Note and n and \n", v.text("Other.md"))
        let r1 = opsPut(opsRun(v, "note_random", ["scope": "A"]))
        let r2 = opsPut(opsRun(v, "note_random", ["scope": "A"]))
        XCTAssertEqual(r1?.open, r2?.open)
        XCTAssertEqual("A/Note copy.md", r1?.open)
        XCTAssertTrue(opsFail(opsRun(v, "note_random", ["scope": "nope"])))
    }

    func testZettel() {
        let v = Vault()
        let o = opsRun(v, "zettel_new", ["title": "An idea", "folder": "Z"])
        XCTAssertEqual("Z/202612191030 An idea.md", opsPut(o)?.open)
        opsApply(v, o)
        XCTAssertEqual("# An idea\n\n", v.text("Z/202612191030 An idea.md"))
        XCTAssertTrue(opsFail(opsRun(v, "zettel_new", ["title": "An idea", "folder": "Z"])))
        v.put("Plain.md", "x\n"); v.put("Ref.md", "[[Plain]]\n")
        opsApply(v, opsRun(v, "zettel_id", path: "Plain.md"))
        XCTAssertEqual("[[202612191030 Plain]]\n", v.text("Ref.md"))
        XCTAssertTrue(opsFail(opsRun(v, "zettel_id", path: "202612191030 Plain.md")))
    }

    func testFolderNotes() {
        let v = Vault()
        v.put("Proj/Alpha.md", "a #proj\n"); v.put("Proj/Beta.md", "b #proj\n"); v.put("Proj/Sub/Deep.md", "d\n"); v.put("Proj/Sub/Sub.md", "# Sub\n")
        let o = opsRun(v, "folder_note", ["folder": "Proj"])
        XCTAssertEqual("Proj/Proj.md", opsPut(o)?.open)
        opsApply(v, o)
        XCTAssertEqual("# Proj\n\n%% index:start %%\n- [[Alpha]]\n- [[Beta]]\n- 📁 [[Sub]]\n%% index:end %%\n", v.text("Proj/Proj.md"))
        v.put("Proj/Gamma.md", "g\n")
        opsApply(v, opsRun(v, "folder_note", ["folder": "Proj"]))
        let t2 = v.text("Proj/Proj.md")!
        XCTAssertTrue(t2.contains("- [[Gamma]]"))
        XCTAssertEqual(1, t2.components(separatedBy: "index:start").count - 1)
        v.put("Proj/Proj.md", "# Mine\ntext\n")
        opsApply(v, opsRun(v, "folder_note", ["folder": "Proj"]))
        XCTAssertTrue(v.text("Proj/Proj.md")!.hasPrefix("# Mine\ntext\n\n%% index:start %%"))

        opsApply(v, opsRun(v, "moc_tag", ["tag": "proj", "title": "Map"]))
        XCTAssertEqual("# Map\n\n%% moc:start %%\n- [[Alpha]]\n- [[Beta]]\n%% moc:end %%\n", v.text("Map.md"))
        let e = opsEdit(opsRun(v, "insert_index", ["scope": "#proj", "style": "list"], path: "X.md", text: "ab", s: 1, e: 1))
        XCTAssertEqual("a- [[Alpha]]\n- [[Beta]]b", e?.text)
        let tb = opsEdit(opsRun(v, "insert_index", ["scope": "#proj", "style": "table"], path: "X.md", text: "", s: 0, e: 0))
        XCTAssertTrue(tb?.text.hasPrefix("| Note | Words |\n| --- | --- |\n| [[Alpha]] | ") ?? false)
        XCTAssertTrue(opsFail(opsRun(v, "insert_index", ["scope": "#none"], path: "X.md", text: "", s: 0, e: 0)))
    }
}
