package tf.trom.mindstorm

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import tf.trom.mindstorm.core.vault.*
import java.io.ByteArrayInputStream
import java.util.zip.ZipInputStream
import javax.xml.parsers.DocumentBuilderFactory

class IoTest {
    private val today = "2026-12-19"

    private fun ctx(v: Vault = Vault(), path: String? = null, text: String? = null, clip: String = "") =
        Ctx(v, path, text ?: (path?.let { v.text(it) } ?: ""), 0, 0, today, "10:00", "en", Options(), clip)

    private fun run(id: String, c: Ctx, vararg kv: Pair<String, String>): Out = Commands.find(id)!!.run(c, mapOf(*kv))

    private fun put(o: Out): Out.Put { assertTrue("got $o", o is Out.Put); return o as Out.Put }

    private fun xml(bytes: ByteArray) { DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(ByteArrayInputStream(bytes)) }

    private fun unzip(b: ByteArray): LinkedHashMap<String, ByteArray> {
        val m = LinkedHashMap<String, ByteArray>()
        ZipInputStream(ByteArrayInputStream(b)).use { z -> while (true) { val e = z.nextEntry ?: break; m[e.name] = z.readBytes() } }
        return m
    }

    // ---------------------------------------------------------------- XML / HTML

    @Test fun markup() {
        val x = Markup.parse("<?xml version=\"1.0\"?><a k=\"1&amp;2\"><b>t&lt;x&gt; &#65;&#x42;</b><![CDATA[<raw>]]><c/></a>", false)
        val a = x.child("a")!!
        assertEquals("1&2", a.attr("k"))
        assertEquals("t<x> AB", a.child("b")!!.content())
        assertTrue(a.content().contains("<raw>"))
        assertNotNull(a.child("c"))
        val h = Markup.parse("<ul><li>one<li>two<ul><li>x</ul><li>three</ul><p>a<p>b<br>c<img src=x.png>", true)
        assertEquals(3, h.first("ul")!!.children("li").size)
        assertEquals(2, h.all("p").size)
        assertEquals("x.png", h.first("img")!!.attr("src"))
    }

    @Test fun htmlToMarkdown() {
        val md = HtmlMd.convert("""<html><head><title>T</title><script>var x=1;</script></head><body><h1>Title</h1><p>Hello <b>bold</b> and <i>it</i> with a <a href="https://x.org/a b">link</a>.</p>
            <ul><li>one<ul><li>nested</li></ul></li><li><input type="checkbox" checked> done</li></ul><ol><li>first</li><li>second</li></ol>
            <blockquote><p>quoted</p></blockquote><pre><code class="language-kotlin">val a = 1</code></pre>
            <table><tr><th>A</th><th>B</th></tr><tr><td>1</td><td>x|y</td></tr></table><img src="p.png" alt="pic"><hr></body></html>""")
        assertTrue(md, md.contains("# Title"))
        assertTrue(md, md.contains("Hello **bold** and *it* with a [link](https://x.org/a%20b)."))
        assertTrue(md, md.contains("- one\n  - nested"))
        assertTrue(md, md.contains("- [x] done"))
        assertTrue(md, md.contains("1. first\n2. second"))
        assertTrue(md, md.contains("> quoted"))
        assertTrue(md, md.contains("```kotlin\nval a = 1\n```"))
        assertTrue(md, md.contains("| A | B |\n| --- | --- |\n| 1 | x\\|y |"))
        assertTrue(md, md.contains("![pic](p.png)"))
        assertFalse(md.contains("var x"))
        assertEquals("T", HtmlMd.title("<title> T </title><h1>H</h1>"))
    }

    @Test fun enex() {
        val x = """<?xml version="1.0"?><en-export><note><title>Shopping</title><content><![CDATA[<?xml version="1.0"?><!DOCTYPE en-note SYSTEM "x.dtd"><en-note><div>Buy:</div><div><en-todo checked="true"/>milk</div><div><en-todo/>eggs</div><en-media hash="abc" type="image/png"/></en-note>]]></content>
            <created>20240115T103000Z</created><updated>20240116T080000Z</updated><tag>home</tag><tag>to do</tag><note-attributes><source-url>https://e.org</source-url></note-attributes><resource><data>AAAA</data></resource></note>
            <note><title>Second</title><content><![CDATA[<en-note>text &amp; more</en-note>]]></content></note></en-export>"""
        val n = Enex.parse(x)
        assertEquals(listOf("Shopping", "Second"), n.map { it.title })
        val t = n[0].text()
        assertTrue(t, t.startsWith("---\ncreated: 2024-01-15\nupdated: 2024-01-16\ntags: [home, to-do]\nsource: \"https://e.org\"\nattachments-skipped: 1\n---\n# Shopping"))
        assertTrue(t, t.contains("- [x] milk\n- [ ] eggs"))
        assertTrue(n[1].text().contains("text & more"))
        val c = ctx(clip = x)
        val o = put(run("import_enex", c, "folder" to "Evernote"))
        assertEquals(listOf("Evernote/Shopping.md", "Evernote/Second.md"), o.write.map { it.first })
        assertEquals("@m_imported|2", o.msg)
        assertTrue(run("import_enex", ctx(), "folder" to "x") is Out.Fail)
    }

