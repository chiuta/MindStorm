import Foundation

// Portul Swift al CmdViews.kt (3/3): table kanban și tipuri de note.

extension CmdViews {
    static func board(_ c: Ctx) -> [Column]? { Kanban.isBoard(c.text) ? Kanban.parse(c.text) : nil }

    static func boardNames(_ c: Ctx) -> [String] { board(c)?.map { $0.name } ?? [] }

    static func kanbanCmds(_ l: inout [Cmd]) {
        glob(&l, "kanban_new", "kanban_cmds", { _ in [Param(key: "name"), Param(key: "columns", def: "To do, Doing, Done")] }) { c, a in
            let n = Names.file(arg(a, "name"))
            if arg(a, "name").isEmpty { return .fail("@m_no_title") }
            let p = Names.path("", n)
            if c.vault.text(p) != nil { return .msg("@m_exists") }
            var cols = Views.splitTop(arg(a, "columns")).map { Column(name: $0, cards: []) }
            if cols.isEmpty { cols = [Column(name: "To do", cards: []), Column(name: "Doing", cards: []), Column(name: "Done", cards: [])] }
            return .put(write: [(p, Kanban.write(cols, title: n))], open: p, msg: "@m_created|" + Views.arg(n))
        }
        note(&l, "kanban_add_card", "kanban_cmds", { c in [Param(key: "column", def: "", choices: boardNames(c)), Param(key: "card")] }) { c, a in
            guard let cols = board(c) else { return .fail("@m_no_board") }
            if arg(a, "card").isEmpty { return .fail("@m_no_title") }
            let i = max(0, cols.firstIndex { TaskKit.eqIC($0.name, arg(a, "column")) } ?? -1)
            if cols.isEmpty { return .fail("@m_no_board") }
            var nc = cols
            nc[i].cards.append(arg(a, "card"))
            let nt = Kanban.rewrite(c.text, nc)
            return .edit(nt, nt.count, nt.count)
        }
        note(&l, "kanban_add_column", "kanban_cmds", { _ in [Param(key: "name")] }) { c, a in
            guard let cols = board(c) else { return .fail("@m_no_board") }
            let n = arg(a, "name")
            if n.isEmpty { return .fail("@m_no_title") }
            if cols.contains(where: { TaskKit.eqIC($0.name, n) }) { return .msg("@m_exists") }
            let nt = Kanban.rewrite(c.text, cols + [Column(name: n, cards: [])])
            return .edit(nt, nt.count, nt.count)
        }
        note(&l, "kanban_archive", "kanban_cmds", { c in [Param(key: "column", def: "Done", choices: boardNames(c))] }) { c, a in
            guard let cols = board(c), let path = c.path else { return .fail("@m_no_board") }
            let i = cols.firstIndex { TaskKit.eqIC($0.name, arg(a, "column")) } ?? -1
            if i < 0 || cols[i].cards.isEmpty { return .msg("@m_nothing_changed") }
            var nc = cols
            nc[i].cards = []
            let ap = Names.path(Names.folder(path), Md.baseName(path) + " archive")
            let old = c.vault.text(ap) ?? ("# " + Md.baseName(ap) + "\n\n")
            let add = cols[i].cards.map { "- [x] " + $0 + " (" + c.today + ")\n" }.joined()
            return .put(write: [(path, Kanban.rewrite(c.text, nc)), (ap, KA.trimEnd(old) + "\n" + add)], msg: "@m_archived|\(cols[i].cards.count)")
        }
        note(&l, "kanban_view", "kanban_cmds", noParams) { c, _ in
            guard let path = c.path, Kanban.isBoard(c.text) else { return .fail("@m_no_board") }
            return .show(kanbanReport(c.vault, path))
        }
        glob(&l, "act_kanban_show", "kanban_cmds", { _ in [Param(key: "path")] }) { c, a in .show(kanbanReport(c.vault, arg(a, "path"))) }
        glob(&l, "act_kanban_move", "kanban_cmds", { _ in [Param(key: "path"), Param(key: "from"), Param(key: "card"), Param(key: "to")] }) { c, a in
            let p = arg(a, "path")
            guard let t = c.vault.text(p) else { return .fail("@m_no_target") }
            let nc = Kanban.move(Kanban.parse(t), from: TaskKit.toIntOrNull(arg(a, "from")) ?? -1, card: TaskKit.toIntOrNull(arg(a, "card")) ?? -1, to: TaskKit.toIntOrNull(arg(a, "to")) ?? -1)
            return .put(write: [(p, Kanban.rewrite(t, nc))], then: Act(cmd: "act_kanban_show", args: ["path": p]))
        }
    }

