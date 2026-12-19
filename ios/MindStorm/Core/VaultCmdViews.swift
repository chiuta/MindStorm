import Foundation

// Portul Swift al CmdViews.kt (1/3): ajutoare, vederile, vederile salvate și înregistrarea comenzilor.
// Formulele, relațiile, interogările, câmpurile în text, tablele kanban și tipurile sunt în VaultCmdViews2/3.swift.
// Excepțiile Kotlin prinse de `Commands.run` devin `Out.fail(mesaj)` prin `guarded`; pozițiile din text sunt în caractere.

enum CmdViews {
    static let yesNo = ["no", "yes"]
    static let noParams: (Ctx) -> [Param] = { _ in [] }

    /// Ca `Commands.run`: orice excepție devine `Fail(mesajul)`.
    static func guarded(_ needsNote: Bool, _ f: @escaping (Ctx, [String: String]) throws -> Out) -> (Ctx, [String: String]) -> Out {
        return { c, a in
            if needsNote && c.path == nil { return .fail("?") }
            do { return try f(c, a) }
            catch let e as FormulaError { return .fail(e.message) }
            catch let e as KException { return .fail(e.message) }
            catch { return .fail("\(error)") }
        }
    }

    static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) throws -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: guarded(true, run)))
    }

    static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) throws -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: guarded(false, run)))
    }

    static func arg(_ a: [String: String], _ k: String) -> String { KA.trim(a[k] ?? "") }

    /// Textul selecției, cu indicii limitați la text (în caractere).
    static func selection(_ c: Ctx) -> String { KU.sub(Array(c.text), c.s, c.e) }

    /// `text.substring(0, s) + ins + text.substring(e)` cu `s`, `e` limitați la text; rezultatul `Edit` are cursorul după text.
    static func insertAt(_ c: Ctx, _ ins: String) -> Out {
        let ch = Array(c.text)
        let s = min(max(c.s, 0), ch.count)
        let e = min(max(c.e, s), ch.count)
        return .edit(KU.sub(ch, 0, s) + ins + KU.sub(ch, e, ch.count), s + ins.count, s + ins.count)
    }

    static let summaryChoices = [""] + Views.opChoices + ["earliest", "latest"]
    static let chartSort = ["", "key", "key_desc", "value", "value_desc"]

    static func param(_ k: String, _ type: String) -> Param {
        switch k {
        case "summary": return Param(key: k, def: "", choices: summaryChoices)
        case "op": return Param(key: k, def: "count", choices: Views.opChoices)
        case "kind": return Param(key: k, def: "bar", choices: ["bar", "pie", "line"])
        case "sort": return type == "chart" ? Param(key: k, def: "", choices: chartSort) : Param(key: k)
        case "date": return Param(key: k, def: type == "timeline" ? "start" : "date")
        case "end": return Param(key: k, def: "end")
        default: return Param(key: k)
        }
    }

    static let viewKeys: [(String, [String])] = [
        ("table", ["scope", "filter", "cols", "sort", "group", "order", "limit", "summary"]),
        ("list", ["scope", "filter", "cols", "sort", "group", "order", "limit"]),
        ("board", ["scope", "filter", "group", "order", "cols", "sort", "limit"]),
        ("calendar", ["scope", "filter", "date", "month"]),
        ("gallery", ["scope", "filter", "cols", "sort", "group", "order", "limit"]),
        ("timeline", ["scope", "filter", "date", "end", "sort", "limit"]),
        ("chart", ["scope", "filter", "group", "value", "op", "kind", "sort", "limit"]),
        ("pivot", ["scope", "filter", "rows", "columns", "value", "op"]),
    ]

    static func wikiOf(_ v: Vault, _ p: String) -> String { "[[" + Views.linkTo(v, p) + "]]" }

    /// Textul unei valori de proprietate scrise în YAML: liste, numere, text.
    static func yaml(_ x: FV) -> String {
        switch x {
        case .l(let items): return Props.list(items.map { Fields.show($0) })
        case .n(let d): return Fields.num(d)
        case .b(let b): return b ? "true" : "false"
        default: return Props.scalar(Fields.show(x))
        }
    }

    // ---- nume de tipuri ----
    static let TYPES = "Types/"
    static let reserved: Set<String> = ["tags", "tag", "aliases", "type"]
    private static let wsRun = TaskKit.Rx(TaskKit.S + "+")

    static func typeNames(_ v: Vault) -> [String] {
        KA.sorted(v.paths.filter { TaskKit.starts($0, TYPES) }.map { Md.baseName($0) }) { KA.cmp($0, $1) }
    }

    static func tagOf(_ name: String) -> String { wsRun.replace(KU.lower(KA.trim(name)), with: "-") }

    static func typePath(_ v: Vault, _ name: String) -> String? {
        v.paths.first { TaskKit.starts($0, TYPES) && TaskKit.eqIC(Md.baseName($0), KA.trim(name)) }
    }

    /// Câmpurile unui tip: cheile din proprietățile notei-tip, cu valorile implicite (text gol = fără valoare).
    static func typeFields(_ v: Vault, _ name: String) -> [(String, FV)] {
        guard let p = typePath(v, name) else { return [] }
        return Fields.propList(v, p).filter { !reserved.contains(KU.lower($0.0)) && !TaskKit.starts($0.0, "mindstorm-") }.map { ($0.0, FV.from($0.1)) }
    }

    static func kanbanReport(_ v: Vault, _ path: String) -> VReport {
        let cols = Kanban.parse(v.text(path) ?? "")
        var board: [(String, [RItem])] = []
        for (i, c) in cols.enumerated() {
            let next = (i + 1) % cols.count
            var items: [RItem] = []
            for (j, card) in c.cards.enumerated() {
                let act: Act? = cols.count > 1 ? Act(cmd: "act_kanban_move", args: ["path": path, "from": String(i), "card": String(j), "to": String(next)]) : nil
                items.append(RItem(text: Views.raw(card), act: act))
            }
            board.append((Views.raw(c.name), items))
        }
        var blocks: [RB] = []
        if cols.count > 1 { blocks.append(.l([RItem(text: "@t_kanban_hint")])) }
        blocks.append(.board(board))
        return VReport(title: "@c_kanban_view", blocks: blocks)
    }

    // ---- vederile ----
    static func viewCmds(_ l: inout [Cmd]) {
        for (type, keys) in viewKeys {
            glob(&l, "view_" + type, "view_" + type, { _ in keys.map { param($0, type) } + [Param(key: "save")] }) { c, a in
                var rest = a
                rest["save"] = nil
                let again = Act(cmd: "view_" + type, args: rest)
                let save = arg(a, "save")
                let out = try Views.run(type, c, a, again)
                if save.isEmpty { return out }
                if case .fail = out { return out }
                return .put(write: [(Views.path(save), Views.defNote(type, a, Names.file(save)))], msg: "@m_view_saved|" + Views.arg(Names.file(save)), then: again)
            }
        }
        // mutarea unui card între coloane: schimbă proprietatea de grupare
        glob(&l, "act_set_prop", "view_board", { _ in [Param(key: "path"), Param(key: "key"), Param(key: "value"), Param(key: "again")] }) { c, a in
            let p = arg(a, "path")
            guard let t = c.vault.text(p) else { return .fail("@m_no_target") }
            let key = Fields.propList(c.vault, p).first { TaskKit.eqIC($0.0, arg(a, "key")) }?.0 ?? arg(a, "key")
            let value = arg(a, "value")
            let nt = value.isEmpty ? Props.remove(t, key) : Props.set(t, key, Props.scalar(value))
            var ag = Views.dec(a["again"] ?? "")
            let cmd = ag["cmd"]
            ag["cmd"] = nil
            return .put(write: [(p, nt)], then: cmd.map { Act(cmd: $0, args: ag) })
        }
        glob(&l, "act_view_day", "view_calendar", { _ in [Param(key: "date"), Param(key: "ids")] }) { c, a in .show(Views.day(c, a)) }
    }

    static func savedCmds(_ l: inout [Cmd]) {
        glob(&l, "view_run", "view_saved", { c in [Param(key: "name", def: "", choices: Views.names(c.vault))] }) { c, a in
            let name = arg(a, "name")
            guard let (type, m) = Views.read(c.vault, name) else { return .fail("@m_no_view") }
            var mm = m
            if let mo = a["month"] { mm["month"] = mo }
            return try Views.run(type, c, mm, Act(cmd: "view_run", args: ["name": name]))
        }
        glob(&l, "views_saved", "view_saved", noParams) { c, _ in
            let names = Views.names(c.vault)
            if names.isEmpty { return .show(VReport(title: "@c_views_saved", blocks: [.l([RItem(text: "@t_no_views")])])) }
            let items = try names.map { n -> RItem in
                guard let p = c.vault.paths.first(where: { TaskKit.starts($0, Views.DIR) && TaskKit.eq(Md.baseName($0), n) }) else {
                    throw KException(message: "Collection contains no element matching the predicate.")
                }
                return RItem(text: Views.raw(n), path: p, sub: Views.raw(Views.read(c.vault, n)?.0 ?? ""), act: Act(cmd: "view_run", args: ["name": n]))
            }
            return .show(VReport(title: "@c_views_saved", blocks: [.l(items)]))
        }
        glob(&l, "view_delete", "view_saved", { c in [Param(key: "name", def: "", choices: Views.names(c.vault)), Param(key: "confirm", def: "no", choices: yesNo)] }) { c, a in
            if arg(a, "confirm") != "yes" { return .fail("@m_confirm") }
            guard let p = c.vault.paths.first(where: { TaskKit.starts($0, Views.DIR) && TaskKit.eqIC(Md.baseName($0), arg(a, "name")) }) else { return .fail("@m_no_view") }
            return .put(delete: [p], msg: "@m_deleted|" + Views.arg(Md.baseName(p)))
        }
        note(&l, "view_snapshot", "view_saved", { c in [Param(key: "name", def: "", choices: Views.names(c.vault))] }) { c, a in
            let name = arg(a, "name")
            guard let block = try Views.snapshotBlock(c, name) else { return .fail("@m_no_view") }
            let nt = Views.place(c.text, name, block, c.e)
            let mark = Array("%% view:" + name + ":end %%")
            let i = KU.indexOf(Array(nt), mark)
            let end = i < 0 ? c.e : i + mark.count
            return .edit(nt, end, end)
        }
        note(&l, "view_refresh", "view_saved", noParams) { c, _ in
            let nt = try Views.refresh(c, c.text)
            if TaskKit.eq(nt, c.text) { return .msg("@m_nothing_changed") }
            return .edit(nt, min(c.s, nt.count), min(c.e, nt.count))
        }
        glob(&l, "view_refresh_all", "view_saved", noParams) { c, _ in
            var w: [(String, String)] = []
            for p in c.vault.paths {
                guard let t = c.vault.text(p) else { continue }
                if !KA.has(t, "%% view:") { continue }
                let nt = try Views.refresh(c, t)
                if !TaskKit.eq(nt, t) { w.append((p, nt)) }
            }
            return w.isEmpty ? .msg("@m_nothing_changed") : .put(write: w, msg: "@m_props_changed|\(w.count)")
        }
    }

    static func add(_ l: inout [Cmd]) {
        viewCmds(&l)
        savedCmds(&l)
        formulaCmds(&l)
        relationCmds(&l)
        queryCmds(&l)
        fieldCmds(&l)
        kanbanCmds(&l)
        typeCmds(&l)
    }
}