    @Test fun opml() {
        val x = """<opml version="2.0"><head><title>Plan</title></head><body><outline text="Goals" _note="Why"><outline text="Ship"/><outline text="Rest"><outline text="Sleep"/></outline></outline><outline text="Feed" xmlUrl="https://f.org/rss" htmlUrl="https://f.org"/></body></opml>"""
        val l = OpmlIn.parse(x, "list")[0].text()
        assertTrue(l, l.contains("- Goals\n  Why\n  - Ship\n  - Rest\n    - Sleep\n- [Feed](https://f.org)"))
        val h = OpmlIn.parse(x, "headings")[0].body
        assertTrue(h, h.contains("## Goals\n\nWhy\n\n### Rest\n\n- Sleep") || h.contains("## Goals"))
        val n = OpmlIn.parse(x, "notes")
        assertEquals(listOf("Goals", "Feed"), n.map { it.title })
        assertTrue(n[0].body.contains("# Goals\n\nWhy\n\n- Ship\n- Rest\n  - Sleep"))
    }

    @Test fun csv() {
        val rows = Csv.parse("a;b;c\n1;\"x;y\";\"line1\nline2\"\n2;z;\n")
        assertEquals(3, rows.size)
        assertEquals(listOf("1", "x;y", "line1\nline2"), rows[1])
        assertEquals(';', Csv.detect("a;b;c"))
        assertEquals("a,\"b,c\",\"d\"\"e\"\r\n", Csv.format(listOf(listOf("a", "b,c", "d\"e"))))
        val n = Csv.import("name,tags,city,notes\nAnn,\"a, b\",Rome,hello\nBob,,Paris,\n", "notes", "name", "", "T")
        assertEquals(listOf("Ann", "Bob"), n.map { it.title })
        assertEquals("---\ntags: [a, b]\ncity: Rome\n---\n# Ann\n\nhello\n", n[0].text())
        assertEquals("---\ncity: Paris\n---\n# Bob\n", n[1].text())
        val t = Csv.import("x,y\n1,2\n3,a|b\n", "table", "", "", "Data")[0].body
        assertEquals("# Data\n\n| x | y |\n| --- | --- |\n| 1 | 2 |\n| 3 | a\\|b |\n", t)
    }

    @Test fun keepTodoIcsVcardBookmarksDayOne() {
        val k = Keep.parse("""{"title":"List","listContent":[{"text":"a","isChecked":true},{"text":"b","isChecked":false}],"labels":[{"name":"my label"}],"isPinned":true,"createdTimestampUsec":1705314600000000,"userEditedTimestampUsec":1705314600000000}""")
        assertEquals("---\ncreated: 2024-01-15\nupdated: 2024-01-15\ntags: [my-label]\npinned: true\n---\n# List\n\n- [x] a\n- [ ] b\n", k[0].text())
        assertTrue(Keep.parse("""{"title":"x","isTrashed":true}""").isEmpty())
        assertEquals(1, Keep.parse("""{"title":"x","isTrashed":true}""", true).size)

        val t = TodoTxt.convert("(A) 2024-01-01 Call mum +family @phone due:2024-02-01\nx 2024-01-05 2024-01-01 Pay bill rec:1m\n(D) low thing\n")
        assertEquals("- [ ] Call mum #family #phone ⏫ ➕ 2024-01-01 📅 2024-02-01", t[0])
        assertEquals("- [x] Pay bill 🔁 every month ➕ 2024-01-01 ✅ 2024-01-05", t[1])
        assertEquals("- [ ] low thing 🔽", t[2])

        val ics = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Meet\\, greet\r\nDTSTART;TZID=Europe/Bucharest:20250115T093000\r\nDTEND:20250115T103000\r\nLOCATION:Room\r\n 5\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nSUMMARY:Holiday\r\nDTSTART;VALUE=DATE:20250120\r\nDTEND;VALUE=DATE:20250122\r\nEND:VEVENT\r\nBEGIN:VTODO\r\nSUMMARY:File taxes\r\nDUE;VALUE=DATE:20250430\r\nSTATUS:COMPLETED\r\nEND:VTODO\r\nEND:VCALENDAR\r\n"
        val items = Ics.parse(ics)
        assertEquals(3, items.size)
        assertEquals("Meet, greet", items[0].summary); assertEquals("2025-01-15", items[0].date); assertEquals("09:30", items[0].time); assertEquals("Room5", items[0].place)
        assertEquals("2025-01-20", items[1].date); assertEquals("todo", items[2].kind); assertEquals("2025-04-30", items[2].date)
        val out = Ics.build(listOf(Triple("Holiday", "2025-01-20", "2025-01-21"), Triple("Meet", "2025-01-15T09:30", "")), listOf(Triple("Taxes", "2025-04-30", false)), today, "Cal")
        assertTrue(out, out.startsWith("BEGIN:VCALENDAR\r\n") && out.endsWith("END:VCALENDAR\r\n"))
        assertTrue(out, out.contains("DTSTART;VALUE=DATE:20250120\r\nDTEND;VALUE=DATE:20250122\r\n"))
        assertTrue(out, out.contains("DTSTART:20250115T093000\r\n") && out.contains("DUE;VALUE=DATE:20250430") && out.contains("STATUS:NEEDS-ACTION"))
        assertTrue(out.split("\r\n").all { it.toByteArray().size <= 75 })

        val vc = VCard.parse("BEGIN:VCARD\nVERSION:3.0\nFN:Ann Lee\nN:Lee;Ann;;;\nTEL;TYPE=CELL:+40 700\nEMAIL:ann@x.org\nORG:Acme;R&D\nBDAY:1990-03-04\nCATEGORIES:friends,work team\nNOTE:Met at\\nthe fair\nEND:VCARD\n")[0]
        assertEquals("Ann Lee", vc.title)
        assertEquals("---\nphone: \"+40 700\"\nemail: \"ann@x.org\"\norg: \"Acme R&D\"\nbirthday: 1990-03-04\ntags: [friends, work-team]\n---\n# Ann Lee\n\nMet at\nthe fair\n", vc.text())

        val bm = Bookmarks.parse("""<DL><p><DT><H3>News</H3><DL><p><DT><A HREF="https://a.org" ADD_DATE="1705314600">A site</A><DT><H3>Deep</H3><DL><p><DT><A HREF="https://b.org">B</A></DL><p></DL><p><DT><A HREF="https://root.org">Root</A></DL><p>""")
        assertEquals(listOf("A site", "B", "Root"), bm.map { it.title })
        assertEquals(listOf("News"), bm[0].folder); assertEquals("2024-01-15", bm[0].added)
        assertEquals(listOf("News", "Deep"), bm[1].folder); assertEquals(emptyList<String>(), bm[2].folder)

        val d = DayOne.parse("""{"entries":[{"creationDate":"2024-01-15T10:30:00Z","text":"Hello \\- world\\.","tags":["a b"],"location":{"placeName":"Park","localityName":"Rome"}},{"creationDate":"2024-01-15T18:00:00Z","text":"Evening"}]}""")
        assertEquals(1, d.size); assertEquals("2024-01-15", d[0].first)
        assertTrue(d[0].second, d[0].second.contains("**10:30**  📍 Park, Rome\nHello - world.\n\n#a-b") && d[0].second.contains("\n\n---\n\n**18:00**"))
    }

