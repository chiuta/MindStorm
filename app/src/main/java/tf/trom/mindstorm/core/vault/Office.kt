package tf.trom.mindstorm.core.vault

import tf.trom.mindstorm.core.vault.Markup.escape as esc

/** Arhivă ZIP fără compresie (metoda „stored”), deterministă: același conținut → aceiași octeți. Suficientă pentru DOCX, EPUB și arhive de note. */
object Zip {
    private val table = IntArray(256) { n -> var c = n; repeat(8) { c = if (c and 1 != 0) (c ushr 1) xor 0xEDB88320.toInt() else c ushr 1 }; c }

    fun crc32(b: ByteArray): Int { var c = -1; for (x in b) c = table[(c xor x.toInt()) and 0xFF] xor (c ushr 8); return c.inv() }

    private fun ByteArrayBuilder.le16(v: Int) { add(v and 0xFF); add((v ushr 8) and 0xFF) }
    private fun ByteArrayBuilder.le32(v: Int) { le16(v and 0xFFFF); le16((v ushr 16) and 0xFFFF) }

    class ByteArrayBuilder { private val l = java.io.ByteArrayOutputStream(); fun add(b: Int) = l.write(b); fun add(b: ByteArray) = l.write(b); val size: Int get() = l.size(); fun bytes(): ByteArray = l.toByteArray() }

    fun store(entries: List<Pair<String, ByteArray>>): ByteArray {
        val out = ByteArrayBuilder()
        val central = ByteArrayBuilder()
        for ((name, data) in entries) {
            val nb = name.toByteArray(Charsets.UTF_8)
            val crc = crc32(data)
            val flag = if (nb.all { it >= 0 }) 0 else 0x0800
            val off = out.size
            out.le32(0x04034b50); out.le16(20); out.le16(flag); out.le16(0); out.le16(0); out.le16(0x21)
            out.le32(crc); out.le32(data.size); out.le32(data.size); out.le16(nb.size); out.le16(0); out.add(nb); out.add(data)
            central.le32(0x02014b50); central.le16(20); central.le16(20); central.le16(flag); central.le16(0); central.le16(0); central.le16(0x21)
            central.le32(crc); central.le32(data.size); central.le32(data.size); central.le16(nb.size); central.le16(0); central.le16(0); central.le16(0); central.le16(0); central.le32(0); central.le32(off); central.add(nb)
        }
        val cd = central.bytes()
        val start = out.size
        out.add(cd)
        out.le32(0x06054b50); out.le16(0); out.le16(0); out.le16(entries.size); out.le16(entries.size); out.le32(cd.size); out.le32(start); out.le16(0)
        return out.bytes()
    }

    fun text(name: String, s: String): Pair<String, ByteArray> = name to s.toByteArray(Charsets.UTF_8)
}

/** Notă → fișier Word (.docx), din blocurile Markdown. */
object Docx {
    private const val W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
    private const val R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

    private class Fm(val b: Boolean = false, val i: Boolean = false, val s: Boolean = false, val code: Boolean = false, val mark: Boolean = false, val link: Boolean = false, val sup: Boolean = false, val color: String = "") {
        fun xml(): String {
            val b0 = StringBuilder()
            if (code) b0.append("<w:rFonts w:ascii=\"Consolas\" w:hAnsi=\"Consolas\" w:cs=\"Consolas\"/>")
            if (b) b0.append("<w:b/>"); if (i) b0.append("<w:i/>"); if (s) b0.append("<w:strike/>")
            val col = if (link) "0563C1" else color
            if (col.isNotEmpty()) b0.append("<w:color w:val=\"$col\"/>")
            if (code) b0.append("<w:sz w:val=\"20\"/>")
            if (mark) b0.append("<w:highlight w:val=\"yellow\"/>")
            if (link) b0.append("<w:u w:val=\"single\"/>")
            if (sup) b0.append("<w:vertAlign w:val=\"superscript\"/>")
            return if (b0.isEmpty()) "" else "<w:rPr>$b0</w:rPr>"
        }
    }

    private class St(val rels: ArrayList<String> = ArrayList(), val nums: ArrayList<Int> = ArrayList())

