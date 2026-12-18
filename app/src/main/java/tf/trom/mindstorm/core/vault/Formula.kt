package tf.trom.mindstorm.core.vault

/** Eroare de sintaxă sau de evaluare într-o formulă; `message` e textul pentru utilizator. */
class FormulaError(msg: String) : Exception(msg)

sealed class FNode {
    data class Num(val v: Double) : FNode()
    data class Str(val v: String) : FNode()
    data class Bool(val v: Boolean) : FNode()
    object Nul : FNode()
    data class Id(val name: String) : FNode()
    data class Un(val op: Char, val a: FNode) : FNode()
    data class Bin(val op: String, val a: FNode, val b: FNode) : FNode()
    data class Call(val fn: String, val args: List<FNode>) : FNode()
    data class Lst(val items: List<FNode>) : FNode()
}

/** Contextul unei evaluări: vault-ul, nota curentă, data de azi; ține minte câmpurile calculate o dată. */
class Env(val v: Vault, val today: String, val lang: String = "en") {
    var path: String = ""
    private val cache = HashMap<String, Map<String, Any?>>()

    fun fields(p: String): Map<String, Any?> = cache.getOrPut(p) { Fields.all(v, p) }
    fun get(p: String, name: String): Any? = if (name.trim().startsWith("file.", true)) Fields.get(v, p, name) else Fields.get(v, p, name, fields(p))
}

/**
 * Limbajul de formule al modului Vault, scris de la zero: numere, text între ghilimele, liste `[a, b]`,
 * operatori `+ - * / % ^`, comparații, `and`/`or`/`not` (sau `&&` `||` `!`), câmpuri (`cost`, `file.name`, `{nume cu spații}`)
 * și funcții (`if`, `round`, `dateBetween`, `rollup` …). Datele se scriu `AAAA-LL-ZZ`; `data - data` dă zile.
 */
object Formula {
    private enum class K { NUM, STR, ID, BRACE, OP, END }
    private class Tok(val k: K, val s: String, val n: Double = 0.0)

    val functions: Set<String> = setOf(
        "if", "empty", "coalesce", "not", "type",
        "abs", "round", "floor", "ceil", "sqrt", "pow", "mod", "sign", "min", "max", "sum", "avg", "mean", "median", "number", "tonumber", "ln",
        "length", "len", "lower", "upper", "trim", "concat", "join", "replace", "contains", "startswith", "endswith", "substring", "split", "repeat",
        "capitalize", "format", "text", "test", "regexreplace", "padstart", "indexof",
        "count", "first", "last", "sort", "reverse", "unique", "at", "slice",
        "today", "date", "dateadd", "datebetween", "year", "month", "day", "weekday", "week", "quarter", "formatdate", "startof", "endof",
        "prop", "rel", "rollup", "reverse_rel", "link",
    )

    // ------------------------------------------------------------------ analiză

