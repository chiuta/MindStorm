import Foundation

// Portul Swift al MdDoc.kt (partea 2): descompunerea în blocuri. Expresiile regulate folosesc clasele `\s` ca în Java (KU.WS).

enum MdDoc {
    private static func rx(_ parts: String...) -> RX { RX(parts.joined()) }

    private static let reFence = rx("^(", KU.WS, "*)(```+|~~~+)", KU.WS, "*([^", KU.WSC, "`]*)", KU.WS, "*.*$")
    private static let reHead = rx("^", KU.WS, "{0,3}(#{1,6})", KU.WS, "+(.*?)(?:", KU.WS, "+#+)?", KU.WS, "*$")
    private static let reHr = rx("^", KU.WS, #"{0,3}([-*_])(?:"#, KU.WS, #"*\1){2,}"#, KU.WS, "*$")
    private static let reList = rx("^(", KU.WS, "*)([-*+]|[0-9]{1,9}[.)])", KU.WS, "+(.*)$")
    private static let reTask = rx(#"^\[(.)\]"#, KU.WS, "+(.*)$")
    private static let reDelim = rx("^", KU.WS, #"*\|?"#, KU.WS, "*:?-+:?", KU.WS, #"*(\|"#, KU.WS, "*:?-+:?", KU.WS, #"*)*\|?"#, KU.WS, "*$")
    private static let reCallout = rx(#"^\[!([A-Za-z0-9_-]+)\]([+-]?)"#, KU.WS, "*(.*)$")
    private static let reFnDef = rx(#"^\[\^([^\]"#, KU.WSC, #"]+)\]:"#, KU.WS, "*(.*)$")
    private static let reBlockId = rx(KU.WS, #"\^[A-Za-z0-9\-]+"#, KU.WS, "*$")

    private static func noId(_ s: String) -> String { reBlockId.replace(s) { _ in "" } }
    private static func rmPre(_ s: String, _ p: String) -> String { MDK.sw(s, p) ? MDK.str(MDK.u(s).dropFirst(p.utf16.count)) : s }
    private static func rmSuf(_ s: String, _ p: String) -> String { MDK.ew(s, p) ? MDK.str(MDK.u(s).dropLast(p.utf16.count)) : s }
    private static func isDigit(_ s: String) -> Bool { if let f = s.utf16.first { return f >= 48 && f <= 57 }; return false }

    static func parse(_ text: String) -> [MB] {
        blocks(stripComments(MDK.split(MDK.crlf(MDK.body(text)))))
    }

    /// `%%…%%` (și pe mai multe linii), în afara blocurilor de cod.
    static func stripComments(_ lines: [String]) -> [String] {
        var out: [String] = []
        var fence = false
        var open = false
        let pct: [UInt16] = [37, 37]
        for l in lines {
            if !open && reFence.full(l) != nil { fence.toggle(); out.append(l); continue }
            if fence { out.append(l); continue }
            var s = MDK.u(l)
            var b: [UInt16] = []
            while true {
                if open {
                    let e = MDK.indexOf(s, pct)
                    if e < 0 { s = []; break }
                    s = Array(s[(e + 2)...])
                    open = false
                }
                let st = MDK.indexOf(s, pct)
                if st < 0 { b.append(contentsOf: s); break }
                b.append(contentsOf: s[0..<st])
                s = Array(s[(st + 2)...])
                open = true
            }
            let r = MDK.str(b)
            if MDK.isBlank(r) && !MDK.isBlank(l) { continue }
            out.append(r)
        }
        return out
    }

    private static func blocks(_ lines: [String]) -> [MB] {
        var out: [MB] = []
        var i = 0
        while i < lines.count {
            let l = lines[i]
            if MDK.isBlank(l) { i += 1; continue }
            if let f = reFence.full(l) {
                let ind = f[1].utf16.count
                let m3 = String(f[2].prefix(3))
                let m0 = f[2].first!
                var body: [String] = []
                i += 1
                while i < lines.count && !(MDK.sw(MDK.trimStart(lines[i]), m3) && MDK.trim(lines[i]).allSatisfy { $0 == m0 }) {
                    let a = MDK.u(lines[i])
                    body.append(ind > 0 && a.count >= ind && MDK.isBlank(MDK.sub(a, 0, ind)) ? MDK.sub(a, ind, a.count) : lines[i])
                    i += 1
                }
                i += 1
                out.append(.code(lang: f[3], text: body.joined(separator: "\n")))
                continue
            }
            if MDK.sw(MDK.trim(l), "$$") {
                let t = MDK.trim(l)
                if t.utf16.count > 3 && MDK.ew(t, "$$") { out.append(.math(tex: MDK.trim(rmSuf(rmPre(t, "$$"), "$$")))); i += 1; continue }
                var body: [String] = []
                let first = rmPre(t, "$$")
                if !MDK.isBlank(first) { body.append(first) }
                i += 1
                while i < lines.count && !MDK.ew(MDK.trim(lines[i]), "$$") { body.append(lines[i]); i += 1 }
                if i < lines.count {
                    let last = rmSuf(MDK.trim(lines[i]), "$$")
                    if !MDK.isBlank(last) { body.append(last) }
                    i += 1
                }
                out.append(.math(tex: MDK.trim(body.joined(separator: "\n"))))
                continue
            }
            if let h = reHead.full(l) { out.append(.h(level: h[1].utf16.count, inl: inline(noId(h[2])))); i += 1; continue }
            if reHr.full(l) != nil { out.append(.hr); i += 1; continue }
            if MDK.sw(MDK.trimStart(l), ">") {
                var inner: [String] = []
                while i < lines.count && MDK.sw(MDK.trimStart(lines[i]), ">") { inner.append(rmPre(rmPre(MDK.trimStart(lines[i]), ">"), " ")); i += 1 }
                if let c = reCallout.full(MDK.trim(inner[0])) {
                    out.append(.q(blocks: blocks(Array(inner.dropFirst())), callout: c[1].lowercased(), title: MDK.isBlank(c[3]) ? [] : inline(c[3]), fold: c[2]))
                } else { out.append(.q(blocks: blocks(inner))) }
                continue
            }
            if let fd = reFnDef.full(MDK.trim(l)) { out.append(.fn(id: fd[1], inl: inline(fd[2]))); i += 1; continue }
            if l.utf16.contains(124) && i + 1 < lines.count && reDelim.full(lines[i + 1]) != nil && lines[i + 1].utf16.contains(45) {
                let head = cells(l)
                let al: [Character] = cells(lines[i + 1]).map { c in
                    let t = MDK.trim(c)
                    if MDK.sw(t, ":") && MDK.ew(t, ":") { return "c" }
                    if MDK.ew(t, ":") { return "r" }
                    if MDK.sw(t, ":") { return "l" }
                    return "n"
                }
                i += 2
                var rows: [[[MI]]] = []
                while i < lines.count && !MDK.isBlank(lines[i]) && lines[i].utf16.contains(124) { rows.append(cells(lines[i]).map { inline($0) }); i += 1 }
                out.append(.tbl(head: head.map { inline($0) }, rows: rows, align: al))
                continue
            }
            if reList.full(l) != nil { let (b, ni) = list(lines, i); out.append(b); i = ni; continue }
            var para: [String] = []
            while i < lines.count && !MDK.isBlank(lines[i]) && !(!para.isEmpty && startsBlock(lines, i)) { para.append(noId(MDK.trim(lines[i]))); i += 1 }
            out.append(.p(inl: inline(para.joined(separator: "\n"))))
        }
        return out
    }

    private static func startsBlock(_ lines: [String], _ i: Int) -> Bool {
        let l = lines[i]
        return reFence.full(l) != nil || reHead.full(l) != nil || reHr.full(l) != nil || MDK.sw(MDK.trimStart(l), ">") || reList.full(l) != nil || MDK.sw(MDK.trim(l), "$$")
    }

    private static func cells(_ line: String) -> [String] {
        var t = MDK.u(MDK.trim(line))
        if t.first == 124 { t.removeFirst() }
        if t.last == 124 && !(t.count >= 2 && t[t.count - 2] == 92) { t.removeLast() }
        var out: [String] = []
        var cur: [UInt16] = []
        var i = 0
        var code = false
        let rr: [UInt16] = [93, 93]
        let ll: [UInt16] = [91, 91]
        while i < t.count {
            let c = t[i]
            if c == 92 && i + 1 < t.count && t[i + 1] == 124 { cur.append(124); i += 2; continue }
            if c == 96 { code.toggle() }
            if c == 124 && !code && !(i > 0 && MDK.starts(t, rr, i - 2) && MDK.lastIndexOf(t, ll, i) > MDK.lastIndexOf(t, rr, i - 3)) {
                out.append(MDK.trim(MDK.str(cur)))
                cur.removeAll()
            } else { cur.append(c) }
            i += 1
        }
        out.append(MDK.trim(MDK.str(cur)))
        return out
    }

    private static func indentOf(_ s: String) -> Int {
        var n = 0
        for c in s.utf16 { if c == 32 { n += 1 } else if c == 9 { n += 4 } else { break } }
        return n
    }

    private static func list(_ lines: [String], _ from: Int) -> (MB, Int) {
        let first = reList.full(lines[from])!
        let base = indentOf(first[1])
        let ordered = isDigit(first[2])
        let start = ordered ? (Int(String(first[2].prefix(while: { $0.isASCII && $0.isNumber }))) ?? 1) : 1
        var items: [LItem] = []
        var i = from
        while i < lines.count {
            guard let m = reList.full(lines[i]) else { break }
            if indentOf(m[1]) != base || isDigit(m[2]) != ordered { break }
            let markerW = m[1].utf16.count + m[2].utf16.count + 1
            var body: [String] = [m[3]]
            i += 1
            while i < lines.count {
                let n = lines[i]
                if MDK.isBlank(n) {
                    var j = i
                    while j < lines.count && MDK.isBlank(lines[j]) { j += 1 }
                    if j < lines.count && indentOf(lines[j]) > base { for _ in i..<j { body.append("") }; i = j; continue }
                    break
                }
                if indentOf(n) > base {
                    let a = MDK.u(n)
                    body.append(a.count >= markerW && MDK.isBlank(MDK.sub(a, 0, markerW)) ? MDK.sub(a, markerW, a.count) : MDK.trimStart(n))
                    i += 1
                    continue
                }
                if reList.full(n) != nil || startsBlock(lines, i) { break }
                body.append(MDK.trim(n))
                i += 1
            }
            var task: Character? = nil
            var head = noId(body[0])
            if let t = reTask.full(head) { task = t[1].first; head = t[2] }
            body[0] = head
            items.append(LItem(task, blocks(body)))
        }
        return (.li(items: items, ordered: ordered, start: start), i)
    }
}
