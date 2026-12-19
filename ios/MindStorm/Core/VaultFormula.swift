import Foundation

// Portul Swift al Formula.kt (1/4): eroarea, arborele, contextul de evaluare, analiza lexicală și cea sintactică.
// Textul formulei se parcurge pe unități UTF-16, ca în Kotlin; excepțiile Kotlin devin `throws` (FormulaError sau KException).

/// Eroare de sintaxă sau de evaluare într-o formulă; `message` e textul pentru utilizator.
struct FormulaError: Error {
    var message: String
    init(_ m: String) { message = m }
}

indirect enum FNode {
    case num(Double)
    case str(String)
    case bool(Bool)
    case nul
    case id(String)
    case un(Character, FNode)
    case bin(String, FNode, FNode)
    case call(String, [FNode])
    case lst([FNode])
}

/// Contextul unei evaluări: vault-ul, nota curentă, data de azi; ține minte câmpurile calculate o dată.
final class Env {
    let v: Vault
    let today: String
    let lang: String
    var path: String = ""
    private var cache: [String: FMap] = [:]

    init(_ v: Vault, _ today: String, _ lang: String = "en") {
        self.v = v
        self.today = today
        self.lang = lang
    }

    func fields(_ p: String) -> FMap {
        if let m = cache[p] { return m }
        let m = Fields.all(v, p)
        cache[p] = m
        return m
    }

    func get(_ p: String, _ name: String) -> FV {
        if TaskKit.eqIC(TaskKit.take(KA.trim(name), 5), "file.") { return Fields.get(v, p, name) }
        return Fields.get(v, p, name, fields(p))
    }
}

/// Limbajul de formule al modului Vault: numere, text între ghilimele, liste `[a, b]`, operatori, comparații, `and`/`or`/`not`,
/// câmpuri (`cost`, `file.name`, `{nume cu spații}`) și funcții. Datele se scriu `AAAA-LL-ZZ`; `data - data` dă zile.
enum Formula {
    fileprivate enum K { case num, str, id, brace, op, end }
    fileprivate struct Tok { var k: K; var s: String; var n: Double = 0 }

    static let functions: Set<String> = [
        "if", "empty", "coalesce", "not", "type",
        "abs", "round", "floor", "ceil", "sqrt", "pow", "mod", "sign", "min", "max", "sum", "avg", "mean", "median", "number", "tonumber", "ln",
        "length", "len", "lower", "upper", "trim", "concat", "join", "replace", "contains", "startswith", "endswith", "substring", "split", "repeat",
        "capitalize", "format", "text", "test", "regexreplace", "padstart", "indexof",
        "count", "first", "last", "sort", "reverse", "unique", "at", "slice",
        "today", "date", "dateadd", "datebetween", "year", "month", "day", "weekday", "week", "quarter", "formatdate", "startof", "endof",
        "prop", "rel", "rollup", "reverse_rel", "link",
    ]

    /// `Char.isDigit()` din Kotlin pe o unitate UTF-16 (categoria Nd).
    static func isDigitU(_ u: UInt16) -> Bool { Unicode.Scalar(u)?.properties.generalCategory == .decimalNumber }

    // ------------------------------------------------------------------ analiză lexicală

    fileprivate static func lex(_ src: String) throws -> [Tok] {
        let u = Array(src.utf16)
        let n = u.count
        var out: [Tok] = []
        var i = 0
        func sub(_ a: Int, _ b: Int) -> String { String(decoding: u[a..<b], as: UTF16.self) }
        func letter(_ x: UInt16) -> Bool { KA.isLetterUnit(x) }
        while i < n {
            let c = u[i]
            if KA.isWs(c) { i += 1; continue }
            if isDigitU(c) || (c == 46 && i + 1 < n && isDigitU(u[i + 1])) {
                var j = i
                while j < n && isDigitU(u[j]) { j += 1 }
                if j < n && u[j] == 46 && j + 1 < n && isDigitU(u[j + 1]) {
                    j += 1
                    while j < n && isDigitU(u[j]) { j += 1 }
                }
                let t = sub(i, j)
                guard let d = Double(t) else { throw KException(message: "For input string: \"" + t + "\"") }
                out.append(Tok(k: .num, s: t, n: d))
                i = j
            } else if c == 34 || c == 39 {
                var sb: [UInt16] = []
                var j = i + 1
                var closed = false
                while j < n {
                    let d = u[j]
                    if d == 92 && j + 1 < n {
                        let e = u[j + 1]
                        sb.append(e == 110 ? 10 : (e == 116 ? 9 : e))
                        j += 2
                    } else if d == c { closed = true; j += 1; break } else { sb.append(d); j += 1 }
                }
                if !closed { throw FormulaError("ghilimele neînchise") }
                out.append(Tok(k: .str, s: String(decoding: sb, as: UTF16.self)))
                i = j
            } else if c == 123 {
                guard let j = u[(i + 1)...].firstIndex(of: 125) else { throw FormulaError("lipsește }") }
                out.append(Tok(k: .brace, s: KA.trim(sub(i + 1, j))))
                i = j + 1
            } else if letter(c) || c == 95 {
                var j = i
                while j < n && (letter(u[j]) || isDigitU(u[j]) || u[j] == 95 || (u[j] == 46 && j + 1 < n && (letter(u[j + 1]) || u[j + 1] == 95))) { j += 1 }
                let w = sub(i, j)
                switch KU.lower(w) {
                case "and": out.append(Tok(k: .op, s: "&&"))
                case "or": out.append(Tok(k: .op, s: "||"))
                case "not": out.append(j < n && u[j] == 40 ? Tok(k: .id, s: w) : Tok(k: .op, s: "!"))
                default: out.append(Tok(k: .id, s: w))
                }
                i = j
            } else {
                let two = i + 1 < n ? sub(i, i + 2) : ""
                if ["&&", "||", "==", "!=", "<=", ">="].contains(two) { out.append(Tok(k: .op, s: two)); i += 2 }
                else if two == "<>" { out.append(Tok(k: .op, s: "!=")); i += 2 }
                else if c == 61 { out.append(Tok(k: .op, s: "==")); i += 1 }
                else if "+-*/%^()[],<>!".utf16.contains(c) { out.append(Tok(k: .op, s: sub(i, i + 1))); i += 1 }
                else { throw FormulaError("caracter neașteptat: " + sub(i, i + 1)) }
            }
        }
        out.append(Tok(k: .end, s: ""))
        return out
    }

