import Foundation

// Portul Swift al Formula.kt (4/4, partea întâi): funcțiile de text și de listă.
// Lungimile și pozițiile sunt în unități UTF-16, ca în Kotlin; regexurile utilizatorului sunt în sintaxa Java (TaskKit.Rx(user:)).

extension Formula {
    static func callText(_ fn: String, _ a: [FV]) throws -> FV? {
        switch fn {
        case "length", "len":
            try need(fn, a, 1)
            if let l = a[0].list { return .n(Double(l.count)) }
            return .n(Double(TaskKit.len(text(a[0]))))
        case "lower": try need(fn, a, 1); return .s(KU.lower(text(a[0])))
        case "upper": try need(fn, a, 1); return .s(text(a[0]).uppercased())
        case "trim": try need(fn, a, 1); return .s(KA.trim(text(a[0])))
        case "capitalize": try need(fn, a, 1); return .s(capitalize(text(a[0])))
        case "concat": return .s(a.map { text($0) }.joined())
        case "join":
            try need(fn, a, 1, 2)
            let l = a[0].list ?? [a[0]]
            return .s(l.map { text($0) }.joined(separator: a.count > 1 ? text(a[1]) : ", "))
        case "replace":
            try need(fn, a, 3)
            let f = text(a[1])
            return .s(f.isEmpty ? text(a[0]) : KU.lit(text(a[0]), f, text(a[2])))
        case "contains":
            try need(fn, a, 2)
            if let l = a[0].list { return .b(l.contains { same($0, a[1]) }) }
            let f = text(a[1])
            return .b(!f.isEmpty && TaskKit.containsIC(text(a[0]), f))
        case "startswith": try need(fn, a, 2); return .b(startsIC(text(a[0]), text(a[1])))
        case "endswith": try need(fn, a, 2); return .b(endsIC(text(a[0]), text(a[1])))
        case "substring":
            try need(fn, a, 2, 3)
            let s = text(a[0])
            let n = TaskKit.len(s)
            let from = clamp(KA.toInt(num(a[1]) ?? 0.0), 0, n)
            let to = a.count > 2 ? clamp(KA.toInt(num(a[2]) ?? Double(n)), from, n) : n
            return .s(TaskKit.sub(s, from, to))
        case "split":
            try need(fn, a, 2)
            let sep = text(a[1]), s = text(a[0])
            if s.isEmpty { return .l([]) }
            if sep.isEmpty { return .l(s.utf16.map { FV.s(String(decoding: [$0], as: UTF16.self)) }) }
            return .l(ksplit(s, sep).map { FV.s($0) })
        case "repeat":
            try need(fn, a, 2)
            let n = clamp(KA.toInt(num(a[1]) ?? 0.0), 0, 1000)
            return .s(String(repeating: text(a[0]), count: n))
        case "padstart":
            try need(fn, a, 2, 3)
            let s = text(a[0])
            let w = clamp(KA.toInt(num(a[1]) ?? 0.0), 0, 1000)
            let ch = a.count > 2 && !text(a[2]).isEmpty ? TaskKit.sub(text(a[2]), 0, 1) : " "
            let n = TaskKit.len(s)
            return .s(n >= w ? s : String(repeating: ch, count: w - n) + s)
        case "indexof": try need(fn, a, 2); return .n(Double(indexOf16(text(a[0]), text(a[1]))))
        case "format", "text":
            try need(fn, a, 1, 2)
            if a.count > 1, let xv = num(a[0]) {
                let d = clamp(KA.toInt(num(a[1]) ?? 0.0), 0, 12)
                let f = Foundation.pow(10.0, Double(d))
                let r = (abs(xv) * f + 0.5).rounded(.down) / f * (xv < 0 ? -1.0 : 1.0)
                return .s(javaFixed(r, d))
            }
            return .s(text(a[0]))
        case "test":
            try need(fn, a, 2)
            guard let rx = TaskKit.Rx(user: text(a[1]), ci: true) else { throw FormulaError("test: expresie regulată greșită") }
            return .b(rx.has(text(a[0])))
        case "regexreplace":
            try need(fn, a, 3)
            guard let rx = TaskKit.Rx(user: text(a[1]), ci: false), let r = javaReplaceAll(rx, text(a[0]), text(a[2]), groupNames(text(a[1]))) else {
                throw FormulaError("regexReplace: expresie regulată greșită")
            }
            return .s(r)
        default: return nil
        }
    }

    static func callList(_ fn: String, _ a: [FV]) throws -> FV? {
        switch fn {
        case "count": return .n(Double(flat(a).count))
        case "first": try need(fn, a, 1); return a[0].list.map { $0.first ?? .null } ?? a[0]
        case "last": try need(fn, a, 1); return a[0].list.map { $0.last ?? .null } ?? a[0]
        case "sort":
            try need(fn, a, 1)
            guard let l = a[0].list else { return a[0] }
            return .l(KA.sorted(l) { compare($0, $1) })
        case "reverse":
            try need(fn, a, 1)
            if let l = a[0].list { return .l(Array(l.reversed())) }
            return .s(reverseStr(text(a[0])))
        case "unique":
            try need(fn, a, 1)
            guard let l = a[0].list else { return a[0] }
            var out: [FV] = []
            for x in l where !out.contains(where: { same($0, x) }) { out.append(x) }
            return .l(out)
        case "at":
            try need(fn, a, 2)
            guard let l = a[0].list, let d = num(a[1]) else { return .null }
            let k = KA.toInt(d)
            let i = k < 0 ? l.count + k : k
            return i >= 0 && i < l.count ? l[i] : .null
        case "slice":
            try need(fn, a, 2, 3)
            guard let l = a[0].list else { return a[0] }
            let from = clamp(KA.toInt(num(a[1]) ?? 0.0), 0, l.count)
            let to = a.count > 2 ? clamp(KA.toInt(num(a[2]) ?? Double(l.count)), from, l.count) : l.count
            return .l(Array(l[from..<to]))
        default: return nil
        }
    }
}