    private fun lex(src: String): List<Tok> {
        val out = ArrayList<Tok>()
        var i = 0
        while (i < src.length) {
            val c = src[i]
            when {
                c.isWhitespace() -> i++
                c.isDigit() || (c == '.' && i + 1 < src.length && src[i + 1].isDigit()) -> {
                    var j = i
                    while (j < src.length && src[j].isDigit()) j++
                    if (j < src.length && src[j] == '.' && j + 1 < src.length && src[j + 1].isDigit()) { j++; while (j < src.length && src[j].isDigit()) j++ }
                    out.add(Tok(K.NUM, src.substring(i, j), src.substring(i, j).toDouble())); i = j
                }
                c == '"' || c == '\'' -> {
                    val sb = StringBuilder()
                    var j = i + 1
                    var closed = false
                    while (j < src.length) {
                        val d = src[j]
                        if (d == '\\' && j + 1 < src.length) {
                            val e = src[j + 1]
                            sb.append(when (e) { 'n' -> '\n'; 't' -> '\t'; else -> e }); j += 2
                        } else if (d == c) { closed = true; j++; break } else { sb.append(d); j++ }
                    }
                    if (!closed) throw FormulaError("ghilimele neînchise")
                    out.add(Tok(K.STR, sb.toString())); i = j
                }
                c == '{' -> {
                    val j = src.indexOf('}', i + 1)
                    if (j < 0) throw FormulaError("lipsește }")
                    out.add(Tok(K.BRACE, src.substring(i + 1, j).trim())); i = j + 1
                }
                c.isLetter() || c == '_' -> {
                    var j = i
                    while (j < src.length && (src[j].isLetterOrDigit() || src[j] == '_' || (src[j] == '.' && j + 1 < src.length && (src[j + 1].isLetter() || src[j + 1] == '_')))) j++
                    val w = src.substring(i, j)
                    val lw = w.lowercase()
                    when (lw) {
                        "and" -> out.add(Tok(K.OP, "&&"))
                        "or" -> out.add(Tok(K.OP, "||"))
                        "not" -> if (src.startsWith("(", j)) out.add(Tok(K.ID, w)) else out.add(Tok(K.OP, "!"))
                        else -> out.add(Tok(K.ID, w))
                    }
                    i = j
                }
                else -> {
                    val two = if (i + 1 < src.length) src.substring(i, i + 2) else ""
                    when {
                        two == "&&" || two == "||" || two == "==" || two == "!=" || two == "<=" || two == ">=" -> { out.add(Tok(K.OP, two)); i += 2 }
                        two == "<>" -> { out.add(Tok(K.OP, "!=")); i += 2 }
                        c == '=' -> { out.add(Tok(K.OP, "==")); i++ }
                        "+-*/%^()[],<>!".indexOf(c) >= 0 -> { out.add(Tok(K.OP, c.toString())); i++ }
                        else -> throw FormulaError("caracter neașteptat: $c")
                    }
                }
            }
        }
        out.add(Tok(K.END, ""))
        return out
    }

    private class Parser(val t: List<Tok>) {
        var i = 0
        fun peek(): Tok = t[i]
        fun op(s: String): Boolean = t[i].k == K.OP && t[i].s == s
        fun take(): Tok = t[i++]
        fun expect(s: String) { if (!op(s)) throw FormulaError("lipsește $s"); i++ }

        fun expr(): FNode = or()
        fun or(): FNode { var a = and(); while (op("||")) { i++; a = FNode.Bin("||", a, and()) }; return a }
        fun and(): FNode { var a = eq(); while (op("&&")) { i++; a = FNode.Bin("&&", a, eq()) }; return a }
        fun eq(): FNode { var a = cmp(); while (op("==") || op("!=")) { val o = take().s; a = FNode.Bin(o, a, cmp()) }; return a }
        fun cmp(): FNode { var a = add(); while (op("<") || op(">") || op("<=") || op(">=")) { val o = take().s; a = FNode.Bin(o, a, add()) }; return a }
        fun add(): FNode { var a = mul(); while (op("+") || op("-")) { val o = take().s; a = FNode.Bin(o, a, mul()) }; return a }
        fun mul(): FNode { var a = unary(); while (op("*") || op("/") || op("%")) { val o = take().s; a = FNode.Bin(o, a, unary()) }; return a }
        fun unary(): FNode {
            if (op("-")) { i++; return FNode.Un('-', unary()) }
            if (op("!")) { i++; return FNode.Un('!', unary()) }
            return pow()
        }
        fun pow(): FNode { val a = atom(); if (op("^")) { i++; return FNode.Bin("^", a, unary()) }; return a }

        fun atom(): FNode {
            val k = take()
            when (k.k) {
                K.NUM -> return FNode.Num(k.n)
                K.STR -> return FNode.Str(k.s)
                K.BRACE -> return FNode.Id(k.s)
                K.ID -> {
                    val lw = k.s.lowercase()
                    if (op("(")) {
                        i++
                        val args = ArrayList<FNode>()
                        if (!op(")")) {
                            args.add(expr())
                            while (op(",")) { i++; args.add(expr()) }
                        }
                        expect(")")
                        if (lw !in functions) throw FormulaError("funcție necunoscută: ${k.s}")
                        return FNode.Call(lw, args)
                    }
                    return when (lw) { "true" -> FNode.Bool(true); "false" -> FNode.Bool(false); "null" -> FNode.Nul; else -> FNode.Id(k.s) }
                }
                K.OP -> {
                    if (k.s == "(") { val e = expr(); expect(")"); return e }
                    if (k.s == "[") {
                        val items = ArrayList<FNode>()
                        if (!op("]")) {
                            items.add(expr())
                            while (op(",")) { i++; items.add(expr()) }
                        }
                        expect("]")
                        return FNode.Lst(items)
                    }
                    throw FormulaError("neașteptat: ${k.s}")
                }
                K.END -> throw FormulaError("formulă incompletă")
            }
        }
    }

