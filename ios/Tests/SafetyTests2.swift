import XCTest
@testable import MindStorm

// Oglinda celei de-a doua părți din SafetyTest.kt: criptare (doar unde există CryptoKit), blocuri, registru.
// Pe Linux, unde CryptoKit lipsește, Crypt.encrypt/decrypt întorc nil; testele de criptare (inclusiv jetonul-etalon) rulează numai sub `#if canImport(CryptoKit)`.

/// Jetonul-etalon: sare 0..15, nonce 16..27, textul „Secret ✓ ăâî”, parola „correct horse”.
let sfGold = "%%enc:v1:AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGyHBfng76WTjSiWeBupNzEKhoC0CGL+x6fwLaQG91waHSQ==%%"

/// Poziția (în caractere) a primei apariții a lui `needle` în `t`.
func sfIdx(_ t: String, _ needle: String) -> Int { KU.indexOf(Array(t), Array(needle)) }

final class SafetyTests2: XCTestCase {
    // ---------------------------------------------------------------- criptare

#if canImport(CryptoKit)
    func testCrypt() {
        let salt: [UInt8] = (0..<16).map { UInt8($0) }
        let nonce: [UInt8] = (0..<12).map { UInt8(16 + $0) }
        // valoare de referință: aceeași pe Android, iOS și în orice implementare AES-256-GCM + PBKDF2-HMAC-SHA256 (100 000)
        XCTAssertEqual(Crypt.encrypt("Secret ✓ ăâî", "correct horse", salt: salt, nonce: nonce), sfGold)
        XCTAssertEqual(Crypt.decrypt(sfGold, "correct horse"), "Secret ✓ ăâî")
        XCTAssertNil(Crypt.decrypt(sfGold, "wrong"))
        XCTAssertNil(Crypt.decrypt("%%enc:v1:AAAA%%", "x"))
        XCTAssertNil(Crypt.decrypt("not base64 at all !!", "x"))
        let a = Crypt.encrypt("same", "pw") ?? ""
        let b = Crypt.encrypt("same", "pw") ?? ""
        XCTAssertFalse(a.isEmpty)
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(Crypt.decrypt(a, "pw"), "same")
        XCTAssertEqual(Crypt.count("x \(a) y \(b) z"), 2)
        XCTAssertFalse(Crypt.has("plain %% text %%"))
        // o zonă a textului
        let text = "Public line\nSecret part here\nTail"
        guard let (enc, pos) = Crypt.encryptRange(text, sfIdx(text, "Secret"), sfIdx(text, "\nTail"), "pw") else { return XCTFail("encryptRange") }
        XCTAssertTrue(enc.hasPrefix("Public line\n%%enc:v1:") && enc.hasSuffix("%%\nTail"))
        XCTAssertEqual(pos, enc.count - 5)
        XCTAssertFalse(enc.contains("Secret"))
        let (dec, ok, bad) = Crypt.decryptAll(enc, 0, 0, "pw")
        XCTAssertEqual(dec, text)
        XCTAssertEqual(ok, 1)
        XCTAssertEqual(bad, 0)
        let (same, ok2, bad2) = Crypt.decryptAll(enc, 0, 0, "other")
        XCTAssertEqual(same, enc)
        XCTAssertEqual(ok2, 0)
        XCTAssertEqual(bad2, 1)
        // nimic selectat = tot textul
        XCTAssertEqual(Crypt.decryptAll(Crypt.encryptRange(text, 5, 5, "pw")?.0 ?? "", 3, 3, "pw").0, text)
    }