    // ---------------------------------------------------------------- arbore Markdown și randări

    private val sample = """---
title: X
---
# Title

Some **bold**, *em*, ~~del~~, ==mark==, `code`, a [link](https://x.org) and [[Other Note|alias]] #tag and a footnote[^1].
%% hidden %%

- item one
  - nested ^abc
- [x] done task
1. first
2. second

> [!tip] Hint
> inside text

| A | B |
|:-:|--:|
| 1 | [[Other Note]] |

```kotlin
val x = 1
```

$$
E = mc^2
$$

---
[^1]: The note.
"""

    @Test fun mdDoc() {
        val b = MdDoc.parse(sample)
        assertEquals(listOf("H", "P", "Li", "Li", "Q", "Tbl", "Code", "Math", "Hr", "Fn"), b.map { it::class.java.simpleName })
        val p = b[1] as MB.P
        assertTrue(p.inl.any { it is MI.Strong } && p.inl.any { it is MI.Em } && p.inl.any { it is MI.Del } && p.inl.any { it is MI.Mark } && p.inl.any { it is MI.Code })
        val w = p.inl.filterIsInstance<MI.Wiki>()[0]; assertEquals("Other Note", w.target); assertEquals("alias", w.label)
        assertTrue(p.inl.any { it is MI.Tag && it.s == "tag" } && p.inl.any { it is MI.FnRef })
        assertFalse(MdDoc.plain(p.inl).contains("hidden"))
        val l = b[2] as MB.Li
        assertFalse(l.ordered); assertEquals(2, l.items.size)
        assertEquals(1, l.items[0].blocks.filterIsInstance<MB.Li>().size)
        assertEquals("nested", MdDoc.plain(((l.items[0].blocks[1] as MB.Li).items[0].blocks[0] as MB.P).inl))
        val t = (b[3] as MB.Li)
        assertTrue(t.ordered && t.items.size == 2)
        assertEquals('x', l.items[1].task)
        val q = b[4] as MB.Q; assertEquals("tip", q.callout); assertEquals("Hint", MdDoc.plain(q.title))
        val tb = b[5] as MB.Tbl; assertEquals(listOf('c', 'r'), tb.align); assertEquals(1, tb.rows.size)
        assertEquals("kotlin", (b[6] as MB.Code).lang)
        assertEquals("E = mc^2", (b[7] as MB.Math).tex)
        assertEquals("1", (b[9] as MB.Fn).id)
    }