    /** Analizează o formulă; aruncă [FormulaError] dacă e greșită. */
    fun parse(src: String): FNode {
        if (src.isBlank()) throw FormulaError("formulă goală")
        val p = Parser(lex(src))
        val n = p.expr()
        if (p.peek().k != K.END) throw FormulaError("neașteptat: " + p.peek().s)
        return n
    }

    /** Parse + evaluare; erorile de evaluare devin [FormulaError]. */
    fun run(src: String, env: Env): Any? = eval(parse(src), env)

    // ------------------------------------------------------------------ valori

    fun truthy(x: Any?): Boolean = when (x) {
        null -> false
        is Boolean -> x
        is Double -> x != 0.0
        is String -> x.isNotEmpty() && x.lowercase() != "false"
        is List<*> -> x.isNotEmpty()
        else -> true
    }

    private fun num(x: Any?): Double? = Fields.number(x)
    private fun text(x: Any?): String = Fields.show(x)
    private fun isNumeric(x: Any?): Boolean = x is Double || (x is String && x.trim().toDoubleOrNull() != null && Regex("-?\\d+(\\.\\d+)?").matches(x.trim()))
    private fun isEmpty(x: Any?): Boolean = x == null || (x is String && x.isEmpty()) || (x is List<*> && x.isEmpty())

    fun same(a: Any?, b: Any?): Boolean {
        if (isEmpty(a) && isEmpty(b)) return true
        if (isEmpty(a) || isEmpty(b)) return false
        if (a is List<*> || b is List<*>) {
            val x = if (a is List<*>) a else listOf(a)
            val y = if (b is List<*>) b else listOf(b)
            return x.size == y.size && x.indices.all { same(x[it], y[it]) }
        }
        if (isNumeric(a) && isNumeric(b)) return num(a) == num(b)
        return text(a).equals(text(b), true)
    }

    /** Ordinea a două valori: numerele ca numere, restul ca text fără litere mari/mici; golul la sfârșit. */
    fun compare(a: Any?, b: Any?): Int {
        val ea = isEmpty(a); val eb = isEmpty(b)
        if (ea && eb) return 0
        if (ea) return 1
        if (eb) return -1
        if (isNumeric(a) && isNumeric(b)) return num(a)!!.compareTo(num(b)!!)
        return text(a).lowercase().compareTo(text(b).lowercase())
    }

    private fun arith(op: String, a: Any?, b: Any?): Any? {
        if (op == "+") {
            if (a is List<*> || b is List<*>) {
                val x = if (a is List<*>) a else if (a == null) emptyList() else listOf(a)
                val y = if (b is List<*>) b else if (b == null) emptyList() else listOf(b)
                return x + y
            }
            val da = Fields.date(a); val nb = if (b is Double) b else null
            if (da != null && nb != null && a is String && !isNumeric(a)) return DateX.addDays(da, nb.toInt())
            if ((a is String && !isNumeric(a)) || (b is String && !isNumeric(b))) return text(a) + text(b)
        }
        if (op == "-") {
            val da = Fields.date(a); val db = Fields.date(b)
            if (da != null && db != null && a is String && b is String && !isNumeric(a) && !isNumeric(b)) return (DateX.ed(da)!! - DateX.ed(db)!!).toDouble()
            val nb = if (b is Double) b else null
            if (da != null && nb != null && a is String && !isNumeric(a)) return DateX.addDays(da, -nb.toInt())
        }
        if (a == null && b == null) return null
        val x = if (a == null) 0.0 else num(a) ?: return null
        val y = if (b == null) 0.0 else num(b) ?: return null
        return when (op) {
            "+" -> x + y
            "-" -> x - y
            "*" -> x * y
            "/" -> if (y == 0.0) null else x / y
            "%" -> if (y == 0.0) null else x - y * Math.floor(x / y)
            else -> { val r = Math.pow(x, y); if (r.isNaN() || r.isInfinite()) null else r }
        }
    }