    // ------------------------------------------------------------------ analiză sintactică

    fileprivate final class P {
        let t: [Tok]
        var i = 0
        init(_ t: [Tok]) { self.t = t }

        func peek() -> Tok { t[min(i, t.count - 1)] }
        func op(_ s: String) -> Bool { let k = peek(); return k.k == .op && k.s == s }
        func take() -> Tok { let k = peek(); i += 1; return k }
        func expect(_ s: String) throws { if !op(s) { throw FormulaError("lipsește " + s) }; i += 1 }

        func expr() throws -> FNode { try or() }
        func or() throws -> FNode { var a = try and(); while op("||") { i += 1; a = .bin("||", a, try and()) }; return a }
        func and() throws -> FNode { var a = try eq(); while op("&&") { i += 1; a = .bin("&&", a, try eq()) }; return a }
        func eq() throws -> FNode { var a = try cmp(); while op("==") || op("!=") { let o = take().s; a = .bin(o, a, try cmp()) }; return a }
        func cmp() throws -> FNode { var a = try add(); while op("<") || op(">") || op("<=") || op(">=") { let o = take().s; a = .bin(o, a, try add()) }; return a }
        func add() throws -> FNode { var a = try mul(); while op("+") || op("-") { let o = take().s; a = .bin(o, a, try mul()) }; return a }
        func mul() throws -> FNode { var a = try unary(); while op("*") || op("/") || op("%") { let o = take().s; a = .bin(o, a, try unary()) }; return a }

        func unary() throws -> FNode {
            if op("-") { i += 1; return .un("-", try unary()) }
            if op("!") { i += 1; return .un("!", try unary()) }
            return try pow()
        }

        func pow() throws -> FNode {
            let a = try atom()
            if op("^") { i += 1; return .bin("^", a, try unary()) }
            return a
        }

        func list(_ close: String) throws -> [FNode] {
            var items: [FNode] = []
            if !op(close) {
                items.append(try expr())
                while op(",") { i += 1; items.append(try expr()) }
            }
            try expect(close)
            return items
        }

        func atom() throws -> FNode {
            let k = take()
            switch k.k {
            case .num: return .num(k.n)
            case .str: return .str(k.s)
            case .brace: return .id(k.s)
            case .id:
                let lw = KU.lower(k.s)
                if op("(") {
                    i += 1
                    let args = try list(")")
                    if !Formula.functions.contains(lw) { throw FormulaError("funcție necunoscută: " + k.s) }
                    return .call(lw, args)
                }
                switch lw {
                case "true": return .bool(true)
                case "false": return .bool(false)
                case "null": return .nul
                default: return .id(k.s)
                }
            case .op:
                if k.s == "(" { let e = try expr(); try expect(")"); return e }
                if k.s == "[" { return .lst(try list("]")) }
                throw FormulaError("neașteptat: " + k.s)
            case .end: throw FormulaError("formulă incompletă")
            }
        }
    }

    /// Analizează o formulă; aruncă [FormulaError] dacă e greșită.
    static func parse(_ src: String) throws -> FNode {
        if KA.blank(src) { throw FormulaError("formulă goală") }
        let p = P(try lex(src))
        let n = try p.expr()
        if p.peek().k != .end { throw FormulaError("neașteptat: " + p.peek().s) }
        return n
    }
}
