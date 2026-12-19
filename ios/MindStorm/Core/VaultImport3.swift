import Foundation

// Portul Swift al Import.kt (3/4): Keep, DayOne. JSON-ul se citește cu JSONSerialization, cu semantica `opt*` din org.json
// (testele Kotlin rulează pe org.json 20240303): lipsă / null → valoarea implicită; un element de alt tip decât cel cerut = JSONException.

private enum JX {
    struct Err: Error {}
    typealias Obj = [String: Any]

    static func parse(_ t: String) -> Any? {
        guard let d = t.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: d, options: [])
    }

    private static func isBool(_ n: NSNumber) -> Bool { String(cString: n.objCType) == "c" }

    /// `JSONObject.optString`: numerele și booleenii devin text, null/lipsă → "".
    static func text(_ v: Any) -> String {
        if v is NSNull { return "" }
        if let s = v as? String { return s }
        if let n = v as? NSNumber {
            let t = String(cString: n.objCType)
            if isBool(n) { return n.boolValue ? "true" : "false" }
            if t == "d" || t == "f" { return KA.dstr(n.doubleValue) }
            if t == "Q" { return String(n.uint64Value) }
            return String(n.int64Value)
        }
        if let d = try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed]), let s = String(data: d, encoding: .utf8) { return s }
        return ""
    }

    static func str(_ o: Obj, _ k: String) -> String { o[k].map { text($0) } ?? "" }

    /// `optBoolean`: booleeni sau șirurile "true"/"false"; orice altceva → false.
    static func bool(_ o: Obj, _ k: String) -> Bool {
        guard let v = o[k] else { return false }
        if let n = v as? NSNumber { return isBool(n) ? n.boolValue : false }
        if let s = v as? String { return KU.lower(s) == "true" }
        return false
    }

    /// `optLong`: numere (zecimalele se trunchiază) sau șiruri numerice; altfel 0.
    static func long(_ o: Obj, _ k: String) -> Int64 {
        guard let v = o[k] else { return 0 }
        if let n = v as? NSNumber {
            if isBool(n) { return 0 }
            let t = String(cString: n.objCType)
            if t == "Q" { return Int64(bitPattern: n.uint64Value) }
            if t == "d" || t == "f" { return OT.toLong(n.doubleValue) }
            return n.int64Value
        }
        if let s = v as? String, let f = s.unicodeScalars.first, (f.value >= 48 && f.value <= 57) || f.value == 45 {
            if let i = Int64(s) { return i }
            if let d = Double(s), d.isFinite { return OT.toLong(d) }
        }
        return 0
    }

    static func arr(_ o: Obj, _ k: String) -> [Any]? { o[k] as? [Any] }
    static func obj(_ o: Obj, _ k: String) -> Obj? { o[k] as? Obj }

    /// `getJSONObject(i)`: altceva decât un obiect aruncă JSONException.
    static func el(_ v: Any) throws -> Obj {
        guard let o = v as? Obj else { throw Err() }
        return o
    }
}

enum Keep {
    private static let reWs = RX(KU.WS + "+")

