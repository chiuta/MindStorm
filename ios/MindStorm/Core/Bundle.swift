import Foundation

/// Arhivă ZIP fără compresie (metoda „stored"): destul pentru câteva fișiere text, fără dependențe.
enum Zip {
    private static let table: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in data { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }

    private static func le16(_ v: UInt16) -> Data { Data([UInt8(v & 0xFF), UInt8(v >> 8)]) }
    private static func le32(_ v: UInt32) -> Data { Data([UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)]) }

    static func build(_ files: [(String, Data)], now: Date = Date()) -> Data {
        let cal = Calendar(identifier: .gregorian)
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
        let hr: Int = c.hour ?? 0
        let mi: Int = c.minute ?? 0
        let se: Int = c.second ?? 0
        let yr: Int = max((c.year ?? 1980) - 1980, 0)
        let mo: Int = c.month ?? 1
        let dy: Int = c.day ?? 1
        let time = UInt16((hr << 11) | (mi << 5) | (se / 2))
        let date = UInt16((yr << 9) | (mo << 5) | dy)
        var out = Data()
        var central = Data()
        for (name, data) in files {
            let nameData = Data(name.utf8)
            let crc = crc32(data)
            let offset = UInt32(out.count)
            out += le32(0x04034b50) + le16(20) + le16(0x0800) + le16(0) + le16(time) + le16(date)
            out += le32(crc) + le32(UInt32(data.count)) + le32(UInt32(data.count)) + le16(UInt16(nameData.count)) + le16(0)
            out += nameData + data
            central += le32(0x02014b50) + le16(20) + le16(20) + le16(0x0800) + le16(0) + le16(time) + le16(date)
            central += le32(crc) + le32(UInt32(data.count)) + le32(UInt32(data.count)) + le16(UInt16(nameData.count))
            central += le16(0) + le16(0) + le16(0) + le16(0) + le32(0) + le32(offset) + nameData
        }
        let cdOffset = UInt32(out.count)
        out += central
        out += le32(0x06054b50) + le16(0) + le16(0) + le16(UInt16(files.count)) + le16(UInt16(files.count))
        out += le32(UInt32(central.count)) + le32(cdOffset) + le16(0)
        return out
    }
}

/// Pachetul pentru CartaColibri — același conținut ca pe Android (folder de Markdown + `cartacolibri-export.json`).
enum CartaBundle {
    struct Bundle { var folder: String; var reportPath: String; var files: [(String, Data)] }

    static func build(_ s: Session, _ labels: ReportLabels = ReportLabels(), libraryPath: String = "", now: Int64 = Util.nowMs()) -> Bundle {
        let folder = "mindstorm/\(Util.isoDate(s.createdAt))-\(Util.slug(s.title))-\(s.id.prefix(4))"
        let reportPath = "\(folder)/report.md"
        let md = Data(Report.markdown(s, labels, now: now).utf8)

        var prefix = libraryPath.trimmingCharacters(in: .whitespaces)
        while prefix.hasSuffix("/") || prefix.hasSuffix("\\") { prefix.removeLast() }
        var itemPath = reportPath
        if !prefix.isEmpty {
            let sep = (prefix.contains("\\") && !prefix.contains("/")) ? "\\" : "/"
            itemPath = prefix + sep + reportPath.replacingOccurrences(of: "/", with: sep)
        }
        let first = Report.summaryLine(s, labels)
        let item: [String: Any] = [
            "path": itemPath, "title": s.title, "ext": "md", "size": md.count, "loc": "", "snippet": first,
            "tags": Report.tags(s), "starred": s.notes.contains { $0.starred }, "note": first,
        ]
        let export: [String: Any] = ["format": "cartacolibri-export", "version": 1, "created": Util.isoDateTime(now), "items": [item]]
        let exportData = (try? JSONSerialization.data(withJSONObject: export, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
        let readme = """
        MINDSTORM -> CartaColibri

        1. Copy the folder "mindstorm" into a folder that CartaColibri indexes
           (or: cartacolibri add <folder-containing-mindstorm>).
        2. Index it:           cartacolibri index
        3. Bring in the tags:  cartacolibri import-json cartacolibri-export.json
           (set "Library folder path" in MINDSTORM so the paths match your computer).

        The report is plain Markdown: \(folder)/report.md
        Written text is the record; audio is not part of this bundle.

        """
        return Bundle(folder: folder, reportPath: reportPath, files: [
            (reportPath, md),
            ("\(folder)/.mindstorm/session.json", SessionJson.toJson(s)),
            ("cartacolibri-export.json", exportData),
            ("README-CartaColibri.txt", Data(readme.utf8)),
        ])
    }

    static func zip(_ b: Bundle) -> Data { Zip.build(b.files) }
}