    fun eval(n: FNode, e: Env): Any? = when (n) {
        is FNode.Num -> n.v
        is FNode.Str -> n.v
        is FNode.Bool -> n.v
        is FNode.Nul -> null
        is FNode.Id -> e.get(e.path, n.name)
        is FNode.Lst -> n.items.map { eval(it, e) }
        is FNode.Un -> if (n.op == '-') { num(eval(n.a, e))?.let { -it } } else !truthy(eval(n.a, e))
        is FNode.Bin -> when (n.op) {
            "&&" -> truthy(eval(n.a, e)) && truthy(eval(n.b, e))
            "||" -> truthy(eval(n.a, e)) || truthy(eval(n.b, e))
            "==" -> same(eval(n.a, e), eval(n.b, e))
            "!=" -> !same(eval(n.a, e), eval(n.b, e))
            "<", ">", "<=", ">=" -> {
                val a = eval(n.a, e); val b = eval(n.b, e)
                if (isEmpty(a) || isEmpty(b)) false else {
                    val d = compare(a, b)
                    when (n.op) { "<" -> d < 0; ">" -> d > 0; "<=" -> d <= 0; else -> d >= 0 }
                }
            }
            else -> arith(n.op, eval(n.a, e), eval(n.b, e))
        }
        is FNode.Call -> call(n.fn, n.args, e)
    }

    // ------------------------------------------------------------------ funcții

    private fun flat(args: List<Any?>): List<Any?> = if (args.size == 1 && args[0] is List<*>) (args[0] as List<*>).toList() else args

    private fun nums(args: List<Any?>): List<Double> = flat(args).mapNotNull { num(it) }

    private fun need(fn: String, args: List<Any?>, min: Int, max: Int = min) {
        if (args.size < min || args.size > max) throw FormulaError("$fn: număr greșit de argumente")
    }

    private fun dateArg(x: Any?, e: Env): String? {
        if (x == null) return null
        Fields.date(x)?.let { return it }
        if (x is String) return DateX.natural(x.trim().lowercase(), e.today)
        return null
    }

    private fun related(e: Env, rel: String): List<String> {
        val reverse = rel.startsWith("<")
        val name = rel.removePrefix("<").trim()
        if (!reverse) return Fields.links(e.v, e.get(e.path, name), e.path)
        return e.v.paths.filter { p -> p != e.path && Fields.links(e.v, e.get(p, name), p).contains(e.path) }
    }

    private fun months(a: String, b: String): Int {
        val x = DateX.parse(a)!!; val y = DateX.parse(b)!!
        var m = (x.y * 12 + x.m) - (y.y * 12 + y.m)
        if (m > 0 && x.d < y.d) m-- else if (m < 0 && x.d > y.d) m++
        return m
    }