    private static func one(_ o: [String: Any], _ withTrashed: Bool) throws -> INote? {
        if JX.bool(o, "isTrashed") && !withTrashed { return nil }
        var title = KA.trim(JX.str(o, "title"))
        var body = ""
        let text = JX.str(o, "textContent")
        if !KA.blank(text) { body += KA.trim(text) + "\n" }
        let list = JX.arr(o, "listContent")
        if let list = list {
            if !body.isEmpty { body += "\n" }
            for e in list {
                let x = try JX.el(e)
                body += (JX.bool(x, "isChecked") ? "- [x] " : "- [ ] ") + JX.str(x, "text") + "\n"
            }
        }
        if let ann = JX.arr(o, "annotations"), ann.count > 0 {
            body += "\n"
            for e in ann {
                let a = try JX.el(e)
                let u = JX.str(a, "url")
                if !u.isEmpty {
                    let t = JX.str(a, "title")
                    body += "- [" + (t.isEmpty ? u : t) + "](" + u + ")\n"
                }
            }
        }
        if title.isEmpty {
            let src = KA.blank(text) ? (list?.first.flatMap { $0 as? [String: Any] }.map { JX.str($0, "text") } ?? "") : text
            let t = KA.takeStr(KA.trim(IX.firstLine(src)), 60)
            title = t.isEmpty ? "Keep" : t
        }
        var props: [(String, String)] = []
        let c = JX.long(o, "createdTimestampUsec") / 1_000_000
        let u = JX.long(o, "userEditedTimestampUsec") / 1_000_000
        if c > 0 { props.append(("created", Iso.fromEpoch(c).0)) }
        if u > 0 { props.append(("updated", Iso.fromEpoch(u).0)) }
        if let labels = JX.arr(o, "labels"), labels.count > 0 {
            var names: [String] = []
            for e in labels { names.append(reWs.replace(KA.trim(JX.str(try JX.el(e), "name"))) { _ in "-" }) }
            props.append(("tags", Props.list(names.filter { !$0.isEmpty })))
        }
        if JX.bool(o, "isPinned") { props.append(("pinned", "true")) }
        if JX.bool(o, "isArchived") { props.append(("archived", "true")) }
        return INote(title, "# " + title + "\n\n" + KA.trim(body), props)
    }

    /// O notă (obiect) sau mai multe (listă); Google Takeout dă un fișier JSON pe notă.
    static func parse(_ json: String, _ withTrashed: Bool = false) -> [INote] {
        let t = KA.trim(json)
        guard let v = JX.parse(t) else { return [] }
        do {
            if IX.starts(t, "[") {
                guard let a = v as? [Any] else { return [] }
                var out: [INote] = []
                for e in a { if let n = try one(try JX.el(e), withTrashed) { out.append(n) } }
                return out
            }
            guard IX.starts(t, "{"), let o = v as? [String: Any] else { return [] }
            if let n = try one(o, withTrashed) { return [n] }
            return []
        } catch { return [] }
    }
}

enum DayOne {
    private static let reUnesc = RX(#"\\([.!()\-\[\]#*_>+`{}|~])"#)
    private static let reMoment = RX(#"!\[\]\(dayone-moment://[^)]*\)"#)
    private static let reWs = RX(KU.WS + "+")

    private static func unesc(_ s: String) -> String { reUnesc.replace(s) { $0[1] } }

    /// Intrări pe zile: (dată, text) — mai multe intrări în aceeași zi se unesc.
    /// Kotlin lasă JSONException să iasă când o intrare/etichetă are alt tip (comanda întoarce atunci Fail); aici rezultatul e lista goală.
    static func parse(_ json: String) -> [(String, String)] {
        let t = KA.trim(json)
        guard IX.starts(t, "{"), let o = JX.parse(t) as? [String: Any], let a = JX.arr(o, "entries") else { return [] }
        var byDay: [String: [String]] = [:]
        do {
            for el in a {
                let e = try JX.el(el)
                let (d, time) = Iso.parse(JX.str(e, "creationDate"))
                if d.isEmpty { continue }
                var b = ""
                if !time.isEmpty { b += "**" + time + "**  " }
                var loc = ""
                if let l = JX.obj(e, "location") { loc = [JX.str(l, "placeName"), JX.str(l, "localityName")].filter { !KA.blank($0) }.joined(separator: ", ") }
                if !loc.isEmpty { b += "📍 " + loc }
                b += "\n"
                b += KA.trim(reMoment.replace(unesc(JX.str(e, "text"))) { _ in "" })
                if let tags = JX.arr(e, "tags"), tags.count > 0 {
                    var names: [String] = []
                    for tg in tags {
                        guard let s = tg as? String else { throw JX.Err() }
                        names.append("#" + reWs.replace(s) { _ in "-" })
                    }
                    b += "\n\n" + names.joined(separator: " ")
                }
                byDay[d, default: []].append(KA.trim(b))
            }
        } catch { return [] }
        return byDay.keys.sorted { KA.cmp($0, $1) < 0 }.map { ($0, byDay[$0]!.joined(separator: "\n\n---\n\n")) }
    }
}
