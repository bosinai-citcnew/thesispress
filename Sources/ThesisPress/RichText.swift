import AppKit
import ThesisCore

/// 把有格式的文字（從 Word、Google 文件、網頁複製或匯入的）轉成內文標記：
/// 大字或整行粗體的短句變成標題，粗體斜體保留，項目清單和表格也轉過來。
enum RichText {

    /// 剪貼簿上如果是有格式的文字，轉成標記；純文字就回傳 nil（照一般方式貼上）
    static func markup(from pb: NSPasteboard) -> String? {
        var attr: NSAttributedString?
        if let d = pb.data(forType: .rtf) {
            attr = NSAttributedString(rtf: d, documentAttributes: nil)
        } else if let d = pb.data(forType: .rtfd) {
            attr = NSAttributedString(rtfd: d, documentAttributes: nil)
        } else if let d = pb.data(forType: .html) {
            attr = NSAttributedString(html: d, documentAttributes: nil)
        }
        guard let a = attr, a.length > 0 else { return nil }
        return Markup.guessHeadings(markup(a))
    }

    static func isBold(_ f: NSFont?) -> Bool {
        guard let f = f else { return false }
        if f.fontDescriptor.symbolicTraits.contains(.bold) { return true }
        let w = (f.fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any])?[.weight] as? CGFloat ?? 0
        return w >= 0.3
    }

    static func isItalic(_ f: NSFont?) -> Bool {
        f?.fontDescriptor.symbolicTraits.contains(.italic) ?? false
    }

    static func markup(_ a: NSAttributedString) -> String {
        let ns = a.string as NSString
        let full = NSRange(location: 0, length: ns.length)

        // 內文字級：出現最多的字級
        var sizeCount: [CGFloat: Int] = [:]
        a.enumerateAttribute(.font, in: full) { v, r, _ in
            let s = ((v as? NSFont)?.pointSize ?? 12).rounded()
            let text = ns.substring(with: r).trimmingCharacters(in: .whitespacesAndNewlines)
            sizeCount[s, default: 0] += text.count
        }
        let bodySize = sizeCount.max { $0.value < $1.value }?.key ?? 12

        struct Para { var text: String; var size: CGFloat; var allBold: Bool; var list: NSTextList?; var cell: NSTextTableBlock? }
        var paras: [Para] = []
        ns.enumerateSubstrings(in: full, options: [.byParagraphs]) { _, range, _, _ in
            guard range.length > 0 else { paras.append(Para(text: "", size: bodySize, allBold: false, list: nil, cell: nil)); return }
            var out = ""
            var maxSize: CGFloat = 0
            var boldChars = 0, totalChars = 0
            a.enumerateAttributes(in: range) { attrs, r, _ in
                var t = ns.substring(with: r).replacingOccurrences(of: "\u{2028}", with: " ")
                    .replacingOccurrences(of: "\u{FFFC}", with: "")
                let font = attrs[.font] as? NSFont
                let core = t.trimmingCharacters(in: .whitespaces)
                if !core.isEmpty {
                    maxSize = max(maxSize, (font?.pointSize ?? bodySize).rounded())
                    totalChars += core.count
                    if isBold(font) { boldChars += core.count }
                }
                t = t.replacingOccurrences(of: "*", with: "\\*")
                let b = isBold(font), i = isItalic(font)
                if !core.isEmpty, b || i {
                    // 記號要貼著文字，前後空白放外面
                    let lead = String(t.prefix { $0 == " " })
                    let trail = String(t.reversed().prefix { $0 == " " })
                    let mark = b && i ? "***" : (b ? "**" : "*")
                    out += lead + mark + core.replacingOccurrences(of: "*", with: "\\*").replacingOccurrences(of: "\\\\*", with: "\\*") + mark + trail
                } else {
                    out += t
                }
            }
            let style = a.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle
            let cell = style?.textBlocks.last as? NSTextTableBlock
            paras.append(Para(text: out.trimmingCharacters(in: .whitespaces), size: maxSize == 0 ? bodySize : maxSize,
                              allBold: totalChars > 0 && boldChars == totalChars, list: style?.textLists.last, cell: cell))
        }

        // 比內文大的字級，由大到小對應第 1、2、3 層標題
        let bigger = Set(paras.filter { $0.size >= bodySize + 2 && !$0.text.isEmpty && $0.cell == nil }.map { $0.size }).sorted(by: >)
        var lines: [String] = []
        var listCounters: [ObjectIdentifier: Int] = [:]
        var row: [String] = []
        var currentTable: NSTextTable?
        var currentRow = -1

        func flushRow() {
            if !row.isEmpty { lines.append("| " + row.joined(separator: " | ") + " |") }
            row = []
        }

        for p in paras {
            if let c = p.cell {
                if c.table !== currentTable { flushRow(); currentTable = c.table; currentRow = c.startingRow }
                if c.startingRow != currentRow { flushRow(); currentRow = c.startingRow }
                row.append(stripMarks(p.text).replacingOccurrences(of: "|", with: "／"))
                continue
            }
            if currentTable != nil { flushRow(); currentTable = nil; currentRow = -1 }
            let t = p.text
            if t.isEmpty { continue }
            if let idx = bigger.firstIndex(of: p.size), stripMarks(t).count <= 60 {
                lines.append(String(repeating: "#", count: min(idx + 1, 3)) + " " + stripMarks(t))
                continue
            }
            if let list = p.list {
                let id = ObjectIdentifier(list)
                let n = (listCounters[id] ?? 0) + 1
                listCounters[id] = n
                let ordered = list.markerFormat.rawValue.contains("decimal") || list.markerFormat.rawValue.contains("roman") || list.markerFormat.rawValue.contains("alpha")
                // HTML 轉過來時項目符號常常已經在文字裡（「•	」「1.	」），去掉
                let clean = t.replacingOccurrences(of: "^\\t?([•◦▪■●○‣·-]|[0-9a-zA-Z]{1,3}[.)])\\t", with: "", options: .regularExpression)
                lines.append((ordered ? "\(n). " : "- ") + clean)
                continue
            }
            lines.append(t)
        }
        flushRow()
        return lines.joined(separator: "\n")
    }

    /// 標題裡不需要粗體記號
    static func stripMarks(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "\\*", with: "\u{0}")
        t = t.replacingOccurrences(of: "*", with: "")
        return t.replacingOccurrences(of: "\u{0}", with: "*").trimmingCharacters(in: .whitespaces)
    }
}