    private fun call(fn: String, argNodes: List<FNode>, e: Env): Any? {
        if (fn == "if") {
            if (argNodes.size < 2 || argNodes.size > 3) throw FormulaError("if: număr greșit de argumente")
            return if (truthy(eval(argNodes[0], e))) eval(argNodes[1], e) else if (argNodes.size == 3) eval(argNodes[2], e) else null
        }
        if (fn == "coalesce") {
            for (a in argNodes) { val x = eval(a, e); if (!isEmpty(x)) return x }
            return null
        }
        val a = argNodes.map { eval(it, e) }
        when (fn) {
            "empty" -> { need(fn, a, 1); return isEmpty(a[0]) }
            "not" -> { need(fn, a, 1); return !truthy(a[0]) }
            "type" -> {
                need(fn, a, 1)
                val x = a[0]
                return when { isEmpty(x) -> "empty"; x is Boolean -> "boolean"; x is List<*> -> "list"; isNumeric(x) -> "number"; Fields.isDate(x) -> "date"; else -> "text" }
            }
            "abs" -> { need(fn, a, 1); return num(a[0])?.let { Math.abs(it) } }
            "round" -> {
                need(fn, a, 1, 2)
                val x = num(a[0]) ?: return null
                val d = if (a.size > 1) (num(a[1]) ?: 0.0).toInt() else 0
                val f = Math.pow(10.0, d.toDouble())
                return Math.floor(x * f + 0.5) / f
            }
            "floor" -> { need(fn, a, 1); return num(a[0])?.let { Math.floor(it) } }
            "ceil" -> { need(fn, a, 1); return num(a[0])?.let { Math.ceil(it) } }
            "sqrt" -> { need(fn, a, 1); val x = num(a[0]) ?: return null; return if (x < 0) null else Math.sqrt(x) }
            "ln" -> { need(fn, a, 1); val x = num(a[0]) ?: return null; return if (x <= 0) null else Math.log(x) }
            "pow" -> { need(fn, a, 2); return arith("^", a[0], a[1]) }
            "mod" -> { need(fn, a, 2); return arith("%", a[0], a[1]) }
            "sign" -> { need(fn, a, 1); return num(a[0])?.let { if (it > 0) 1.0 else if (it < 0) -1.0 else 0.0 } }
            "min" -> { val l = nums(a); return if (l.isEmpty()) null else l.min() }
            "max" -> { val l = nums(a); return if (l.isEmpty()) null else l.max() }
            "sum" -> return nums(a).sum()
            "avg", "mean" -> { val l = nums(a); return if (l.isEmpty()) null else l.sum() / l.size }
            "median" -> return Agg.apply("median", flat(a))
            "number", "tonumber" -> { need(fn, a, 1); return num(a[0]) }
            "length", "len" -> { need(fn, a, 1); return (if (a[0] is List<*>) (a[0] as List<*>).size else text(a[0]).length).toDouble() }
            "lower" -> { need(fn, a, 1); return text(a[0]).lowercase() }
            "upper" -> { need(fn, a, 1); return text(a[0]).uppercase() }
            "trim" -> { need(fn, a, 1); return text(a[0]).trim() }
            "capitalize" -> { need(fn, a, 1); val s = text(a[0]); return if (s.isEmpty()) s else s.substring(0, 1).uppercase() + s.substring(1) }
            "concat" -> return a.joinToString("") { text(it) }
            "join" -> { need(fn, a, 1, 2); val l = if (a[0] is List<*>) (a[0] as List<*>) else listOf(a[0]); return l.joinToString(if (a.size > 1) text(a[1]) else ", ") { text(it) } }
            "replace" -> { need(fn, a, 3); val f = text(a[1]); return if (f.isEmpty()) text(a[0]) else text(a[0]).replace(f, text(a[2])) }
            "contains" -> {
                need(fn, a, 2)
                val x = a[0]
                if (x is List<*>) return x.any { same(it, a[1]) }
                val f = text(a[1])
                return f.isNotEmpty() && text(x).contains(f, true)
            }
            "startswith" -> { need(fn, a, 2); return text(a[0]).startsWith(text(a[1]), true) }
            "endswith" -> { need(fn, a, 2); return text(a[0]).endsWith(text(a[1]), true) }
            "substring" -> {
                need(fn, a, 2, 3)
                val s = text(a[0])
                val from = (num(a[1]) ?: 0.0).toInt().coerceIn(0, s.length)
                val to = if (a.size > 2) (num(a[2]) ?: s.length.toDouble()).toInt().coerceIn(from, s.length) else s.length
                return s.substring(from, to)
            }
            "split" -> { need(fn, a, 2); val sep = text(a[1]); val s = text(a[0]); return if (s.isEmpty()) emptyList<Any?>() else if (sep.isEmpty()) s.map { it.toString() } else s.split(sep) }
            "repeat" -> { need(fn, a, 2); val n = (num(a[1]) ?: 0.0).toInt().coerceIn(0, 1000); return text(a[0]).repeat(n) }
            "padstart" -> {
                need(fn, a, 2, 3)
                val s = text(a[0]); val w = (num(a[1]) ?: 0.0).toInt().coerceIn(0, 1000)
                val ch = if (a.size > 2 && text(a[2]).isNotEmpty()) text(a[2]).substring(0, 1) else " "
                return if (s.length >= w) s else ch.repeat(w - s.length) + s
            }
            "indexof" -> { need(fn, a, 2); return text(a[0]).indexOf(text(a[1])).toDouble() }
            "format", "text" -> {
                need(fn, a, 1, 2)
                val x = a[0]
                if (a.size > 1 && num(x) != null) {
                    val d = (num(a[1]) ?: 0.0).toInt().coerceIn(0, 12)
                    val f = Math.pow(10.0, d.toDouble())
                    val r = Math.floor(Math.abs(num(x)!!) * f + 0.5) / f * (if (num(x)!! < 0) -1 else 1)
                    val s = String.format(java.util.Locale.ROOT, "%." + d + "f", r)
                    return s
                }
                return text(x)
            }
            "test" -> { need(fn, a, 2); return try { Regex(text(a[1]), RegexOption.IGNORE_CASE).containsMatchIn(text(a[0])) } catch (ex: Exception) { throw FormulaError("test: expresie regulată greșită") } }
            "regexreplace" -> { need(fn, a, 3); return try { Regex(text(a[1])).replace(text(a[0]), text(a[2])) } catch (ex: Exception) { throw FormulaError("regexReplace: expresie regulată greșită") } }
            "count" -> { val l = flat(a); return l.size.toDouble() }
            "first" -> { need(fn, a, 1); val l = a[0]; return if (l is List<*>) l.firstOrNull() else l }
            "last" -> { need(fn, a, 1); val l = a[0]; return if (l is List<*>) l.lastOrNull() else l }
            "sort" -> { need(fn, a, 1); val l = a[0]; return if (l is List<*>) l.sortedWith { x, y -> compare(x, y) } else l }
            "reverse" -> { need(fn, a, 1); val l = a[0]; return if (l is List<*>) l.reversed() else text(l).reversed() }
            "unique" -> {
                need(fn, a, 1)
                val l = a[0] as? List<*> ?: return a[0]
                val out = ArrayList<Any?>()
                for (x in l) if (out.none { same(it, x) }) out.add(x)
                return out
            }
            "at" -> { need(fn, a, 2); val l = a[0] as? List<*> ?: return null; val i = (num(a[1]) ?: return null).toInt(); return l.getOrNull(if (i < 0) l.size + i else i) }
            "slice" -> {
                need(fn, a, 2, 3)
                val l = a[0] as? List<*> ?: return a[0]
                val from = (num(a[1]) ?: 0.0).toInt().coerceIn(0, l.size)
                val to = if (a.size > 2) (num(a[2]) ?: l.size.toDouble()).toInt().coerceIn(from, l.size) else l.size
                return l.subList(from, to).toList()
            }
            "today" -> return e.today
            "date" -> { need(fn, a, 1); return dateArg(a[0], e) }
            "dateadd" -> {
                need(fn, a, 2, 3)
                val d = dateArg(a[0], e) ?: return null
                val n = (num(a[1]) ?: return null).toInt()
                return when ((if (a.size > 2) text(a[2]) else "days").lowercase().trimEnd('s')) {
                    "week" -> DateX.addDays(d, n * 7)
                    "month" -> DateX.addMonths(d, n)
                    "year" -> DateX.addYears(d, n)
                    else -> DateX.addDays(d, n)
                }
            }
            "datebetween" -> {
                need(fn, a, 2, 3)
                val x = dateArg(a[0], e) ?: return null
                val y = dateArg(a[1], e) ?: return null
                val days = DateX.ed(x)!! - DateX.ed(y)!!
                return when ((if (a.size > 2) text(a[2]) else "days").lowercase().trimEnd('s')) {
                    "week" -> (days / 7).toDouble()
                    "month" -> months(x, y).toDouble()
                    "year" -> (months(x, y) / 12).toDouble()
                    else -> days.toDouble()
                }
            }
            "year" -> { need(fn, a, 1); return dateArg(a[0], e)?.let { DateX.parse(it)!!.y.toDouble() } }
            "month" -> { need(fn, a, 1); return dateArg(a[0], e)?.let { DateX.parse(it)!!.m.toDouble() } }
            "day" -> { need(fn, a, 1); return dateArg(a[0], e)?.let { DateX.parse(it)!!.d.toDouble() } }
            "weekday" -> { need(fn, a, 1); return dateArg(a[0], e)?.let { DateX.weekday(it).toDouble() } }
            "week" -> { need(fn, a, 1); return dateArg(a[0], e)?.let { DateX.isoWeek(it).second.toDouble() } }
            "quarter" -> { need(fn, a, 1); return dateArg(a[0], e)?.let { DateX.quarter(it).toDouble() } }
            "formatdate" -> { need(fn, a, 2); val d = dateArg(a[0], e) ?: return null; return DateX.format(d, text(a[1]), "00:00", e.lang) }
            "startof", "endof" -> {
                need(fn, a, 2)
                val d = dateArg(a[0], e) ?: return null
                val start = fn == "startof"
                return when (text(a[1]).lowercase().trimEnd('s')) {
                    "week" -> if (start) DateX.startOfWeek(d) else DateX.endOfWeek(d)
                    "month" -> if (start) DateX.startOfMonth(d) else DateX.endOfMonth(d)
                    "year" -> if (start) DateX.startOfYear(d) else DateX.endOfYear(d)
                    else -> d
                }
            }
            "prop" -> { need(fn, a, 1); return e.get(e.path, text(a[0])) }
            "rel" -> { need(fn, a, 1); return related(e, text(a[0])).map { Md.baseName(it) } }
            "reverse_rel" -> { need(fn, a, 1); return related(e, "<" + text(a[0])).map { Md.baseName(it) } }
            "rollup" -> {
                need(fn, a, 2, 3)
                val vals = ArrayList<Any?>()
                for (p in related(e, text(a[0]))) {
                    val x = e.get(p, text(a[1]))
                    if (x is List<*>) vals.addAll(x) else vals.add(x)
                }
                return Agg.apply(if (a.size > 2) text(a[2]).lowercase() else "list", vals)
            }
            "link" -> { need(fn, a, 1); return "[[" + text(a[0]) + "]]" }
        }
        throw FormulaError("funcție necunoscută: $fn")
    }
}

