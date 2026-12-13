import Foundation

/// 「像不像 AI 寫的」粗略分析。
///
/// 沒有任何方法能確定一段文字是不是 AI 寫的，這裡只看幾個 AI 文字常見的特徵，
/// 給一個 0～100 的「AI 風格指標」、理由和修改建議。完全離線計算。
public struct AIStyleReport: Equatable {
    public enum Level: String { case low = "低", medium = "中", high = "偏高", unknown = "無法判斷" }

    public struct Phrase: Equatable { public var text: String; public var count: Int }
    public struct ParagraphScore: Equatable { public var index: Int; public var excerpt: String; public var score: Int }

    public var score: Int
    public var level: Level
    public var reasons: [String]
    public var suggestions: [String]
    public var phrases: [Phrase]
    /// 分數最高的幾段
    public var paragraphs: [ParagraphScore]
    public var characterCount: Int
}

public enum AIStyle {

    public static let zhPhrases = [
        "值得注意的是", "綜上所述", "總而言之", "總的來說", "至關重要", "不可或缺", "扮演著重要的角色", "扮演著關鍵的角色",
        "扮演重要角色", "在當今", "日益", "深入探討", "全面提升", "有效提升", "進一步", "此外", "與此同時",
        "不僅如此", "具有重要意義", "提供了寶貴", "提供了重要", "賦能", "助力", "一方面", "另一方面", "旨在",
        "顯著提升", "多維度", "多元化", "新的視角", "深遠的影響", "不斷發展", "持續發展", "快速發展", "迅速發展",
        "密切相關", "息息相關", "有助於", "奠定了基礎", "提供了參考", "具有一定的", "在一定程度上", "隨著科技",
        "隨著社會", "數位化轉型", "無疑", "毋庸置疑", "關鍵在於", "核心在於", "全方位", "深刻理解", "綜合考量"
    ]

    public static let enPhrases = [
        "delve", "tapestry", "testament to", "in today's", "it is important to note", "it is worth noting",
        "it is crucial to", "furthermore", "moreover", "additionally", "crucial", "pivotal", "landscape",
        "underscore", "foster", "leverage", "robust", "seamless", "holistic", "multifaceted", "navigate",
        "realm", "intricate", "comprehensive", "notably", "in conclusion", "plays a crucial role", "plays a vital role",
        "plays a pivotal role", "shed light", "paving the way", "ever-evolving", "a myriad of", "nuanced",
        "invaluable", "meticulous", "embark", "unlock", "harness", "elevate", "in the realm of", "dynamic"
    ]

    static let zhTransitions = ["此外", "然而", "因此", "首先", "其次", "最後", "總之", "同時", "另外", "再者", "綜上所述", "總而言之"]
    static let enTransitions = ["furthermore", "moreover", "additionally", "however", "in addition", "therefore", "overall", "firstly", "secondly", "finally", "in conclusion"]

    public static func analyze(_ text: String) -> AIStyleReport {
        let clean = text.components(separatedBy: .newlines)
            .filter { l in
                let t = l.trimmingCharacters(in: .whitespaces)
                // 標題、圖、表、參考文獻這些不算
                return !t.isEmpty && !t.hasPrefix("#") && !t.hasPrefix("[圖]") && !t.hasPrefix("[表]") && !t.contains("|")
            }
        let joined = clean.joined(separator: "\n")
        let chars = joined.filter { !$0.isWhitespace }.count
        guard chars >= 200 else {
            return AIStyleReport(score: 0, level: .unknown, reasons: ["文字太少（至少要 200 字），無法判斷。"],
                                 suggestions: [], phrases: [], paragraphs: [], characterCount: chars)
        }
        let s = signals(joined)
        var reasons: [String] = []
        var suggestions: [String] = []

        if s.phraseDensity >= 3 {
            let top = s.phrases.prefix(5).map { "「\($0.text)」\($0.count) 次" }.joined(separator: "、")
            reasons.append("常見的 AI 套話比較多，每千字約 \(String(format: "%.1f", s.phraseDensity)) 個：\(top)。")
            suggestions.append("把套話換成具體的說法：與其說「扮演著重要的角色」，不如直接寫它做了什麼、影響了多少。")
        }
        if s.sentences >= 8 && s.lengthCV < 0.4 {
            reasons.append("句子長短很平均（變化係數 \(String(format: "%.2f", s.lengthCV))）。人寫的文章通常長句短句交錯。")
            suggestions.append("適度混用短句和長句，重點句可以寫短一點。")
        }
        if s.transitionRatio >= 0.2 {
            reasons.append("約 \(Int(s.transitionRatio * 100))% 的句子用「此外、然而、因此」這類轉折詞開頭。")
            suggestions.append("減少句首轉折詞，讓段落之間靠內容本身銜接。")
        }
        if s.specificRatio < 0.12 {
            reasons.append("很少出現具體的數字、年份或引用（只有 \(Int(s.specificRatio * 100))% 的句子有）。")
            suggestions.append("加入你自己的資料、樣本數、研究結果和文獻出處，例如「（王小明，2023）」。")
        }
        if s.firstPersonRatio == 0 && s.sentences >= 15 {
            reasons.append("整篇看不到研究者自己的立場或做法（如「本研究」「研究者」「we」）。")
            suggestions.append("寫出你實際怎麼做、為什麼這樣做，這是 AI 很難編出來的部分。")
        }
        if reasons.isEmpty {
            reasons.append("沒有看到明顯的 AI 文字特徵。")
        }
        suggestions.append("這只是粗略的提示，不是判定。學校或期刊若使用偵測工具，結果可能不同。")

        // 逐段打分，找出最需要改寫的段落
        var paras: [AIStyleReport.ParagraphScore] = []
        for (i, p) in clean.enumerated() where p.count >= 60 {
            let ps = signals(p)
            let sc = score(ps, short: true)
            let excerpt = String(p.trimmingCharacters(in: .whitespaces).prefix(40))
            paras.append(AIStyleReport.ParagraphScore(index: i, excerpt: excerpt, score: sc))
        }
        paras.sort { $0.score > $1.score }

        let total = score(s, short: false)
        let level: AIStyleReport.Level = total >= 60 ? .high : (total >= 35 ? .medium : .low)
        return AIStyleReport(score: total, level: level, reasons: reasons, suggestions: suggestions,
                             phrases: s.phrases, paragraphs: Array(paras.prefix(5).filter { $0.score >= 35 }),
                             characterCount: chars)
    }

