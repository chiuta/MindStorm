import Foundation

// Portul Swift al CmdOps.kt (3/3): proprietăți în masă și vedere de proprietăți, redenumiri în masă,
// titluri (redenumire cu legături, sincronizare nume ↔ titlu) și legături automate.

extension CmdOps {
    /// Aplică `f` pe textul fiecărei note din `scope`; întoarce notele schimbate.
    private static func eachNote(_ c: Ctx, _ scope: String, _ f: (String, String) -> String?) -> OMap {
        var w = OMap()
        for p in VQuery.scope(c.vault, scope) {
            guard let x = c.vault.text(p) else { continue }
            guard let y = f(p, x) else { continue }
            if x != y { w[p] = y }
        }
        return w
    }

    // ---- proprietăți în masă ----
    static func addProps(_ l: inout [Cmd]) {
        gcmd(&l, "props_set", "bulk_props", { _ in [Param(key: "scope"), Param(key: "key"), Param(key: "value")] }) { (c: Ctx, a: [String: String]) -> Out in
            let k = arg(a, "key")
            if k.isEmpty { return .fail("@m_no_key") }
            let w = eachNote(c, arg(a, "scope")) { _, x in Props.set(x, k, yamlValue(arg(a, "value"))) }
            return done(w, "@m_props_changed|" + String(w.count))
        }
        gcmd(&l, "props_remove", "bulk_props", { _ in [Param(key: "scope"), Param(key: "key")] }) { (c: Ctx, a: [String: String]) -> Out in
            let k = arg(a, "key")
            if k.isEmpty { return .fail("@m_no_key") }
            let w = eachNote(c, arg(a, "scope")) { _, x in Props.remove(x, k) }
            return done(w, "@m_props_changed|" + String(w.count))
        }
        gcmd(&l, "props_rename", "bulk_props", { _ in [Param(key: "scope"), Param(key: "old"), Param(key: "new")] }) { (c: Ctx, a: [String: String]) -> Out in
            if arg(a, "old").isEmpty || arg(a, "new").isEmpty { return .fail("@m_no_key") }
            let w = eachNote(c, arg(a, "scope")) { _, x in Props.rename(x, arg(a, "old"), arg(a, "new")) }
            return done(w, "@m_props_changed|" + String(w.count))
        }
        gcmd(&l, "props_add_item", "bulk_props", { _ in [Param(key: "scope"), Param(key: "key", def: "aliases"), Param(key: "item")] }) { (c: Ctx, a: [String: String]) -> Out in
            if arg(a, "key").isEmpty || arg(a, "item").isEmpty { return .fail("@m_no_key") }
            let w = eachNote(c, arg(a, "scope")) { _, x in Props.addItem(x, arg(a, "key"), arg(a, "item")) }
            return done(w, "@m_props_changed|" + String(w.count))
        }
        gcmd(&l, "props_remove_item", "bulk_props", { _ in [Param(key: "scope"), Param(key: "key", def: "aliases"), Param(key: "item")] }) { (c: Ctx, a: [String: String]) -> Out in
            if arg(a, "key").isEmpty || arg(a, "item").isEmpty { return .fail("@m_no_key") }
            let w = eachNote(c, arg(a, "scope")) { _, x in Props.removeItem(x, arg(a, "key"), arg(a, "item")) }
            return done(w, "@m_props_changed|" + String(w.count))
        }
        ncmd(&l, "alias_add", "bulk_props", { _ in [Param(key: "alias")] }) { (c: Ctx, a: [String: String]) -> Out in
            if arg(a, "alias").isEmpty { return .fail("@m_no_key") }
            return edited(c, Props.addItem(c.text, "aliases", arg(a, "alias")))
        }
        gcmd(&l, "aliases_from_h1", "bulk_props", { _ in [Param(key: "scope")] }) { (c: Ctx, a: [String: String]) -> Out in
            let w = eachNote(c, arg(a, "scope")) { p, x in
                guard let h1 = c.vault.info(p)?.headings.first(where: { $0.level == 1 })?.text else { return nil }
                if OT.eqi(h1, Md.baseName(p)) { return nil }
                return Props.addItem(x, "aliases", h1)
            }
            return done(w, "@m_props_changed|" + String(w.count))
        }
    }

    // ---- vedere de proprietăți ----
    private static let dateRe = RX("^[0-9]{4}-[0-9]{2}-[0-9]{2}")

    private static func kind(_ v: PV) -> String {
        switch v {
        case .l: return "list"
        case .b: return "checkbox"
        case .n: return "number"
        case .s(let s): return dateRe.test(s) ? "date" : "text"
        }
    }

