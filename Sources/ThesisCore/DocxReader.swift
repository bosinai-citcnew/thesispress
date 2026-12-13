import Foundation

/// 從 Word 檔（也包括 Google 文件下載成的 .docx）讀出內文，轉成本程式的標記。
public struct DocxImport {
    public var body: String
    /// 圖片：名稱 → 內容
    public var images: [String: Data]
    /// 文件裡標成「標題（Title）」樣式的那一行，通常就是論文題目
    public var title: String?
}

public enum DocxReader {

    /// inflate：解開 ZIP 裡壓縮過的資料（App 提供，用系統的解壓功能）
    public static func read(_ data: Data, imagePrefix: String = "img", inflate: (Data, Int) -> Data?) -> DocxImport? {
        guard let zip = ZipReader(data), let doc = zip.read("word/document.xml", inflate: inflate) else { return nil }
        let styles = zip.read("word/styles.xml", inflate: inflate).map(parseStyles) ?? [:]
        let rels = zip.read("word/_rels/document.xml.rels", inflate: inflate).map(parseRels) ?? [:]

        let p = DocParser(styles: styles)
        let xml = XMLParser(data: doc)
        xml.delegate = p
        xml.parse()

        var images: [String: Data] = [:]
        var lines: [String] = []
        var title: String?
        var n = 0
        let els = p.elements
        var i = 0
        while i < els.count {
            let e = els[i]
            switch e {
            case .title(let s):
                if title == nil { title = s } else { lines.append(s) }
            case .heading(let level, let s):
                lines.append(String(repeating: "#", count: max(1, min(level, 4))) + " " + s)
            case .paragraph(let s, let list):
                if list { lines.append("- " + s) } else { lines.append(s) }
            case .image(let rid):
                guard let target = rels[rid] else { break }
                let path = target.hasPrefix("/") ? String(target.dropFirst()) : "word/" + target
                guard let img = zip.read(path, inflate: inflate) else { break }
                n += 1
                let ext = (target as NSString).pathExtension.lowercased()
                let name = "\(imagePrefix)\(n).\(ext.isEmpty ? "png" : ext)"
                images[name] = img
                // 下一段如果是「圖 1-1 xxx」，就拿來當圖說
                var caption = ""
                if i + 1 < els.count, case .paragraph(let next, false) = els[i + 1], let c = captionText(next, figure: true) {
                    caption = c; i += 1
                }
                lines.append("[圖] \(name) | \(caption)")
            case .table(let rows):
                var caption = ""
                // 前一段如果是「表 1-1 xxx」，拿來當表名稱
                if let last = lines.last, let c = captionText(last, figure: false) {
                    caption = c; lines.removeLast()
                }
                lines.append("[表] \(caption)")
                for r in rows { lines.append(r.map { $0.replacingOccurrences(of: "|", with: "／") }.joined(separator: " | ")) }
                lines.append("")
            }
            i += 1
        }
        // 多餘的空行收起來
        var out: [String] = []
        for l in lines {
            if l.trimmingCharacters(in: .whitespaces).isEmpty, out.last?.isEmpty ?? true { continue }
            out.append(l)
        }
        return DocxImport(body: out.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines),
                          images: images, title: title)
    }

    /// 「圖 1-1　研究架構」→「研究架構」
    static func captionText(_ s: String, figure: Bool) -> String? {
        let pattern = figure ? "^(圖|Figure|Fig\\.)\\s*[0-9]+([-.．][0-9]+)?[\\s　:：.．]*" : "^(表|Table)\\s*[0-9]+([-.．][0-9]+)?[\\s　:：.．]*"
        guard let r = s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return s[r.upperBound...].trimmingCharacters(in: .whitespaces)
    }

    // MARK: 樣式與關聯

    struct StyleInfo { var name: String; var outline: Int?; var basedOn: String? }

    /// styleId → 標題層級（1～4）。0 代表「Title」樣式。
    static func parseStyles(_ d: Data) -> [String: Int] {
        final class P: NSObject, XMLParserDelegate {
            var infos: [String: StyleInfo] = [:]
            var cur: String?
            var inPPr = false
            func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String] = [:]) {
                switch e {
                case "w:style":
                    cur = a["w:styleId"]
                    if let c = cur { infos[c] = StyleInfo(name: "", outline: nil, basedOn: nil) }
                case "w:name": if let c = cur { infos[c]?.name = (a["w:val"] ?? "").lowercased() }
                case "w:basedOn": if let c = cur { infos[c]?.basedOn = a["w:val"] }
                case "w:outlineLvl": if let c = cur, let v = Int(a["w:val"] ?? "") { infos[c]?.outline = v }
                default: break
                }
            }
            func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
                if e == "w:style" { cur = nil }
            }
        }
        let p = P()
        let x = XMLParser(data: d)
        x.delegate = p
        x.parse()
        var out: [String: Int] = [:]
        for (id, info) in p.infos {
            if info.name == "title" { out[id] = 0; continue }
            if info.name.hasPrefix("heading "), let n = Int(info.name.dropFirst(8)) { out[id] = n; continue }
            if let o = info.outline, o < 9 { out[id] = o + 1; continue }
            // 承襲標題樣式的自訂樣式
            var b = info.basedOn, depth = 0
            while let bid = b, depth < 5, let bi = p.infos[bid] {
                if bi.name.hasPrefix("heading "), let n = Int(bi.name.dropFirst(8)) { out[id] = n; break }
                b = bi.basedOn; depth += 1
            }
        }
        return out
    }

    static func parseRels(_ d: Data) -> [String: String] {
        final class P: NSObject, XMLParserDelegate {
            var map: [String: String] = [:]
            func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String] = [:]) {
                if e == "Relationship", let id = a["Id"], let t = a["Target"] { map[id] = t }
            }
        }
        let p = P()
        let x = XMLParser(data: d)
        x.delegate = p
        x.parse()
        return p.map
    }

    enum Element {
        case title(String)
        case heading(Int, String)
        case paragraph(String, list: Bool)
        case image(String)
        case table([[String]])
    }

    final class DocParser: NSObject, XMLParserDelegate {
        let styles: [String: Int]
        var elements: [Element] = []

        var inPara = false
        var styleLevel: Int?
        var outline: Int?
        var isList = false
        var text = ""
        var inText = false
        var bold = false, italic = false, inRPr = false
        var images: [String] = []

        var tableDepth = 0
        var rows: [[String]] = []
        var row: [String] = []
        var cell = ""

        init(styles: [String: Int]) { self.styles = styles }

        func parser(_ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String] = [:]) {
            switch e {
            case "w:tbl":
                tableDepth += 1
                if tableDepth == 1 { rows = [] }
            case "w:tr": if tableDepth == 1 { row = [] }
            case "w:tc": if tableDepth == 1 { cell = "" }
            case "w:p":
                inPara = true; styleLevel = nil; outline = nil; isList = false; text = ""; images = []
            case "w:pStyle":
                if let v = a["w:val"], let l = styles[v] { styleLevel = l }
            case "w:outlineLvl":
                if let v = Int(a["w:val"] ?? ""), v < 9 { outline = v + 1 }
            case "w:numPr": isList = true
            case "w:rPr": inRPr = true; bold = false; italic = false
            case "w:b": if inRPr { bold = !["0", "false"].contains(a["w:val"] ?? "") }
            case "w:i": if inRPr { italic = !["0", "false"].contains(a["w:val"] ?? "") }
            case "w:r": bold = false; italic = false
            case "w:t": inText = true; pending = ""
            case "w:tab": text += "\t"
            case "w:br", "w:cr": if a["w:type"] != "page" { text += " " }
            case "a:blip": if let r = a["r:embed"] { images.append(r) }
            case "v:imagedata": if let r = a["r:id"] { images.append(r) }
            default: break
            }
        }

        var pending = ""

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inText { pending += string }
        }

        func parser(_ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
            switch e {
            case "w:t":
                inText = false
                if !pending.isEmpty {
                    let escaped = pending.replacingOccurrences(of: "*", with: "\\*")
                    let lead = String(escaped.prefix { $0 == " " })
                    let trail = String(escaped.reversed().prefix { $0 == " " })
                    let core = escaped.trimmingCharacters(in: .whitespaces)
                    if core.isEmpty { text += escaped }
                    else if bold && italic { text += lead + "***" + core + "***" + trail }
                    else if bold { text += lead + "**" + core + "**" + trail }
                    else if italic { text += lead + "*" + core + "*" + trail }
                    else { text += escaped }
                }
                pending = ""
            case "w:rPr": inRPr = false
            case "w:p":
                inPara = false
                let s = text.replacingOccurrences(of: "\t", with: " ").trimmingCharacters(in: .whitespaces)
                if tableDepth > 0 {
                    cell += (cell.isEmpty || s.isEmpty ? "" : " ") + s
                    return
                }
                for r in images { elements.append(.image(r)) }
                guard !s.isEmpty else { return }
                let level = styleLevel ?? outline
                if level == 0 { elements.append(.title(stripFormatting(s))) }
                else if let l = level, l >= 1, l <= 4 { elements.append(.heading(l, stripFormatting(s))) }
                else { elements.append(.paragraph(s, list: isList)) }
            case "w:tc": if tableDepth == 1 { row.append(cell) }
            case "w:tr": if tableDepth == 1 { rows.append(row) }
            case "w:tbl":
                if tableDepth == 1, !rows.isEmpty { elements.append(.table(rows)) }
                tableDepth -= 1
            default: break
            }
        }

        func stripFormatting(_ s: String) -> String {
            s.replacingOccurrences(of: "***", with: "").replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "\\*", with: "\u{1}").replacingOccurrences(of: "*", with: "")
                .replacingOccurrences(of: "\u{1}", with: "*")
        }
    }
}