    private fun run(t: String, f: Fm): String = if (t.isEmpty()) "" else "<w:r>${f.xml()}<w:t xml:space=\"preserve\">${esc(t)}</w:t></w:r>"

    private fun runs(k: List<MI>, f: Fm, st: St): String {
        val b = StringBuilder()
        for (x in k) when (x) {
            is MI.T -> b.append(run(x.s, f))
            is MI.Strong -> b.append(runs(x.k, Fm(true, f.i, f.s, f.code, f.mark, f.link, f.sup, f.color), st))
            is MI.Em -> b.append(runs(x.k, Fm(f.b, true, f.s, f.code, f.mark, f.link, f.sup, f.color), st))
            is MI.Del -> b.append(runs(x.k, Fm(f.b, f.i, true, f.code, f.mark, f.link, f.sup, f.color), st))
            is MI.Mark -> b.append(runs(x.k, Fm(f.b, f.i, f.s, f.code, true, f.link, f.sup, f.color), st))
            is MI.Code -> b.append(run(x.s, Fm(f.b, f.i, f.s, true, f.mark, f.link, f.sup, f.color)))
            is MI.Link -> {
                st.rels.add(x.url); val id = "rIdL" + st.rels.size
                b.append("<w:hyperlink r:id=\"$id\">").append(runs(x.k, Fm(f.b, f.i, f.s, f.code, f.mark, true, f.sup, f.color), st)).append("</w:hyperlink>")
            }
            is MI.Wiki -> b.append(run((if (x.embed) "[" else "") + x.label.ifEmpty { x.target.ifEmpty { x.anchor.trimStart('#', '^') } } + (if (x.embed) "]" else ""), f))
            is MI.Img -> b.append(run("[" + x.alt.ifEmpty { x.url } + "]", f))
            is MI.Tag -> b.append(run("#" + x.s, Fm(f.b, f.i, f.s, f.code, f.mark, f.link, f.sup, "00796B")))
            is MI.Math -> b.append(run(x.tex, Fm(f.b, true, f.s, f.code, f.mark, f.link, f.sup, f.color)))
            is MI.FnRef -> b.append(run("[" + x.id + "]", Fm(f.b, f.i, f.s, f.code, f.mark, f.link, true, f.color)))
            MI.Br -> b.append("<w:r><w:br/></w:r>")
        }
        return b.toString()
    }

    private fun para(style: String, body: String, extra: String = "", num: String = "", ind: Int = 0, after: Int = -1): String {
        val b = StringBuilder()
        if (style.isNotEmpty()) b.append("<w:pStyle w:val=\"$style\"/>")
        b.append(num).append(extra)
        if (after >= 0) b.append("<w:spacing w:after=\"$after\"/>")
        if (ind > 0) b.append("<w:ind w:left=\"$ind\"/>")
        return "<w:p>" + (if (b.isEmpty()) "" else "<w:pPr>$b</w:pPr>") + body + "</w:p>"
    }

    private const val QUOTE_BORDER = "<w:pBdr><w:left w:val=\"single\" w:sz=\"18\" w:space=\"8\" w:color=\"7E57C2\"/></w:pBdr>"

    private fun blocks(bs: List<MB>, st: St, ind: Int, extra: String): String {
        val b = StringBuilder()
        for (x in bs) when (x) {
            is MB.H -> b.append(para("Heading${x.level}", runs(x.inl, Fm(), st), extra, ind = ind))
            is MB.P -> b.append(para("", runs(x.inl, Fm(), st), extra, ind = ind))
            is MB.Code -> for (l in x.text.split("\n")) b.append(para("Code", run(l, Fm(code = true)), "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"F4F1FA\"/>", ind = ind, after = 0))
            is MB.Hr -> b.append(para("", "", "<w:pBdr><w:bottom w:val=\"single\" w:sz=\"6\" w:space=\"1\" w:color=\"999999\"/></w:pBdr>", ind = ind))
            is MB.Math -> b.append(para("", run(x.tex, Fm(i = true)), "<w:jc w:val=\"center\"/>"))
            is MB.Fn -> b.append(para("", run("[" + x.id + "] ", Fm(sup = true)) + runs(x.inl, Fm(), st), extra, ind = ind))
            is MB.Q -> {
                val e = QUOTE_BORDER + if (x.callout != null) "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"F4F1FA\"/>" else ""
                if (x.callout != null) b.append(para("", if (x.title.isEmpty()) run(x.callout.replaceFirstChar { it.uppercase() }, Fm(b = true)) else runs(x.title, Fm(b = true), st), e, ind = ind + 240, after = 0))
                b.append(blocks(x.blocks, st, ind + 240, e))
            }
            is MB.Li -> b.append(list(x, st, 0, ind))
            is MB.Tbl -> b.append(table(x, st))
        }
        return b.toString()
    }

