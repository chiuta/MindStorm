import XCTest
@testable import MindStorm

// Oglinda lui OpsTest.kt (3/3): proprietăți în masă, redenumiri în masă, titluri, registrul comenzilor (fără comenzile de analiză). Ajutoarele sunt în OpsTests.swift.
final class OpsTests3: XCTestCase {
    func testBulkProps() {
        let v = Vault()
        v.put("A.md", "---\nstatus: draft\naliases: [x]\n---\n# Alpha Title\n"); v.put("B.md", "# Beta\ntext\n"); v.put("Dir/C.md", "---\nstatus: done\n---\nc\n")
        opsApply(v, opsRun(v, "props_set", ["scope": "Dir", "key": "status", "value": "archived"]))
        XCTAssertTrue(v.text("Dir/C.md")!.contains("status: archived"))
        opsApply(v, opsRun(v, "props_set", ["scope": "", "key": "list", "value": "[a, b]"]))
        XCTAssertTrue(v.text("B.md")!.contains("list: [a, b]"))
        opsApply(v, opsRun(v, "props_rename", ["scope": "", "old": "status", "new": "state"]))
        XCTAssertTrue(v.text("A.md")!.contains("state: draft") && v.text("Dir/C.md")!.contains("state: archived"))
        opsApply(v, opsRun(v, "props_add_item", ["scope": "", "key": "tags", "item": "t1"]))
        XCTAssertTrue(v.text("B.md")!.contains("tags: [t1]"))
        opsApply(v, opsRun(v, "props_remove_item", ["scope": "", "key": "tags", "item": "t1"]))
        XCTAssertFalse(v.text("B.md")!.contains("t1"))
        opsApply(v, opsRun(v, "props_remove", ["scope": "where state = draft", "key": "state"]))
        XCTAssertFalse(v.text("A.md")!.contains("state"))
        XCTAssertTrue(v.text("Dir/C.md")!.contains("state"))
        opsApply(v, opsRun(v, "aliases_from_h1", ["scope": ""]))
        XCTAssertTrue(v.text("A.md")!.contains("Alpha Title"))
        XCTAssertTrue(opsFail(opsRun(v, "props_set", ["key": ""])))
        XCTAssertEqual("---\naliases: [Z]\n---\nb", opsEdit(opsRun(v, "alias_add", ["alias": "Z"], path: "N.md", text: "b"))?.text)

        guard let r = opsReport(opsRun(v, "props_report")), case .l(let items) = r.blocks[0] else { return XCTFail("expected report") }
        XCTAssertTrue(items.contains { $0.text.hasPrefix("state (1)") })
        guard let vals = opsReport(opsRun(v, "props_values", ["key": "state"])), case .l(let vi) = vals.blocks[1] else { return XCTFail("expected report") }
        XCTAssertEqual("archived", vi[0].text)
        guard let notes = opsReport(opsRun(v, "act_props_notes", ["key": "state", "value": "archived"])), case .l(let ni) = notes.blocks[1] else { return XCTFail("expected report") }
        XCTAssertEqual("Dir/C.md", ni[0].path)
    }