    func testCryptCommandsAndHistoryPurge() {
        let v = Vault()
        let body = "---\ntags: [a]\n---\n\n# Diary\n\nDear diary, secret."
        v.put("D.md", body)
        // fără selecție se criptează corpul, nu și proprietățile
        let e = sfEdit(sfRun(v, "encrypt_text", ["password": "pw"], path: "D.md"))
        XCTAssertTrue(e.text.hasPrefix("---\ntags: [a]\n---\n%%enc:v1:"))
        XCTAssertFalse(e.text.contains("diary"))
        XCTAssertEqual(sfFail(sfRun(v, "encrypt_text", ["password": ""], path: "D.md")), "@m_password_empty")
        // decriptare
        XCTAssertEqual(sfFail(sfRun(v, "decrypt_text", ["password": "bad"], path: "D.md", text: e.text)), "@m_wrong_password")
        XCTAssertEqual(sfFail(sfRun(v, "decrypt_text", ["password": "pw"], path: "D.md")), "@m_crypt_none")
        let d = sfEdit(sfRun(v, "decrypt_text", ["password": "pw"], path: "D.md", text: e.text))
        XCTAssertEqual(d.text, body)
        // selecție
        let sel = sfEdit(sfRun(v, "encrypt_text", ["password": "pw"], path: "D.md", s: sfIdx(body, "Dear"), e: body.count))
        XCTAssertTrue(sel.text.contains("Diary\n\n%%enc:v1:"))

        // textul vechi în clar dispare din istoric când nota devine criptată
        v.put("D.md", e.text)
        History.onSave(v, "D.md", "plain old", "plain new", sfToday, "09:00").apply(v)
        XCTAssertEqual(History.versions(v, "D.md").count, 1)
        let purge = History.onSave(v, "D.md", body, e.text, sfToday, "12:00")
        XCTAssertTrue(purge.write.isEmpty)
        XCTAssertEqual(purge.delete.count, 1)
        purge.apply(v)
        XCTAssertTrue(History.versions(v, "D.md").isEmpty)
    }
#else
    /// Fără CryptoKit: criptarea e „indisponibilă”, restul (numărarea jetoanelor, comenzile) rămâne în picioare.
    func testCryptUnavailable() {
        XCTAssertFalse(Crypt.available)
        XCTAssertNil(Crypt.encrypt("x", "pw"))
        XCTAssertNil(Crypt.decrypt(sfGold, "correct horse"))
        XCTAssertEqual(Crypt.count("x \(sfGold) y \(sfGold) z"), 2)
        XCTAssertTrue(Crypt.has(sfGold))
        XCTAssertFalse(Crypt.has("plain %% text %%"))
        let v = Vault()
        v.put("D.md", "---\ntags: [a]\n---\n\n# Diary\n\nDear diary, secret.")
        XCTAssertEqual(sfFail(sfRun(v, "encrypt_text", ["password": "pw"], path: "D.md")), "@m_nothing_changed")
        XCTAssertEqual(sfFail(sfRun(v, "encrypt_text", ["password": ""], path: "D.md")), "@m_password_empty")
        XCTAssertEqual(sfFail(sfRun(v, "decrypt_text", ["password": "pw"], path: "D.md")), "@m_crypt_none")
        XCTAssertEqual(sfFail(sfRun(v, "decrypt_text", ["password": "correct horse"], path: "D.md", text: "a\n" + sfGold)), "@m_wrong_password")
    }
#endif

    /// Partea de istoric a testului Kotlin, fără criptare efectivă: o notă care conține un jeton `%%enc:v1:…%%` își pierde versiunile în clar.
    func testHistoryPurgeOnEncryptedText() {
        let v = Vault()
        let body = "---\ntags: [a]\n---\n\n# Diary\n\nDear diary, secret."
        let enc = "---\ntags: [a]\n---\n" + sfGold
        v.put("D.md", enc)
        History.onSave(v, "D.md", "plain old", "plain new", sfToday, "09:00").apply(v)
        XCTAssertEqual(History.versions(v, "D.md").count, 1)
        let purge = History.onSave(v, "D.md", body, enc, sfToday, "12:00")
        XCTAssertTrue(purge.write.isEmpty)
        XCTAssertEqual(purge.delete.count, 1)
        purge.apply(v)
        XCTAssertTrue(History.versions(v, "D.md").isEmpty)
    }

    // ---------------------------------------------------------------- blocuri