    /// Intrările (cheie, număr) în ordinea „număr descrescător, apoi cheie”.
    private static func byCount(_ counts: [String: Int]) -> [(String, Int)] {
        var e: [(String, Int)] = []
        for (k, n) in counts { e.append((k, n)) }
        return OT.sorted(e) { $0.1 != $1.1 ? $0.1 > $1.1 : OT.less($0.0, $1.0) }
    }

    static func addPropsView(_ l: inout [Cmd]) {
        gcmd(&l, "props_report", "props_view", noParams) { (c: Ctx, _: [String: String]) -> Out in
            var keys: [String: [String]] = [:]
            var counts: [String: Int] = [:]
            var kinds: [String: String] = [:]
            for p in c.vault.paths {
                guard let props = c.vault.info(p)?.props else { continue }
                for (k, v) in props {
                    counts[k, default: 0] += 1
                    if kinds[k] == nil { kinds[k] = kind(v) }
                    var l2 = keys[k] ?? []
                    for s in propStrings(v) where l2.count < 3 && !l2.contains(s) { l2.append(s) }
                    keys[k] = l2
                }
            }
            var items: [RItem] = []
            for (k, n) in byCount(counts) {
                let sub = (kinds[k] ?? "") + " · " + (keys[k] ?? []).joined(separator: ", ")
                items.append(RItem(text: k + " (" + String(n) + ")", sub: sub, act: Act(cmd: "props_values", args: ["key": k])))
            }
            let blk: RB = items.isEmpty ? .h("@t_nothing_here") : .l(items)
            return .show(VReport(title: "@c_props_report", blocks: [blk]))
        }
        gcmd(&l, "props_values", "props_view", { _ in [Param(key: "key")] }) { (c: Ctx, a: [String: String]) -> Out in
            let k = arg(a, "key")
            var counts: [String: Int] = [:]
            for p in c.vault.paths { for s in propStrings(c.vault.info(p)?.props[k]) { counts[s, default: 0] += 1 } }
            var items: [RItem] = []
            for (v, n) in byCount(counts) {
                items.append(RItem(text: v, sub: String(n), act: Act(cmd: "act_props_notes", args: ["key": k, "value": v])))
            }
            let blk: RB = items.isEmpty ? .h("@t_nothing_here") : .l(items)
            return .show(VReport(title: "@c_props_values", blocks: [.h(k), blk]))
        }
        gcmd(&l, "act_props_notes", "props_view", { _ in [Param(key: "key"), Param(key: "value")] }) { (c: Ctx, a: [String: String]) -> Out in
            let k = arg(a, "key")
            let v = arg(a, "value")
            let ps = c.vault.paths.filter { p in propStrings(c.vault.info(p)?.props[k]).contains(where: { OT.eqi($0, v) }) }
            let items = ps.map { RItem(text: Md.baseName($0), path: $0, sub: Names.folder($0)) }
            return .show(VReport(title: "@c_props_values", blocks: [.h(k + " = " + v), .l(items)]))
        }
    }

