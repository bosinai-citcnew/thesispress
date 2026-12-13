import Foundation

/// 一段文字裡的一小段，可以是粗體或斜體
public struct Run: Equatable {
    public var text: String
    public var bold: Bool
    public var italic: Bool
    public init(_ text: String, bold: Bool = false, italic: Bool = false) {
        self.text = text; self.bold = bold; self.italic = italic
    }
}

/// 內文的一個區塊
public enum Block: Equatable {
    case heading(level: Int, text: String)
    case paragraph([Run])
    case listItem(marker: String, runs: [Run])
    case quote([Run])
    case figure(asset: String, caption: String)
    case table(caption: String, rows: [[String]])
    case pageBreak
}

/// 內文標記：工具列的按鈕會幫使用者插入這些，使用者不用自己記。
///
///     # 章標題              ## 節標題            ### 小節            #### 第四層
///     [圖] 圖片名稱 | 圖說    [表] 表名稱（下一行開始用 | 分欄）
///     - 項目符號            1. 編號項目           > 引文              [換頁]
///     **粗體**  *斜體*
///
/// 一般文字每一行就是一段（和 Word 一樣），不用空行分段。
public enum Markup {

    public static func parse(_ text: String) -> [Block] {
        var blocks: [Block] = []
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var i = 0
        while i < lines.count {
            let raw = lines[i]
            let line = raw.trimmingCharacters(in: .whitespaces)
            i += 1
            if line.isEmpty { continue }

            if let (level, title) = heading(line) {
                blocks.append(.heading(level: level, text: title))
                continue
            }
            if isPageBreak(line) {
                blocks.append(.pageBreak)
                continue
            }
            if let fig = figure(line) {
                blocks.append(.figure(asset: fig.0, caption: fig.1))
                continue
            }
            // [表] 表名稱，接著用 | 分欄的幾行
            if let caption = tableCaption(line) {
                var rows: [[String]] = []
                while i < lines.count, isTableRow(lines[i]) {
                    if let r = tableRow(lines[i]) { rows.append(r) }
                    i += 1
                }
                blocks.append(.table(caption: caption, rows: rows))
                continue
            }
            // 沒有 [表] 開頭、直接貼上的 Markdown 表格
            if isTableRow(raw) && line.hasPrefix("|") {
                var rows: [[String]] = []
                if let r = tableRow(raw) { rows.append(r) }
                while i < lines.count, isTableRow(lines[i]) {
                    if let r = tableRow(lines[i]) { rows.append(r) }
                    i += 1
                }
                blocks.append(.table(caption: "", rows: rows))
                continue
            }
            if line.hasPrefix("> ") || line.hasPrefix("＞") {
                let rest = line.hasPrefix("> ") ? String(line.dropFirst(2)) : String(line.dropFirst(1))
                blocks.append(.quote(inline(rest.trimmingCharacters(in: .whitespaces))))
                continue
            }
            if let (marker, rest) = listItem(line) {
                blocks.append(.listItem(marker: marker, runs: inline(rest)))
                continue
            }
            blocks.append(.paragraph(inline(line)))
        }
        return blocks
    }

