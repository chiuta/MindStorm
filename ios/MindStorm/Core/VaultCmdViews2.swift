import Foundation

// Portul Swift al CmdViews.kt (2/3): formule, relații, interogări, câmpuri în text.

extension CmdViews {
    static let helpGroups: [(String, [String])] = [
        ("logic", ["if", "empty", "coalesce", "not", "type"]),
        ("math", ["abs", "round", "floor", "ceil", "sqrt", "pow", "mod", "sign", "min", "max", "sum", "avg", "median", "number", "ln"]),
        ("text", ["length", "lower", "upper", "trim", "capitalize", "concat", "join", "replace", "contains", "startsWith", "endsWith", "substring", "split", "repeat", "padStart", "indexOf", "format", "test", "regexReplace"]),
        ("list", ["count", "first", "last", "sort", "reverse", "unique", "at", "slice"]),
        ("date", ["today", "date", "dateAdd", "dateBetween", "year", "month", "day", "weekday", "week", "quarter", "formatDate", "startOf", "endOf"]),
        ("rel", ["prop", "rel", "reverse_rel", "rollup", "link"]),
        ("ops", Agg.ops),
        ("fields", ["file.name", "file.path", "file.folder", "file.tags", "file.links", "file.inlinks", "file.aliases", "file.words", "file.size", "file.tasks", "file.tasks_open", "file.headings", "file.day", "{name with spaces}"]),
    ]

    static func env(_ c: Ctx) -> Env {
        let e = Env(c.vault, c.today, c.lang)
        e.path = c.path ?? ""
        return e
    }

    /// `List.contains` din Kotlin: egalitate exactă a șirurilor.
    static func has(_ l: [String], _ s: String) -> Bool { l.contains { TaskKit.eq($0, s) } }

    /// `removePrefix("[[").removeSuffix("]]").trim()`.
    static func linkTarget(_ s: String) -> String {
        var x = s
        if TaskKit.starts(x, "[[") { x = TaskKit.sub(x, 2) }
        if TaskKit.ends(x, "]]") { x = TaskKit.sub(x, 0, TaskKit.len(x) - 2) }
        return KA.trim(x)
    }

    static func formulaCmds(_ l: inout [Cmd]) {
        glob(&l, "calc", "formulas", { c in [Param(key: "expr", def: selection(c))] }) { c, a in
            let src = arg(a, "expr")
            if src.isEmpty { return .fail("@m_no_formula") }
            do {
                let r = Fields.show(try Formula.run(src, env(c)))
                return .msg(r.isEmpty ? "∅" : Views.raw(r))
            } catch let e as FormulaError { return .fail("@m_bad_formula|" + Views.arg(e.message)) }
        }
        note(&l, "calc_insert", "formulas", { c in [Param(key: "expr", def: selection(c))] }) { c, a in
            let src = arg(a, "expr")
            if src.isEmpty { return .fail("@m_no_formula") }
            do {
                return insertAt(c, Fields.show(try Formula.run(src, env(c))))
            } catch let e as FormulaError { return .fail("@m_bad_formula|" + Views.arg(e.message)) }
        }
        glob(&l, "formula_help", "formulas", noParams) { _, _ in
            var blocks: [RB] = []
            for (g, names) in helpGroups {
                blocks.append(.h("@t_fn_" + g))
                blocks.append(.mono(names.joined(separator: "  ")))
            }
            blocks.append(.h("@t_fn_examples"))
            blocks.append(.mono("Total = price * qty\nDays = dateBetween(due, today())\n=if(status == \"done\", \"✓\", \"…\")\nBudget = rollup(\"projects\", \"cost\", \"sum\")\nWeek = formatDate(due, \"YYYY-[W]WW\")"))
            return .show(VReport(title: "@c_formula_help", blocks: blocks))
        }
    }

