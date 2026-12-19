import Foundation

// Portul Swift al Analysis.kt, partea 4: rapoartele despre vault (cifre, cronologie, frecvența cuvintelor) și sănătatea legăturilor.

/// Rapoarte despre vault: cifre, sănătatea legăturilor, duplicate.
enum VaultStats {
    private static let monthRe = RX(#"^([0-9]{4}-[0-9]{2})"#)

    private static func kv(_ label: String, _ value: Int) -> RItem { RItem(text: label, sub: "\(value)") }

    private static func byCountThenName(_ a: (String, Int), _ b: (String, Int)) -> Int {
        a.1 != b.1 ? KA.ci(b.1, a.1) : KA.cmp(a.0, b.0)
    }

    static func report(_ v: Vault) -> VReport {
        let g = GraphX(v)
        let paths = v.paths
        var words = 0, chars = 0, heads = 0, open = 0, done = 0, links = 0, withProps = 0
        var targets = Set<[UInt16]>()
        var folders = Set<String>()
        var sizes: [(String, Int)] = []
        for p in paths {
            let text = v.text(p) ?? ""
            let w = Goals.words(text)
            words += w
            chars += text.utf16.count
            sizes.append((p, w))
            let f = Names.folder(p)
            if !f.isEmpty { folders.insert(f) }
            guard let info = v.info(p) else { continue }
            heads += info.headings.count
            for t in info.tasks { if t.done { done += 1 } else { open += 1 } }
            for l in info.links { links += 1; targets.insert(Array(KU.lower(l.target).utf16)) }
            if !info.props.isEmpty { withProps += 1 }
        }
        let tags = v.tagCounts()
        let items: [RItem] = [
            kv("@t_s_notes", v.size), kv("@t_s_folders", folders.count), kv("@t_s_words", words), kv("@t_s_chars", chars),
            kv("@t_s_avg_words", v.size == 0 ? 0 : words / v.size), kv("@t_s_links", links), kv("@t_s_link_targets", targets.count),
            kv("@t_s_unresolved", v.unresolved().count), kv("@t_s_orphans", v.orphans().count), kv("@t_s_tags", tags.count),
            kv("@t_s_tasks_open", open), kv("@t_s_tasks_done", done), kv("@t_s_headings", heads), kv("@t_s_with_props", withProps),
        ]
        let buckets: [(String, ClosedRange<Int>)] = [("0", 0...0), ("1–49", 1...49), ("50–199", 50...199), ("200–499", 200...499),
                                                      ("500–999", 500...999), ("1000+", 1000...2147483647)]
        let counts = buckets.map { b in sizes.filter { b.1.contains($0.1) }.count }
        let mx = counts.max() ?? 0
        let rows: [[String]] = buckets.enumerated().map { [$0.element.0, "\(counts[$0.offset])", TextStats.bar(counts[$0.offset], mx)] }
        let longest = Array(KA.sorted(sizes, byCountThenName).prefix(10))
        let linked = Array(KA.sorted(paths.map { p in (p, g.index(p).map { g.inn[$0].count } ?? 0) }, byCountThenName).prefix(10)).filter { $0.1 > 0 }
        let topTags = Array(KA.sorted(tags.map { ($0.key, $0.value) }, byCountThenName).prefix(10))
        var blocks: [RB] = [.l(items), .h("@t_s_sizes"), .t(cols: ["@t_col_size", "@t_col_notes", "@t_col_bar"], rows: rows, paths: [])]
        if !longest.isEmpty {
            blocks.append(.h("@t_s_longest"))
            blocks.append(.l(longest.map { RItem(text: Md.baseName($0.0), path: $0.0, sub: "\($0.1)") }))
        }
        if !linked.isEmpty {
            blocks.append(.h("@t_s_most_linked"))
            blocks.append(.l(linked.map { RItem(text: Md.baseName($0.0), path: $0.0, sub: "\($0.1)") }))
        }
        if !topTags.isEmpty {
            blocks.append(.h("@t_s_top_tags"))
            blocks.append(.l(topTags.map { RItem(text: "#" + $0.0, sub: "\($0.1)", act: Act(cmd: "tag_notes", args: ["tag": $0.0])) }))
        }
        return VReport(title: "@c_vault_stats", blocks: blocks)
    }

    /// Luna (aaaa-LL) în care a fost scrisă nota: din `created` / `date`, altfel din începutul numelui.
    static func monthOf(_ v: Vault, _ p: String) -> String? {
        let props = v.info(p)?.props ?? [:]
        var cand: [String] = [props["created"], props["date"], props["created-at"]].compactMap { $0.map { KA.kstr($0) } }
        cand.append(Md.baseName(p))
        for s in cand { if let m = monthRe.first(KA.trim(s)) { return m[1] } }
        return nil
    }

    static func timeline(_ v: Vault) -> VReport {
        var counts: [String: Int] = [:]
        for p in v.paths {
            guard let m = monthOf(v, p) else { continue }
            counts[m, default: 0] += 1
        }
        let mx = counts.values.max() ?? 0
        let rows: [[String]] = counts.keys.sorted { KA.cmp($0, $1) < 0 }.map { [$0, "\(counts[$0] ?? 0)", TextStats.bar(counts[$0] ?? 0, mx)] }
        let b: RB = rows.isEmpty ? .h("@t_nothing_here") : .t(cols: ["@t_col_month", "@t_col_notes", "@t_col_bar"], rows: rows, paths: [])
        return VReport(title: "@c_stats_timeline", blocks: [b])
    }

    /// Frecvența cuvintelor din `paths`: cele mai folosite `top` cuvinte de cel puțin `minLen` litere. `top` negativ: ca `take` din Kotlin.
    static func frequency(_ v: Vault, _ paths: [String], _ top: Int, _ minLen: Int) throws -> VReport {
        var m: [[UInt16]: (w: String, c: Int)] = [:]
        for p in paths {
            for w in TextStats.words(Md.mask(Md.body(v.text(p) ?? ""))) {
                let k = KU.lower(w)
                let u = Array(k.utf16)
                if u.count >= minLen && u.contains(where: { KA.isLetterUnit($0) }) { m[u, default: (w: k, c: 0)].c += 1 }
            }
        }
        let all = KA.sorted(Array(m.values)) { a, b in a.c != b.c ? KA.ci(b.c, a.c) : KA.cmp(a.w, b.w) }
        let sorted = try KA.take(all, top)
        let mx = sorted.first?.c ?? 0
        let rows: [[String]] = sorted.map { [$0.w, "\($0.c)", TextStats.bar($0.c, mx)] }
        let b: RB = rows.isEmpty ? .h("@t_nothing_here") : .t(cols: ["@t_col_word", "@t_col_count", "@t_col_bar"], rows: rows, paths: [])
        return VReport(title: "@c_word_freq", blocks: [b])
    }
}

enum Health {
    private static let cap = 30
    private static let wsRe = RX(KU.WS + "+")

