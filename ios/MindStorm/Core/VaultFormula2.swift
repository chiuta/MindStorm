import Foundation

// Portul Swift al Formula.kt (2/4): valorile (adevăr, egalitate, ordine), aritmetica și evaluarea arborelui.
// Numerele întregi din Kotlin (Int pe 32 de biți) se ating doar la date; restul e Double ca în Kotlin.

extension FV {
    var isStr: Bool { if case .s = self { return true }; return false }
    var isList: Bool { if case .l = self { return true }; return false }
    var list: [FV]? { if case .l(let a) = self { return a }; return nil }
    var dbl: Double? { if case .n(let d) = self { return d }; return nil }
}

extension Formula {
    private static let reNumeric = TaskKit.Rx("-?[0-9]+(\\.[0-9]+)?")

    /// Parse + evaluare; erorile de evaluare sunt `FormulaError`.
    static func run(_ src: String, _ env: Env) throws -> FV { try eval(try parse(src), env) }

    // ------------------------------------------------------------------ valori

    static func truthy(_ x: FV) -> Bool {
        switch x {
        case .null: return false
        case .b(let b): return b
        case .n(let d): return d != 0.0
        case .s(let s): return !s.isEmpty && KU.lower(s) != "false"
        case .l(let a): return !a.isEmpty
        }
    }

    static func num(_ x: FV) -> Double? { Fields.number(x) }
    static func text(_ x: FV) -> String { Fields.show(x) }

    static func isNumeric(_ x: FV) -> Bool {
        switch x {
        case .n: return true
        case .s(let s):
            let t = KA.trim(s)
            return KU.toDouble(t) != nil && reNumeric.entire(t) != nil
        default: return false
        }
    }

    static func isEmpty(_ x: FV) -> Bool {
        switch x {
        case .null: return true
        case .s(let s): return s.isEmpty
        case .l(let a): return a.isEmpty
        default: return false
        }
    }

    static func same(_ a: FV, _ b: FV) -> Bool {
        if isEmpty(a) && isEmpty(b) { return true }
        if isEmpty(a) || isEmpty(b) { return false }
        if a.isList || b.isList {
            let x: [FV] = a.list ?? [a]
            let y: [FV] = b.list ?? [b]
            return x.count == y.count && zip(x, y).allSatisfy { same($0, $1) }
        }
        if isNumeric(a) && isNumeric(b) { return num(a) == num(b) }
        return TaskKit.eqIC(text(a), text(b))
    }

    /// Ordinea a două valori: numerele ca numere, restul ca text fără litere mari/mici; golul la sfârșit.
    static func compare(_ a: FV, _ b: FV) -> Int {
        let ea = isEmpty(a), eb = isEmpty(b)
        if ea && eb { return 0 }
        if ea { return 1 }
        if eb { return -1 }
        if isNumeric(a) && isNumeric(b) { return KU.cmpDouble(num(a) ?? 0, num(b) ?? 0) }
        return KA.cmp(KU.lower(text(a)), KU.lower(text(b)))
    }

    private static func listOf(_ x: FV) -> [FV] { x.list ?? (x.isNull ? [] : [x]) }

    static func arith(_ op: String, _ a: FV, _ b: FV) -> FV {
        if op == "+" {
            if a.isList || b.isList { return .l(listOf(a) + listOf(b)) }
            let da = Fields.date(a)
            if let d = da, let nb = b.dbl, a.isStr, !isNumeric(a) { return .s(TaskKit.addDays32(d, KA.toInt(nb))) }
            if (a.isStr && !isNumeric(a)) || (b.isStr && !isNumeric(b)) { return .s(text(a) + text(b)) }
        }
        if op == "-" {
            let da = Fields.date(a), db = Fields.date(b)
            if let x = da, let y = db, a.isStr, b.isStr, !isNumeric(a), !isNumeric(b) {
                return .n(Double((DateX.ed(x) ?? 0) - (DateX.ed(y) ?? 0)))
            }
            if let d = da, let nb = b.dbl, a.isStr, !isNumeric(a) { return .s(TaskKit.addDays32(d, -KA.toInt(nb))) }
        }
        if a.isNull && b.isNull { return .null }
        var x = 0.0, y = 0.0
        if !a.isNull { guard let t = num(a) else { return .null }; x = t }
        if !b.isNull { guard let t = num(b) else { return .null }; y = t }
        switch op {
        case "+": return .n(x + y)
        case "-": return .n(x - y)
        case "*": return .n(x * y)
        case "/": return y == 0.0 ? .null : .n(x / y)
        case "%": return y == 0.0 ? .null : .n(x - y * (x / y).rounded(.down))
        default:
            let r = Foundation.pow(x, y)
            return r.isNaN || r.isInfinite ? .null : .n(r)
        }
    }

    static func eval(_ n: FNode, _ e: Env) throws -> FV {
        switch n {
        case .num(let v): return .n(v)
        case .str(let s): return .s(s)
        case .bool(let b): return .b(b)
        case .nul: return .null
        case .id(let name): return e.get(e.path, name)
        case .lst(let items): return .l(try items.map { try eval($0, e) })
        case .un(let op, let a):
            let x = try eval(a, e)
            if op == "-" { if let d = num(x) { return .n(-d) }; return .null }
            return .b(!truthy(x))
        case .bin(let op, let a, let b):
            switch op {
            case "&&":
                if !truthy(try eval(a, e)) { return .b(false) }
                return .b(truthy(try eval(b, e)))
            case "||":
                if truthy(try eval(a, e)) { return .b(true) }
                return .b(truthy(try eval(b, e)))
            case "==":
                let x = try eval(a, e), y = try eval(b, e)
                return .b(same(x, y))
            case "!=":
                let x = try eval(a, e), y = try eval(b, e)
                return .b(!same(x, y))
            case "<", ">", "<=", ">=":
                let x = try eval(a, e), y = try eval(b, e)
                if isEmpty(x) || isEmpty(y) { return .b(false) }
                let d = compare(x, y)
                switch op {
                case "<": return .b(d < 0)
                case ">": return .b(d > 0)
                case "<=": return .b(d <= 0)
                default: return .b(d >= 0)
                }
            default:
                let x = try eval(a, e), y = try eval(b, e)
                return arith(op, x, y)
            }
        case .call(let fn, let args): return try call(fn, args, e)
        }
    }
}