    private fun list(l: MB.Li, st: St, level: Int, ind: Int): String {
        val b = StringBuilder()
        val numId: Int
        if (l.ordered) { st.nums.add(l.start); numId = 1 + st.nums.size } else numId = 1
        for (it in l.items) {
            var first = true
            for (k in it.blocks) {
                when {
                    k is MB.Li -> b.append(list(k, st, level + 1, ind))
                    first && k is MB.P -> {
                        val box = if (it.task != null) run(if (it.task != ' ') "☒ " else "☐ ", Fm()) else ""
                        b.append(para("ListParagraph", box + runs(k.inl, Fm(), st), num = "<w:numPr><w:ilvl w:val=\"${minOf(level, 8)}\"/><w:numId w:val=\"$numId\"/></w:numPr>", ind = 0, after = 60))
                    }
                    else -> b.append(blocks(listOf(k), st, ind + 720 * (level + 1), ""))
                }
                first = false
            }
        }
        return b.toString()
    }

    private fun table(t: MB.Tbl, st: St): String {
        val w = maxOf(t.head.size, t.rows.maxOfOrNull { it.size } ?: 0)
        if (w == 0) return ""
        val cw = 9026 / w
        val sides = listOf("top", "left", "bottom", "right", "insideH", "insideV").joinToString("") { "<w:$it w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"999999\"/>" }
        val b = StringBuilder("<w:tbl><w:tblPr><w:tblW w:w=\"0\" w:type=\"auto\"/><w:tblBorders>$sides</w:tblBorders></w:tblPr><w:tblGrid>")
        repeat(w) { b.append("<w:gridCol w:w=\"$cw\"/>") }
        b.append("</w:tblGrid>")
        fun row(r: List<List<MI>>, head: Boolean) {
            b.append("<w:tr>").append(if (head) "<w:trPr><w:tblHeader/></w:trPr>" else "")
            for (c in 0 until w) {
                val al = when (t.align.getOrElse(c) { 'n' }) { 'c' -> "<w:jc w:val=\"center\"/>"; 'r' -> "<w:jc w:val=\"right\"/>"; else -> "" }
                b.append("<w:tc><w:tcPr><w:tcW w:w=\"$cw\" w:type=\"dxa\"/>").append(if (head) "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"EEEEEE\"/>" else "").append("</w:tcPr>")
                b.append(para("", runs(r.getOrElse(c) { emptyList() }, Fm(b = head), st), al, after = 0)).append("</w:tc>")
            }
            b.append("</w:tr>")
        }
        row(t.head, true); for (r in t.rows) row(r, false)
        return b.append("</w:tbl>").append(para("", "")).toString()
    }