    static func heading(_ line: String) -> (Int, String)? {
        guard line.hasPrefix("#") else { return nil }
        var level = 0
        for ch in line { if ch == "#" { level += 1 } else { break } }
        guard level >= 1, level <= 6 else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first == " " || rest.first == "　" else { return nil }
        let title = rest.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "　")))
        guard !title.isEmpty else { return nil }
        return (min(level, 4), title)
    }

    static func isPageBreak(_ line: String) -> Bool {
        let l = line.lowercased()
        return l == "[換頁]" || l == "[分頁]" || l == "[pagebreak]" || l == "[page break]" || l == "\u{0C}"
    }

    /// `[圖] 名稱 | 圖說`、`[Figure] 名稱 | caption`、`![圖說](名稱)`
    static func figure(_ line: String) -> (String, String)? {
        for tag in ["[圖]", "[figure]", "[Figure]", "[FIGURE]"] where line.hasPrefix(tag) {
            let rest = line.dropFirst(tag.count).trimmingCharacters(in: .whitespaces)
            let parts = rest.components(separatedBy: "|")
            let name = parts[0].trimmingCharacters(in: .whitespaces)
            let caption = parts.count > 1 ? parts[1...].joined(separator: "|").trimmingCharacters(in: .whitespaces) : ""
            return (name, caption)
        }
        if line.hasPrefix("!["), let close = line.range(of: "]("), line.hasSuffix(")") {
            let caption = String(line[line.index(line.startIndex, offsetBy: 2)..<close.lowerBound])
            let name = String(line[close.upperBound..<line.index(before: line.endIndex)])
            return (name.trimmingCharacters(in: .whitespaces), caption)
        }
        return nil
    }

    static func tableCaption(_ line: String) -> String? {
        for tag in ["[表]", "[table]", "[Table]", "[TABLE]"] where line.hasPrefix(tag) {
            return line.dropFirst(tag.count).trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    static func isTableRow(_ raw: String) -> Bool {
        let l = raw.trimmingCharacters(in: .whitespaces)
        return !l.isEmpty && (l.contains("|") || l.contains("｜"))
    }

    /// 一行表格。Markdown 的分隔線（|---|---|）回傳 nil。
    static func tableRow(_ raw: String) -> [String]? {
        var l = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "｜", with: "|")
        if l.hasPrefix("|") { l.removeFirst() }
        if l.hasSuffix("|") { l.removeLast() }
        let cells = l.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        let isRule = cells.allSatisfy { c in !c.isEmpty && c.allSatisfy { "-:= ".contains($0) } }
        return isRule ? nil : cells
    }

    static func listItem(_ line: String) -> (String, String)? {
        for b in ["- ", "* ", "• ", "・"] where line.hasPrefix(b) {
            return ("•", String(line.dropFirst(b.count)).trimmingCharacters(in: .whitespaces))
        }
        // 1. 2) （1）
        var digits = ""
        var idx = line.startIndex
        while idx < line.endIndex, line[idx].isASCII, line[idx].isNumber { digits.append(line[idx]); idx = line.index(after: idx) }
        if !digits.isEmpty, digits.count <= 3, idx < line.endIndex, line[idx] == "." || line[idx] == ")" {
            let after = line.index(after: idx)
            if after < line.endIndex, line[after] == " " {
                return ("\(digits).", String(line[after...]).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }

    /// **粗體**、*斜體*、***粗斜體***
    public static func inline(_ s: String) -> [Run] {
        var runs: [Run] = []
        var bold = false, italic = false
        var buf = ""
        let chars = Array(s)
        var i = 0
        func flush() { if !buf.isEmpty { runs.append(Run(buf, bold: bold, italic: italic)); buf = "" } }
        while i < chars.count {
            if chars[i] == "\\", i + 1 < chars.count, chars[i + 1] == "*" {
                buf.append("*"); i += 2; continue
            }
            if chars[i] == "*" {
                var n = 0
                while i + n < chars.count, chars[i + n] == "*" { n += 1 }
                // 只有成對出現時才當成格式，單獨一個 * 照原樣顯示
                let marker = String(repeating: "*", count: n)
                let rest = String(chars[(i + n)...])
                let closes = rest.contains(marker)
                if (n >= 2 && (bold || closes)) || (n == 1 && (italic || closes)) || (n >= 3 && ((bold && italic) || closes)) {
                    flush()
                    if n >= 3 { bold.toggle(); italic.toggle() }
                    else if n == 2 { bold.toggle() }
                    else { italic.toggle() }
                    i += n
                    continue
                }
                buf.append(contentsOf: marker); i += n; continue
            }
            buf.append(chars[i]); i += 1
        }
        flush()
        return runs.isEmpty ? [Run("")] : runs
    }

    /// 只要文字，不要格式
    public static func plain(_ runs: [Run]) -> String { runs.map { $0.text }.joined() }

    /// 把一般文字（貼上或從 Word 匯入）中常見的標題寫法，轉成標記。例如「第一章 緒論」→「# 緒論」。
    public static func guessHeadings(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        return lines.map { raw -> String in
            var l = raw.trimmingCharacters(in: .whitespaces)
            // 整行粗體（很多 Word 檔用粗體當標題）先拿掉 ** 再判斷
            if l.count > 4, l.hasPrefix("**"), l.hasSuffix("**") {
                let inner = String(l.dropFirst(2).dropLast(2))
                if !inner.contains("**") { l = inner.trimmingCharacters(in: .whitespaces) }
            }
            guard !l.isEmpty, !l.hasPrefix("#"), l.count <= 40 else { return raw }
            if let t = strip(l, pattern: "^第[一二三四五六七八九十百零〇0-9]+章[\\s　:：、]*") { return "# " + t }
            if let t = strip(l, pattern: "^第[一二三四五六七八九十百零〇0-9]+節[\\s　:：、]*") { return "## " + t }
            if let t = strip(l, pattern: "^(?i:chapter)\\s+[0-9IVX]+[\\s.:：]*") { return "# " + t }
            if let t = strip(l, pattern: "^[0-9]+\\.[0-9]+\\.[0-9]+\\s+") { return "### " + t }
            if let t = strip(l, pattern: "^[0-9]+\\.[0-9]+\\s+") { return "## " + t }
            return raw
        }.joined(separator: "\n")
    }

    static func strip(_ s: String, pattern: String) -> String? {
        guard let r = s.range(of: pattern, options: .regularExpression) else { return nil }
        let rest = s[r.upperBound...].trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : rest
    }
}