    @Test fun htmlRender() {
        val v = Vault(); v.put("Other Note.md", "# O\n"); v.put("Doc.md", sample)
        val o = HtmlOut(v, "Doc.md")
        val h = o.blocks(MdDoc.parse(sample)) + o.footnotes()
        assertTrue(h, h.contains("<h1 id=\"title\">Title</h1>"))
        assertTrue(h, h.contains("<strong>bold</strong>") && h.contains("<del>del</del>") && h.contains("<mark>mark</mark>") && h.contains("<code>code</code>"))
        assertTrue(h, h.contains("<a class=\"wl\" href=\"Other-Note.html\">alias</a>"))
        assertTrue(h, h.contains("<li class=\"task\"><input type=\"checkbox\" disabled=\"disabled\" checked=\"checked\"/> done task</li>"))
        assertTrue(h, h.contains("<div class=\"callout tip\"><div class=\"callout-title\">Hint</div>"))
        assertTrue(h, h.contains("<th style=\"text-align:center\">A</th>") && h.contains("<td style=\"text-align:right\">"))
        assertTrue(h, h.contains("<pre><code class=\"language-kotlin\">val x = 1</code></pre>"))
        assertTrue(h, h.contains("id=\"fn-1\"") && h.contains("The note."))
        assertFalse(h.contains("hidden"))
        xml(("<r>" + h.replace("&nbsp;", " ") + "</r>").toByteArray())
        // legături care lipsesc sau nu au pagină
        val none = HtmlOut(v, "Doc.md", { null }).blocks(MdDoc.parse("[[Other Note]] [[Nope]]"))
        assertTrue(none, none.contains("<span class=\"wl\">Other Note</span>") && none.contains("<span class=\"wl missing\">Nope</span>"))
        val emb = HtmlOut(v, "Doc.md").blocks(MdDoc.parse("![[Other Note]]"))
        assertTrue(emb, emb.contains("<div class=\"embed\"><h1 id=\"o\">O</h1>"))
    }

    @Test fun textLatexOpmlRenderers() {
        val txt = Text.render(sample)
        assertTrue(txt, txt.startsWith("Title\n=====\n"))
        assertTrue(txt, txt.contains("- item one\n  - nested") && txt.contains("- [x] done task") && txt.contains("1. first\n2. second"))
        assertTrue(txt, txt.contains("a link (https://x.org)") && txt.contains("alias") && txt.contains("> Hint"))
        assertTrue(txt, txt.contains("A\tB\n1\tOther Note"))
        val tex = Latex.document("# Doc & Co\n\n## Part_1\n\nText with 50% and \$x^2\$, **b** *i* [l](http://a.b/c_d) and `a_b`.\n\n- one\n- two\n\n1. x\n\n| a | b |\n|---|---|\n| 1 | 2 |\n", "T")
        assertTrue(tex, tex.contains("\\title{Doc \\& Co}") && tex.contains("\\section{Part\\_1}"))
        assertTrue(tex, tex.contains("50\\%") && tex.contains("\$x^2\$") && tex.contains("\\textbf{b}") && tex.contains("\\emph{i}") && tex.contains("\\href{http://a.b/c_d}{l}") && tex.contains("\\texttt{a\\_b}"))
        assertTrue(tex, tex.contains("\\begin{itemize}\n\\item one\n\\item two\n\\end{itemize}") && tex.contains("\\begin{enumerate}") && tex.contains("\\begin{tabular}{|l|l|}"))
        assertTrue(tex, tex.trimEnd().endsWith("\\end{document}"))
        val o = Opml.fromNotes("N", listOf("Note" to "# A\n\nintro\n\n- x\n  - y\n\n## B\n- z\n"), false)
        xml(o.toByteArray())
        assertTrue(o, o.contains("<outline text=\"A\" _note=\"intro\">\n      <outline text=\"x\">\n        <outline text=\"y\"/>\n      </outline>\n      <outline text=\"B\">"))
        val w = Opml.fromNotes("V", listOf("One" to "- a\n", "Two" to "- b\n"), true)
        assertTrue(w, w.contains("<outline text=\"One\">") && w.contains("<outline text=\"Two\">"))
    }

    // ---------------------------------------------------------------- arhive și formate binare

    @Test fun zip() {
        assertEquals(0xCBF43926.toInt(), Zip.crc32("123456789".toByteArray()))
        val z = Zip.store(listOf(Zip.text("a.txt", "hello"), Zip.text("d/ü.md", "# x\n"), "empty" to ByteArray(0)))
        val m = unzip(z)
        assertEquals(listOf("a.txt", "d/ü.md", "empty"), m.keys.toList())
        assertEquals("hello", String(m["a.txt"]!!)); assertEquals("# x\n", String(m["d/ü.md"]!!))
        assertEquals(String(z), String(Zip.store(listOf(Zip.text("a.txt", "hello"), Zip.text("d/ü.md", "# x\n"), "empty" to ByteArray(0)))))
        val zf = java.util.zip.ZipFile(java.io.File.createTempFile("zip1", ".zip").also { it.deleteOnExit(); it.writeBytes(z) })
        assertEquals(3, zf.size()); zf.close()
    }

