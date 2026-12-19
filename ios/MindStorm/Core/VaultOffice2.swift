import Foundation

// Portul Swift al Office.kt, partea Docx (2/2): tabele, numerotare, stiluri și arhiva finală.

extension Docx {
    static let xmlHead = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"#

    static func table(_ head: [[MI]], _ rows: [[[MI]]], _ align: [Character], _ st: St) -> String {
        let w = max(head.count, rows.map { $0.count }.max() ?? 0)
        if w == 0 { return "" }
        let cw = 9026 / w
        var sides = ""
        for s in ["top", "left", "bottom", "right", "insideH", "insideV"] { sides += "<w:" + s + #" w:val="single" w:sz="4" w:space="0" w:color="999999"/>"# }
        var b = #"<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/><w:tblBorders>"# + sides + "</w:tblBorders></w:tblPr><w:tblGrid>"
        for _ in 0..<w { b += #"<w:gridCol w:w=""# + String(cw) + #""/>"# }
        b += "</w:tblGrid>"
        func row(_ r: [[MI]], _ hd: Bool) {
            b += "<w:tr>" + (hd ? "<w:trPr><w:tblHeader/></w:trPr>" : "")
            for c in 0..<w {
                let al: String
                switch c < align.count ? align[c] : "n" {
                case "c": al = #"<w:jc w:val="center"/>"#
                case "r": al = #"<w:jc w:val="right"/>"#
                default: al = ""
                }
                b += #"<w:tc><w:tcPr><w:tcW w:w=""# + String(cw) + #"" w:type="dxa"/>"#
                b += (hd ? #"<w:shd w:val="clear" w:color="auto" w:fill="EEEEEE"/>"# : "") + "</w:tcPr>"
                b += para("", runs(c < r.count ? r[c] : [], Fm(b: hd), st), al, after: 0) + "</w:tc>"
            }
            b += "</w:tr>"
        }
        row(head, true)
        for r in rows { row(r, false) }
        return b + "</w:tbl>" + para("", "")
    }

    static func numbering(_ st: St) -> String {
        var b = xmlHead + #"<w:numbering xmlns:w=""# + W + #"">"#
        b += #"<w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="hybridMultilevel"/>"#
        let bullets = ["•", "◦", "▪"]
        for l in 0...8 {
            b += #"<w:lvl w:ilvl="\#(l)"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="\#(bullets[l % 3])"/>"#
            b += #"<w:lvlJc w:val="left"/><w:pPr><w:ind w:left="\#(720 * (l + 1))" w:hanging="360"/></w:pPr></w:lvl>"#
        }
        b += #"</w:abstractNum><w:abstractNum w:abstractNumId="1"><w:multiLevelType w:val="hybridMultilevel"/>"#
        let fmts = ["decimal", "lowerLetter", "lowerRoman"]
        for l in 0...8 {
            b += #"<w:lvl w:ilvl="\#(l)"><w:start w:val="1"/><w:numFmt w:val="\#(fmts[l % 3])"/><w:lvlText w:val="%\#(l + 1)."/>"#
            b += #"<w:lvlJc w:val="left"/><w:pPr><w:ind w:left="\#(720 * (l + 1))" w:hanging="360"/></w:pPr></w:lvl>"#
        }
        b += #"</w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>"#
        for (i, s) in st.nums.enumerated() {
            b += #"<w:num w:numId="\#(i + 2)"><w:abstractNumId w:val="1"/><w:lvlOverride w:ilvl="0"><w:startOverride w:val="\#(s)"/></w:lvlOverride></w:num>"#
        }
        return b + "</w:numbering>"
    }

    static func styles() -> String {
        func h(_ n: Int, _ sz: Int) -> String {
            #"<w:style w:type="paragraph" w:styleId="Heading\#(n)"><w:name w:val="heading \#(n)"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>"#
                + #"<w:pPr><w:keepNext/><w:spacing w:before="\#(n == 1 ? 360 : 240)" w:after="120"/><w:outlineLvl w:val="\#(n - 1)"/></w:pPr><w:rPr><w:b/><w:sz w:val="\#(sz)"/></w:rPr></w:style>"#
        }
        var s = xmlHead + #"<w:styles xmlns:w=""# + W + #""><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri" w:eastAsia="Calibri"/>"#
        s += #"<w:sz w:val="22"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>"#
        s += #"<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>"#
        s += h(1, 36) + h(2, 30) + h(3, 26) + h(4, 24) + h(5, 22) + h(6, 22)
        s += #"<w:style w:type="paragraph" w:styleId="ListParagraph"><w:name w:val="List Paragraph"/><w:basedOn w:val="Normal"/><w:qFormat/></w:style>"#
        s += #"<w:style w:type="paragraph" w:styleId="Code"><w:name w:val="Code"/><w:basedOn w:val="Normal"/><w:rPr><w:rFonts w:ascii="Consolas" w:hAnsi="Consolas" w:cs="Consolas"/><w:sz w:val="20"/></w:rPr></w:style></w:styles>"#
        return s
    }

    static func build(_ note: String, _ title: String, _ lang: String = "en") -> Data {
        let st = St()
        let body = blocks(MdDoc.parse(note), st, 0, "")
        var doc = xmlHead + #"<w:document xmlns:w=""# + W + #"" xmlns:r=""# + R + #""><w:body>"# + body
        doc += #"<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="708" w:footer="708" w:gutter="0"/></w:sectPr></w:body></w:document>"#
        let relNs = #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">"#
        var rels = xmlHead + relNs
        rels += #"<Relationship Id="rId1" Type=""# + R + #"/styles" Target="styles.xml"/><Relationship Id="rId2" Type=""# + R + #"/numbering" Target="numbering.xml"/>"#
        for (i, u) in st.rels.enumerated() {
            rels += #"<Relationship Id="rIdL\#(i + 1)" Type=""# + R + #"/hyperlink" Target=""# + esc(u) + #"" TargetMode="External"/>"#
        }
        rels += "</Relationships>"
        var ct = xmlHead + #"<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>"#
        ct += #"<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>"#
        ct += #"<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/><Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/></Types>"#
        var root = xmlHead + relNs + #"<Relationship Id="rId1" Type=""# + R + #"/officeDocument" Target="word/document.xml"/>"#
        root += #"<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/></Relationships>"#
        var core = xmlHead + #"<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/">"#
        core += "<dc:title>" + esc(title) + "</dc:title><dc:language>" + esc(lang) + "</dc:language></cp:coreProperties>"
        return Zip.store([Zip.text("[Content_Types].xml", ct), Zip.text("_rels/.rels", root), Zip.text("word/document.xml", doc), Zip.text("word/styles.xml", styles()),
                          Zip.text("word/numbering.xml", numbering(st)), Zip.text("word/_rels/document.xml.rels", rels), Zip.text("docProps/core.xml", core)])
    }
}
