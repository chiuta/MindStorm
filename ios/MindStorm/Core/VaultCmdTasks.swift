import Foundation

// Portul Swift al CmdTasks.kt: bifare, date, priorități, repetare, stări, stiluri Logseq/Org, interogări, agendă, planul zilei,
// arhivare, sortare. Comenzile se adaugă cu instrucțiuni separate, în aceeași ordine ca în Kotlin.
// Ctx.s/e și Out.edit sunt în caractere (ca în VaultCmdEdit), dar Kotlin numără în unități UTF-16; ca emoji și „\r\n” să dea aceeași poziție
// logică, comenzile de aici convertesc selecția în UTF-16 la intrare și rezultatul înapoi în caractere (vezi toU16 / edit16).
// Liniile se despart pe „\n” la nivel de UTF-16 (TaskKit.nl): `components(separatedBy:)` nu desparte „\r\n”, care în Swift e un singur caracter.

private typealias Rx = TaskKit.Rx

enum CmdTasks {
    private static let S = TaskKit.S
    private static let D = TaskKit.D
    private static let DOT = TaskKit.DOT

    private static let noParams: (Ctx) -> [Param] = { _ in [] }
    private static let listItem = Rx(#"^(\#(S)*)([-*+]|\#(D)+[.)])\#(S)+(\#(DOT)*)$"#)
    private static let statusChars: [(String, Character)] = [
        ("todo", " "), ("doing", "/"), ("done", "x"), ("cancelled", "-"), ("deferred", ">"),
        ("scheduled", "<"), ("question", "?"), ("important", "!"), ("star", "*"),
    ]
    private static let logseqRe = Rx(#"^(\#(S)*(?:[-*+]\#(S)+)?)(TODO|DOING|DONE|LATER|NOW|WAITING|CANCELED|CANCELLED|IN-PROGRESS)\#(S)+(\#(DOT)*)$"#)
    private static let logseqPri = Rx(#"\[#[ABC]\]\#(S)*"#)
    private static let bulletRe = Rx(#"^(\#(S)*[-*+]\#(S)+)(\#(DOT)*)$"#)
    private static let bulletStart = Rx(#"^\#(S)*[-*+]\#(S)"#)
    private static let timeArg = Rx(#"^(\#(D){1,2}):(\#(D){2})$"#)

    private static func note(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: true, params: params, run: run))
    }

    private static func glob(_ l: inout [Cmd], _ id: String, _ opt: String, _ params: @escaping (Ctx) -> [Param], _ run: @escaping (Ctx, [String: String]) -> Out) {
        l.append(Cmd(id: id, opt: opt, needsNote: false, params: params, run: run))
    }

    // Pozițiile: Kotlin numără în unități UTF-16 (un emoji = 2, „\r\n” = 2), iar Ctx.s/e și Out.edit sunt în caractere (VaultCmdEdit).
    // Comenzile de aici convertesc selecția în UTF-16 la intrare, calculează ca în Kotlin și convertesc rezultatul înapoi
    // (o poziție care cade în mijlocul unui caracter se rotunjește în jos); așa „\r\n” și emoji dau aceeași poziție logică.

    /// Caractere → unități UTF-16.
    private static func toU16(_ t: String, _ charPos: Int) -> Int {
        var n = 0
        var i = 0
        for ch in t {
            if i >= charPos { break }
            n += ch.utf16.count
            i += 1
        }
        return n
    }

    /// Unități UTF-16 → caractere (rotunjit în jos).
    private static func toChars(_ t: String, _ u16: Int) -> Int {
        var n = 0
        var i = 0
        for ch in t {
            let k = ch.utf16.count
            if n + k > u16 { break }
            n += k
            i += 1
        }
        return i
    }

    /// Rezultat de editare; pozițiile sunt în UTF-16, limitate la text.
    private static func edit16(_ t: String, _ s: Int, _ e: Int) -> Out {
        let n = t.utf16.count
        return .edit(t, toChars(t, min(max(s, 0), n)), toChars(t, min(max(e, 0), n)))
    }

    private static func str16(_ a: [UInt16], _ from: Int, _ to: Int) -> String {
        String(decoding: a[from..<to], as: UTF16.self)
    }

    /// `LineOps.lineAt` pe UTF-16: numărul de „\n” dinaintea lui `pos`.
    private static func lineAt16(_ t: [UInt16], _ pos: Int) -> Int {
        var n = 0
        var i = 0
        let end = max(0, min(pos, t.count))
        while i < end { if t[i] == 10 { n += 1 }; i += 1 }
        return n
    }

    /// `Fmt.lineStart` pe UTF-16.
    private static func lineStart16(_ t: [UInt16], _ i: Int) -> Int {
        if i <= 0 { return 0 }
        var k = min(i, t.count) - 1
        while k >= 0 { if t[k] == 10 { return k + 1 }; k -= 1 }
        return 0
    }

    /// `Fmt.lineEnd` pe UTF-16.
    private static func lineEnd16(_ t: [UInt16], _ i: Int) -> Int {
        var k = max(0, min(i, t.count))
        while k < t.count { if t[k] == 10 { return k }; k += 1 }
        return t.count
    }

    /// `LineOps.offsetOf` pe UTF-16: începutul liniei `line`.
    private static func offsetOf16(_ text: String, _ line: Int) -> Int {
        let l = TaskKit.nl(text)
        var off = 0
        var j = 0
        let n = max(0, min(line, l.count))
        while j < n { off += l[j].utf16.count + 1; j += 1 }
        return min(off, text.utf16.count)
    }

    /// Indicii primei și ultimei linii atinse de selecție (`s`, `e` în UTF-16).
    private static func lineRange(_ t: [UInt16], _ s: Int, _ e: Int) -> (Int, Int) {
        let a = lineAt16(t, s)
        var b = lineAt16(t, e)
        if e > s && b > a && e - 1 < t.count && t[e - 1] == 10 { b -= 1 }
        return (a, b)
    }

    private static func indentOf(_ l: String) -> Int {
        var n = 0
        for u in l.utf16 {
            if u == 32 { n += 1 } else if u == 9 { n += 4 } else { break }
        }
        return n
    }

    /// Face din linie o sarcină (`- [ ] text`), dacă nu e deja.
    static func makeTask(_ l: String) -> String {
        if TaskParse.isTask(l) { return l }
        if TaskKit.isBlank(l) { return l }
        if let m = listItem.entire(l) { return m[1] + m[2] + " [ ] " + m[3] }
        let ind = TaskKit.lead(l)
        return ind + "- [ ] " + TaskKit.sub(l, TaskKit.len(ind))
    }

    /// Aplică `f` pe fiecare linie din selecție (sarcină sau nu); `f` întoarce liniile care o înlocuiesc.
    private static func mapLines(_ c: Ctx, _ onlyTasks: Bool, _ f: (String) -> [String]) -> Out {
        let t16 = Array(c.text.utf16)
        let s16 = toU16(c.text, c.s)
        let e16 = toU16(c.text, c.e)
        let lines = TaskKit.nl(c.text)
        let (a, b) = lineRange(t16, s16, e16)
        var out: [String] = []
        var changed = false
        var j = 0
        while j < lines.count {
            let l = lines[j]
            if j >= a && j <= b && (!onlyTasks || TaskParse.isTask(l)) && !TaskKit.isBlank(l) {
                let r = f(l)
                if r.count != 1 || !TaskKit.eq(r[0], l) { changed = true }
                out.append(contentsOf: r)
            } else { out.append(l) }
            j += 1
        }
        if !changed { return .fail("@m_not_task") }
        let text = out.joined(separator: "\n")
        let col = s16 - lineStart16(t16, s16)
        let ls = offsetOf16(text, a)
        let firstLen = (a >= 0 && a < out.count) ? out[a].utf16.count : 0
        let pos = ls + min(col, firstLen)
        return edit16(text, pos, pos)
    }

    /// Data dintr-un parametru: "" = fără dată (șterge), nil = nu am înțeles.
    private static func dateArg(_ c: Ctx, _ a: [String: String], _ def: String) -> String? {
        let p = TaskKit.trim(a["when"] ?? def)
        if p.isEmpty { return "" }
        if DateX.parse(p) != nil { return p }
        return DateX.natural(p, c.today)
    }

    private static func setField(_ l: inout [Cmd], _ id: String, _ opt: String, _ field: String) {
        note(&l, id, opt, { (_: Ctx) -> [Param] in [Param(key: "when", def: "today")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let d = dateArg(c, a, "today") else { return .fail("@m_bad_date") }
            return mapLines(c, true) { (line: String) -> [String] in [TaskEdit.setDate(line, field, d.isEmpty ? nil : d)] }
        }
    }

    private static func priOf(_ name: String) -> Int {
        let low = TaskKit.lower(name)
        let i = TaskParse.priNames.firstIndex(where: { TaskKit.eq($0, low) }) ?? -1
        return i < 0 ? 3 : i
    }

    private static func logseqSet(_ line: String, _ state: String) -> String {
        if let m = logseqRe.entire(line) { return m[1] + (state.isEmpty ? "" : state + " ") + m[3] }
        let b = bulletRe.entire(line)
        if state.isEmpty { return line }
        if let x = b { return x[1] + state + " " + x[2] }
        return "- " + state + " " + TaskKit.trimStart(line)
    }

    private static func logseqNext(_ line: String, _ flow: String) -> String {
        let cur: String = logseqRe.entire(line)?[2] ?? ""
        let next: String
        switch cur {
        case "TODO": next = "DOING"
        case "DOING", "IN-PROGRESS": next = "DONE"
        case "LATER": next = "NOW"
        case "NOW": next = "DONE"
        case "": next = flow == "later" ? "LATER" : "TODO"
        default: next = ""
        }
        return logseqSet(line, next)
    }

    private static func orgDate(_ date: String) -> String {
        "<" + date + " " + TaskKit.take(DateX.weekdayName(DateX.weekday(date), "en"), 3) + ">"
    }

    private static func orgLine(_ c: Ctx, _ kind: String, _ date: String?) -> Out {
        let t16 = Array(c.text.utf16)
        let s16 = toU16(c.text, c.s)
        var lines = TaskKit.nl(c.text)
        let i = lineAt16(t16, s16)
        if i < 0 || i >= lines.count { return .fail("?") }
        let ind = TaskKit.lead(lines[i])
        let pad = ind + (bulletStart.has(lines[i]) ? "  " : "")
        let re = Rx(#"^\#(S)*"# + kind + #":\#(S)*<\#(DOT)*>\#(S)*$"#)
        let has = i + 1 < lines.count && re.entire(lines[i + 1]) != nil
        if let d = date {
            if has { lines[i + 1] = pad + kind + ": " + orgDate(d) } else { lines.insert(pad + kind + ": " + orgDate(d), at: i + 1) }
        } else {
            if has { lines.remove(at: i + 1) } else { return .fail("@m_not_task") }
        }
        let text = lines.joined(separator: "\n")
        let pos = offsetOf16(text, i) + min(s16 - lineStart16(t16, s16), lines[i].utf16.count)
        return edit16(text, pos, pos)
    }

    /// Mută sarcinile terminate (și copiii lor indentați) în secțiunea `## Archive` de la sfârșit.
    static func archive(_ text: String) -> String? {
        let lines = TaskKit.nl(text)
        let arch = lines.firstIndex(where: { TaskKit.eqIC(TaskKit.trim($0), "## Archive") }) ?? -1
        let limit = arch >= 0 ? arch : lines.count
        var moved: [String] = []
        var keep: [String] = []
        var i = 0
        while i < lines.count {
            let l = lines[i]
            let t: TaskX? = i < limit ? TaskParse.parse("", 0, l, "") : nil
            if let x = t, !x.isOpen {
                let ind = indentOf(l)
                moved.append(l)
                i += 1
                while i < limit && !TaskKit.isBlank(lines[i]) && indentOf(lines[i]) > ind { moved.append(lines[i]); i += 1 }
            } else { keep.append(l); i += 1 }
        }
        if moved.isEmpty { return nil }
        while let last = keep.last, TaskKit.isBlank(last) { keep.removeLast() }
        if arch < 0 { keep.append(""); keep.append("## Archive"); keep.append("") }
        keep.append(contentsOf: moved)
        return keep.joined(separator: "\n") + "\n"
    }

    /// Sortează blocurile de sarcini (linie + copii mai indentați) din `a`...`b` după `by`.
    static func sortBlock(_ lines: [String], _ a: Int, _ b: Int, _ by: String) -> [String] {
        var blocks: [[String]] = []
        var j = a
        while j <= b {
            var blk = [lines[j]]
            let ind = indentOf(lines[j])
            j += 1
            while j <= b && !TaskKit.isBlank(lines[j]) && indentOf(lines[j]) > ind { blk.append(lines[j]); j += 1 }
            blocks.append(blk)
        }
        func key(_ blk: [String]) -> String {
            guard let t = TaskParse.parse("", 0, blk[0], "") else { return "~" }
            return TaskQuery.key(t, by)
        }
        let keys: [String] = blocks.map { key($0) }
        let order = TaskKit.stable(Array(0..<blocks.count)) { (x: Int, y: Int) -> Int in TaskKit.cmp(keys[x], keys[y]) }
        var out: [String] = Array(lines[0..<a])
        for k in order { out.append(contentsOf: blocks[k]) }
        out.append(contentsOf: lines[(b + 1)...])
        return out
    }

    private static func sameLines(_ x: [String], _ y: [String]) -> Bool {
        if x.count != y.count { return false }
        var i = 0
        while i < x.count { if !TaskKit.eq(x[i], y[i]) { return false }; i += 1 }
        return true
    }

    static func add(_ l: inout [Cmd]) {
        addStates(&l)
        addDates(&l)
        addPriority(&l)
        addLogseq(&l)
        addQueries(&l)
        addPlan(&l)
        addArchive(&l)
    }

    // --- bifare și stări
    private static func addStates(_ l: inout [Cmd]) {
        note(&l, "task_toggle", "task_toggle", noParams) { (c: Ctx, _: [String: String]) -> Out in
            let done = c.opts.on("task_done_date")
            let rec = c.opts.on("task_recur")
            return mapLines(c, false) { (line: String) -> [String] in
                TaskParse.isTask(line) ? TaskEdit.toggle(line, c.today, done, rec) : [makeTask(line)]
            }
        }
        note(&l, "task_status", "task_states", { (_: Ctx) -> [Param] in [Param(key: "status", def: "doing", choices: statusChars.map { $0.0 })] }) { (c: Ctx, a: [String: String]) -> Out in
            let want = a["status"] ?? "doing"
            let ch: Character = statusChars.first(where: { TaskKit.eq($0.0, want) })?.1 ?? "/"
            let done = c.opts.on("task_done_date")
            return mapLines(c, false) { (line0: String) -> [String] in
                var line = TaskEdit.setStatus(makeTask(line0), ch)
                line = TaskEdit.setDate(line, "cancelled", ch == "-" ? c.today : nil)
                if done { line = TaskEdit.setDate(line, "done", ch == "x" ? c.today : nil) }
                return [line]
            }
        }
        note(&l, "task_cancel", "task_states", noParams) { (c: Ctx, _: [String: String]) -> Out in
            mapLines(c, true) { (line: String) -> [String] in
                // Kotlin: parse(...)!! (mapLines(onlyTasks) dă doar linii-sarcini)
                guard let t = TaskParse.parse("", 0, line, "") else { return [line] }
                if t.isCancelled { return [TaskEdit.setDate(TaskEdit.setStatus(line, " "), "cancelled", nil)] }
                return [TaskEdit.setDate(TaskEdit.setDate(TaskEdit.setStatus(line, "-"), "done", nil), "cancelled", c.today)]
            }
        }
    }

    // --- date
    private static func addDates(_ l: inout [Cmd]) {
        setField(&l, "task_due", "task_dates", "due")
        setField(&l, "task_scheduled", "task_dates", "scheduled")
        setField(&l, "task_start", "task_dates", "start")
        note(&l, "task_created", "task_dates", noParams) { (c: Ctx, _: [String: String]) -> Out in
            mapLines(c, true) { (line: String) -> [String] in [TaskEdit.setDate(line, "created", c.today)] }
        }
    }

    // --- priorități și repetare
    private static func addPriority(_ l: inout [Cmd]) {
        note(&l, "task_priority", "task_priority", { (_: Ctx) -> [Param] in [Param(key: "level", def: "high", choices: TaskParse.priNames)] }) { (c: Ctx, a: [String: String]) -> Out in
            let p = priOf(a["level"] ?? "high")
            return mapLines(c, true) { (line: String) -> [String] in [TaskEdit.setPriority(line, p)] }
        }
        note(&l, "task_priority_up", "task_priority", noParams) { (c: Ctx, _: [String: String]) -> Out in
            mapLines(c, true) { (line: String) -> [String] in
                guard let t = TaskParse.parse("", 0, line, "") else { return [line] }
                return [TaskEdit.setPriority(line, max(0, t.pri - 1))]
            }
        }
        note(&l, "task_priority_down", "task_priority", noParams) { (c: Ctx, _: [String: String]) -> Out in
            mapLines(c, true) { (line: String) -> [String] in
                guard let t = TaskParse.parse("", 0, line, "") else { return [line] }
                return [TaskEdit.setPriority(line, min(5, t.pri + 1))]
            }
        }
        note(&l, "task_recur", "task_recur", { (_: Ctx) -> [Param] in [Param(key: "rule", def: "every week")] }) { (c: Ctx, a: [String: String]) -> Out in
            let r = TaskKit.trim(a["rule"] ?? "")
            if !r.isEmpty && Recur.parse(r) == nil { return .fail("@m_bad_rule") }
            return mapLines(c, true) { (line: String) -> [String] in [TaskEdit.setRecur(line, r.isEmpty ? nil : r)] }
        }
    }

    // --- stiluri Logseq / Org
    private static func addLogseq(_ l: inout [Cmd]) {
        note(&l, "todo_cycle", "task_logseq", { (_: Ctx) -> [Param] in [Param(key: "flow", def: "todo", choices: ["todo", "later"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let flow = a["flow"] ?? "todo"
            return mapLines(c, false) { (line: String) -> [String] in [logseqNext(line, flow)] }
        }
        note(&l, "todo_set", "task_logseq", { (_: Ctx) -> [Param] in [Param(key: "state", def: "TODO", choices: ["TODO", "DOING", "DONE", "LATER", "NOW", "WAITING", "CANCELED", "none"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let s = a["state"] ?? "TODO"
            return mapLines(c, false) { (line: String) -> [String] in [logseqSet(line, s == "none" ? "" : s)] }
        }
        note(&l, "todo_priority", "task_logseq", { (_: Ctx) -> [Param] in [Param(key: "level", def: "A", choices: ["A", "B", "C", "none"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let lv = a["level"] ?? "A"
            return mapLines(c, false) { (line: String) -> [String] in
                let m = logseqRe.entire(line)
                let base: String
                if let x = m { base = x[1] + x[2] + " " + logseqPri.replace(x[3], with: "") } else { base = logseqPri.replace(line, with: "") }
                if lv == "none" { return [base] }
                if let x = m { return [x[1] + x[2] + " [#" + lv + "] " + logseqPri.replace(x[3], with: "")] }
                if let b = bulletRe.entire(base) { return [b[1] + "[#" + lv + "] " + b[2]] }
                return ["[#" + lv + "] " + base]
            }
        }
        note(&l, "org_scheduled", "task_logseq", { (_: Ctx) -> [Param] in [Param(key: "when", def: "today")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let d = dateArg(c, a, "today") else { return .fail("@m_bad_date") }
            return orgLine(c, "SCHEDULED", d.isEmpty ? nil : d)
        }
        note(&l, "org_deadline", "task_logseq", { (_: Ctx) -> [Param] in [Param(key: "when", def: "today")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let d = dateArg(c, a, "today") else { return .fail("@m_bad_date") }
            return orgLine(c, "DEADLINE", d.isEmpty ? nil : d)
        }
    }

    // --- interogări și agendă
    private static func showQuery(_ c: Ctx, _ q: String, _ re: Act, _ title: String?) -> Out {
        do {
            var r = try TaskView.query(c.vault, q, c.today, re)
            if let t = title { r.title = t }
            return .show(r)
        } catch let e as QueryError {
            return .fail(e.message)
        } catch {
            return .fail("\(error)")
        }
    }

    private static func addQueries(_ l: inout [Cmd]) {
        glob(&l, "tasks_query", "task_query", { (_: Ctx) -> [Param] in [Param(key: "q", def: "not done; due before tomorrow; sort by due")] }) { (c: Ctx, a: [String: String]) -> Out in
            let q = a["q"] ?? ""
            return showQuery(c, q, Act(cmd: "tasks_query", args: ["q": q]), nil)
        }
        glob(&l, "tasks_overdue", "agenda", noParams) { (c: Ctx, _: [String: String]) -> Out in
            showQuery(c, "not done; overdue; sort by due", Act(cmd: "tasks_overdue"), "@c_tasks_overdue")
        }
        glob(&l, "tasks_today", "agenda", noParams) { (c: Ctx, _: [String: String]) -> Out in
            showQuery(c, "not done; due on or before today; sort by due", Act(cmd: "tasks_today"), "@c_tasks_today")
        }
        glob(&l, "tasks_week", "agenda", noParams) { (c: Ctx, _: [String: String]) -> Out in
            showQuery(c, "not done; due this week; sort by due; sort by priority", Act(cmd: "tasks_week"), "@c_tasks_week")
        }
        glob(&l, "agenda", "agenda", noParams) { (c: Ctx, _: [String: String]) -> Out in .show(TaskView.agenda(c.vault, c.today)) }
        glob(&l, "agenda_board", "agenda", noParams) { (c: Ctx, _: [String: String]) -> Out in .show(TaskView.board(c.vault, c.today)) }
    }

    // --- planul zilei
    private static func addPlan(_ l: inout [Cmd]) {
        glob(&l, "plan_view", "day_planner", { (_: Ctx) -> [Param] in [Param(key: "when", def: "today")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let d = dateArg(c, a, "today"), !d.isEmpty else { return .fail("@m_bad_date") }
            return .show(DayPlan.view(c.vault, d))
        }
        note(&l, "plan_insert", "day_planner", { (c: Ctx) -> [Param] in [Param(key: "start", def: c.time), Param(key: "minutes", def: "30")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let st = timeArg.entire(TaskKit.trim(a["start"] ?? c.time)) else { return .fail("@m_bad_time") }
            let a0 = DayPlan.minutes(st[1], st[2])
            let len = TaskKit.toIntOrNull(a["minutes"] ?? "30") ?? 30
            let ins = "- [ ] " + DayPlan.fmt(a0) + " - " + DayPlan.fmt(TaskKit.add32(a0, len)) + " "
            let t16 = Array(c.text.utf16)
            let s16 = toU16(c.text, c.s)
            let ls = lineStart16(t16, s16)
            let le = lineEnd16(t16, s16)
            let cur = str16(t16, ls, le)
            let n = ins.utf16.count
            if TaskKit.isBlank(cur) {
                let t = str16(t16, 0, ls) + ins + str16(t16, le, t16.count)
                return edit16(t, ls + n, ls + n)
            }
            let t = str16(t16, 0, le) + "\n" + ins + str16(t16, le, t16.count)
            return edit16(t, le + 1 + n, le + 1 + n)
        }
        note(&l, "plan_shift", "day_planner", { (_: Ctx) -> [Param] in [Param(key: "minutes", def: "15")] }) { (c: Ctx, a: [String: String]) -> Out in
            guard let d = TaskKit.toIntOrNull(TaskKit.trim(a["minutes"] ?? "15")) else { return .fail("@m_bad_time") }
            let t16 = Array(c.text.utf16)
            let s16 = toU16(c.text, c.s)
            let lines = TaskKit.nl(c.text)
            let (x, y) = c.s == c.e ? (0, lines.count - 1) : lineRange(t16, s16, toU16(c.text, c.e))
            var out: [String] = []
            var i = 0
            while i < lines.count { out.append(i >= x && i <= y ? DayPlan.shift(lines[i], d) : lines[i]); i += 1 }
            if sameLines(out, lines) { return .fail("@m_not_task") }
            let t = out.joined(separator: "\n")
            return edit16(t, min(s16, t.utf16.count), min(s16, t.utf16.count))
        }
    }

    // --- arhivare și sortare, acțiunea internă de bifare din rapoarte
    private static func addArchive(_ l: inout [Cmd]) {
        note(&l, "tasks_archive", "task_archive", noParams) { (c: Ctx, _: [String: String]) -> Out in
            guard let t = archive(c.text) else { return .fail("@m_no_done") }
            let s16 = toU16(c.text, c.s)
            return edit16(t, min(s16, t.utf16.count), min(s16, t.utf16.count))
        }
        note(&l, "tasks_sort", "task_sort", { (_: Ctx) -> [Param] in [Param(key: "by", def: "due", choices: ["due", "scheduled", "start", "priority", "status", "description"])] }) { (c: Ctx, a: [String: String]) -> Out in
            let t16 = Array(c.text.utf16)
            let s16 = toU16(c.text, c.s)
            let lines = TaskKit.nl(c.text)
            let x: Int
            let y: Int
            if c.s == c.e {
                let i = lineAt16(t16, s16)
                if i < 0 || i >= lines.count { return .fail("?") }
                let base = indentOf(lines[i])
                func inside(_ k: Int) -> Bool {
                    !TaskKit.isBlank(lines[k]) && indentOf(lines[k]) >= base && (TaskParse.isTask(lines[k]) || indentOf(lines[k]) > base)
                }
                var p = i
                var q = i
                while p > 0 && inside(p - 1) { p -= 1 }
                while q < lines.count - 1 && inside(q + 1) { q += 1 }
                while p < q && !(TaskParse.isTask(lines[p]) && indentOf(lines[p]) == base) { p += 1 }
                x = p
                y = q
            } else {
                let r = lineRange(t16, s16, toU16(c.text, c.e))
                x = r.0
                y = r.1
            }
            if x >= y || x < 0 || y >= lines.count || !TaskParse.isTask(lines[x]) { return .fail("@m_not_task") }
            let out = sortBlock(lines, x, y, a["by"] ?? "due")
            if sameLines(out, lines) { return .fail("@m_not_task") }
            let t = out.joined(separator: "\n")
            return edit16(t, min(s16, t.utf16.count), min(s16, t.utf16.count))
        }

        // --- acțiune internă, din rapoarte: bifează o sarcină după cale și linie
        glob(&l, "act_task_toggle", "task_toggle", noParams) { (c: Ctx, a: [String: String]) -> Out in
            guard let path = a["path"] else { return .fail("@m_task_moved") }
            guard let text = c.vault.text(path) else { return .fail("@m_task_moved") }
            let want = a["text"] ?? ""
            var lines = TaskKit.nl(text)
            var i = a["line"].flatMap { TaskKit.toIntOrNull($0) } ?? -1
            if i < 0 || i >= lines.count || !TaskKit.eq(lines[i], want) { i = lines.firstIndex(where: { TaskKit.eq($0, want) }) ?? -1 }
            if i < 0 { return .fail("@m_task_moved") }
            let r = TaskEdit.toggle(lines[i], c.today, c.opts.on("task_done_date"), c.opts.on("task_recur"))
            lines.remove(at: i)
            lines.insert(contentsOf: r, at: i)
            var then: Act? = nil
            if let cmd = a["re"] {
                var args: [String: String] = [:]
                for (k, v) in a where TaskKit.starts(k, "re.") { args[TaskKit.sub(k, 3)] = v }
                then = Act(cmd: cmd, args: args)
            }
            return .put(write: [(path, lines.joined(separator: "\n"))], then: then)
        }
    }
}