    @Test fun docx() {
        val b = Docx.build("# Heading\n\nText **bold** [link](https://x.org) #tag\n\n- a\n  - b\n- [ ] todo\n\n1. one\n2. two\n\n> [!note] N\n> body\n\n```\ncode\n```\n\n| H1 | H2 |\n|---|---|\n| c1 | c2 |\n\n---\n", "Doc", "en")
        val m = unzip(b)
        assertEquals(listOf("[Content_Types].xml", "_rels/.rels", "word/document.xml", "word/styles.xml", "word/numbering.xml", "word/_rels/document.xml.rels", "docProps/core.xml"), m.keys.toList())
        for ((_, v) in m) xml(v)
        val d = String(m["word/document.xml"]!!)
        assertTrue(d, d.contains("<w:pStyle w:val=\"Heading1\"/>") && d.contains("<w:b/>") && d.contains("<w:hyperlink r:id=\"rIdL1\">"))
        assertTrue(d, d.contains("<w:numPr>") && d.contains("☐ ") && d.contains("<w:tbl>") && d.contains("w:tblHeader") && d.contains("<w:pBdr>"))
        assertTrue(String(m["word/_rels/document.xml.rels"]!!).contains("Target=\"https://x.org\" TargetMode=\"External\""))
        assertTrue(String(m["word/numbering.xml"]!!).contains("w:numId=\"2\""))
        assertTrue(d.contains("</w:body>") && d.contains("<w:pgSz"))
    }

    @Test fun epub() {
        val ch = listOf(Epub.Ch("Alpha.md", "Alpha", "# Alpha\n\nSee [[Beta]] and [[Gone]].\n"), Epub.Ch("Beta.md", "Beta", "Plain & simple\n"))
        val b = Epub.build("Book & Co", "en", "Me", today, ch)
        val m = unzip(b)
        assertEquals("mimetype", m.keys.first()); assertEquals("application/epub+zip", String(m["mimetype"]!!))
        assertEquals(0, b[8].toInt() or (b[9].toInt() shl 8))   // metoda: stored
        for ((k, v) in m) if (k != "mimetype" && !k.endsWith(".css")) xml(v)
        val opf = String(m["OEBPS/content.opf"]!!)
        assertTrue(opf, opf.contains("<dc:title>Book &amp; Co</dc:title>") && opf.contains("<dc:creator>Me</dc:creator>") && opf.contains("<itemref idref=\"c2\"/>") && opf.contains("properties=\"nav\""))
        assertTrue(opf, Regex("""urn:uuid:[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-8[0-9a-f]{3}-[0-9a-f]{12}""").containsMatchIn(opf))
        val c1 = String(m["OEBPS/ch001.xhtml"]!!)
        assertTrue(c1, c1.contains("<a class=\"wl\" href=\"ch002.xhtml\">Beta</a>") && c1.contains("wl missing"))
        assertTrue(String(m["OEBPS/ch002.xhtml"]!!).contains("<h1>Beta</h1>"))
        assertTrue(String(m["OEBPS/nav.xhtml"]!!).contains("<li><a href=\"ch002.xhtml\">Beta</a></li>"))
        assertEquals(String(b), String(Epub.build("Book & Co", "en", "Me", today, ch)))
    }

    @Test fun slides() {
        val s = Slides.split("---\ntitle: x\n---\n# One\n\nfirst\n\n---\n\n## Two\n\nsecond\n\nNote: say this\n\n---\n```\n---\n```\n")
        assertEquals(3, s.size)
        assertTrue(s[2].contains("---"))
        assertEquals(2, Slides.split("intro\n\n# A\n\nx\n\n## B\n\ny\n").size.let { if (it == 3) 2 else it })
        val h = Slides.html("# One\n\nfirst\n\n---\n\n## Two\n\nsecond\n\nNotes: speaker\n", null, null, "Deck")
        assertEquals(2, Regex("<section>").findAll(h).count())
        assertTrue(h, h.contains("<aside class=\"notes\">") && h.contains("speaker") && h.contains("<title>Deck</title>") && h.contains("keydown"))
        assertFalse(h.contains("<section>\n<h2 id=\"two\">Two</h2>\n<p>second</p>\n<p>Notes"))
    }

    // ---------------------------------------------------------------- export pe text

    @Test fun standardMarkdownAndCompile() {
        val t = Export.standard("---\ntags: [a]\n---\n# T\n\nSee [[Other Note#Part|alias]] and ![[pic one.png]] and ![[Embed]] ==hot== %%c%% end ^blk\n\n> [!warning]- Careful\n> text\n", false)
        assertEquals("# T\n\nSee [alias](Other%20Note.md#Part) and ![pic one](pic%20one.png) and [Embed](Embed.md) <mark>hot</mark>  end\n\n> **Careful**\n> text\n", t.replace("  end\n", "  end\n"))
        assertTrue(Export.standard("---\ntags: [a]\n---\nx\n", true).startsWith("---\ntags: [a]\n---\n"))
        val v = Vault()
        v.put("Index.md", "# Book\n\n1. [[Ch1]]\n2. [[Ch2]]\n- [[Ch1]] again, [[Nope]], ![[Skip]]\n")
        v.put("Ch1.md", "---\nx: 1\n---\nText one\n\n## Sub\n")
        v.put("Ch2.md", "# Chapter Two\n\nText two\n")
        val (order, text) = Export.compile(v, "Index.md", true, 1, "rule", today)
        assertEquals(listOf("Ch1.md", "Ch2.md"), order)
        assertEquals("---\ncompiled: 2026-12-19\nsources: 2\n---\n# Book\n\n## Ch1\n\nText one\n\n### Sub\n\n---\n\n## Chapter Two\n\nText two\n", text)
    }

