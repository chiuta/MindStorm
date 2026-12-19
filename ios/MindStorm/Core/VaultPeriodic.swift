import Foundation

// Portul Swift al Periodic.kt: note periodice (zilnice, săptămânale ISO, lunare, trimestriale, anuale), calendar,
// „în această zi”, serii și hartă de activitate, jurnal. Lungimile și tăierile de text sunt pe unități UTF-16, ca în Kotlin.

private typealias Rx = TaskKit.Rx

enum PKind {
    case day, week, month, quarter, year

    var folder: String {
        switch self {
        case .day: return "Daily"
        case .week: return "Weekly"
        case .month: return "Monthly"
        case .quarter: return "Quarterly"
        case .year: return "Yearly"
        }
    }
}

/// Note periodice: zilnice, săptămânale (ISO), lunare, trimestriale, anuale; calendar, „în această zi", hartă de activitate.
enum Periodic {
    private static let D = TaskKit.D

    private static let dayRe = Rx(#"^(\#(D){4}-\#(D){2}-\#(D){2})$"#)
    private static let weekRe = Rx(#"^(\#(D){4})-W(\#(D){2})$"#)
    private static let monthRe = Rx(#"^(\#(D){4})-(\#(D){2})$"#)
    private static let quarterRe = Rx(#"^(\#(D){4})-Q([1-4])$"#)
    private static let yearRe = Rx(#"^(\#(D){4})$"#)

    static func name(_ k: PKind, _ date: String) -> String {
        let y = DateX.pad(DateX.parse(date)?.y ?? 0, 4)
        switch k {
        case .day: return date
        case .week:
            let w = DateX.isoWeek(date)
            return DateX.pad(w.0, 4) + "-W" + DateX.pad(w.1, 2)
        case .month: return TaskKit.take(date, 7)
        case .quarter: return y + "-Q" + String(DateX.quarter(date))
        case .year: return y
        }
    }

    static func path(_ k: PKind, _ date: String) -> String { k.folder + "/" + name(k, date) + ".md" }

    /// Prima zi a perioadei care conține `date`.
    static func start(_ k: PKind, _ date: String) -> String {
        switch k {
        case .day: return date
        case .week: return DateX.startOfWeek(date)
        case .month: return DateX.startOfMonth(date)
        case .quarter:
            // Kotlin: parse(date)!! (NPE la dată invalidă; comenzile dau mereu date valide)
            guard let c = DateX.parse(date) else { return date }
            return DateX.pad(c.y, 4) + "-" + DateX.pad((DateX.quarter(date) - 1) * 3 + 1, 2) + "-01"
        case .year: return DateX.startOfYear(date)
        }
    }

    static func end(_ k: PKind, _ date: String) -> String {
        switch k {
        case .day: return date
        case .week: return DateX.endOfWeek(date)
        case .month: return DateX.endOfMonth(date)
        case .quarter: return DateX.endOfMonth(DateX.addMonths(start(k, date), 2))
        case .year: return DateX.endOfYear(date)
        }
    }

    /// Perioada vecină: `delta` perioade înainte (+) sau înapoi (-), ca dată de început.
    static func neighbor(_ k: PKind, _ date: String, _ delta: Int) -> String {
        switch k {
        case .day: return DateX.addDays(date, delta)
        case .week: return DateX.addDays(start(k, date), 7 * delta)
        case .month: return DateX.addMonths(start(k, date), delta)
        case .quarter: return DateX.addMonths(start(k, date), 3 * delta)
        case .year: return DateX.addYears(start(k, date), delta)
        }
    }

    /// Ce fel de notă periodică este `path` (după nume) și data ei de început; nil dacă nu e.
    static func parse(_ path: String) -> (PKind, String)? {
        let b = Md.baseName(path)
        if dayRe.entire(b) != nil, DateX.parse(b) != nil { return (.day, b) }
        if let m = weekRe.entire(b) {
            guard let y = Int(m[1]), let w = Int(m[2]) else { return nil }
            if w < 1 || w > 53 { return nil }
            return (.week, DateX.addDays(DateX.startOfWeek(DateX.pad(y, 4) + "-01-04"), 7 * (w - 1)))
        }
        if let m = quarterRe.entire(b) {
            let q = Int(m[2]) ?? 1
            return (.quarter, m[1] + "-" + DateX.pad((q - 1) * 3 + 1, 2) + "-01")
        }
        if let m = monthRe.entire(b) {
            let mo = Int(m[2]) ?? 0
            if mo < 1 || mo > 12 { return nil }
            return (.month, b + "-01")
        }
        if yearRe.entire(b) != nil { return (.year, b + "-01-01") }
        return nil
    }

    private static func link(_ k: PKind, _ date: String) -> String { "[[" + name(k, date) + "]]" }

    static func defaultText(_ k: PKind, _ date: String) -> String {
        let title = name(k, date)
        let nav = link(k, neighbor(k, date, -1)) + " · " + link(k, neighbor(k, date, 1))
        switch k {
        case .day: return "# " + title + "\n\n## Tasks\n\n- [ ] \n\n## Notes\n\n"
        case .week:
            let s = start(k, date)
            let days = (0...6).map { "- [[" + DateX.addDays(s, $0) + "]]" }.joined(separator: "\n")
            return "# " + title + "\n\n" + nav + "\n\n## Days\n\n" + days + "\n\n## Goals\n\n- [ ] \n\n## Review\n\n"
        case .month, .quarter, .year:
            return "# " + title + "\n\n" + nav + "\n\n## Goals\n\n- [ ] \n\n## Review\n\n"
        }
    }

    /// (cale, text nou) dacă nota nu există încă, altfel (cale, nil). Șablonul: `Templates/<Daily|Weekly|…>.md`.
    static func ensure(_ v: Vault, _ k: PKind, _ date: String, _ time: String, _ lang: String) -> (String, String?) {
        let p = path(k, date)
        if v.text(p) != nil { return (p, nil) }
        let tpl = v.text("Templates/" + k.folder + ".md")
        let s = start(k, date)
        let text: String
        if let t = tpl {
            text = Snip.expand(t, name(k, date), s, time, lang, "", "", "00000000-0000-4000-8000-000000000000").0
        } else {
            text = defaultText(k, date)
        }
        return (p, text)
    }

    // ---- calendar ----

    private static func resolveMonth(_ arg: String, _ today: String) -> String? {
        let a = TaskKit.lower(TaskKit.trim(arg))
        if a.isEmpty || a == "this month" || a == "now" { return DateX.startOfMonth(today) }
        if a == "next month" { return DateX.startOfMonth(DateX.addMonths(DateX.startOfMonth(today), 1)) }
        if a == "last month" || a == "previous month" { return DateX.startOfMonth(DateX.addMonths(DateX.startOfMonth(today), -1)) }
        if let m = monthRe.entire(a) {
            let mo = Int(m[2]) ?? 0
            if mo >= 1 && mo <= 12 { return a + "-01" }
        }
        if DateX.parse(a) != nil { return DateX.startOfMonth(a) }
        if let d = DateX.natural(a, today) { return DateX.startOfMonth(d) }
        return nil
    }

    static func month(_ arg: String, _ today: String) -> String? { resolveMonth(arg, today) }

    /// Calendarul unei luni: zilele cu notă se deschid, celelalte creează nota zilei; punctele arată sarcinile deschise cu scadența în ziua respectivă.
    static func calendar(_ v: Vault, _ monthStart: String, _ today: String) -> VReport {
        guard let c = DateX.parse(monthStart) else { return VReport(title: "@c_calendar", blocks: []) }
        var open: [String: Int] = [:]
        for t in TaskParse.all(v) where t.isOpen {
            if let d = t.due { open[d, default: 0] += 1 }
        }
        var cells: [RCell] = []
        let lead = DateX.weekday(monthStart) - 1
        var i = 0
        while i < lead { cells.append(RCell(label: "")); i += 1 }
        for d in 1...DateX.daysIn(c.y, c.m) {
            let date = DateX.pad(c.y, 4) + "-" + DateX.pad(c.m, 2) + "-" + DateX.pad(d, 2)
            let p = v.dailyPath(date)
            let has = v.text(p) != nil
            let label = TaskKit.eq(date, today) ? "[" + String(d) + "]" : String(d)
            cells.append(RCell(label: label, count: open[date] ?? 0, path: has ? p : nil, act: has ? nil : Act(cmd: "daily_open", args: ["when": date])))
        }
        let prev = TaskKit.take(DateX.startOfMonth(DateX.addMonths(monthStart, -1)), 7)
        let next = TaskKit.take(DateX.startOfMonth(DateX.addMonths(monthStart, 1)), 7)
        let head = (1...7).map { "@t_wd" + String($0) }
        let title = "@t_my|@t_m" + String(c.m) + "|" + String(c.y)
        let nav: [RItem] = [
            RItem(text: "@t_prev_month", act: Act(cmd: "calendar", args: ["month": prev])),
            RItem(text: "@t_next_month", act: Act(cmd: "calendar", args: ["month": next])),
            RItem(text: "@t_this_month", act: Act(cmd: "calendar", args: ["month": "this month"])),
        ]
        return VReport(title: "@c_calendar", blocks: [.h(title), .grid(head: head, cells: cells), .l(nav)])
    }

    // ---- în această zi, hartă de activitate ----

    static func dailyNotes(_ v: Vault) -> [(String, String)] {
        var out: [(String, String)] = []
        for p in v.paths {
            if let x = parse(p), x.0 == PKind.day { out.append((x.1, p)) }
        }
        return TaskKit.stable(out) { (a: (String, String), b: (String, String)) -> Int in TaskKit.cmp(a.0, b.0) }
    }

    static func onThisDay(_ v: Vault, _ date: String) -> VReport {
        let md = TaskKit.sub(date, 5)
        let y = TaskKit.sub(date, 0, 4)
        var items: [RItem] = []
        for (d, p) in dailyNotes(v).reversed() {
            if TaskKit.eq(TaskKit.sub(d, 5), md) && !TaskKit.eq(TaskKit.sub(d, 0, 4), y) {
                let line = TaskKit.nl(Md.body(v.text(p) ?? "")).first(where: { !TaskKit.isBlank($0) && !TaskKit.starts($0, "#") })
                let first = line.map { TaskKit.trim($0) } ?? ""
                items.append(RItem(text: d, path: p, sub: TaskKit.take(first, 140)))
            }
        }
        for p in v.paths {
            if parse(p)?.0 == PKind.day { continue }
            guard let pv = v.info(p)?.props["created"] else { continue }
            let cr = TaskKit.kstr(pv)
            if TaskKit.len(cr) >= 10 && TaskKit.eq(TaskKit.sub(cr, 5, 10), md) && !TaskKit.eq(TaskKit.sub(cr, 0, 4), y) {
                items.append(RItem(text: Md.baseName(p), path: p, sub: TaskKit.take(cr, 10)))
            }
        }
        var blocks: [RB] = []
        blocks.append(.h(TaskKit.sub(date, 5)))
        if items.isEmpty { blocks.append(.h("@t_nothing_here")) } else { blocks.append(.l(items)) }
        return VReport(title: "@c_on_this_day", blocks: blocks)
    }

    private static let wsRe = TaskKit.Rx(#"\#(TaskKit.S)+"#)

    /// `Vault.words` din Kotlin: corpul notei împărțit la `\s+` (ASCII), fără șirurile goale sau doar din spații Unicode.
    /// (`Vault.words` din Swift desparte și la NBSP, U+2003, U+0085 etc., deci numără altfel.)
    private static func words(_ v: Vault, _ path: String) -> Int {
        wsRe.split(Md.body(v.text(path) ?? "")).filter { !TaskKit.isBlank($0) }.count
    }

    private static func shade(_ words: Int) -> Character {
        if words <= 0 { return "·" }
        if words <= 50 { return "░" }
        if words <= 150 { return "▒" }
        if words <= 300 { return "▓" }
        return "█"
    }

    /// (serie curentă, cea mai lungă serie) de zile consecutive cu notă zilnică nevidă, până la `today`.
    static func streaks(_ v: Vault, _ today: String) -> (Int, Int) {
        var set = Set<Int>()
        for (d, p) in dailyNotes(v) {
            if !p.isEmpty && !TaskKit.isBlank(Md.body(v.text(p) ?? "")), let e = DateX.ed(d) { set.insert(e) }
        }
        var best = 0
        var run = 0
        var prev = Int.min
        for d in set.sorted() {
            run = d == prev + 1 ? run + 1 : 1
            if run > best { best = run }
            prev = d
        }
        guard let t = DateX.ed(today) else { return (0, best) }
        var cur = 0
        var d = set.contains(t) ? t : t - 1
        while set.contains(d) { cur += 1; d -= 1 }
        return (cur, best)
    }

    /// 26 de săptămâni (coloane) × 7 zile (rânduri); culoarea după numărul de cuvinte din nota zilnică.
    static func heatmap(_ v: Vault, _ today: String) -> VReport {
        let weeks = 26
        let first = DateX.addDays(DateX.startOfWeek(today), -7 * (weeks - 1))
        var rows: [String] = []
        for wd in 0...6 {
            var sb = ""
            for w in 0..<weeks {
                let d = DateX.addDays(first, 7 * w + wd)
                if TaskKit.cmp(d, today) > 0 { sb.append(" ") }
                else { sb.append(shade(v.text(v.dailyPath(d)) != nil ? words(v, v.dailyPath(d)) : 0)) }
            }
            rows.append(sb)
        }
        let (cur, best) = streaks(v, today)
        return VReport(title: "@c_heatmap", blocks: [.mono(rows.joined(separator: "\n")), .h("@t_streak|" + String(cur) + "|" + String(best))])
    }

    static func feed(_ v: Vault, _ days: Int) -> VReport {
        let n = min(max(days, 1), 60)
        var items: [RItem] = []
        for (d, p) in dailyNotes(v).reversed().prefix(n) {
            let kept = TaskKit.kLines(Md.body(v.text(p) ?? "")).filter { !TaskKit.isBlank($0) && !TaskKit.starts($0, "# ") }
            let body = TaskKit.trim(kept.joined(separator: "\n"))
            items.append(RItem(text: d, path: p, sub: TaskKit.take(body, 400)))
        }
        return VReport(title: "@c_journal_feed", blocks: [items.isEmpty ? RB.h("@t_nothing_here") : RB.l(items)])
    }
}
