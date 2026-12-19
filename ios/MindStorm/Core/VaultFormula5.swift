import Foundation

// Portul Swift al Formula.kt (4/4, partea a doua): funcțiile de dată și de relații, plus `Agg` (calculele de rezumat).

extension Formula {
    private static func part(_ x: FV, _ e: Env, _ f: (YMD) -> Double) -> FV {
        guard let d = dateArg(x, e), let c = DateX.parse(d) else { return .null }
        return .n(f(c))
    }

    static func callDate(_ fn: String, _ a: [FV], _ e: Env) throws -> FV? {
        switch fn {
        case "today": return .s(e.today)
        case "date":
            try need(fn, a, 1)
            return dateArg(a[0], e).map { FV.s($0) } ?? .null
        case "dateadd":
            try need(fn, a, 2, 3)
            guard let d = dateArg(a[0], e), let nn = num(a[1]) else { return .null }
            let n = KA.toInt(nn)
            switch unit(a.count > 2 ? text(a[2]) : "days") {
            case "week": return .s(TaskKit.addDays32(d, TaskKit.mul32(n, 7)))
            case "month": return .s(TaskKit.addMonths32(d, n))
            case "year": return .s(TaskKit.addYears32(d, n))
            default: return .s(TaskKit.addDays32(d, n))
            }
        case "datebetween":
            try need(fn, a, 2, 3)
            guard let x = dateArg(a[0], e), let y = dateArg(a[1], e) else { return .null }
            let days = (DateX.ed(x) ?? 0) - (DateX.ed(y) ?? 0)
            switch unit(a.count > 2 ? text(a[2]) : "days") {
            case "week": return .n(Double(days / 7))
            case "month": return .n(Double(months(x, y)))
            case "year": return .n(Double(months(x, y) / 12))
            default: return .n(Double(days))
            }
        case "year": try need(fn, a, 1); return part(a[0], e) { Double($0.y) }
        case "month": try need(fn, a, 1); return part(a[0], e) { Double($0.m) }
        case "day": try need(fn, a, 1); return part(a[0], e) { Double($0.d) }
        case "weekday": try need(fn, a, 1); return dateArg(a[0], e).map { FV.n(Double(DateX.weekday($0))) } ?? .null
        case "week": try need(fn, a, 1); return dateArg(a[0], e).map { FV.n(Double(DateX.isoWeek($0).1)) } ?? .null
        case "quarter": try need(fn, a, 1); return dateArg(a[0], e).map { FV.n(Double(DateX.quarter($0))) } ?? .null
        case "formatdate":
            try need(fn, a, 2)
            guard let d = dateArg(a[0], e) else { return .null }
            return .s(DateX.format(d, text(a[1]), "00:00", e.lang))
        case "startof", "endof":
            try need(fn, a, 2)
            guard let d = dateArg(a[0], e) else { return .null }
            let start = fn == "startof"
            switch unit(text(a[1])) {
            case "week": return .s(start ? DateX.startOfWeek(d) : DateX.endOfWeek(d))
            case "month": return .s(start ? DateX.startOfMonth(d) : DateX.endOfMonth(d))
            case "year": return .s(start ? DateX.startOfYear(d) : DateX.endOfYear(d))
            default: return .s(d)
            }
        default: return nil
        }
    }

    static func callRel(_ fn: String, _ a: [FV], _ e: Env) throws -> FV? {
        switch fn {
        case "prop": try need(fn, a, 1); return e.get(e.path, text(a[0]))
        case "rel": try need(fn, a, 1); return .l(related(e, text(a[0])).map { FV.s(Md.baseName($0)) })
        case "reverse_rel": try need(fn, a, 1); return .l(related(e, "<" + text(a[0])).map { FV.s(Md.baseName($0)) })
        case "rollup":
            try need(fn, a, 2, 3)
            var vals: [FV] = []
            for p in related(e, text(a[0])) {
                let x = e.get(p, text(a[1]))
                if let l = x.list { vals.append(contentsOf: l) } else { vals.append(x) }
            }
            return try Agg.apply(a.count > 2 ? KU.lower(text(a[2])) : "list", vals)
        case "link": try need(fn, a, 1); return .s("[[" + text(a[0]) + "]]")
        default: return nil
        }
    }
}