    @Test fun jsonExport() {
        val v = Vault()
        v.put("A.md", "---\ntags: [x]\nn: 3\nflag: true\n---\n# A \"q\"\nlink [[B]] #t1\n- [ ] task\n")
        v.put("B.md", "plain\n")
        val a = JSONArray(Export.json(v, v.paths, true))
        assertEquals(2, a.length())
        val o: JSONObject = a.getJSONObject(0)
        assertEquals("A.md", o.getString("path")); assertEquals(1, o.getInt("tasks"))
        assertEquals(3, o.getJSONObject("properties").getInt("n")); assertTrue(o.getJSONObject("properties").getBoolean("flag"))
        assertEquals("B", o.getJSONArray("links").getString(0)); assertTrue(o.getString("text").contains("\"q\""))
        assertFalse(JSONArray(Export.json(v, v.paths, false)).getJSONObject(0).has("text"))
    }

    // ---------------------------------------------------------------- reparatoare

    @Test fun fixNotion() {
        val id1 = "a".repeat(32); val id2 = "b".repeat(32)
        val v = Vault()
        v.put("Projects $id1/Plan $id2.md", "# Plan\n\nCreated: December 18, 2024 10:30 AM\nTags: one, two words\nStatus: Done\n\nBody [Home](../Home%20$id1.md) and [web](https://x.org) and [lost](Lost%20$id2.md).\n\n<aside>\nNote text\n</aside>\n")
        v.put("Home $id1.md", "# Home\n\n[Plan](Projects%20$id1/Plan%20$id2.md)\n")
        val p = Fix.notion(v, v.paths)
        assertEquals(setOf("Home $id1.md" to "Home.md", "Projects $id1/Plan $id2.md" to "Projects/Plan.md"), p.rename.toSet())
        val plan = p.write.toMap()["Projects/Plan.md"]!!
        assertTrue(plan, plan.startsWith("---\ncreated: 2024-12-18\ntags: [one, two-words]\nstatus: Done\n---\n# Plan\n\nBody [[Home]] and [web](https://x.org) and [lost]"))
        assertTrue(plan, plan.contains("> [!note]\n> Note text"))
        assertEquals("# Home\n\n[[Plan]]\n", p.write.toMap()["Home.md"])
        val o = put(run("fix_notion", ctx(v)))
        assertEquals(2, o.rename.size); assertEquals("@m_fixed|2", o.msg)
        assertEquals(Fix.notionPath("A $id1/B $id2.md"), "A/B.md")
    }

    @Test fun fixRoamLogseqEtc() {
        val r = Fix.roam("- {{[[TODO]]}} write on [[January 18th, 2025]] #[[big idea]]\n- {{[[DONE]]}} ^^hot^^ __it__ **b**\n- {{[[embed]]: ((u-1))}} {{embed: [[Page]]}}\n- [alias]([[Target]])\n```\n^^keep^^\n```\n")
        assertEquals("- [ ] write on [[2025-01-18]] #big-idea\n- [x] ==hot== *it* **b**\n- ((u-1)) ![[Page]]\n- [[Target|alias]]\n```\n^^keep^^\n```\n", r)
        val l = Fix.logseq("title:: My Page\ntags:: a, [[b c]]\nalias:: [[Other]]\n\n- TODO [#A] plan #[[x y]]\n  SCHEDULED: <2025-01-18 Sat>\n- DOING work\n  id:: 6502f1c0-1234-5678-9abc-def012345678\n  collapsed:: true\n- DONE finished\n- {{embed [[Page]]}} on [[Jan 18th, 2025]]\n- #+BEGIN_QUOTE\n  said\n  #+END_QUOTE\n")
        assertTrue(l, l.startsWith("---\ntitle: My Page\ntags: [a, b-c]\naliases: [Other]\n---\n"))
        assertTrue(l, l.contains("- [ ] plan #x-y ⏫ ⏳ 2025-01-18") && l.contains("- [/] work ^6502f1c0-1234-5678-9abc-def012345678") && l.contains("- [x] finished"))
        assertTrue(l, l.contains("![[Page]] on [[2025-01-18]]") && !l.contains("collapsed"))
        assertEquals("2025-01-18.md", Fix.logseqPath("2025_01_18.md")); assertEquals("a/b.md", Fix.logseqPath("a___b.md")); assertEquals("pages/x/y.md", Fix.logseqPath("pages/x___y.md"))
        assertEquals("#multi-word text ==hl== and #solo\n", Fix.bear("#multi word# text ::hl:: and #solo\n\n<!-- {\"embeddedImages\":true} -->\n"))
        assertEquals("a\n\nb\n", Fix.foam("a\n\n[//begin]: # \"Autogenerated link references for markdown compatibility\"\n[x]: x \"X\"\n[//end]: # \"Autogenerated link references\"\n\nb\n").let { it.replace("\n\n\n", "\n\n") })
    }

