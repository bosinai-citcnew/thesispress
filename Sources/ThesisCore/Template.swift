import Foundation

public enum TemplateID {
    public static let zhThesis = "zh-thesis"
    public static let zhArticle = "zh-article"
    public static let enThesis = "en-thesis"
    public static let enAPA = "en-apa"
    public static let all = [zhThesis, zhArticle, enThesis, enAPA]
}

/// 整份文件的編排方式
public enum DocLayout: String, Codable {
    /// 學位論文：封面、前置頁（羅馬數字頁碼）、每章換頁、正文阿拉伯數字頁碼
    case thesis
    /// 期刊／研討會：標題、作者、摘要接著正文，章節不換頁
    case article
    /// APA 第 7 版投稿稿件：標題頁、摘要頁、正文、參考文獻各自換頁，頁碼在右上角
    case apaManuscript
}

public enum DocLanguage: String, Codable { case zh, en }

public enum HeadingNumbering: String, Codable {
    /// 第一章、第一節、一、（一）
    case chineseThesis
    /// 壹、一、（一）、1.
    case chineseArticle
    /// Chapter 1、1.1、1.1.1
    case decimal
    /// 不編號（APA）
    case none
}

public enum TextAlign: String, Codable { case left, center, justified }

public enum CJKFontKind: String, Codable {
    /// 標楷體
    case kai
    /// 細明體／宋體
    case ming
}

public enum PageNumberPosition: String, Codable { case bottomCenter, topRight }

public struct HeadingStyle: Equatable {
    public var size: Double
    public var bold: Bool
    public var italic: Bool
    public var align: TextAlign
    /// 單位：點
    public var spaceBefore: Double
    public var spaceAfter: Double

    public init(size: Double, bold: Bool = true, italic: Bool = false, align: TextAlign = .left,
                spaceBefore: Double = 12, spaceAfter: Double = 6) {
        self.size = size; self.bold = bold; self.italic = italic; self.align = align
        self.spaceBefore = spaceBefore; self.spaceAfter = spaceAfter
    }
}

public struct TemplateLabels: Equatable {
    public var abstractZh = "摘要"
    public var abstractEn = "Abstract"
    public var keywordsZh = "關鍵詞："
    public var keywordsEn = "Keywords: "
    public var toc = "目錄"
    public var lof = "圖目錄"
    public var lot = "表目錄"
    public var acknowledgments = "誌謝"
    public var references = "參考文獻"
    public var appendix = "附錄"
    public var figure = "圖"
    public var table = "表"
}

public struct ThesisTemplate: Equatable {
    public var id: String
    public var name: String
    public var summary: String
    public var language: DocLanguage
    public var layout: DocLayout
    public var paper: String
    public var pageWidth: Double      // 點（1/72 英吋）
    public var pageHeight: Double
    public var marginTop: Double
    public var marginBottom: Double
    public var marginLeft: Double
    public var marginRight: Double
    public var bodySize: Double
    /// 行距倍數：1.5 倍、2 倍
    public var lineSpacing: Double
    /// 段落首行縮排，以內文字的大小為單位（中文 2 字）
    public var firstLineIndentEm: Double
    public var paragraphSpacing: Double
    public var latinFont: String
    public var cjkFont: CJKFontKind
    public var bodyAlign: TextAlign
    /// 四層標題的樣式
    public var headings: [HeadingStyle]
    public var numbering: HeadingNumbering
    /// 學位論文：每一章從新的一頁開始
    public var chapterNewPage: Bool
    public var pageNumbers: PageNumberPosition
    public var labels: TemplateLabels
    /// 參考文獻依筆畫／字母排序
    public var sortReferences: Bool

    public var textWidth: Double { pageWidth - marginLeft - marginRight }
    public var textHeight: Double { pageHeight - marginTop - marginBottom }

    public static let cm = 72.0 / 2.54
    public static let a4 = (w: 595.28, h: 841.89)
    public static let letter = (w: 612.0, h: 792.0)

    public static var all: [ThesisTemplate] { TemplateID.all.map { with(id: $0) } }

    public static func with(id: String) -> ThesisTemplate {
        switch id {
        case TemplateID.zhArticle: return zhArticle
        case TemplateID.enThesis: return enThesis
        case TemplateID.enAPA: return enAPA
        default: return zhThesis
        }
    }

    // MARK: - 四種內建範本