    /// Notele cu eticheta tipului, fără câmpurile lui (perechi cale → câmpuri lipsă).
    static func missing(_ v: Vault, _ name: String) -> [(String, [String])] {
        let fields = typeFields(v, name)
        var out: [(String, [String])] = []
        for p in v.withTag("#" + tagOf(name)) where !TaskKit.starts(p, TYPES) {
            let have = Set(Fields.all(v, p).keys.map { TaskKit.K16(KU.lower($0)) })
            let miss = fields.map { $0.0 }.filter { !have.contains(TaskKit.K16(KU.lower($0))) }
            if !miss.isEmpty { out.append((p, miss)) }
        }
        return out
    }

    static func typeCmds(_ l: inout [Cmd]) {
        glob(&l, "type_new", "types", { _ in [Param(key: "name"), Param(key: "fields", def: "status=todo, due, cost=0")] }) { c, a in
            let n = Names.file(arg(a, "name"))
            if arg(a, "name").isEmpty { return .fail("@m_no_title") }
            if typePath(c.vault, n) != nil { return .msg("@m_exists") }
            var t = "# " + n + "\n"
            for f in Views.splitTop(arg(a, "fields")) {
                let i = Formula.indexOf16(f, "=")
                let k = KA.trim(i < 0 ? f : TaskKit.sub(f, 0, i))
                if k.isEmpty { continue }
                let x = i < 0 ? "" : KA.trim(TaskKit.sub(f, i + 1))
                t = Props.set(t, k, x.isEmpty ? "" : yaml(Fields.value(x)))
            }
            let p = Names.path("Types", n)
            return .put(write: [(p, t)], open: p, msg: "@m_created|" + Views.arg(n))
        }
        note(&l, "type_apply", "types", { c in [Param(key: "type", def: "", choices: typeNames(c.vault))] }) { c, a in
            let name = arg(a, "type")
            guard let tp = typePath(c.vault, name) else { return .fail("@m_no_type") }
            var t = Props.addItem(c.text, "tags", tagOf(Md.baseName(tp)))
            let have = Set(Md.frontmatter(t).0.keys.map { TaskKit.K16(KU.lower($0)) })
            for (k, x) in typeFields(c.vault, name) where !have.contains(TaskKit.K16(KU.lower(k))) {
                t = Props.set(t, k, x.isNull || Fields.show(x).isEmpty ? "" : yaml(x))
            }
            if TaskKit.eq(t, c.text) { return .msg("@m_nothing_changed") }
            return .edit(t, min(c.s, t.count), min(c.e, t.count))
        }
        glob(&l, "type_check", "types", noParams) { c, _ in
            var blocks: [RB] = []
            for n in typeNames(c.vault) {
                let m = missing(c.vault, n)
                if m.isEmpty { continue }
                blocks.append(.h("@t_type_head|" + Views.arg(n) + "|" + String(m.count)))
                blocks.append(.l(m.map { RItem(text: Views.raw(Md.baseName($0.0)), path: $0.0, sub: Views.raw($0.1.joined(separator: ", "))) }))
            }
            if blocks.isEmpty { blocks.append(.l([RItem(text: "@t_h_ok")])) }
            return .show(VReport(title: "@c_type_check", blocks: blocks))
        }
        glob(&l, "type_fix", "types", { _ in [Param(key: "confirm", def: "no", choices: yesNo)] }) { c, a in
            if arg(a, "confirm") != "yes" { return .fail("@m_confirm") }
            var w: [(String, String)] = []
            for n in typeNames(c.vault) {
                var defaults: [TaskKit.K16: FV] = [:]
                for (k, x) in typeFields(c.vault, n) { defaults[TaskKit.K16(KU.lower(k))] = x }
                for (p, ks) in missing(c.vault, n) {
                    guard var t = w.first(where: { TaskKit.eq($0.0, p) })?.1 ?? c.vault.text(p) else { continue }
                    for k in ks {
                        let d = defaults[TaskKit.K16(KU.lower(k))]
                        t = Props.set(t, k, d == nil || d!.isNull || Fields.show(d!).isEmpty ? "" : yaml(d!))
                    }
                    w.removeAll { TaskKit.eq($0.0, p) }
                    w.append((p, t))
                }
            }
            return w.isEmpty ? .msg("@m_nothing_changed") : .put(write: w, msg: "@m_props_changed|\(w.count)")
        }
    }
}