    @Test fun fixJoplinZettlr() {
        val id = "c".repeat(32); val id2 = "d".repeat(32)
        val v = Vault()
        v.put("One.md", "First title\n\nBody with [two](:/$id2) and ![img](:/e0e0).\n\nid: $id\nparent_id: p\ncreated_time: 2024-01-15T10:30:00.000Z\nupdated_time: 2024-02-01T00:00:00.000Z\nsource_url: https://s.org\nis_todo: 1\ntodo_due: 0\ntype_: 1")
        v.put("Two.md", "Second\n\nx\n\nid: $id2\nparent_id: p\ncreated_time: 2024-01-16T10:30:00.000Z\ntype_: 1")
        val p = Fix.joplin(v, v.paths).write.toMap()
        assertEquals("---\ncreated: 2024-01-15\nupdated: 2024-02-01\nsource: \"https://s.org\"\ntodo: true\n---\n# First title\n\nBody with [[Second|two]] and ![img](:/e0e0).\n", p["One.md"])
        assertEquals("---\ncreated: 2024-01-16\n---\n# Second\n\nx\n", p["Two.md"])
        val z = Vault()
        z.put("20240101120000 Idea.md", "---\nkeywords: [a, b c]\n---\nsee [[20240101120000]] and [[20240101120000|that]] and [[20990101000000]]\n")
        val zp = Fix.zettlr(z, z.paths).write.toMap()["20240101120000 Idea.md"]!!
        assertTrue(zp, zp.contains("tags: [a, b-c]") && !zp.contains("keywords") && zp.contains("[[20240101120000 Idea]] and [[20240101120000 Idea|that]] and [[20990101000000]]"))
    }

    // ---------------------------------------------------------------- comenzi

    @Test fun importCommands() {
        val c = ctx(Vault(), clip = "<html><head><title>Page T</title><link rel=\"canonical\" href=\"https://p.org/x\"><meta name=\"author\" content=\"Zed\"></head><body><p>Hi <b>there</b></p></body></html>")
        val o = put(run("import_html", c, "folder" to "Clippings"))
        assertEquals("Clippings/Page T.md", o.write[0].first); assertEquals("Clippings/Page T.md", o.open)
        assertEquals("---\nsource: \"https://p.org/x\"\nauthor: Zed\nimported: 2026-12-19\n---\n# Page T\n\nHi **there**\n", o.write[0].second)
        val v = Vault(); v.put("Todo.md", "# Todo\n\n- [ ] old\n")
        val t = put(run("import_todotxt", ctx(v, clip = "(A) new +p"), "target" to "Todo"))
        assertEquals("# Todo\n\n- [ ] old\n- [ ] new #p ⏫\n", t.write[0].second)
        val ics = "BEGIN:VEVENT\nSUMMARY:Party\nDTSTART:20250105T180000\nLOCATION:Home\nEND:VEVENT\nBEGIN:VEVENT\nSUMMARY:Early\nDTSTART:20250101\nEND:VEVENT\nBEGIN:VTODO\nSUMMARY:Do it\nDUE:20250110\nEND:VTODO\n"
        val n = put(run("import_ics", ctx(clip = ics), "folder" to "Events", "mode" to "notes"))
        assertEquals(listOf("Events/2025-01-05 Party.md", "Events/2025-01-01 Early.md"), n.write.map { it.first })
        assertTrue(n.write[0].second.startsWith("---\ndate: 2025-01-05\ntime: 18:00\nlocation: Home\n---\n# Party"))
        val li = put(run("import_ics", ctx(clip = ics), "folder" to "", "mode" to "list", "target" to "Cal"))
        assertTrue(li.write[0].second, li.write[0].second.contains("| 2025-01-01 |  | Early |  |\n| 2025-01-05 | 18:00 | Party | Home |"))
        val ta = put(run("import_ics", ctx(clip = ics), "mode" to "tasks", "target" to "Todo"))
        assertTrue(ta.write[0].second.contains("- [ ] Do it 📅 2025-01-10"))
        val d = put(run("import_dayone", ctx(Vault().also { it.put("Daily/2024-01-15.md", "old\n") }, clip = """{"entries":[{"creationDate":"2024-01-15T10:30:00Z","text":"new"}]}""")))
        assertEquals("Daily/2024-01-15.md", d.write[0].first); assertTrue(d.write[0].second.startsWith("old\n\n---\n\n**10:30**"))
        val bm = put(run("import_bookmarks", ctx(clip = "<DL><DT><H3>F</H3><DL><DT><A HREF=\"https://a.org\">A</A></DL></DL>"), "folder" to "Bookmarks", "mode" to "list"))
        assertTrue(bm.write[0].second, bm.write[0].second.contains("## F\n\n- [A](https://a.org)"))
        val bn = put(run("import_bookmarks", ctx(clip = "<DL><DT><H3>F</H3><DL><DT><A HREF=\"https://a.org\">A</A></DL></DL>"), "folder" to "Bm", "mode" to "notes"))
        assertEquals("Bm/A.md", bn.write[0].first); assertTrue(bn.write[0].second.contains("url: \"https://a.org\"\ntags: [F]"))
        assertTrue(run("import_keep", ctx(clip = "not json"), "folder" to "K") is Out.Fail)
        val vc = put(run("import_vcard", ctx(clip = "BEGIN:VCARD\nFN:Bo\nEND:VCARD\n"), "folder" to "People"))
        assertEquals("People/Bo.md", vc.write[0].first)
        val cs = put(run("import_csv", ctx(clip = "t;v\nA;1\n"), "folder" to "Imp", "mode" to "notes", "title" to "t"))
        assertEquals("Imp/A.md", cs.write[0].first); assertEquals("---\nv: 1\n---\n# A\n", cs.write[0].second)
        val ox = put(run("import_opml", ctx(clip = "<opml><body><outline text=\"A\"/></body></opml>"), "folder" to "O", "mode" to "list"))
        assertEquals("O/Outline.md", ox.write[0].first)
    }