    /// 台灣大學院校常見的碩博士論文格式
    public static var zhThesis: ThesisTemplate {
        ThesisTemplate(
            id: TemplateID.zhThesis, name: "中文碩博士論文",
            summary: "A4、標楷體與 Times New Roman、12 點、1.5 倍行距，「第一章／第一節」，封面、摘要、目錄、圖表目錄齊全。",
            language: .zh, layout: .thesis, paper: "A4",
            pageWidth: a4.w, pageHeight: a4.h,
            marginTop: 2.5 * cm, marginBottom: 2.5 * cm, marginLeft: 3.0 * cm, marginRight: 2.5 * cm,
            bodySize: 12, lineSpacing: 1.5, firstLineIndentEm: 2, paragraphSpacing: 0,
            latinFont: "Times New Roman", cjkFont: .kai, bodyAlign: .justified,
            headings: [
                HeadingStyle(size: 18, align: .center, spaceBefore: 0, spaceAfter: 24),
                HeadingStyle(size: 16, spaceBefore: 18, spaceAfter: 12),
                HeadingStyle(size: 14, spaceBefore: 12, spaceAfter: 6),
                HeadingStyle(size: 12, spaceBefore: 6, spaceAfter: 6)
            ],
            numbering: .chineseThesis, chapterNewPage: true, pageNumbers: .bottomCenter,
            labels: TemplateLabels(), sortReferences: true)
    }

    /// 中文期刊／研討會論文
    public static var zhArticle: ThesisTemplate {
        ThesisTemplate(
            id: TemplateID.zhArticle, name: "中文期刊／研討會論文",
            summary: "A4、單欄、標楷體與 Times New Roman、12 點、單行間距，「壹、一、（一）」，中英文摘要接著正文。",
            language: .zh, layout: .article, paper: "A4",
            pageWidth: a4.w, pageHeight: a4.h,
            marginTop: 2.54 * cm, marginBottom: 2.54 * cm, marginLeft: 2.54 * cm, marginRight: 2.54 * cm,
            bodySize: 12, lineSpacing: 1.2, firstLineIndentEm: 2, paragraphSpacing: 6,
            latinFont: "Times New Roman", cjkFont: .kai, bodyAlign: .justified,
            headings: [
                HeadingStyle(size: 14, align: .left, spaceBefore: 18, spaceAfter: 8),
                HeadingStyle(size: 12, spaceBefore: 12, spaceAfter: 6),
                HeadingStyle(size: 12, spaceBefore: 8, spaceAfter: 4),
                HeadingStyle(size: 12, bold: false, spaceBefore: 6, spaceAfter: 4)
            ],
            numbering: .chineseArticle, chapterNewPage: false, pageNumbers: .bottomCenter,
            labels: TemplateLabels(), sortReferences: true)
    }

    /// 英文碩博士論文（APA 第 7 版）
    public static var enThesis: ThesisTemplate {
        var labels = TemplateLabels()
        labels.toc = "Table of Contents"
        labels.lof = "List of Figures"
        labels.lot = "List of Tables"
        labels.acknowledgments = "Acknowledgments"
        labels.references = "References"
        labels.appendix = "Appendix"
        labels.figure = "Figure"
        labels.table = "Table"
        labels.abstractZh = "摘要"
        return ThesisTemplate(
            id: TemplateID.enThesis, name: "英文學位論文（APA 7）",
            summary: "A4、Times New Roman 12 點、2 倍行距、Chapter 1／1.1，參考文獻依 APA 第 7 版。",
            language: .en, layout: .thesis, paper: "A4",
            pageWidth: a4.w, pageHeight: a4.h,
            marginTop: 2.54 * cm, marginBottom: 2.54 * cm, marginLeft: 3.0 * cm, marginRight: 2.54 * cm,
            bodySize: 12, lineSpacing: 2.0, firstLineIndentEm: 3, paragraphSpacing: 0,
            latinFont: "Times New Roman", cjkFont: .ming, bodyAlign: .left,
            headings: [
                HeadingStyle(size: 16, align: .center, spaceBefore: 0, spaceAfter: 24),
                HeadingStyle(size: 13, spaceBefore: 12, spaceAfter: 6),
                HeadingStyle(size: 12, spaceBefore: 8, spaceAfter: 4),
                HeadingStyle(size: 12, italic: true, spaceBefore: 6, spaceAfter: 4)
            ],
            numbering: .decimal, chapterNewPage: true, pageNumbers: .bottomCenter,
            labels: labels, sortReferences: true)
    }

    /// 英文期刊稿件（APA 第 7 版投稿格式）
    public static var enAPA: ThesisTemplate {
        var labels = TemplateLabels()
        labels.toc = "Contents"
        labels.lof = "Figures"
        labels.lot = "Tables"
        labels.acknowledgments = "Author Note"
        labels.references = "References"
        labels.appendix = "Appendix"
        labels.figure = "Figure"
        labels.table = "Table"
        return ThesisTemplate(
            id: TemplateID.enAPA, name: "英文期刊稿件（APA 7）",
            summary: "Letter、Times New Roman 12 點、2 倍行距、四邊 1 英吋，標題頁、摘要頁、APA 標題層級，頁碼在右上角。",
            language: .en, layout: .apaManuscript, paper: "Letter",
            pageWidth: letter.w, pageHeight: letter.h,
            marginTop: 72, marginBottom: 72, marginLeft: 72, marginRight: 72,
            bodySize: 12, lineSpacing: 2.0, firstLineIndentEm: 3, paragraphSpacing: 0,
            latinFont: "Times New Roman", cjkFont: .ming, bodyAlign: .left,
            headings: [
                HeadingStyle(size: 12, align: .center, spaceBefore: 0, spaceAfter: 0),
                HeadingStyle(size: 12, spaceBefore: 0, spaceAfter: 0),
                HeadingStyle(size: 12, italic: true, spaceBefore: 0, spaceAfter: 0),
                HeadingStyle(size: 12, spaceBefore: 0, spaceAfter: 0)
            ],
            numbering: .none, chapterNewPage: false, pageNumbers: .topRight,
            labels: labels, sortReferences: true)
    }

