import XCTest
@testable import MindStorm

// Nuanțele portului Swift, cu valori luate dintr-o rulare Kotlin/Java (JDK 21) pe aceleași intrări: șabloane de înlocuire, tipare scrise de utilizator,
// adrese web, rotunjirea progresului, numerele din rândul de totaluri, celulele Anki, emoji.
// Singurele diferențe cunoscute față de Java: la „case=no” ICU pliază literele mai larg („ß” ~ „ss”, „İ” ~ „i”).

extension ExtraTests {
    private typealias RC = (String, Bool, Bool, String, String, String?, Int)

    /// (tipar, regex?, case?, text, înlocuire, rezultat sau nil = Bad, număr de înlocuiri)
    private static let replaceCases: [RC] = [
        ("a.b", false, false, "a.b axb A.B", "X", "X axb X", 2), ("a.b", false, true, "a.b axb A.B", "X", "X axb A.B", 1),
        ("price", false, true, "price price", "\\", "\\ \\", 2), ("(", false, true, "f(x) (y)", "[", "f[x) [y)", 2),
        ("[x]", false, true, "a[x]b[X]", "$1\\n", "a$1\\nb[X]", 1), ("a|b", false, false, "a|b A|B a b", "<$0>", "<$0> <$0> a b", 2),
        (#"\d"#, false, true, #"\d 5 \d"#, "#", "# 5 #", 2), ("$1", false, true, "cost $1 and $12", "$$", "cost $$ and $$2", 2),
        ("é", false, false, "Éé e\u{301}", "E", "EE e\u{301}", 2), ("😀", false, true, "x😀y😀", "<>", "x<>y<>", 2),
        ("a\nb", false, true, "a\nb a\r\nb", "-", "- a\r\nb", 1), (" ", false, true, "a b  c", "_", "a_b__c", 3),
        (#"(\d+)-(\d+)"#, true, true, "10-20 and 3-4", "$0|$1|$2", "10-20|10|20 and 3-4|3|4", 2),
        (#"(\d+)-(\d+)"#, true, true, "10-20 and 3-4", "$3", nil, 0), ("a", true, true, "abc", "$9", nil, 0), ("a", true, true, "xyz", "$9", "xyz", 0),
        ("(a)(b)?", true, true, "ab a", "[$1|$2]", "[a|b] [a|]", 2), ("(a)(b)?", true, true, "ab a", "$10", "a0 a0", 2),
        ("(a)(b)?", true, true, "ab a", "$1$2$20", "abb0 a0", 2),
        ("(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)", true, true, "abcdefghij", "$10|$11|$1", "j|a1|a", 1),
        ("(a)", true, true, "a", "$", nil, 0), ("(a)", true, true, "a", "x$", nil, 0), ("(a)", true, true, "a", "\\", nil, 0), ("(a)", true, true, "a", "x\\", nil, 0),
        ("(a)", true, true, "a", "\\$1", "$1", 1), ("(a)", true, true, "a", "\\\\$1", "\\a", 1), ("(a)", true, true, "a", "\\n\\t", "nt", 1),
        ("(a)", true, true, "a", "$a", nil, 0), ("(a)", true, true, "a", "$-", nil, 0), ("(a)", true, true, "a", "${1}", nil, 0), ("(a)", true, true, "a", "$ 1", nil, 0),
        (#"(?<first>\d+)-(?<second>\d+)"#, true, true, "10-20 and 3-4", "${second}-${first}", "20-10 and 4-3", 2),
        (#"(?<first>\d+)-(?<second>\d+)"#, true, true, "10-20", "${nope}", nil, 0), (#"(?<first>\d+)-(?<second>\d+)"#, true, true, "10-20", "${first", nil, 0),
        (#"(?<first>\d+)-(?<second>\d+)"#, true, true, "10-20", "${}", nil, 0), (#"(?<first>\d+)-(?<second>\d+)"#, true, true, "10-20", "${1a}", nil, 0),
        (#"(?<first>\d+)-(?<second>\d+)"#, true, true, "10-20", "${first}$2", "1020", 1),
        (#"(?<first>\d+)-(?<second>\d+)?"#, true, true, "10-", "[${second}]", "[]", 1),
        (#"(?<y>\d{4})-(?<m>\d{2})"#, true, true, "2026-12 2025-01", "${m}/${y}", "12/2026 01/2025", 2),
        ("a*", true, true, "baac", "X", "XbXXcX", 4), ("x*", true, true, "", "X", "X", 1), ("^", true, true, "a\nb", "> ", "> a\nb", 1),
        ("(?m)^", true, true, "a\nb", "> ", "> a\n> b", 2), ("$", true, true, "a\nb\n", "!", "a\nb!\n!", 2), ("(?m)$", true, true, "a\nb\n", "!", "a!\nb!\n!", 3),
        (#"\b"#, true, true, "ab cd", "|", "|ab| |cd|", 4), (#"\b"#, true, true, "é ab", "|", "é |ab|", 2), (#"\w+"#, true, true, "über ab_1 ñ", "<$0>", "ü<ber> <ab_1> ñ", 2),
        (#"\s+"#, true, true, "a\u{A0}b c\u{2003}d\te", "_", "a\u{A0}b_c\u{2003}d_e", 2), (#"\s"#, true, true, "a\u{85}b\u{2028}c", "_", "a\u{85}b\u{2028}c", 0),
        (#"\d+"#, true, true, "12 \u{661}\u{662} 7", "N", "N \u{661}\u{662} N", 2), (#"[^\s]+"#, true, true, "ab \u{A0}cd", "w", "w w", 2),
        (#"\p{L}+"#, true, true, "abc é def 12", "L", "L L L 12", 3), (#"\p{Upper}"#, true, true, "aBcÉ", "U", "aUcÉ", 1),
        (".", true, true, "a\nb\rc\u{85}d\u{2028}e", "x", "x\nx\rx\u{85}x\u{2028}x", 5), ("(?s).", true, true, "a\nb", "x", "xxx", 3),
        ("a.b", true, true, "a\u{B}b a\u{C}b", "x", "x x", 2), ("a{2,3}", true, true, "a aa aaa aaaa", "X", "a X X Xa", 3),
        ("a{", true, true, "a{", "X", nil, 0), ("a}", true, true, "a}", "X", "X", 1), ("[", true, true, "[", "X", nil, 0), ("(", true, true, "(", "X", nil, 0),
        ("*a", true, true, "a", "X", nil, 0), ("(?<n>a)(?<n>b)", true, true, "ab", "X", nil, 0), ("\\", true, true, "a", "X", nil, 0),
        ("(?<=a)b", true, true, "ab cb", "X", "aX cb", 1), ("a++", true, true, "aaa", "X", "X", 1), (#"(a)\1"#, true, true, "aa a", "X", "X a", 1),
        (#"\Qa.b\E+"#, true, true, "a.bbb axb", "X", "X axb", 1), ("[a-z]+", true, false, "abc ABC Éa", "w", "w w Éw", 3), ("é+", true, false, "ÉéÉ", "w", "w", 1),
        ("(?i)abc", true, true, "ABC abc", "x", "x x", 2), ("a.c", true, false, "A\nC ABC", "x", "A\nC x", 1), (#"\R"#, true, true, "a\r\nb\nc", "-", "a-b-c", 2),
        ("(a|b)+", true, true, "abab c", "<$1>", "<b> c", 1), ("(a)|(b)", true, true, "ab", "[$1$2]", "[a][b]", 2),
        (#"(\w+)@(\w+)\.com"#, true, true, "joe@site.com, ann@org.com", "$2:$1", "site:joe, org:ann", 2), ("^#{1,6}\\s", true, true, "## Title", "", "Title", 1),
        (#"(\*\*)(.+?)\1"#, true, true, "**a** and **b c**", "<b>$2</b>", "<b>a</b> and <b>b c</b>", 2), ("😀+", true, true, "😀😀 😀", "x", "x x", 2),
        (".", true, true, "😀a", "x", "xx", 2), (#"a\z"#, true, true, "a\n", "x", "a\n", 0), (#"a\Z"#, true, true, "a\n", "x", "x\n", 1),
    ]

    func testJavaReplaceParity() {
        var bad: [String] = []
        for c in ExtraTests.replaceCases {
            var got: String? = nil
            var n = 0
            if let rx = try? FindReplace.regex(c.0, c.1, c.2), let r = try? FindReplace.apply(c.3, rx, c.4, !c.1) { got = r.0; n = r.1 }
            if got != c.5 || (c.5 != nil && n != c.6) { bad.append("\(c.0.debugDescription) → \(c.4.debugDescription) on \(c.3.debugDescription): got \(String(describing: got)) x\(n), want \(String(describing: c.5)) x\(c.6)") }
        }
        XCTAssertTrue(bad.isEmpty, "\n" + bad.joined(separator: "\n"))
    }

    func testJavaUrlsParity() {
        let cases: [(String, [(String, String)])] = [
            ("visit https://example.com.", [("https://example.com", "example.com")]), ("(https://a.org/x_(y))", [("https://a.org/x", "a.org")]),
            ("http://a.b/c?d=1&e=2#f,", [("http://a.b/c?d=1&e=2#f", "a.b")]), ("<https://foo.bar/baz>", [("https://foo.bar/baz", "foo.bar")]),
            ("\"https://a.io\" and 'https://b.io'", [("https://a.io", "a.io"), ("https://b.io", "b.io")]),
            ("http://www.WWW.example.com/x", [("http://www.WWW.example.com/x", "www.example.com")]), ("ftp://x.y/z", []),
            ("https://x and http://localhost:8080/a.b", []), ("https://user@example.com/a", [("https://user@example.com/a", "user@example.com")]),
            ("https://example.com:8080/a", [("https://example.com:8080/a", "example.com")]), ("https://a.com/b**bold**", [("https://a.com/b**bold", "a.com")]),
            ("https://a.com/é»”", [("https://a.com/é", "a.com")]), ("https://a.com/x\u{A0}y", [("https://a.com/x\u{A0}y", "a.com")]),
            ("https://a.com/x\u{2028}y https://b.com", [("https://a.com/x\u{2028}y", "a.com"), ("https://b.com", "b.com")]),
            ("```\nhttps://a.com\n```\nhttps://b.com", [("https://b.com", "b.com")]), ("```\nhttps://unterminated.com\nhttps://also.com", []),
            ("[a](https://a.com/b) [c](https://d.com/e(f))", [("https://a.com/b", "a.com"), ("https://d.com/e", "d.com")]),
            ("https://a.com/a^b https://c.com/d\\e", [("https://a.com/a", "a.com"), ("https://c.com/d", "c.com")]),
            ("https://.com https://a. https://a.b", [("https://.com", ".com"), ("https://a.b", "a.b")]),
            ("see https://a.com/x!?. and https://b.com/y;:", [("https://a.com/x", "a.com"), ("https://b.com/y", "b.com")]),
            ("https://a.com\u{85}https://b.com", [("https://a.com\u{85}https://b.com", "a.com\u{85}https")]),
            ("https://a.com/x\u{B}https://b.com/y", [("https://a.com/x", "a.com"), ("https://b.com/y", "b.com")]),
            ("https://a.com/1,2,3, https://b.com/4;5;", [("https://a.com/1,2,3", "a.com"), ("https://b.com/4;5", "b.com")]),
        ]
        for c in cases {
            let got = Urls.inText(c.0).map { $0 + " @ " + Urls.host($0) }
            XCTAssertEqual(got, c.1.map { $0.0 + " @ " + $0.1 }, c.0.debugDescription)
        }
    }

    func testJavaNumbersParity() {
        // (celulele unei coloane, rezultatul fiecărei operații); „” = coloană fără numere
        let cases: [([String], [String: String])] = [
            (["0.1", "0.2"], ["sum": "0.3", "avg": "0.15"]), (["1", "2", "2"], ["sum": "5", "avg": "1.666667"]),
            (["-1", "+2", "-0"], ["sum": "1", "avg": "0.333333", "min": "-1", "max": "2"]), (["1 250,5", "3"], ["sum": "1253.5", "avg": "626.75"]),
            (["1\u{A0}250", "5 %"], ["sum": "1255"]), (["99999999999999999999", "1"], ["sum": "9.223372036854775E12", "min": "1"]),
            (["0.0000004", "0.0000004"], ["sum": "1.0E-6", "avg": "0"]), (["12345678.123456789"], ["sum": "1.2345678123457E7"]),
            (["x", "y"], ["sum": "", "count": "2"]), (["1.5%", "2,5 %"], ["sum": "4", "avg": "2"]), (["\u{661}\u{662}\u{663}"], ["sum": "", "count": "1"]),
            (["1.2.3", "--1", "1,", ".5", "5."], ["sum": "", "count": "5"]), (["9007199254740993"], ["sum": "9.223372036854775E12"]),
            (["33.3333333", "33.3333333", "33.3333333"], ["sum": "100", "avg": "33.333333"]), (["1.0000005", "2.0000005"], ["sum": "3.000001", "avg": "1.500001"]),
            (["  4  ", "\t5\t"], ["sum": "9"]), (["0.0000015"], ["sum": "2.0E-6"]), (["+7,25", "-3,125"], ["sum": "4.125", "avg": "2.0625", "min": "-3.125", "max": "7.25"]),
        ]
        for c in cases {
            let text = "| Item | Val |\n|---|---|\n" + c.0.map { "| r | " + $0 + " |\n" }.joined()
            for (op, want) in c.1 {
                let rows = Tables.total(text, 0, op).flatMap { Tables.at($0.text, 0) }?.rows
                XCTAssertEqual(rows?.last?[1], want, "\(c.0.debugDescription) \(op)")
            }
        }
        // Math.round (jumătățile în sus) la procente și bară
        let prg: [(Int, Int, String)] = [(1, 3, "▰▰▰▱▱▱▱▱▱▱ 1/3 (33%)"), (2, 3, "▰▰▰▰▰▰▰▱▱▱ 2/3 (67%)"), (1, 8, "▰▱▱▱▱▱▱▱▱▱ 1/8 (13%)"), (3, 8, "▰▰▰▰▱▱▱▱▱▱ 3/8 (38%)"),
                                         (5, 8, "▰▰▰▰▰▰▱▱▱▱ 5/8 (63%)"), (1, 16, "▰▱▱▱▱▱▱▱▱▱ 1/16 (6%)"), (1, 20, "▰▱▱▱▱▱▱▱▱▱ 1/20 (5%)"),
                                         (3, 20, "▰▰▱▱▱▱▱▱▱▱ 3/20 (15%)"), (1, 25, "▱▱▱▱▱▱▱▱▱▱ 1/25 (4%)"), (24, 25, "▰▰▰▰▰▰▰▰▰▰ 24/25 (96%)")]
        for p in prg { XCTAssertEqual(Progress.line(Progress.P(p.0, p.1)), p.2, "\(p.0)/\(p.1)") }
    }

    func testJavaTextParity() throws {
        let anki: [(String, String)] = [("**bold**", "<b>bold</b>"), ("a **b** c **d**", "a <b>b</b> c <b>d</b>"), ("**a\nb**", "**a<br>b**"),
                                        ("**a\u{2028}b**", "**a\u{2028}b**"), ("**a\u{B}b**", "<b>a\u{B}b</b>"), ("****", "****"), ("***a***", "<b>*a</b>*"),
                                        ("$1 cost **$2**", "$1 cost <b>$2</b>"), ("R&D <b>x</b> **y**", "R&amp;D &lt;b&gt;x&lt;/b&gt; <b>y</b>"),
                                        ("tab\there **t\tu**", "tab here <b>t u</b>"), ("**a\rb**", "**a\rb**"), ("**a**b**", "<b>a</b>b**")]
        for a in anki {
            let t = AnkiExport.tsv([Flash(path: "N.md", line: 0, last: 0, idx: 0, kind: "single", front: a.0, back: "", sched: nil, deck: "d")])
            XCTAssertEqual(String(t.dropFirst("#separator:tab\n#html:true\n#tags column:3\n".count).dropLast(4)), a.1, a.0.debugDescription)
        }
        XCTAssertEqual(Emoji.find("up").joined(separator: ","), "upside_down_face,arrow_up,chart_with_upwards_trend,page_facing_up,point_up,thumbsup")
        XCTAssertEqual(Emoji.find("point").joined(separator: ","), "point_down,point_left,point_right,point_up,disappointed")
        XCTAssertEqual(Emoji.find("z").joined(separator: ","), "zany_face,zap,pizza")
        XCTAssertEqual(Emoji.find(":smile:").joined(separator: ","), "smile,smiley,sweat_smile")
        XCTAssertEqual(Emoji.find("x").joined(separator: ","), "x,exclamation,exploding_head,expressionless")
        XCTAssertEqual(Emoji.find("TADA"), ["tada"])
        XCTAssertTrue(Emoji.find("up_").isEmpty)
        let rep: [(String, String)] = [("``:smile:`` :fire:", "``😄`` 🔥"), ("`a` :fire: `b` :zap: `c`", "`a` 🔥 `b` ⚡ `c`"), ("x :smile::tada: y", "x 😄🎉 y"),
                                       (":smile:smile:", "😄smile:"), ("  ```\n:fire:\n  ```\n:fire:", "  ```\n:fire:\n  ```\n🔥"), ("```\n:fire:\n~~~\n:fire:", "```\n:fire:\n~~~\n🔥"),
                                       (":+1::-1:", "👍👎"), (":UPPER: :Smile:", ":UPPER: :Smile:"), ("a:b:c:smile:", "a:b:c😄"), ("é:smile:é", "é😄é"),
                                       (":heart: :warning: :v:", "❤\u{FE0F} ⚠\u{FE0F} ✌\u{FE0F}"), ("line1 :fire:\r\nline2 :zap:\r\n", "line1 🔥\r\nline2 ⚡\r\n"),
                                       ("`:fire:", "`🔥"), (":fire:`", "🔥`"), ("a`b`c`d :fire:`e`f", "a`b`c`d :fire:`e`f"), (":::", ":::")]
        for r in rep { XCTAssertEqual(Emoji.replace(r.0).0, r.1, r.0.debugDescription) }
        let ex: [(String, String, String)] = [("a\r\nbb\r\nccc", "bb", "bb"), ("\n\n  hit  \n", "hit", "hit"), ("abc\ndef", "$", "def"), ("line one\nline two", "two$", "line two")]
        for e in ex { XCTAssertEqual(FindReplace.excerpt(e.0, try FindReplace.regex(e.1, e.1 == "$" || e.1 == "two$", true)), e.2, e.0.debugDescription) }
    }
}