    private static func section(_ blocks: inout [RB], _ key: String, _ items: [RItem]) {
        if items.isEmpty { return }
        blocks.append(.h("@" + key + "|\(items.count)"))
        blocks.append(.l(items.count > cap ? Array(items.prefix(cap)) + [RItem(text: "@t_more|\(items.count - cap)")] : items))
    }

    private static func note(_ p: String, _ sub: String = "") -> RItem {
        RItem(text: Md.baseName(p), path: p, sub: sub.isEmpty ? Names.folder(p) : sub)
    }

    private static func folders(_ g: [String]) -> String {
        g.map { Names.folder($0).isEmpty ? "/" : Names.folder($0) }.joined(separator: ", ")
    }

    /// Grupează căile după o cheie, în ordinea primei apariții (`LinkedHashMap` din Kotlin); cheile se compară pe unități UTF-16.
    private static func group(_ paths: [String], _ key: (String) -> String?) -> [[String]] {
        var order: [[UInt16]] = []
        var by: [[UInt16]: [String]] = [:]
        for p in paths {
            guard let k = key(p) else { continue }
            let u = Array(k.utf16)
            if by[u] == nil { order.append(u); by[u] = [] }
            by[u]?.append(p)
        }
        return order.compactMap { by[$0] }
    }

    /// Corpul normalizat, pentru a găsi note identice.
    private static func norm(_ text: String) -> String {
        KA.trim(wsRe.replace(KU.lower(Md.body(text))) { _ in " " })
    }

    static func duplicates(_ v: Vault) -> [[String]] {
        group(v.paths) { p in
            let t = norm(v.text(p) ?? "")
            return TextStats.words(t).count >= 5 ? t : nil
        }.filter { $0.count > 1 }
    }

    static func report(_ v: Vault) -> VReport {
        var blocks: [RB] = []
        let paths = v.paths
        let missing: [RItem] = v.unresolved().sorted { KA.cmp($0.key, $1.key) < 0 }.map { e in
            let used = KA.takeStr(e.value.map { Md.baseName($0) }.joined(separator: ", "), 80)
            return RItem(text: e.key, sub: "@t_used_in|" + used, act: Act(cmd: "act_create_note", args: ["name": e.key]))
        }
        section(&blocks, "t_h_missing", missing)
        var badHeads: [RItem] = []
        for p in paths {
            for l in v.outgoing(p) {
                guard let t = v.resolve(l.target, from: p) else { continue }
                if let h = l.heading, v.section(t, h) == nil {
                    badHeads.append(RItem(text: Md.baseName(p) + " → " + Md.baseName(t) + "#" + h, path: p))
                } else if let b = l.block, v.block(t, b) == nil {
                    badHeads.append(RItem(text: Md.baseName(p) + " → " + Md.baseName(t) + "#^" + b, path: p))
                }
            }
        }
        section(&blocks, "t_h_bad_anchor", badHeads)
        section(&blocks, "t_h_orphans", v.orphans().map { note($0) })
        let dead = paths.filter { p in
            !v.outgoing(p).contains { l in let r = v.resolve(l.target, from: p); return r != nil && r != p }
        }
        section(&blocks, "t_h_dead_ends", dead.map { note($0) })
        let wc = paths.map { Goals.words(v.text($0) ?? "") }
        section(&blocks, "t_h_empty", paths.indices.filter { wc[$0] == 0 }.map { note(paths[$0]) })
        section(&blocks, "t_h_untagged", paths.filter { (v.info($0)?.tags ?? []).isEmpty }.map { note($0) })
        section(&blocks, "t_h_long", paths.indices.filter { wc[$0] > 3000 }.map { note(paths[$0], "\(wc[$0])") })
        section(&blocks, "t_h_dups", duplicates(v).map { g in
            RItem(text: g.map { Md.baseName($0) }.joined(separator: " = "), path: g[0], sub: folders(g))
        })
        let same = group(paths) { KU.lower(Md.baseName($0)) }.filter { $0.count > 1 }
        section(&blocks, "t_h_same_title", same.map { g in RItem(text: Md.baseName(g[0]), path: g[0], sub: folders(g)) })
        if blocks.isEmpty { blocks.append(.h("@t_h_ok")) }
        return VReport(title: "@c_health_report", blocks: blocks)
    }
}
