import Foundation

// Portul Swift al Formula.kt (3/4): apelul funcțiilor — alegerea, argumentele, funcțiile logice și matematice.
// Fiecare grup de funcții întoarce nil când numele nu e al lui; `.null` e rezultatul „nul” din Kotlin.

extension Formula {
    static func need(_ fn: String, _ a: [FV], _ lo: Int, _ hi: Int? = nil) throws {
        if a.count < lo || a.count > (hi ?? lo) { throw FormulaError(fn + ": număr greșit de argumente") }
    }

    static func flat(_ a: [FV]) -> [FV] { a.count == 1 ? (a[0].list ?? a) : a }

    static func nums(_ a: [FV]) -> [Double] { flat(a).compactMap { num($0) } }

    static func dateArg(_ x: FV, _ e: Env) -> String? {
        if x.isNull { return nil }
        if let d = Fields.date(x) { return d }
        if case .s(let s) = x { return DateX.natural(KU.lower(KA.trim(s)), e.today) }
        return nil
    }

    static func related(_ e: Env, _ rel: String) -> [String] {
        let reverse = rel.hasPrefix("<")
        let name = KA.trim(rel.removingPrefix("<"))
        if !reverse { return Fields.links(e.v, e.get(e.path, name), e.path) }
        return e.v.paths.filter { p in !TaskKit.eq(p, e.path) && Fields.links(e.v, e.get(p, name), p).contains(where: { TaskKit.eq($0, e.path) }) }
    }

    static func months(_ a: String, _ b: String) -> Int {
        guard let x = DateX.parse(a), let y = DateX.parse(b) else { return 0 }
        var m = (x.y * 12 + x.m) - (y.y * 12 + y.m)
        if m > 0 && x.d < y.d { m -= 1 } else if m < 0 && x.d > y.d { m += 1 }
        return m
    }

    static func call(_ fn: String, _ argNodes: [FNode], _ e: Env) throws -> FV {
        if fn == "if" {
            if argNodes.count < 2 || argNodes.count > 3 { throw FormulaError("if: număr greșit de argumente") }
            if truthy(try eval(argNodes[0], e)) { return try eval(argNodes[1], e) }
            return argNodes.count == 3 ? try eval(argNodes[2], e) : .null
        }
        if fn == "coalesce" {
            for n in argNodes {
                let x = try eval(n, e)
                if !isEmpty(x) { return x }
            }
            return .null
        }
        let a = try argNodes.map { try eval($0, e) }
        if let r = try callMath(fn, a) { return r }
        if let r = try callText(fn, a) { return r }
        if let r = try callList(fn, a) { return r }
        if let r = try callDate(fn, a, e) { return r }
        if let r = try callRel(fn, a, e) { return r }
        throw FormulaError("funcție necunoscută: " + fn)
    }

    private static func dbl(_ d: Double?) -> FV { d.map { FV.n($0) } ?? .null }

    static func callMath(_ fn: String, _ a: [FV]) throws -> FV? {
        switch fn {
        case "empty": try need(fn, a, 1); return .b(isEmpty(a[0]))
        case "not": try need(fn, a, 1); return .b(!truthy(a[0]))
        case "type":
            try need(fn, a, 1)
            let x = a[0]
            if isEmpty(x) { return .s("empty") }
            if case .b = x { return .s("boolean") }
            if x.isList { return .s("list") }
            if isNumeric(x) { return .s("number") }
            return .s(Fields.isDate(x) ? "date" : "text")
        case "abs": try need(fn, a, 1); return dbl(num(a[0]).map { abs($0) })
        case "round":
            try need(fn, a, 1, 2)
            guard let x = num(a[0]) else { return .null }
            let d = a.count > 1 ? KA.toInt(num(a[1]) ?? 0.0) : 0
            let f = Foundation.pow(10.0, Double(d))
            return .n((x * f + 0.5).rounded(.down) / f)
        case "floor": try need(fn, a, 1); return dbl(num(a[0]).map { $0.rounded(.down) })
        case "ceil": try need(fn, a, 1); return dbl(num(a[0]).map { $0.rounded(.up) })
        case "sqrt":
            try need(fn, a, 1)
            guard let x = num(a[0]) else { return .null }
            return x < 0 ? .null : .n(x.squareRoot())
        case "ln":
            try need(fn, a, 1)
            guard let x = num(a[0]) else { return .null }
            return x <= 0 ? .null : .n(Foundation.log(x))
        case "pow": try need(fn, a, 2); return arith("^", a[0], a[1])
        case "mod": try need(fn, a, 2); return arith("%", a[0], a[1])
        case "sign": try need(fn, a, 1); return dbl(num(a[0]).map { $0 > 0 ? 1.0 : ($0 < 0 ? -1.0 : 0.0) })
        case "min": let l = nums(a); return l.isEmpty ? .null : .n(kmin(l))
        case "max": let l = nums(a); return l.isEmpty ? .null : .n(kmax(l))
        case "sum": return .n(nums(a).reduce(0.0, +))
        case "avg", "mean":
            let l = nums(a)
            return l.isEmpty ? .null : .n(l.reduce(0.0, +) / Double(l.count))
        case "median": return try Agg.apply("median", flat(a))
        case "number", "tonumber": try need(fn, a, 1); return dbl(num(a[0]))
        default: return nil
        }
    }
}