    static func relationCmds(_ l: inout [Cmd]) {
        note(&l, "relations_report", "relations", noParams) { c, _ in
            let v = c.vault
            guard let me = c.path else { return .fail("?") }
            var blocks: [RB] = []
            for (k, x) in Fields.all(v, me).pairs {
                let ps = Fields.links(v, x, me)
                if !ps.isEmpty {
                    blocks.append(.h(Views.raw(k)))
                    blocks.append(.l(ps.map { RItem(text: Views.raw(Md.baseName($0)), path: $0) }))
                }
            }
            var back = OGroups<String>()
            for p in v.paths {
                if TaskKit.eq(p, me) { continue }
                for (k, x) in Fields.all(v, p).pairs where has(Fields.links(v, x, p), me) { back.add(k, p) }
            }
            for k in KA.sorted(back.keys, { KA.cmp(KU.lower($0), KU.lower($1)) }) {
                blocks.append(.h("@t_rel_back|" + Views.arg(k)))
                blocks.append(.l(back.get(k).map { RItem(text: Views.raw(Md.baseName($0)), path: $0) }))
            }
            if blocks.isEmpty { blocks.append(.l([RItem(text: "@t_rel_none")])) }
            return .show(VReport(title: "@c_relations_report", blocks: blocks))
        }
        note(&l, "relation_add", "relations", { _ in [Param(key: "key", def: "related"), Param(key: "target")] }) { c, a in
            let key = arg(a, "key")
            if key.isEmpty { return .fail("@m_no_key") }
            guard let t = c.vault.resolve(linkTarget(arg(a, "target")), from: c.path) else { return .fail("@m_no_target") }
            let link = wikiOf(c.vault, t)
            let have = Props.items(c.text, key).contains { has(Fields.links(c.vault, .s($0), c.path), t) }
            return have ? .msg("@m_nothing_changed") : .edit(Props.addItem(c.text, key, link), c.s, c.e)
        }
        note(&l, "relation_remove", "relations", { _ in [Param(key: "key", def: "related"), Param(key: "target")] }) { c, a in
            let key = arg(a, "key")
            if key.isEmpty { return .fail("@m_no_key") }
            guard let t = c.vault.resolve(linkTarget(arg(a, "target")), from: c.path) else { return .fail("@m_no_target") }
            let items = Props.items(c.text, key)
            let rest = items.filter { !has(Fields.links(c.vault, .s($0), c.path), t) }
            if rest.count == items.count { return .msg("@m_nothing_changed") }
            return .edit(rest.isEmpty ? Props.remove(c.text, key) : Props.set(c.text, key, Props.list(rest)), c.s, c.e)
        }
        glob(&l, "relation_two_way", "relations", { _ in [Param(key: "key", def: "project"), Param(key: "back", def: "tasks"), Param(key: "scope")] }) { c, a in
            let key = arg(a, "key"), back = arg(a, "back")
            if key.isEmpty || back.isEmpty { return .fail("@m_no_key") }
            let v = c.vault
            var texts: [String: String] = [:]
            for p in VQuery.scope(v, arg(a, "scope")) {
                for t in Fields.links(v, Fields.get(v, p, key), p) {
                    if TaskKit.eq(t, p) { continue }
                    guard let cur = texts[t] ?? v.text(t) else { continue }
                    if Props.items(cur, back).contains(where: { has(Fields.links(v, .s($0), t), p) }) { continue }
                    texts[t] = Props.addItem(cur, back, wikiOf(v, p))
                }
            }
            let changed = texts.map { ($0.key, $0.value) }.filter { kv in v.text(kv.0).map { !TaskKit.eq($0, kv.1) } ?? true }
            let w = KA.sorted(changed) { KA.cmp($0.0, $1.0) }
            return w.isEmpty ? .msg("@m_nothing_changed") : .put(write: w, msg: "@m_props_changed|\(w.count)")
        }
    }

    static func queryCmds(_ l: inout [Cmd]) {
        glob(&l, "query_run", "query", { _ in [Param(key: "query", def: "table file.name, file.words from \"\" sort file.words desc limit 10")] }) { c, a in
            Views.query(c, arg(a, "query"))
        }
        note(&l, "query_insert", "query", { _ in [Param(key: "query", def: "list from #tag")] }) { c, a in
            let out = Views.query(c, arg(a, "query"))
            guard case .show(let r) = out else { return out }
            return insertAt(c, Views.markdown(c.vault, r, c.tr))
        }
    }

    private static let wholeField = TaskKit.Rx("^" + TaskKit.S + "*(?:[-*+]" + TaskKit.S + "+)?([\\p{L}\\p{N}_][\\p{L}\\p{N}_ \\-]*?)::" + TaskKit.S + "*(" + TaskKit.DOT + "*?)" + TaskKit.S + "*$")

    static func fieldCmds(_ l: inout [Cmd]) {
        note(&l, "fields_report", "inline_fields", noParams) { c, _ in
            guard let path = c.path else { return .fail("?") }
            let all = Fields.all(c.vault, path).pairs
            let props = c.vault.info(path)?.props ?? [:]
            func rows(_ x: [(String, FV)]) -> RB { .l(x.map { RItem(text: Views.raw($0.0), sub: Views.raw(Fields.show($0.1))) }) }
            var blocks: [RB] = []
            let a1 = all.filter { props[$0.0] != nil }
            let a2 = all.filter { props[$0.0] == nil }
            if !a1.isEmpty { blocks.append(.h("@t_fields_props")); blocks.append(rows(a1)) }
            if !a2.isEmpty { blocks.append(.h("@t_fields_inline")); blocks.append(rows(a2)) }
            if blocks.isEmpty { blocks.append(.l([RItem(text: "@t_fields_none")])) }
            return .show(VReport(title: "@c_fields_report", blocks: blocks))
        }
        note(&l, "fields_to_props", "inline_fields", noParams) { c, _ in
            let start = Md.frontmatter(c.text).1
            let lines = TaskKit.nl(c.text)
            let masked = TaskKit.nl(Md.mask(c.text))
            var keep: [String] = []
            var order: [String] = []
            var moved: [TaskKit.K16: [FV]] = [:]
            for (i, line) in lines.enumerated() {
                if i >= start && i < masked.count && TaskKit.eq(masked[i], line), let m = wholeField.entire(line), !m[2].isEmpty {
                    let x = Fields.value(m[2])
                    if !x.isNull {
                        let k = KA.trim(m[1])
                        let id = TaskKit.K16(k)
                        if moved[id] == nil { moved[id] = []; order.append(k) }
                        if case .l(let items) = x { moved[id]!.append(contentsOf: items) } else { moved[id]!.append(x) }
                        continue
                    }
                }
                keep.append(line)
            }
            if order.isEmpty { return .msg("@m_nothing_changed") }
            var t = keep.joined(separator: "\n")
            for k in order {
                let vals = moved[TaskKit.K16(k)] ?? []
                t = Props.set(t, k, yaml(vals.count == 1 ? vals[0] : .l(vals)))
            }
            return .edit(t, 0, 0)
        }
        note(&l, "fields_add", "inline_fields", { _ in [Param(key: "key"), Param(key: "value")] }) { c, a in
            let k = arg(a, "key")
            if k.isEmpty { return .fail("@m_no_key") }
            return insertAt(c, k + ":: " + arg(a, "value"))
        }
    }
}