    // ---- redenumiri în masă ----
    private static let slugRe = RX(#"[^\p{L}\p{N}_\-]+"#)

    static func addRenames(_ l: inout [Cmd]) {
        gcmd(&l, "rename_replace", "bulk_rename", { _ in [Param(key: "scope"), Param(key: "find"), Param(key: "replace")] }) { (c: Ctx, a: [String: String]) -> Out in
            let f = arg(a, "find")
            if f.isEmpty { return .fail("@m_no_find") }
            let rep = a["replace"] ?? ""
            let opts: String.CompareOptions = [.caseInsensitive, .literal]
            return renamed(renames(c, VQuery.scope(c.vault, arg(a, "scope"))) { (n: String, _: String) -> String? in
                n.range(of: f, options: opts) != nil ? n.replacingOccurrences(of: f, with: rep, options: opts) : nil
            })
        }
        gcmd(&l, "rename_affix", "bulk_rename", { _ in [Param(key: "scope"), Param(key: "prefix"), Param(key: "suffix")] }) { (c: Ctx, a: [String: String]) -> Out in
            let pre = a["prefix"] ?? ""
            let suf = a["suffix"] ?? ""
            if pre.isEmpty && suf.isEmpty { return .fail("@m_no_find") }
            return renamed(renames(c, VQuery.scope(c.vault, arg(a, "scope"))) { (n: String, _: String) -> String? in pre + n + suf })
        }
        gcmd(&l, "rename_case", "bulk_rename", { _ in [Param(key: "scope"), Param(key: "mode", def: "lower", choices: ["lower", "upper", "title", "slug"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let m = arg(a, "mode")
            return renamed(renames(c, VQuery.scope(c.vault, arg(a, "scope"))) { (n: String, _: String) -> String? in
                switch m {
                case "upper": return n.uppercased()
                case "title": return titleCase(n)
                case "slug": return OT.trimC(slugRe.replace(KU.lower(n)) { _ in "-" }, "-")
                default: return KU.lower(n)
                }
            })
        }
        gcmd(&l, "rename_from_prop", "bulk_rename", { _ in [Param(key: "scope"), Param(key: "key", def: "title")] }) { (c: Ctx, a: [String: String]) -> Out in
            let k = arg(a, "key")
            if k.isEmpty { return .fail("@m_no_key") }
            return renamed(renames(c, VQuery.scope(c.vault, arg(a, "scope"))) { (_: String, p: String) -> String? in
                guard let s = propStrings(c.vault.info(p)?.props[k]).first, !KU.isBlank(s) else { return nil }
                return s
            })
        }
    }

    // ---- titluri: redenumire cu legături, sincronizare nume ↔ titlu ----
    static func addHeadings(_ l: inout [Cmd]) {
        ncmd(&l, "heading_rename", "headings_sync", { (c: Ctx) -> [Param] in
            if let i = Sections.at(c.text, Sections.lineOf(c.text, c.s)) { return [Param(key: "to", def: Md.parse(c.text).headings[i].text)] }
            return [Param(key: "to", def: "")]
        }) { (c: Ctx, a: [String: String]) -> Out in
            guard let me = c.path else { return .fail("?") }
            guard let i = Sections.at(c.text, Sections.lineOf(c.text, c.s)) else { return .fail("@m_no_heading") }
            let to = arg(a, "to")
            if to.isEmpty { return .fail("@m_no_title") }
            let h = Md.parse(c.text).headings[i]
            var lines = c.text.lines
            if h.line >= 0 && h.line < lines.count { lines[h.line] = KU.rep("#", h.level) + " " + to }
            var w = OMap()
            w[me] = Links.renameHeading(c.vault, lines.joined(separator: "\n"), me, me, h.text, to)
            for p in c.vault.paths {
                if p == me { continue }
                guard let t = c.vault.text(p) else { continue }
                let n = Links.renameHeading(c.vault, t, p, me, h.text, to)
                if n != t { w[p] = n }
            }
            return .put(write: w.pairs, msg: "@m_headings_changed|" + String(w.count - 1))
        }
        ncmd(&l, "sync_name_to_h1", "headings_sync", noParams) { (c: Ctx, _: [String: String]) -> Out in
            guard let me = c.path else { return .fail("?") }
            guard let h1 = Md.parse(c.text).headings.first(where: { $0.level == 1 })?.text else { return .fail("@m_no_heading") }
            let nn = Names.file(h1)
            if nn == title(c) { return .msg("@m_nothing_changed") }
            let np = Names.path(Names.folder(me), nn)
            if c.vault.paths.contains(where: { KU.lower($0) == KU.lower(np) }) { return .fail("@m_exists") }
            return .put(rename: [(me, np)], open: np, msg: "@m_moved|" + np)
        }
        ncmd(&l, "sync_h1_to_name", "headings_sync", noParams) { (c: Ctx, _: [String: String]) -> Out in
            var lines = c.text.lines
            if let h1 = Md.parse(c.text).headings.first(where: { $0.level == 1 }), h1.line < lines.count {
                lines[h1.line] = "# " + title(c)
            } else {
                lines.insert("# " + title(c), at: min(Md.frontmatter(c.text).1, lines.count))
            }
            return edited(c, lines.joined(separator: "\n"))
        }
    }

    // ---- legături automate ----
    static func addAutoLink(_ l: inout [Cmd]) {
        let which = [Param(key: "which", def: "first", choices: ["first", "all"])]
        ncmd(&l, "link_mentions", "auto_link", { _ in which }) { (c: Ctx, a: [String: String]) -> Out in
            guard let me = c.path else { return .fail("?") }
            let names = AutoLink.names(c.vault, [me])
            let first = arg(a, "which") != "all"
            var w = OMap()
            for p in c.vault.paths {
                if p == me { continue }
                guard let t = c.vault.text(p) else { continue }
                let n = AutoLink.link(t, names, first)
                if n != t { w[p] = n }
            }
            return done(w, "@m_linked|" + String(w.count))
        }
        ncmd(&l, "autolink", "auto_link", { _ in which }) { (c: Ctx, a: [String: String]) -> Out in
            let names = AutoLink.names(c.vault, c.vault.paths.filter { $0 != c.path })
            let first = arg(a, "which") != "all"
            if c.s == c.e { return edited(c, AutoLink.link(c.text, names, first)) }
            let ch = Array(c.text)
            let sel = KU.sub(ch, c.s, c.e)
            let r = AutoLink.link(sel, names, first, skipFront: false)
            if r == sel { return .msg("@m_nothing_changed") }
            return .edit(KU.sub(ch, 0, c.s) + r + KU.sub(ch, c.e, ch.count), c.s, c.s + r.count)
        }
    }
}