    func testBlocks() {
        let v = Vault()
        let a = "# Alpha\n\nFirst para line\ncontinues here\n\n- item one\n- item two ^k1\n  - child of two\n- item three\n"
        v.put("Alpha.md", a)
        v.put("Beta.md", "See ((k1)) and ((nope)) and `((k1))`.\n\n```\n((k1))\n```\n")
        XCTAssertEqual(Blocks.idOf("- item two ^k1"), "k1")
        XCTAssertNil(Blocks.idOf("no id here"))
        // id deterministic, fără ciocniri
        let i1 = Blocks.newId("Alpha.md\nline", [])
        XCTAssertEqual(i1.count, 6)
        XCTAssertEqual(i1, Blocks.newId("Alpha.md\nline", []))
        XCTAssertNotEqual(Blocks.newId("Alpha.md\nline", [i1]), i1)
        XCTAssertTrue(i1.allSatisfy { ($0 >= "0" && $0 <= "9") || ($0 >= "a" && $0 <= "z") })
        // linia țintă
        XCTAssertEqual(Blocks.targetLine(a, sfIdx(a, "First")), 3)
        XCTAssertEqual(Blocks.targetLine(a, sfIdx(a, "- item two")), 6)
        XCTAssertNil(Blocks.targetLine(a, sfIdx(a, "\n\n- item one") + 1))
        XCTAssertNil(Blocks.targetLine("---\ntags: [x]\n---\nbody", 5))
        // conținutul blocului: elementul de listă cu subelementele lui
        XCTAssertEqual(v.block("Alpha.md", "k1"), "- item two\n  - child of two")
        let f = Blocks.find(v, "k1")
        XCTAssertEqual(f?.0, "Alpha.md")
        XCTAssertEqual(f?.1, "- item two\n  - child of two")
        XCTAssertNil(Blocks.find(v, "zzz"))
        let sr = Blocks.search(v, "ITEM two", 5)
        XCTAssertEqual(sr.count, 1)
        XCTAssertEqual(sr.first?.0, "Alpha.md")
        XCTAssertEqual(sr.first?.1, "k1")
        XCTAssertEqual(sr.first?.2, "- item two\n  - child of two")
        // referințe: cele din cod nu contează
        let beta = v.text("Beta.md") ?? ""
        XCTAssertEqual(Blocks.refs(beta), ["k1", "nope"])
        XCTAssertEqual(Blocks.expand(v, beta), "See item two child of two and ((nope)) and `((k1))`.\n\n```\n((k1))\n```\n")
        XCTAssertEqual(Blocks.expand(v, "no refs"), "no refs")
        // verificare
        let chk = Blocks.check(v)
        guard case .h(let h0) = chk.blocks[0], case .h(let h1) = chk.blocks[1], case .l(let li) = chk.blocks[2] else { return XCTFail("raportul de blocuri") }
        XCTAssertEqual(h0, "@t_block_ids|1")
        XCTAssertEqual(h1, "@t_block_broken|1")
        XCTAssertEqual(li[0].text, "((nope))")
    }