    private fun numbering(st: St): String {
        val b = StringBuilder("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:numbering xmlns:w=\"$W\">")
        b.append("<w:abstractNum w:abstractNumId=\"0\"><w:multiLevelType w:val=\"hybridMultilevel\"/>")
        val bullets = listOf("•", "◦", "▪")
        for (l in 0..8) b.append("<w:lvl w:ilvl=\"$l\"><w:start w:val=\"1\"/><w:numFmt w:val=\"bullet\"/><w:lvlText w:val=\"${bullets[l % 3]}\"/><w:lvlJc w:val=\"left\"/><w:pPr><w:ind w:left=\"${720 * (l + 1)}\" w:hanging=\"360\"/></w:pPr></w:lvl>")
        b.append("</w:abstractNum><w:abstractNum w:abstractNumId=\"1\"><w:multiLevelType w:val=\"hybridMultilevel\"/>")
        val fmts = listOf("decimal", "lowerLetter", "lowerRoman")
        for (l in 0..8) b.append("<w:lvl w:ilvl=\"$l\"><w:start w:val=\"1\"/><w:numFmt w:val=\"${fmts[l % 3]}\"/><w:lvlText w:val=\"%${l + 1}.\"/><w:lvlJc w:val=\"left\"/><w:pPr><w:ind w:left=\"${720 * (l + 1)}\" w:hanging=\"360\"/></w:pPr></w:lvl>")
        b.append("</w:abstractNum><w:num w:numId=\"1\"><w:abstractNumId w:val=\"0\"/></w:num>")
        st.nums.forEachIndexed { i, s -> b.append("<w:num w:numId=\"${i + 2}\"><w:abstractNumId w:val=\"1\"/><w:lvlOverride w:ilvl=\"0\"><w:startOverride w:val=\"$s\"/></w:lvlOverride></w:num>") }
        return b.append("</w:numbering>").toString()
    }

    private fun styles(): String {
        fun h(n: Int, sz: Int) = "<w:style w:type=\"paragraph\" w:styleId=\"Heading$n\"><w:name w:val=\"heading $n\"/><w:basedOn w:val=\"Normal\"/><w:next w:val=\"Normal\"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before=\"${if (n == 1) 360 else 240}\" w:after=\"120\"/><w:outlineLvl w:val=\"${n - 1}\"/></w:pPr><w:rPr><w:b/><w:sz w:val=\"$sz\"/></w:rPr></w:style>"
        return "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:styles xmlns:w=\"$W\"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii=\"Calibri\" w:hAnsi=\"Calibri\" w:cs=\"Calibri\" w:eastAsia=\"Calibri\"/><w:sz w:val=\"22\"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after=\"120\" w:line=\"276\" w:lineRule=\"auto\"/></w:pPr></w:pPrDefault></w:docDefaults>" +
            "<w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\"><w:name w:val=\"Normal\"/><w:qFormat/></w:style>" +
            h(1, 36) + h(2, 30) + h(3, 26) + h(4, 24) + h(5, 22) + h(6, 22) +
            "<w:style w:type=\"paragraph\" w:styleId=\"ListParagraph\"><w:name w:val=\"List Paragraph\"/><w:basedOn w:val=\"Normal\"/><w:qFormat/></w:style>" +
            "<w:style w:type=\"paragraph\" w:styleId=\"Code\"><w:name w:val=\"Code\"/><w:basedOn w:val=\"Normal\"/><w:rPr><w:rFonts w:ascii=\"Consolas\" w:hAnsi=\"Consolas\" w:cs=\"Consolas\"/><w:sz w:val=\"20\"/></w:rPr></w:style></w:styles>"
    }

    fun build(note: String, title: String, lang: String = "en"): ByteArray {
        val st = St()
        val body = blocks(MdDoc.parse(note), st, 0, "")
        val doc = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:document xmlns:w=\"$W\" xmlns:r=\"$R\"><w:body>$body<w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/><w:pgMar w:top=\"1440\" w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\" w:header=\"708\" w:footer=\"708\" w:gutter=\"0\"/></w:sectPr></w:body></w:document>"
        val rels = StringBuilder("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">")
        rels.append("<Relationship Id=\"rId1\" Type=\"$R/styles\" Target=\"styles.xml\"/><Relationship Id=\"rId2\" Type=\"$R/numbering\" Target=\"numbering.xml\"/>")
        st.rels.forEachIndexed { i, u -> rels.append("<Relationship Id=\"rIdL${i + 1}\" Type=\"$R/hyperlink\" Target=\"${esc(u)}\" TargetMode=\"External\"/>") }
        rels.append("</Relationships>")
        val ct = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/>" +
            "<Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/><Override PartName=\"/word/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml\"/><Override PartName=\"/word/numbering.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml\"/><Override PartName=\"/docProps/core.xml\" ContentType=\"application/vnd.openxmlformats-package.core-properties+xml\"/></Types>"
        val root = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"$R/officeDocument\" Target=\"word/document.xml\"/><Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties\" Target=\"docProps/core.xml\"/></Relationships>"
        val core = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><cp:coreProperties xmlns:cp=\"http://schemas.openxmlformats.org/package/2006/metadata/core-properties\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>${esc(title)}</dc:title><dc:language>${esc(lang)}</dc:language></cp:coreProperties>"
        return Zip.store(listOf(Zip.text("[Content_Types].xml", ct), Zip.text("_rels/.rels", root), Zip.text("word/document.xml", doc), Zip.text("word/styles.xml", styles()), Zip.text("word/numbering.xml", numbering(st)), Zip.text("word/_rels/document.xml.rels", rels.toString()), Zip.text("docProps/core.xml", core)))
    }
}

/** Una sau mai multe note → carte EPUB 3 (un capitol pe notă). */
object Epub {
    class Ch(val path: String, val title: String, val text: String)