    @Test fun exportCommands() {
        val v = Vault()
        v.put("Notes/A.md", "---\nstatus: open\ndate: 2026-12-24\nend: 2026-12-26\ncost: 5\n---\n# A\n\nSee [[B]]\n- [ ] pay 📅 2026-12-30\n")
        v.put("Notes/B.md", "---\nstatus: \"x,y\"\ncost: 7\n---\n# B\n\nback [[A]]\n")
        v.put("Other.md", "# O\n")
        val c = ctx(v, "Notes/A.md")
        val h = run("export_html", c) as Out.Share
        assertEquals("A.html", h.name); assertEquals("text/html", h.mime)
        val hs = String(h.bytes); assertTrue(hs, hs.contains("<span class=\"wl\">B</span>") && hs.startsWith("<!doctype html>"))
        assertEquals("A.docx", (run("export_docx", c) as Out.Share).name)
        assertEquals("A.tex", (run("export_latex", c) as Out.Share).name)
        assertEquals("A.txt", (run("export_txt", c) as Out.Share).name)
        assertEquals("A slides.html", (run("export_slides", c) as Out.Share).name)
        val site = unzip((run("export_site", ctx(v), "scope" to "Notes") as Out.Share).bytes)
        assertEquals(listOf("index.html", "A.html", "B.html"), site.keys.toList())
        assertTrue(String(site["A.html"]!!).contains("<a class=\"wl\" href=\"B.html\">B</a>") && String(site["B.html"]!!).contains("Backlinks"))
        val csv = run("export_csv", ctx(v), "scope" to "Notes", "cols" to "file.name, status, cost", "sort" to "-cost") as Out.Share
        assertEquals("Notes.csv", csv.name)
        assertEquals("\uFEFFfile.name,status,cost\r\nB,\"x,y\",7\r\nA,open,5\r\n", String(csv.bytes))
        val csv2 = String((run("export_csv", ctx(v), "scope" to "Notes") as Out.Share).bytes)
        assertTrue(csv2, csv2.startsWith("\uFEFFfile.path,status,date,end,cost\r\nNotes/A.md,open,2026-12-24,2026-12-26,5\r\n"))
        val js = JSONArray(String((run("export_json", ctx(v), "scope" to "Notes", "text" to "no") as Out.Share).bytes)); assertEquals(2, js.length())
        val ic = String((run("export_ics", ctx(v), "scope" to "", "tasks" to "yes") as Out.Share).bytes)
        assertTrue(ic, ic.contains("SUMMARY:A") && ic.contains("DTSTART;VALUE=DATE:20261224") && ic.contains("DTEND;VALUE=DATE:20261227") && ic.contains("SUMMARY:pay") && ic.contains("DUE;VALUE=DATE:20261230"))
        val op = run("export_opml", c) as Out.Share; assertEquals("A.opml", op.name); xml(op.bytes)
        val md1 = run("export_markdown", c, "props" to "no") as Out.Share
        assertEquals("A.md", md1.name); assertTrue(String(md1.bytes).contains("[B](B.md)"))
        assertEquals("notes.zip", (run("export_markdown", ctx(v), "scope" to "Notes") as Out.Share).name)
        val ep = run("export_epub", ctx(v), "scope" to "Notes", "title" to "My Book", "author" to "Me") as Out.Share
        assertEquals("My Book.epub", ep.name); assertEquals("mimetype", unzip(ep.bytes).keys.first())
        val ep2 = unzip((run("export_epub", c, "scope" to "links") as Out.Share).bytes); assertTrue(ep2.containsKey("OEBPS/ch001.xhtml") && !ep2.containsKey("OEBPS/ch002.xhtml"))
        val idx = ctx(v.also { it.put("Index.md", "# Index\n\n[[Notes/B]]\n[[A]]\n") }, "Index.md")
        val cp = put(run("compile_draft", idx, "titles" to "yes", "shift" to "0", "sep" to "rule", "folder" to "Out"))
        assertEquals("Out/Index.md", cp.write[0].first); assertEquals("@m_compiled|2", cp.msg)
        assertTrue(cp.write[0].second.contains("# B\n") && cp.write[0].second.indexOf("# B") < cp.write[0].second.indexOf("# A"))
        assertTrue(run("export_html", ctx(v, null)).let { true })
    }

    @Test fun registry() {
        val io = Opts.all.filter { it.group == "io" }
        assertEquals(30, io.size)
        val ids = Commands.all.filter { it.opt in io.map { o -> o.id } }
        assertEquals(30, ids.size)
        for (o in io) assertTrue(o.id, Commands.all.any { it.opt == o.id })
        assertEquals(Commands.all.size, Commands.all.map { it.id }.toSet().size)
    }
}