    func testBulkRename() {
        let v = Vault()
        v.put("Dir/Old Name.md", "x"); v.put("Dir/old other.md", "y"); v.put("Dir/Keep.md", "---\ntitle: From Prop\n---\n"); v.put("Ref.md", "[[Old Name]] [[old other]]\n")
        opsApply(v, opsRun(v, "rename_replace", ["scope": "Dir", "find": "old", "replace": "new"]))
        XCTAssertEqual(Set(["Dir/new Name.md", "Dir/new other.md", "Dir/Keep.md", "Ref.md"]), Set(v.paths))
        XCTAssertEqual("[[new Name]] [[new other]]\n", v.text("Ref.md"))
        opsApply(v, opsRun(v, "rename_affix", ["scope": "Dir", "prefix": "P-", "suffix": "-S"]))
        XCTAssertTrue(v.paths.contains("Dir/P-Keep-S.md"))
        opsApply(v, opsRun(v, "rename_case", ["scope": "Dir", "mode": "slug"]))
        XCTAssertTrue(v.paths.contains("Dir/p-keep-s.md") && v.paths.contains("Dir/p-new-name-s.md"))
        opsApply(v, opsRun(v, "rename_from_prop", ["scope": "Dir", "key": "title"]))
        XCTAssertTrue(v.paths.contains("Dir/From Prop.md"))
        opsApply(v, opsRun(v, "rename_case", ["scope": "Dir", "mode": "title"]))
        XCTAssertTrue(v.paths.contains("Dir/From Prop.md"))
        let c = Vault(); c.put("a.md", "1"); c.put("A.md", "2")
        let o = opsRun(c, "rename_case", ["scope": "", "mode": "upper"])
        guard let p = opsPut(o) else { return XCTFail("expected Put") }
        XCTAssertEqual(0, p.rename.count)
        XCTAssertTrue((p.msg ?? "").hasSuffix("|0|1") || (p.msg ?? "").contains("|1"))
        XCTAssertTrue(opsFail(opsRun(c, "rename_replace", ["find": ""])))
    }

    func testHeadings() {
        let v = Vault()
        v.put("A.md", "# A\n## Old head\ntext [[#Old head]]\n")
        v.put("B.md", "see [[A#Old head]] and [[A#old head|x]] and [[A#Other]] and [[C#Old head]]\n"); v.put("C.md", "## Old head\n")
        let t = v.text("A.md")!
        opsApply(v, opsRun(v, "heading_rename", ["to": "New head"], path: "A.md", text: t, s: opsIdx(t, "text")))
        XCTAssertEqual("# A\n## New head\ntext [[#New head]]\n", v.text("A.md"))
        XCTAssertEqual("see [[A#New head]] and [[A#New head|x]] and [[A#Other]] and [[C#Old head]]\n", v.text("B.md"))
        XCTAssertTrue(opsFail(opsRun(v, "heading_rename", ["to": "x"], path: "N.md", text: "no headings", s: 0)))

        v.put("Plain Name.md", "## Not h1\n# Real Title\nx\n")
        let o = opsRun(v, "sync_name_to_h1", path: "Plain Name.md")
        XCTAssertEqual("Real Title.md", opsPut(o)?.open)
        XCTAssertEqual("# Plain Name\nx", opsEdit(opsRun(v, "sync_h1_to_name", path: "Plain Name.md", text: "# Real Title\nx"))?.text)
        XCTAssertEqual("---\na: 1\n---\n# Plain Name\nbody", opsEdit(opsRun(v, "sync_h1_to_name", path: "Plain Name.md", text: "---\na: 1\n---\nbody"))?.text)
    }

    /// Registrul local (CmdOps): comenzile de analiză (health, graph_stats, similar, stats, goals) sunt în altă felie și nu se verifică aici.
    func testRegistry() {
        let reg = opsReg
        for c in reg { XCTAssertNotNil(Opts.byId[c.opt], "opțiune lipsă pentru \(c.id)") }
        let ids = reg.map { $0.id }
        XCTAssertEqual(ids.count, Set(ids).count)
        XCTAssertEqual(43, reg.count)
        // fiecare comandă merge pe un vault gol fără să se oprească (poate eșua cu mesaj)
        let v = Vault()
        for c in reg {
            let ctx = Ctx(vault: v, path: c.needsNote ? "N.md" : nil, text: "text", s: 0, e: 0, today: opsToday, time: "10:30", lang: "en", opts: Options())
            _ = c.run(ctx, [:])
        }
        let on = Set(reg.filter { Options().on($0.opt) }.map { $0.opt })
        XCTAssertTrue(on.isSuperset(of: ["tag_ops", "auto_link"]))
        let off = Options()
        off.set("tag_ops", false)
        XCTAssertTrue(reg.filter { off.on($0.opt) }.allSatisfy { $0.opt != "tag_ops" })
    }
}