    struct Signals {
        var phraseDensity: Double      // 每千字幾個套話
        var phrases: [AIStyleReport.Phrase]
        var sentences: Int
        var lengthCV: Double           // 句長的變化係數
        var transitionRatio: Double
        var specificRatio: Double      // 有數字或引用的句子比例
        var firstPersonRatio: Double
    }

    static func signals(_ text: String) -> Signals {
        let lower = text.lowercased()
        var found: [AIStyleReport.Phrase] = []
        for p in zhPhrases + enPhrases {
            let n = count(p, in: lower)
            if n > 0 { found.append(AIStyleReport.Phrase(text: p, count: n)) }
        }
        found.sort { $0.count > $1.count }
        let chars = Double(max(1, text.filter { !$0.isWhitespace }.count))
        // 英文一個字大約算 2 個中文字的份量
        let words = Double(lower.split { !$0.isLetter }.filter { $0.allSatisfy { $0.isASCII } }.count)
        let units = max(1, chars - words * 3 + words * 2) // 把英文字母數換成約略的「字」
        let density = Double(found.reduce(0) { $0 + $1.count }) * 1000 / units

        let sentenceList = splitSentences(text)
        let lengths = sentenceList.map { Double(sentenceLength($0)) }.filter { $0 > 0 }
        let mean: Double = lengths.isEmpty ? 0 : lengths.reduce(0, +) / Double(lengths.count)
        let variance: Double = lengths.isEmpty ? 0 : lengths.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(lengths.count)
        let cv = mean > 0 ? sqrt(variance) / mean : 0

        var trans = 0, specific = 0, firstPerson = 0
        let specificRE = try? NSRegularExpression(pattern: "[0-9０-９]|（[^）]*[0-9]{4}[^）]*）|\\([^)]*[0-9]{4}[^)]*\\)|\\[[0-9]+\\]", options: [])
        for sentence in sentenceList {
            let t = sentence.trimmingCharacters(in: .whitespaces)
            let lt = t.lowercased()
            if zhTransitions.contains(where: { t.hasPrefix($0) }) || enTransitions.contains(where: { lt.hasPrefix($0) }) { trans += 1 }
            if let re = specificRE, re.firstMatch(in: t, options: [], range: NSRange(location: 0, length: (t as NSString).length)) != nil { specific += 1 }
            if ["本研究", "研究者", "筆者", "我們", "本文", "we ", "our ", "this study", "i "].contains(where: { lt.contains($0) }) { firstPerson += 1 }
        }
        let n = Double(max(1, sentenceList.count))
        return Signals(phraseDensity: density, phrases: found, sentences: sentenceList.count, lengthCV: cv,
                       transitionRatio: Double(trans) / n, specificRatio: Double(specific) / n,
                       firstPersonRatio: Double(firstPerson) / n)
    }

    static func score(_ s: Signals, short: Bool) -> Int {
        func ramp(_ v: Double, _ from: Double, _ to: Double) -> Double {
            if from < to { return min(1, max(0, (v - from) / (to - from))) }
            return min(1, max(0, (from - v) / (from - to)))
        }
        let phrase = ramp(s.phraseDensity, 1, 8)
        let uniform = s.sentences >= (short ? 3 : 8) ? ramp(s.lengthCV, 0.6, 0.2) : 0.3
        let trans = ramp(s.transitionRatio, 0.08, 0.35)
        let generic = ramp(s.specificRatio, 0.3, 0.03)
        let total = phrase * 40 + uniform * 25 + trans * 15 + generic * 20
        return Int(total.rounded())
    }

    static func count(_ needle: String, in hay: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        var n = 0
        var r = hay.startIndex..<hay.endIndex
        while let f = hay.range(of: needle, options: [], range: r) {
            n += 1
            r = f.upperBound..<hay.endIndex
        }
        return n
    }

    static func splitSentences(_ text: String) -> [String] {
        var out: [String] = []
        var cur = ""
        let chars = Array(text)
        for (i, c) in chars.enumerated() {
            cur.append(c)
            let isEnd = "。！？!?\n".contains(c) ||
                (c == "." && (i + 1 >= chars.count || chars[i + 1] == " " || chars[i + 1] == "\n"))
            if isEnd {
                if cur.trimmingCharacters(in: .whitespacesAndNewlines).count > 1 { out.append(cur) }
                cur = ""
            }
        }
        if cur.trimmingCharacters(in: .whitespacesAndNewlines).count > 1 { out.append(cur) }
        return out
    }

    /// 中文算字數，英文算單字數 × 2
    static func sentenceLength(_ s: String) -> Int {
        var n = 0
        var inWord = false
        for u in s.unicodeScalars {
            if (0x3400...0x9FFF).contains(Int(u.value)) { n += 1; inWord = false }
            else if CharacterSet.letters.contains(u) { if !inWord { n += 2; inWord = true } }
            else { inWord = false }
        }
        return n
    }
}