    private fun uid(s: String): String {
        var h = 0xcbf29ce484222325uL.toLong(); for (c in s) { h = h xor c.code.toLong(); h *= 0x100000001b3L }
        var g = 0x84222325L xor (h ushr 17)
        val hex = (java.lang.Long.toHexString(h).padStart(16, '0') + java.lang.Long.toHexString(g * 31 + h).padStart(16, '0')).takeLast(32)
        return hex.substring(0, 8) + "-" + hex.substring(8, 12) + "-4" + hex.substring(13, 16) + "-8" + hex.substring(17, 20) + "-" + hex.substring(20, 32)
    }

    private fun page(title: String, lang: String, body: String): String =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE html>\n<html xmlns=\"http://www.w3.org/1999/xhtml\" xmlns:epub=\"http://www.idpf.org/2007/ops\" xml:lang=\"$lang\" lang=\"$lang\"><head><meta charset=\"utf-8\"/><title>${esc(title)}</title><link rel=\"stylesheet\" type=\"text/css\" href=\"style.css\"/></head><body>\n$body</body></html>\n"

    fun build(title: String, lang: String, author: String, date: String, chapters: List<Ch>): ByteArray {
        val included = Vault().also { for (c in chapters) it.put(c.path, c.text) }
        val file = { p: String -> "ch" + (chapters.indexOfFirst { it.path == p } + 1).toString().padStart(3, '0') + ".xhtml" }
        val id = "urn:uuid:" + uid(title + "|" + chapters.joinToString("|") { it.path })
        val ents = ArrayList<Pair<String, ByteArray>>()
        ents.add(Zip.text("mimetype", "application/epub+zip"))
        ents.add(Zip.text("META-INF/container.xml", "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<container version=\"1.0\" xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\"><rootfiles><rootfile full-path=\"OEBPS/content.opf\" media-type=\"application/oebps-package+xml\"/></rootfiles></container>\n"))
        ents.add(Zip.text("OEBPS/style.css", Css.PAGE.replace("max-width:44rem;margin:2rem auto;padding:0 1rem;", "margin:1em;") + ".wl.missing{color:inherit}\n"))
        val manifest = StringBuilder(); val spine = StringBuilder(); val navLis = StringBuilder(); val ncx = StringBuilder()
        chapters.forEachIndexed { i, c ->
            val out = HtmlOut(included, c.path, file)
            val blocks = MdDoc.parse(c.text)
            val body = out.blocks(blocks) + out.footnotes()
            val hasH1 = blocks.any { it is MB.H && it.level == 1 }
            ents.add(Zip.text("OEBPS/" + file(c.path), page(c.title, lang, (if (hasH1) "" else "<h1>" + esc(c.title) + "</h1>\n") + body)))
            manifest.append("<item id=\"c${i + 1}\" href=\"${file(c.path)}\" media-type=\"application/xhtml+xml\"/>\n")
            spine.append("<itemref idref=\"c${i + 1}\"/>\n")
            navLis.append("<li><a href=\"${file(c.path)}\">${esc(c.title)}</a></li>\n")
            ncx.append("<navPoint id=\"n${i + 1}\" playOrder=\"${i + 1}\"><navLabel><text>${esc(c.title)}</text></navLabel><content src=\"${file(c.path)}\"/></navPoint>\n")
        }
        ents.add(Zip.text("OEBPS/nav.xhtml", page(title, lang, "<nav epub:type=\"toc\" id=\"toc\"><h1>${esc(title)}</h1>\n<ol>\n$navLis</ol></nav>\n")))
        ents.add(Zip.text("OEBPS/toc.ncx", "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\" version=\"2005-1\"><head><meta name=\"dtb:uid\" content=\"$id\"/></head><docTitle><text>${esc(title)}</text></docTitle><navMap>\n$ncx</navMap></ncx>\n"))
        ents.add(Zip.text("OEBPS/content.opf", "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<package xmlns=\"http://www.idpf.org/2007/opf\" version=\"3.0\" unique-identifier=\"bookid\" xml:lang=\"$lang\"><metadata xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:identifier id=\"bookid\">$id</dc:identifier><dc:title>${esc(title)}</dc:title><dc:language>$lang</dc:language>" +
            (if (author.isNotBlank()) "<dc:creator>${esc(author)}</dc:creator>" else "") + "<meta property=\"dcterms:modified\">${date}T00:00:00Z</meta></metadata>\n<manifest>\n<item id=\"nav\" href=\"nav.xhtml\" media-type=\"application/xhtml+xml\" properties=\"nav\"/>\n<item id=\"ncx\" href=\"toc.ncx\" media-type=\"application/x-dtbncx+xml\"/>\n<item id=\"css\" href=\"style.css\" media-type=\"text/css\"/>\n$manifest</manifest>\n<spine toc=\"ncx\">\n$spine</spine></package>\n"))
        return Zip.store(ents)
    }
}

/** Notă → prezentare HTML dintr-un singur fișier (săgeți, atingere, vedere de ansamblu, note pentru vorbitor, tipărire). */
object Slides {
    private val reRule = Regex("""^\s{0,3}([-*_])(?:\s*\1){2,}\s*$""")
    private val reNotes = Regex("""^\s*Notes?:\s*(.*)$""")