    func testBlockCommands() {
        let v = Vault()
        let a = "# Alpha\n\nFirst para line\ncontinues here\n\n- item two ^k1\n"
        v.put("Alpha.md", a)
        // id nou la sfârșitul paragrafului
        let e = sfEdit(sfRun(v, "block_id", path: "Alpha.md", s: sfIdx(a, "First") + 3))
        let id = TaskKit.Rx(TaskKit.icu(#"continues here \^([a-z0-9]{6})\n"#)).find(e.text)?.g[1] ?? ""
        XCTAssertEqual(id.count, 6)
        XCTAssertEqual(e.s, sfIdx(a, "First") + 3)
        XCTAssertEqual(e.e, e.s)
        // pe o linie care are deja id se copiază legătura
        guard case .clip(let link, _) = sfRun(v, "block_id", path: "Alpha.md", s: sfIdx(a, "item two")) else { return XCTFail("clip") }
        XCTAssertEqual(link, "[[Alpha#^k1]]")
        XCTAssertNotNil(sfFail(sfRun(v, "block_id", path: "Alpha.md", s: sfIdx(a, "\n\n- item") + 1)))
        // legătură spre un bloc, după cuvinte
        v.put("Notes.md", "x")
        XCTAssertEqual(sfEdit(sfRun(v, "block_link", ["find": "item two"], path: "Notes.md", text: "x", s: 1)).text, "x[[Alpha#^k1]]")
        XCTAssertEqual(sfEdit(sfRun(v, "block_link", ["find": "item two", "style": "ref"], path: "Notes.md", text: "x", s: 0, e: 1)).text, "((k1))")
        XCTAssertNotNil(sfFail(sfRun(v, "block_link", ["find": "nothing like it"], path: "Notes.md")))
        XCTAssertNotNil(sfFail(sfRun(v, "block_link", ["find": ""], path: "Notes.md")))
        XCTAssertFalse(sfShow(sfRun(v, "block_check")).blocks.isEmpty)
        XCTAssertNotNil(Commands.find("block_id"))
    }

    // ---------------------------------------------------------------- registru

    func testRegistry() {
        // Ca în Kotlin: 128 de opțiuni (ultimele 6: replace, note_diff, srs_export, emoji, urls, task_progress, adăugate în felia 8).
        XCTAssertEqual(Opts.all.count, 128)
        let ids = Opts.all.map { $0.id }
        XCTAssertEqual(ids.count, Set(ids).count)
        for g in ["safety", "learn", "cite"] {
            XCTAssertTrue(Opts.all.contains { $0.group == g })
            XCTAssertTrue(Opts.groups.contains(g))
        }
        for c in Commands.all where !c.id.hasPrefix("act_") { XCTAssertNotNil(Opts.byId[c.opt], "option \(c.opt) of \(c.id)") }
        let withCmd = ["hist_list", "hist_snapshot", "hist_restore", "hist_deleted", "hist_clear", "crypt", "srs_new", "srs_cards", "srs_review", "srs_stats", "srs_reset",
                       "bib_import", "bib_cite", "bib_list", "bib_bibliography", "bib_export", "bib_check", "block_id", "block_link", "block_check", "capture", "bookmarks", "searches", "mindmap"]
        for o in withCmd { XCTAssertTrue(Commands.all.contains { $0.opt == o }, "no command for \(o)") }
        let all = Commands.all.map { $0.id }
        XCTAssertEqual(all.count, Set(all).count)
        XCTAssertTrue(Commands.available(Options(["crypt": false]), hasNote: true).allSatisfy { $0.id != "encrypt_text" })
        XCTAssertTrue(Commands.available(Options(), hasNote: true).contains { $0.id == "srs_review" })
        XCTAssertTrue(Commands.available(Options(), hasNote: true).allSatisfy { !$0.id.hasPrefix("act_") })
    }

    /// Id-urile, opțiunile și „needsNote” ale celor patru obiecte, în ordinea din Kotlin (id|opțiune|1 dacă lucrează pe nota deschisă).
    private static let expected: [[String]] = [
        ["hist_list|hist_list|1", "hist_snapshot|hist_snapshot|1", "hist_restore|hist_restore|1", "hist_deleted|hist_deleted|0", "hist_clear|hist_clear|1",
         "act_hist_diff|hist_list|0", "act_hist_restore|hist_restore|0", "act_hist_undelete|hist_deleted|0", "encrypt_text|crypt|1", "decrypt_text|crypt|1"],
        ["bib_import|bib_import|0", "bib_cite|bib_cite|1", "bib_list|bib_list|0", "bib_bibliography|bib_bibliography|1", "bib_export|bib_export|0", "bib_check|bib_check|0"],
        ["srs_new|srs_new|1", "srs_cloze|srs_new|1", "srs_cards|srs_cards|1", "srs_review|srs_review|0", "srs_stats|srs_stats|0", "srs_reset|srs_reset|1",
         "act_srs_show|srs_review|0", "act_srs_grade|srs_review|0"],
        ["block_id|block_id|1", "block_link|block_link|1", "block_check|block_check|0", "capture|capture|0", "bookmark_add|bookmarks|1", "bookmark_remove|bookmarks|1",
         "bookmarks|bookmarks|0", "search_save|searches|0", "searches|searches|0", "search_run|searches|0", "search_delete|searches|0", "act_search_run|searches|0",
         "mindmap|mindmap|1", "mindmap_canvas|mindmap|1"],
    ]

    func testCommandOrder() {
        let adders: [(inout [Cmd]) -> Void] = [{ CmdSafety.add(&$0) }, { CmdCite.add(&$0) }, { CmdLearn.add(&$0) }, { CmdNav.add(&$0) }]
        var every: [String] = []
        for (i, add) in adders.enumerated() {
            var l: [Cmd] = []
            add(&l)
            XCTAssertEqual(l.map { $0.id + "|" + $0.opt + "|" + ($0.needsNote ? "1" : "0") }, SafetyTests2.expected[i])
            every += l.map { $0.id }
        }
        // în registrul global cele patru obiecte apar în aceeași ordine
        let mine = Set(every)
        XCTAssertEqual(Commands.all.map { $0.id }.filter { mine.contains($0) }, every)
    }
}
