import XCTest
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
@testable import MindStorm

/// Ajutoare pentru testele de randare/export: citirea unei arhive ZIP „stored” și verificarea că un XML e bine format.
enum RT {
    private final class Chk: NSObject, XMLParserDelegate {
        var err: String?
        func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) { err = "\(parseError)" }
    }

    /// `nil` dacă XML-ul e bine format, altfel descrierea erorii.
    static func xmlError(_ d: Data) -> String? {
        let p = XMLParser(data: d)
        let c = Chk()
        p.delegate = c
        return p.parse() ? nil : (c.err ?? "xml")
    }

    static func xml(_ d: Data, _ what: String = "", file: StaticString = #filePath, line: UInt = #line) {
        if let e = xmlError(d) { XCTFail("XML invalid \(what): \(e)\n\(String(decoding: d.prefix(600), as: UTF8.self))", file: file, line: line) }
    }

    static func xml(_ s: String, file: StaticString = #filePath, line: UInt = #line) { xml(Data(s.utf8), "", file: file, line: line) }

    /// Intrările, în ordine, citite din directorul central (verifică semnăturile, metoda 0 și CRC-ul).
    static func unzip(_ d: Data, file: StaticString = #filePath, line: UInt = #line) -> [(String, Data)] {
        let b = [UInt8](d)
        func u16(_ o: Int) -> Int { Int(b[o]) | (Int(b[o + 1]) << 8) }
        func u32(_ o: Int) -> Int { u16(o) | (u16(o + 2) << 16) }
        let e = b.count - 22
        guard e >= 0, u32(e) == 0x06054b50 else { XCTFail("fără sfârșit de arhivă", file: file, line: line); return [] }
        let n = u16(e + 10)
        var o = u32(e + 16)
        var out: [(String, Data)] = []
        for _ in 0..<n {
            guard u32(o) == 0x02014b50 else { XCTFail("director central stricat", file: file, line: line); return out }
            let method = u16(o + 10), crc = u32(o + 16), size = u32(o + 24), usize = u32(o + 20)
            let nl = u16(o + 28), el = u16(o + 30), cl = u16(o + 32), lh = u32(o + 42)
            let name = String(decoding: b[(o + 46)..<(o + 46 + nl)], as: UTF8.self)
            guard u32(lh) == 0x04034b50 else { XCTFail("antet local stricat", file: file, line: line); return out }
            let ds = lh + 30 + u16(lh + 26) + u16(lh + 28)
            let data = Data(b[ds..<(ds + size)])
            XCTAssertEqual(method, 0, name, file: file, line: line)
            XCTAssertEqual(size, usize, name, file: file, line: line)
            XCTAssertEqual(UInt32(crc), Zip.crc32(data), name, file: file, line: line)
            out.append((name, data))
            o += 46 + nl + el + cl
        }
        return out
    }

    static func entry(_ z: [(String, Data)], _ name: String) -> String? {
        z.first(where: { $0.0 == name }).map { String(decoding: $0.1, as: UTF8.self) }
    }

    /// Numele tipului unui bloc/element în linie, ca `it::class.java.simpleName` din Kotlin.
    static func kind(_ x: MB) -> String {
        switch x {
        case .h: return "H"
        case .p: return "P"
        case .li: return "Li"
        case .q: return "Q"
        case .code: return "Code"
        case .tbl: return "Tbl"
        case .math: return "Math"
        case .fn: return "Fn"
        case .hr: return "Hr"
        }
    }
}

/// Acces la conținutul blocurilor (în Kotlin: `b[1] as MB.P`, `filterIsInstance<MI.Wiki>()` …).
extension MB {
    var asP: [MI]? { if case .p(let k) = self { return k }; return nil }
    var asH: (level: Int, inl: [MI])? { if case .h(let l, let k) = self { return (l, k) }; return nil }
    var asLi: (items: [LItem], ordered: Bool, start: Int)? { if case .li(let i, let o, let s) = self { return (i, o, s) }; return nil }
    var asQ: (blocks: [MB], callout: String?, title: [MI], fold: String)? { if case .q(let b, let c, let t, let f) = self { return (b, c, t, f) }; return nil }
    var asTbl: (head: [[MI]], rows: [[[MI]]], align: [Character])? { if case .tbl(let h, let r, let a) = self { return (h, r, a) }; return nil }
    var asCode: (lang: String, text: String)? { if case .code(let l, let t) = self { return (l, t) }; return nil }
    var asMath: String? { if case .math(let t) = self { return t }; return nil }
    var asFn: (id: String, inl: [MI])? { if case .fn(let i, let k) = self { return (i, k) }; return nil }
}

extension MI {
    var isStrong: Bool { if case .strong = self { return true }; return false }
    var isEm: Bool { if case .em = self { return true }; return false }
    var isDel: Bool { if case .del = self { return true }; return false }
    var isMark: Bool { if case .mark = self { return true }; return false }
    var isCode: Bool { if case .code = self { return true }; return false }
    var isFnRef: Bool { if case .fnRef = self { return true }; return false }
    var isBr: Bool { if case .br = self { return true }; return false }
    var asWiki: (target: String, label: String, embed: Bool, anchor: String)? { if case .wiki(let t, let l, let e, let a) = self { return (t, l, e, a) }; return nil }
    var asTag: String? { if case .tag(let s) = self { return s }; return nil }
}