    /** Împarte corpul în diapozitive: după liniile `---`, iar dacă nu există, înaintea fiecărui titlu H1/H2. */
    fun split(note: String): List<String> {
        val lines = MdDoc.stripComments(Md.body(note).replace("\r\n", "\n").split("\n"))
        val slides = ArrayList<StringBuilder>(); slides.add(StringBuilder())
        var fence = false
        val hasRule = lines.any { reRule.matches(it) && it.contains('-') && !it.startsWith("    ") }
        for (l in lines) {
            if (l.trimStart().startsWith("```") || l.trimStart().startsWith("~~~")) fence = !fence
            val cut = !fence && if (hasRule) (reRule.matches(l) && l.trim().all { it == '-' || it == ' ' }) else Regex("""^#{1,2}\s""").containsMatchIn(l)
            if (cut) { if (slides.last().isNotBlank()) slides.add(StringBuilder()); if (!hasRule) slides.last().append(l).append('\n'); continue }
            slides.last().append(l).append('\n')
        }
        return slides.map { it.toString().trim('\n') }.filter { it.isNotBlank() }
    }

    fun html(note: String, v: Vault?, path: String?, title: String, lang: String = "en"): String {
        val b = StringBuilder()
        val slides = split(note)
        for (s in slides) {
            val lines = s.split("\n")
            val k = lines.indexOfFirst { reNotes.matches(it) }
            val main = if (k < 0) s else lines.subList(0, k).joinToString("\n")
            val notes = if (k < 0) "" else (listOf(reNotes.matchEntire(lines[k])!!.groupValues[1]) + lines.drop(k + 1)).joinToString("\n")
            val o = HtmlOut(v, path)
            b.append("<section>\n").append(o.blocks(MdDoc.parse(main))).append(o.footnotes())
            if (notes.isNotBlank()) b.append("<aside class=\"notes\">").append(HtmlOut(v, path).blocks(MdDoc.parse(notes))).append("</aside>\n")
            b.append("</section>\n")
        }
        if (slides.isEmpty()) b.append("<section><h1>").append(esc(title)).append("</h1></section>\n")
        return "<!doctype html>\n<html lang=\"${esc(lang)}\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>${esc(title)}</title><style>$CSS</style></head><body>\n" +
            b + "<div id=\"bar\"></div><div id=\"num\"></div>\n<script>$JS</script></body></html>\n"
    }

