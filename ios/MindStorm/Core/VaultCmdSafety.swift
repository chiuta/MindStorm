import Foundation

// Portul Swift al CmdSafety.kt: istoric de versiuni (instantanee, diferențe, restaurare, note șterse) și criptarea textului.
// Pozițiile din text sunt în caractere, ca în restul comenzilor. Fără CryptoKit (Linux) criptarea întoarce „@m_nothing_changed”.

enum CmdSafety {
    private static let YESNO: [String] = ["no", "yes"]
    private static let noParams: (Ctx) -> [Param] = { _ in [] }

    private static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    private static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: run))
    }

    private static func arg(_ a: [String: String], _ k: String) -> String { TaskKit.trim(a[k] ?? "") }

    private static func vid(_ path: String, _ x: Version) -> String { x.file.removingPrefix(History.dir(path)).removingSuffix(".md") }

    private static func restore(_ c: Ctx, _ path: String, _ ver: Version) -> Out {
        guard let old = c.vault.text(ver.file) else { return .fail("@m_hist_missing") }
        let cur: String = path == c.path ? c.text : (c.vault.text(path) ?? "")
        var w: [(String, String)] = []
        if !TaskKit.isBlank(cur) && !TaskKit.eq(cur, old) {
            w.append((History.file(path, History.stamp(c.today, c.time), "before-restore"), cur))
        }
        w.append((path, old))
        return .put(write: w, open: path, msg: "@m_hist_restored|" + ver.date + " " + ver.time)
    }

    /// Poziția (în caractere) de după antet: după al `n`-lea sfârșit de linie, cel mult lungimea textului.
    private static func bodyStart(_ text: String) -> Int {
        let n = Md.frontmatter(text).1
        var seen = 0
        var i = 0
        for ch in text {
            if seen >= n { break }
            i += 1
            if ch == "\n" || ch == "\r\n" { seen += 1 }
        }
        return i
    }

    static func add(_ l: inout [Cmd]) {
        addHistory(&l)
        addActs(&l)
        addCrypt(&l)
    }

    private static func addHistory(_ l: inout [Cmd]) {
        note(&l, "hist_list", "hist_list", noParams) { (c: Ctx, _: [String: String]) -> Out in
            .show(History.report(c.vault, c.path ?? "", c.text))
        }

        note(&l, "hist_snapshot", "hist_snapshot", { (_: Ctx) -> [Param] in [Param(key: "label", def: "")] }) { (c: Ctx, a: [String: String]) -> Out in
            let lab = arg(a, "label")
            let f = History.file(c.path ?? "", History.stamp(c.today, c.time), lab.isEmpty ? "manual" : lab)
            return .put(write: [(f, c.text)], msg: "@m_hist_saved")
        }

        note(&l, "hist_restore", "hist_restore", { (c: Ctx) -> [Param] in
            let p = c.path ?? ""
            let vs: [String] = History.versions(c.vault, p).prefix(30).map { vid(p, $0) }
            return [Param(key: "version", def: vs.first ?? "", choices: vs)]
        }) { (c: Ctx, a: [String: String]) -> Out in
            let p = c.path ?? ""
            guard let ver = History.versions(c.vault, p).first(where: { TaskKit.eq(vid(p, $0), arg(a, "version")) }) else { return .fail("@m_hist_missing") }
            return restore(c, p, ver)
        }

        glob(&l, "hist_deleted", "hist_deleted", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let d = History.deleted(c.vault)
            if d.isEmpty { return .show(VReport(title: "@c_hist_deleted", blocks: [.h("@t_hist_none_deleted")])) }
            let items: [RItem] = d.map { (x: (String, Version)) -> RItem in
                RItem(text: x.0.removingSuffix(".md"), path: nil, sub: x.1.date + " " + x.1.time, act: Act(cmd: "act_hist_undelete", args: ["path": x.0]))
            }
            return .show(VReport(title: "@c_hist_deleted", blocks: [.l(items)]))
        }

        note(&l, "hist_clear", "hist_clear", { (_: Ctx) -> [Param] in [Param(key: "confirm", def: "no", choices: YESNO)] }) { (c: Ctx, a: [String: String]) -> Out in
            if arg(a, "confirm") != "yes" { return .fail("@m_confirm") }
            let vs = History.versions(c.vault, c.path ?? "")
            if vs.isEmpty { return .fail("@m_nothing_changed") }
            return .put(delete: vs.map { $0.file }, msg: "@m_hist_cleared|\(vs.count)")
        }
    }

    private static func addActs(_ l: inout [Cmd]) {
        l.append(Cmd(id: "act_hist_diff", opt: "hist_list", needsNote: false, params: noParams, run: { (c: Ctx, a: [String: String]) -> Out in
            let path = arg(a, "path")
            let file = arg(a, "file")
            guard let ver = History.versions(c.vault, path).first(where: { TaskKit.eq($0.file, file) }) else { return .fail("@m_hist_missing") }
            let cur: String = path == c.path ? c.text : (c.vault.text(path) ?? "")
            let d = LineDiff.context(LineDiff.lines(c.vault.text(file) ?? "", cur))
            let act = Act(cmd: "act_hist_restore", args: ["path": path, "file": file])
            return .show(VReport(title: "@t_hist_diff|" + ver.date + " " + ver.time, blocks: [.diff(d), .l([RItem(text: "@t_hist_restore", act: act)])]))
        }))
        l.append(Cmd(id: "act_hist_restore", opt: "hist_restore", needsNote: false, params: noParams, run: { (c: Ctx, a: [String: String]) -> Out in
            let path = arg(a, "path")
            guard let ver = History.versions(c.vault, path).first(where: { TaskKit.eq($0.file, arg(a, "file")) }) else { return .fail("@m_hist_missing") }
            return restore(c, path, ver)
        }))
        l.append(Cmd(id: "act_hist_undelete", opt: "hist_deleted", needsNote: false, params: noParams, run: { (c: Ctx, a: [String: String]) -> Out in
            let path = arg(a, "path")
            guard let ver = History.versions(c.vault, path).first else { return .fail("@m_hist_missing") }
            if c.vault.text(path) != nil { return .fail("@m_exists") }
            return .put(write: [(path, c.vault.text(ver.file) ?? "")], open: path, msg: "@m_hist_restored|" + ver.date + " " + ver.time)
        }))
    }

    private static func addCrypt(_ l: inout [Cmd]) {
        note(&l, "encrypt_text", "crypt", { (_: Ctx) -> [Param] in [Param(key: "password")] }) { (c: Ctx, a: [String: String]) -> Out in
            let pw = a["password"] ?? ""
            if pw.isEmpty { return .fail("@m_password_empty") }
            var s = c.s
            var e = c.e
            if c.s == c.e { s = bodyStart(c.text); e = c.text.count }
            if s >= e || TaskKit.isBlank(KU.sub(Array(c.text), s, e)) { return .fail("@m_nothing_changed") }
            guard let (t, pos) = Crypt.encryptRange(c.text, s, e, pw) else { return .fail("@m_nothing_changed") }
            return .edit(t, pos, pos)
        }
        note(&l, "decrypt_text", "crypt", { (_: Ctx) -> [Param] in [Param(key: "password")] }) { (c: Ctx, a: [String: String]) -> Out in
            let pw = a["password"] ?? ""
            if pw.isEmpty { return .fail("@m_password_empty") }
            let (t, ok, bad) = Crypt.decryptAll(c.text, c.s, c.e, pw)
            if ok == 0 && bad == 0 { return .fail("@m_crypt_none") }
            if ok == 0 { return .fail("@m_wrong_password") }
            let p = min(c.s, t.count)
            return .edit(t, p, p)
        }
    }
}