    /// 套用「進階」裡的設定
    public func applying(_ o: StyleOverrides) -> ThesisTemplate {
        var t = self
        if let v = o.bodySize, v >= 8, v <= 20 {
            let ratio = v / t.bodySize
            t.bodySize = v
            t.headings = t.headings.map { var h = $0; h.size = (h.size * ratio * 2).rounded() / 2; return h }
        }
        if let v = o.lineSpacing, v >= 1, v <= 3 { t.lineSpacing = v }
        if let p = o.paper {
            if p == "Letter" { t.paper = "Letter"; t.pageWidth = ThesisTemplate.letter.w; t.pageHeight = ThesisTemplate.letter.h }
            if p == "A4" { t.paper = "A4"; t.pageWidth = ThesisTemplate.a4.w; t.pageHeight = ThesisTemplate.a4.h }
        }
        func m(_ v: Double?) -> Double? { guard let v = v, v >= 0.5, v <= 6 else { return nil }; return v * ThesisTemplate.cm }
        if let v = m(o.marginTopCM) { t.marginTop = v }
        if let v = m(o.marginBottomCM) { t.marginBottom = v }
        if let v = m(o.marginLeftCM) { t.marginLeft = v }
        if let v = m(o.marginRightCM) { t.marginRight = v }
        if let v = o.sortReferences { t.sortReferences = v }
        return t
    }

    // MARK: - 編號

    /// 標題前面的編號，例如「第一章　」「1.1 」。counters 是各層目前的號碼（從 1 開始）。
    public func headingPrefix(level: Int, counters: [Int]) -> String {
        func c(_ i: Int) -> Int { i < counters.count ? max(counters[i], 1) : 1 }
        switch numbering {
        case .none:
            return ""
        case .chineseThesis:
            switch level {
            case 1: return "第\(ChineseNumber.string(c(0)))章　"
            case 2: return "第\(ChineseNumber.string(c(1)))節　"
            case 3: return "\(ChineseNumber.string(c(2)))、"
            default: return "（\(ChineseNumber.string(c(3)))）"
            }
        case .chineseArticle:
            switch level {
            case 1: return "\(ChineseNumber.formal(c(0)))、"
            case 2: return "\(ChineseNumber.string(c(1)))、"
            case 3: return "（\(ChineseNumber.string(c(2)))）"
            default: return "\(c(3)). "
            }
        case .decimal:
            let parts = (0..<min(level, 4)).map { String(c($0)) }
            if level == 1 { return "Chapter \(c(0))  " }
            return parts.joined(separator: ".") + "  "
        }
    }

    /// 圖表編號，例如「圖 1-1」「Figure 1.2」「Figure 3」
    public func captionNumber(chapter: Int, index: Int, overall: Int) -> String {
        switch (layout, numbering) {
        case (.thesis, .chineseThesis): return "\(max(chapter, 1))-\(index)"
        case (.thesis, _): return "\(max(chapter, 1)).\(index)"
        default: return "\(overall)"
        }
    }

    public var isChinese: Bool { language == .zh }
}

/// 中文數字（論文編號用）
public enum ChineseNumber {
    static let digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
    static let formalDigits = ["零", "壹", "貳", "參", "肆", "伍", "陸", "柒", "捌", "玖"]

    /// 1 → 一、10 → 十、12 → 十二、20 → 二十、105 → 一百零五
    public static func string(_ n: Int) -> String { convert(n, digits, "十", "百") }
    /// 1 → 壹、10 → 拾
    public static func formal(_ n: Int) -> String { convert(n, formalDigits, "拾", "佰") }

    static func convert(_ n: Int, _ d: [String], _ ten: String, _ hundred: String) -> String {
        guard n > 0 else { return d[0] }
        if n >= 1000 { return String(n) }
        var s = ""
        let h = n / 100, t = (n / 10) % 10, u = n % 10
        if h > 0 { s += d[h] + hundred }
        if t > 0 {
            if !(h == 0 && t == 1) { s += d[t] }
            s += ten
        } else if h > 0 && u > 0 {
            s += d[0]
        }
        if u > 0 { s += d[u] }
        return s
    }
}