    private const val CSS = "html,body{margin:0;height:100%;background:#1b1230;color:#f4f1fa;font-family:system-ui,sans-serif}section{position:absolute;inset:0;display:none;padding:7vh 9vw;box-sizing:border-box;overflow:auto;font-size:calc(.9rem + 1.5vw);line-height:1.4}" +
        "section.on{display:block}h1,h2,h3{color:#d1c4e9;line-height:1.15}a{color:#b39ddb}pre{background:#00000044;padding:.6em 1em;border-radius:8px;overflow:auto;font-size:.7em}code{font-family:ui-monospace,monospace}" +
        "table{border-collapse:collapse;font-size:.8em}td,th{border:1px solid #7e57c2;padding:.2em .6em}blockquote,.callout{border-left:.2em solid #7e57c2;margin:.6em 0;padding:.1em .8em;background:#ffffff11}mark{background:#fff3a3;color:#000}" +
        ".tag{color:#80cbc4}aside.notes{display:none;font-size:.55em;color:#b0a8c8;margin-top:1.5em;border-top:1px solid #7e57c2;padding-top:.5em}body.notes section.on aside.notes{display:block}" +
        "#bar{position:fixed;left:0;bottom:0;height:.35vh;background:#7e57c2}#num{position:fixed;right:1vw;bottom:1vh;font-size:.8rem;opacity:.6}" +
        "body.grid section{display:block;position:relative;width:30%;height:32vh;float:left;margin:1.5%;overflow:hidden;font-size:.55rem;border:1px solid #7e57c2;padding:2vh 2vw;cursor:pointer}body.grid #bar,body.grid #num{display:none}body.grid{overflow:auto}" +
        "@media print{html,body{background:#fff;color:#000;height:auto}section{display:block!important;position:static;page-break-after:always;font-size:16pt;padding:0}h1,h2,h3{color:#000}aside.notes{display:block;color:#444}#bar,#num{display:none}}"

    private const val JS = "(function(){var s=[].slice.call(document.querySelectorAll('section')),i=0,n=s.length,bar=document.getElementById('bar'),num=document.getElementById('num');" +
        "function show(k){i=Math.max(0,Math.min(n-1,k));s.forEach(function(x,j){x.classList.toggle('on',j===i)});bar.style.width=((i+1)/n*100)+'%';num.textContent=(i+1)+' / '+n;try{history.replaceState(null,'','#'+(i+1))}catch(e){}}" +
        "document.addEventListener('keydown',function(e){var k=e.key;if(k==='ArrowRight'||k==='PageDown'||k===' '||k==='Enter')show(i+1);else if(k==='ArrowLeft'||k==='PageUp'||k==='Backspace')show(i-1);else if(k==='Home')show(0);else if(k==='End')show(n-1);" +
        "else if(k==='f'){if(document.documentElement.requestFullscreen)document.documentElement.requestFullscreen()}else if(k==='o')document.body.classList.toggle('grid');else if(k==='s')document.body.classList.toggle('notes');else return;e.preventDefault()});" +
        "document.addEventListener('click',function(e){if(document.body.classList.contains('grid')){var t=e.target.closest('section');if(t){document.body.classList.remove('grid');show(s.indexOf(t))}return}if(e.target.closest('a'))return;show(e.clientX>innerWidth/2?i+1:i-1)});" +
        "var x0=null;document.addEventListener('touchstart',function(e){x0=e.touches[0].clientX});document.addEventListener('touchend',function(e){if(x0===null)return;var d=e.changedTouches[0].clientX-x0;if(Math.abs(d)>40){show(d<0?i+1:i-1)}x0=null});" +
        "show((parseInt(location.hash.slice(1))||1)-1)})();"
}