/** Calcule de rezumat peste o listă de valori: ca în subsolul unui tabel sau într-un rollup. */
object Agg {
    val ops: List<String> = listOf(
        "count", "filled", "empty", "unique", "sum", "avg", "median", "min", "max", "range", "earliest", "latest", "list", "mode",
        "first", "last", "checked", "unchecked", "percent_checked", "percent_filled", "percent_empty",
    )

    private fun blank(x: Any?): Boolean = x == null || (x is String && x.isBlank()) || (x is List<*> && x.isEmpty())
    private fun flat(vals: List<Any?>): List<Any?> { val o = ArrayList<Any?>(); for (x in vals) if (x is List<*>) o.addAll(x) else o.add(x); return o }
    private fun checked(x: Any?): Boolean = x == true || (x is String && x.trim().lowercase() == "true")
    private fun isBool(x: Any?): Boolean = x is Boolean || (x is String && (x.trim().lowercase() == "true" || x.trim().lowercase() == "false"))

    fun apply(op: String, values: List<Any?>): Any? {
        val all = flat(values)
        val filled = all.filter { !blank(it) }
        val nums = filled.mapNotNull { Fields.number(it) }
        return when (op) {
            "count" -> all.size.toDouble()
            "filled" -> filled.size.toDouble()
            "empty" -> (all.size - filled.size).toDouble()
            "unique" -> uniq(filled).size.toDouble()
            "sum" -> nums.sum()
            "avg" -> if (nums.isEmpty()) null else nums.sum() / nums.size
            "median" -> if (nums.isEmpty()) null else nums.sorted().let { s -> if (s.size % 2 == 1) s[s.size / 2] else (s[s.size / 2 - 1] + s[s.size / 2]) / 2 }
            "min" -> if (nums.isEmpty()) null else nums.min()
            "max" -> if (nums.isEmpty()) null else nums.max()
            "range" -> if (nums.isEmpty()) null else nums.max() - nums.min()
            "earliest" -> filled.mapNotNull { Fields.date(it) }.minOrNull()
            "latest" -> filled.mapNotNull { Fields.date(it) }.maxOrNull()
            "list" -> uniq(filled)
            "mode" -> {
                val u = uniq(filled)
                var best: Any? = null; var bn = 0
                for (x in u) { val c = filled.count { Formula.same(it, x) }; if (c > bn) { bn = c; best = x } }
                best
            }
            "first" -> filled.firstOrNull()
            "last" -> filled.lastOrNull()
            "checked" -> all.count { checked(it) }.toDouble()
            "unchecked" -> all.count { !checked(it) }.toDouble()
            "percent_checked" -> if (all.isEmpty()) null else all.count { checked(it) } * 100.0 / all.size
            "percent_filled" -> if (all.isEmpty()) null else filled.size * 100.0 / all.size
            "percent_empty" -> if (all.isEmpty()) null else (all.size - filled.size) * 100.0 / all.size
            else -> throw FormulaError("rollup: operație necunoscută: $op")
        }
    }

    private fun uniq(l: List<Any?>): List<Any?> { val o = ArrayList<Any?>(); for (x in l) if (o.none { Formula.same(it, x) }) o.add(x); return o }
}