/// Calcule de rezumat peste o listă de valori: ca în subsolul unui tabel sau într-un rollup.
enum Agg {
    static let ops: [String] = [
        "count", "filled", "empty", "unique", "sum", "avg", "median", "min", "max", "range", "earliest", "latest", "list", "mode",
        "first", "last", "checked", "unchecked", "percent_checked", "percent_filled", "percent_empty",
    ]

    private static func blank(_ x: FV) -> Bool {
        switch x {
        case .null: return true
        case .s(let s): return KA.blank(s)
        case .l(let a): return a.isEmpty
        default: return false
        }
    }

    private static func flat(_ vals: [FV]) -> [FV] {
        var o: [FV] = []
        for x in vals { if let l = x.list { o.append(contentsOf: l) } else { o.append(x) } }
        return o
    }

    private static func checked(_ x: FV) -> Bool {
        if case .b(let b) = x { return b }
        if case .s(let s) = x { return KU.lower(KA.trim(s)) == "true" }
        return false
    }

    private static func uniq(_ l: [FV]) -> [FV] {
        var o: [FV] = []
        for x in l where !o.contains(where: { Formula.same($0, x) }) { o.append(x) }
        return o
    }

    static func apply(_ op: String, _ values: [FV]) throws -> FV {
        let all = flat(values)
        let filled = all.filter { !blank($0) }
        let nums = filled.compactMap { Fields.number($0) }
        let nc = all.filter { checked($0) }.count
        switch op {
        case "count": return .n(Double(all.count))
        case "filled": return .n(Double(filled.count))
        case "empty": return .n(Double(all.count - filled.count))
        case "unique": return .n(Double(uniq(filled).count))
        case "sum": return .n(nums.reduce(0.0, +))
        case "avg": return nums.isEmpty ? .null : .n(nums.reduce(0.0, +) / Double(nums.count))
        case "median":
            if nums.isEmpty { return .null }
            let s = nums.sorted { KU.cmpDouble($0, $1) < 0 }
            return .n(s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2)
        case "min": return nums.isEmpty ? .null : .n(Formula.kmin(nums))
        case "max": return nums.isEmpty ? .null : .n(Formula.kmax(nums))
        case "range": return nums.isEmpty ? .null : .n(Formula.kmax(nums) - Formula.kmin(nums))
        case "earliest":
            let d = filled.compactMap { Fields.date($0) }
            return d.isEmpty ? .null : .s(d.dropFirst().reduce(d[0]) { KA.cmp($1, $0) < 0 ? $1 : $0 })
        case "latest":
            let d = filled.compactMap { Fields.date($0) }
            return d.isEmpty ? .null : .s(d.dropFirst().reduce(d[0]) { KA.cmp($1, $0) > 0 ? $1 : $0 })
        case "list": return .l(uniq(filled))
        case "mode":
            var best: FV = .null
            var bn = 0
            for x in uniq(filled) {
                let c = filled.filter { Formula.same($0, x) }.count
                if c > bn { bn = c; best = x }
            }
            return best
        case "first": return filled.first ?? .null
        case "last": return filled.last ?? .null
        case "checked": return .n(Double(nc))
        case "unchecked": return .n(Double(all.count - nc))
        case "percent_checked": return all.isEmpty ? .null : .n(Double(nc) * 100.0 / Double(all.count))
        case "percent_filled": return all.isEmpty ? .null : .n(Double(filled.count) * 100.0 / Double(all.count))
        case "percent_empty": return all.isEmpty ? .null : .n(Double(all.count - filled.count) * 100.0 / Double(all.count))
        default: throw FormulaError("rollup: operație necunoscută: " + op)
        }
    }
}
