import Foundation

/// 文中引用和參考文獻清單。
///
/// 內文寫法：
///
///     [@wang2024]                 →（王小明，2024）、(Wang, 2024)
///     [@wang2024, p. 5]           → 加上頁碼
///     [@wang2024; @smith2020]     → 一次引用好幾篇
///     @wang2024                   → 王小明（2024）、Wang (2024)，放在句子裡當主詞
///     [-@wang2024]                → 只寫年份
///
/// 英文文獻用 APA 第 7 版，中文文獻用 APA 中文版的寫法（全形標點、作者用頓號分開、「等人」）。
public enum Cite {

    public static func hasCJK(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x3400...0x9FFF).contains(Int($0.value)) || (0xF900...0xFAFF).contains(Int($0.value)) || (0x20000...0x2FFFF).contains(Int($0.value)) }
    }

    static func isKeyChar(_ c: Character) -> Bool {
        c.isASCII && (c.isLetter || c.isNumber || "_-:.".contains(c))
    }

    static func cleanDOI(_ raw: String) -> String {
        var d = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for p in ["https://doi.org/", "http://doi.org/", "https://dx.doi.org/", "http://dx.doi.org/", "doi.org/", "doi:", "DOI:", "DOI "] where d.hasPrefix(p) {
            d = String(d.dropFirst(p.count)).trimmingCharacters(in: .whitespaces)
        }
        return d
    }

    /// 寫進參考文獻前，把會被當成斜體記號的 * 跳脫
    static func esc(_ s: String) -> String { s.replacingOccurrences(of: "*", with: "\\*") }

    static func endWithPeriod(_ s: String, chinese: Bool) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard let last = t.last else { return t }
        if ".?!。？！".contains(last) { return t }
        return t + (chinese ? "。" : ".")
    }

    /// 專有名詞：轉成句首大寫時保留大寫
    static let properNouns: Set<String> = [
        "english", "chinese", "mandarin", "taiwan", "taiwanese", "china", "japan", "japanese", "korea", "korean",
        "america", "american", "europe", "european", "asia", "asian", "africa", "african", "australia", "british",
        "britain", "canada", "canadian", "germany", "german", "french", "france", "spanish", "india", "indian",
        "hong", "kong", "singapore", "covid-19", "covid", "sars-cov-2", "chatgpt", "google", "microsoft", "facebook",
        "twitter", "youtube", "python", "bayesian", "markov", "gaussian", "newton", "piaget", "vygotsky", "i",
    ]

    /// APA 要求文章和書的標題用句首大寫：「Becoming a Self-Regulated Learner: An Overview」→「Becoming a self-regulated learner: An overview」。
    /// 只在標題看起來是每個字都大寫時才改；縮寫（AI）、大小寫混合的字（iPad、McDonald）和常見專有名詞保留。
    public static func sentenceCase(_ title: String) -> String {
        let words = title.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        let long = words.filter { $0.count > 3 && $0.first?.isLetter == true }
        guard long.count >= 2 else { return title }
        let capped = long.filter { $0.first?.isUppercase == true }.count
        guard Double(capped) / Double(long.count) >= 0.6 else { return title }
        var out: [String] = []
        var capNext = true
        for w in words {
            let parts = w.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
            var newParts: [String] = []
            for (pi, p) in parts.enumerated() {
                let letters = p.filter { $0.isLetter }
                let keep = letters.count >= 2 && (letters == letters.uppercased() || letters.dropFirst().contains { $0.isUppercase })
                let bare = p.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
                if keep || properNouns.contains(bare) || properNouns.contains(w.lowercased().trimmingCharacters(in: CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: "-")).inverted)) {
                    newParts.append(p)
                } else if capNext && pi == 0 {
                    newParts.append(p.prefix(1).uppercased() + p.dropFirst().lowercased())
                } else {
                    newParts.append(p.lowercased())
                }
            }
            let nw = newParts.joined(separator: "-")
            out.append(nw)
            if !w.isEmpty { capNext = [":", "?", "!", "—", "."].contains { w.hasSuffix($0) } || w == "—" || w == "–" }
        }
        return out.joined(separator: " ")
    }

    // MARK: 姓名

    /// 「Hsiao-Ming」→「H.-M.」、「John Paul」→「J. P.」
    static func initials(_ given: String) -> String {
        given.split(separator: " ").map { word -> String in
            word.split(separator: "-", omittingEmptySubsequences: true).compactMap { part -> String? in
                let p = part.trimmingCharacters(in: CharacterSet(charactersIn: "."))
                guard let f = p.first else { return nil }
                // 已經是縮寫（例如 "B.J."）
                if p.count <= 2 && p.uppercased() == p { return p.map { "\($0)." }.joined(separator: " ") }
                return "\(f)."
            }.joined(separator: "-")
        }.joined(separator: " ")
    }

    /// 參考文獻裡的作者：英文「Smith, J., & Lee, K.」，中文「王小明、李大華」
    static func bibAuthors(_ people: [Person], chinese: Bool) -> String {
        if chinese {
            let names = people.map { $0.isChinese ? $0.displayName : apaName($0) }
            if names.count > 20 { return names.prefix(19).joined(separator: "、") + "……" + names.last! }
            return names.joined(separator: "、")
        }
        let names = people.map(apaName)
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]), & \(names[1])"
        case 3...20: return names.dropLast().joined(separator: ", ") + ", & " + names.last!
        default: return names.prefix(19).joined(separator: ", ") + ", . . . " + names.last!
        }
    }

    static func apaName(_ p: Person) -> String {
        if !p.literal.isEmpty { return p.literal }
        if p.isChinese { return p.family + p.given }
        let ini = initials(p.given)
        return ini.isEmpty ? p.family : "\(p.family), \(ini)"
    }

    /// 編者：英文「J. Smith & K. Lee (Eds.)」，中文「陳大文（主編）」
    static func bibEditors(_ people: [Person], chinese: Bool) -> String {
        if chinese {
            return people.map { $0.isChinese ? $0.displayName : editorName($0) }.joined(separator: "、") + "（主編）"
        }
        let names = people.map(editorName)
        let joined: String
        switch names.count {
        case 1: joined = names[0]
        case 2: joined = "\(names[0]) & \(names[1])"
        default: joined = names.dropLast().joined(separator: ", ") + ", & " + names.last!
        }
        return joined + (names.count > 1 ? " (Eds.)" : " (Ed.)")
    }

    static func editorName(_ p: Person) -> String {
        if !p.literal.isEmpty { return p.literal }
        if p.isChinese { return p.family + p.given }
        let ini = initials(p.given)
        return ini.isEmpty ? p.family : "\(ini) \(p.family)"
    }

    // MARK: 文中引用的作者部分

    /// 文中引用的作者：「Smith」「Smith & Lee」「Smith et al.」「王小明、李大華」「王小明等人」
    static func citeAuthors(_ s: Source, narrative: Bool) -> String {
        let a = s.authors
        let zh = s.isChinese
        if a.isEmpty {
            // 沒有作者：用標題前幾個字
            let words = s.title.split(separator: " ")
            let short = zh ? String(s.title.prefix(12)) : words.prefix(4).joined(separator: " ")
            let italic = [.book, .report, .web, .thesis].contains(s.type)
            if zh { return italic ? "《\(short)》" : "〈\(short)〉" }
            return italic ? "*\(esc(short))*" : "“\(short)”"
        }
        if zh {
            switch a.count {
            case 1: return a[0].shortName
            case 2: return "\(a[0].shortName)、\(a[1].shortName)"
            default: return "\(a[0].shortName)等人"
            }
        }
        switch a.count {
        case 1: return a[0].shortName
        case 2: return "\(a[0].shortName) \(narrative ? "and" : "&") \(a[1].shortName)"
        default: return "\(a[0].shortName) et al."
        }
    }

    // MARK: 參考文獻一筆

    /// 一筆參考文獻，用 *…* 標出斜體。suffix 是同一作者同一年的 a、b。
    public static func reference(_ s: Source, yearSuffix: String = "") -> String {
        s.isChinese ? referenceZh(s, yearSuffix: yearSuffix) : referenceEn(s, yearSuffix: yearSuffix)
    }

    static func doiOrURL(_ s: Source) -> String {
        if !s.cleanDOI.isEmpty { return "https://doi.org/\(s.cleanDOI)" }
        return s.url
    }

    static func referenceEn(_ s: Source, yearSuffix: String) -> String {
        let year = (s.year.isEmpty ? "n.d." : s.year) + (s.year.isEmpty && !yearSuffix.isEmpty ? "-" : "") + yearSuffix
        let title = esc(s.title.trimmingCharacters(in: .whitespaces))
        let italicTitle: Bool = [.book, .thesis, .report, .web].contains(s.type)
        let titlePart = italicTitle ? "*\(title)*" : title
        var parts: [String] = []
        let authors = bibAuthors(s.authors, chinese: false)
        var titleUsed = false
        if authors.isEmpty {
            // 沒有作者：標題移到最前面
            parts.append(endWithPeriod(edPart(s, titlePart), chinese: false))
            parts.append("(\(year)).")
            titleUsed = true
        } else {
            parts.append(endWithPeriod(authors, chinese: false))
            parts.append("(\(year)).")
        }
        let container = esc(s.container)
        switch s.type {
        case .article:
            if !titleUsed { parts.append(endWithPeriod(title, chinese: false)) }
            var src = ""
            if !container.isEmpty {
                src = "*\(container)"
                if !s.volume.isEmpty { src += ", \(s.volume)*" } else { src += "*" }
                if !s.issue.isEmpty { src += "(\(s.issue))" }
                if !s.pages.isEmpty { src += ", \(s.pages.replacingOccurrences(of: "-", with: "–"))" }
                parts.append(endWithPeriod(src, chinese: false))
            }
        case .book, .report:
            if !titleUsed { parts.append(endWithPeriod(edPart(s, titlePart), chinese: false)) }
            if !s.publisher.isEmpty, s.publisher != authors.trimmingCharacters(in: CharacterSet(charactersIn: ".")) {
                parts.append(endWithPeriod(esc(s.publisher), chinese: false))
            }
        case .chapter:
            if !titleUsed { parts.append(endWithPeriod(title, chinese: false)) }
            var inPart = "In "
            if !s.editors.isEmpty { inPart += bibEditors(s.editors, chinese: false) + ", " }
            inPart += container.isEmpty ? "" : "*\(container)*"
            var paren: [String] = []
            if !s.edition.isEmpty { paren.append(editionText(s.edition)) }
            if !s.pages.isEmpty { paren.append("pp. \(s.pages.replacingOccurrences(of: "-", with: "–"))") }
            if !paren.isEmpty { inPart += " (\(paren.joined(separator: ", ")))" }
            parts.append(endWithPeriod(inPart, chinese: false))
            if !s.publisher.isEmpty { parts.append(endWithPeriod(esc(s.publisher), chinese: false)) }
        case .thesis:
            let genre = s.genre.isEmpty ? "Master's thesis" : s.genre
            let note = "[\(genre)\(s.publisher.isEmpty ? "" : ", \(esc(s.publisher))")]"
            parts.append(titleUsed ? note + "." : "\(titlePart) \(note).")
        case .conference:
            if !titleUsed { parts.append(endWithPeriod(title, chinese: false)) }
            if !container.isEmpty {
                var inPart = "In "
                if !s.editors.isEmpty { inPart += bibEditors(s.editors, chinese: false) + ", " }
                inPart += "*\(container)*"
                if !s.pages.isEmpty { inPart += " (pp. \(s.pages.replacingOccurrences(of: "-", with: "–")))" }
                parts.append(endWithPeriod(inPart, chinese: false))
            }
            if !s.publisher.isEmpty { parts.append(endWithPeriod(esc(s.publisher), chinese: false)) }
        case .web:
            if !titleUsed { parts.append(endWithPeriod(titlePart, chinese: false)) }
            if !container.isEmpty, container != authors { parts.append(endWithPeriod(container, chinese: false)) }
        }
        let link = doiOrURL(s)
        if !link.isEmpty { parts.append(link) }
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func edPart(_ s: Source, _ title: String) -> String {
        guard !s.edition.isEmpty, [.book, .report].contains(s.type) else { return title }
        return "\(title) (\(editionText(s.edition)))"
    }

    static func editionText(_ e: String) -> String {
        let t = e.trimmingCharacters(in: .whitespaces)
        if t.lowercased().contains("ed") { return t }
        guard let n = Int(t.filter { $0.isNumber }) else { return t }
        let suffix: String
        switch (n % 100, n % 10) {
        case (11...13, _): suffix = "th"
        case (_, 1): suffix = "st"
        case (_, 2): suffix = "nd"
        case (_, 3): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix) ed."
    }

    /// 中文文獻：中文字沒有斜體，照臺灣常見的 APA 中文寫法，書名、期刊名和卷數用粗體
    static func referenceZh(_ s: Source, yearSuffix: String) -> String {
        let year = (s.year.isEmpty ? "無日期" : s.year) + yearSuffix
        let title = esc(s.title.trimmingCharacters(in: .whitespaces))
        let italicTitle: Bool = [.book, .thesis, .report, .web].contains(s.type)
        var titlePart = italicTitle ? "**\(title)**" : title
        if !s.edition.isEmpty, [.book, .report].contains(s.type) {
            let ed = s.edition.contains("版") ? s.edition : "第\(s.edition.filter { $0.isNumber })版"
            titlePart += "（\(ed)）"
        }
        let authors = bibAuthors(s.authors, chinese: true)
        var out = ""
        var titleUsed = false
        if authors.isEmpty {
            out = "\(titlePart)（\(year)）。"
            titleUsed = true
        } else {
            out = "\(authors)（\(year)）。"
        }
        let container = esc(s.container)
        switch s.type {
        case .article:
            if !titleUsed { out += endWithPeriod(title, chinese: true) }
            if !container.isEmpty {
                var src = "**\(container)"
                src += s.volume.isEmpty ? "**" : "，\(s.volume)**"
                if !s.issue.isEmpty { src += "（\(s.issue)）" }
                if !s.pages.isEmpty { src += "，\(s.pages.replacingOccurrences(of: "–", with: "-"))" }
                out += src + "。"
            }
        case .book, .report:
            if !titleUsed { out += endWithPeriod(titlePart, chinese: true) }
            if !s.publisher.isEmpty { out += esc(s.publisher) + "。" }
        case .chapter:
            if !titleUsed { out += endWithPeriod(title, chinese: true) }
            var inPart = "載於"
            if !s.editors.isEmpty { inPart += bibEditors(s.editors, chinese: true) + "，" }
            if !container.isEmpty { inPart += "**\(container)**" }
            if !s.pages.isEmpty { inPart += "（頁\(s.pages.replacingOccurrences(of: "–", with: "-"))）" }
            out += inPart + "。"
            if !s.publisher.isEmpty { out += esc(s.publisher) + "。" }
        case .thesis:
            let genre = s.genre.isEmpty ? "碩士論文" : s.genre
            let note = "〔\(genre)\(s.publisher.isEmpty ? "" : "，\(esc(s.publisher))")〕"
            out += (titleUsed ? note : titlePart + note) + "。"
        case .conference:
            if !titleUsed { out += endWithPeriod(title, chinese: true) }
            if !container.isEmpty {
                var inPart = "載於"
                if !s.editors.isEmpty { inPart += bibEditors(s.editors, chinese: true) + "，" }
                inPart += "**\(container)**"
                if !s.pages.isEmpty { inPart += "（頁\(s.pages.replacingOccurrences(of: "–", with: "-"))）" }
                out += inPart + "。"
            }
            if !s.publisher.isEmpty { out += esc(s.publisher) + "。" }
        case .web:
            if !titleUsed { out += endWithPeriod(titlePart, chinese: true) }
            if !container.isEmpty { out += container + "。" }
        }
        let link = doiOrURL(s)
        if !link.isEmpty { out += link }
        return out
    }
}

// MARK: - 把內文的引用換成文字，並產生參考文獻

public struct CitationResult {
    /// 內文、附錄、摘要裡的 [@…] 都換成引用文字之後的文件；references 已加入產生出來的參考文獻
    public var document: ThesisDocument
    /// 寫了但文獻庫裡找不到的代號
    public var missingKeys: [String]
    /// 內文引用到的文獻代號（照第一次出現的順序）
    public var citedKeys: [String]
}

public enum Citations {

    struct Cluster {
        var range: NSRange
        var items: [(key: String, locator: String, suppressAuthor: Bool)]
        var narrative: Bool
    }

    static let bracketPattern = try! NSRegularExpression(pattern: "\\[(-?@[^\\[\\]\\n]*?)\\]")
    static let narrativePattern = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9_\\[\\-@.])@([A-Za-z0-9_][A-Za-z0-9_:.\\-]*)")

    /// 找出文字裡的引用
    static func clusters(in text: String, keys: Set<String>) -> [Cluster] {
        let ns = text as NSString
        var out: [Cluster] = []
        var covered: [NSRange] = []
        for m in bracketPattern.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let inner = ns.substring(with: m.range(at: 1))
            var items: [(String, String, Bool)] = []
            var ok = true
            for part in inner.components(separatedBy: CharacterSet(charactersIn: ";；")) {
                var p = part.trimmingCharacters(in: .whitespaces)
                var suppress = false
                if p.hasPrefix("-@") { suppress = true; p.removeFirst() }
                guard p.hasPrefix("@") else { ok = false; break }
                p.removeFirst()
                var key = ""
                var idx = p.startIndex
                while idx < p.endIndex, Cite.isKeyChar(p[idx]) { key.append(p[idx]); idx = p.index(after: idx) }
                while let l = key.last, ".:-".contains(l) { key.removeLast() }
                let rest = p.dropFirst(key.count).trimmingCharacters(in: CharacterSet(charactersIn: " ,，"))
                guard !key.isEmpty else { ok = false; break }
                items.append((key, rest, suppress))
            }
            if ok, !items.isEmpty {
                out.append(Cluster(range: m.range, items: items.map { (key: $0.0, locator: $0.1, suppressAuthor: $0.2) }, narrative: false))
                covered.append(m.range)
            }
        }
        for m in narrativePattern.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if covered.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) { continue }
            var key = ns.substring(with: m.range(at: 1))
            var len = m.range.length
            while let l = key.last, ".:-".contains(l), !keys.contains(key) { key.removeLast(); len -= 1 }
            // 句子裡的 @ 只有在文獻庫有這個代號時才算引用，免得把 email 之類的誤當引用
            guard keys.contains(key) else { continue }
            out.append(Cluster(range: NSRange(location: m.range.location, length: len),
                               items: [(key: key, locator: "", suppressAuthor: false)], narrative: true))
        }
        return out.sorted { $0.range.location < $1.range.location }
    }

    /// 所有寫了引用的地方（內文、附錄、摘要、誌謝）
    static func citedTexts(_ doc: ThesisDocument) -> [String] {
        [doc.abstractZh, doc.abstractEn, doc.acknowledgments, doc.body, doc.appendix]
    }

    /// 內文引用到的代號，照第一次出現的順序
    public static func citedKeys(in doc: ThesisDocument) -> [String] {
        let keys = Set(doc.sources.map { $0.key })
        var seen: [String] = []
        for t in citedTexts(doc) {
            for c in clusters(in: t, keys: keys) { for it in c.items where !seen.contains(it.key) { seen.append(it.key) } }
        }
        return seen
    }

    /// 同一位作者同一年有好幾篇時，在年份後面加 a、b
    static func yearSuffixes(_ sources: [Source]) -> [String: String] {
        var groups: [String: [Source]] = [:]
        for s in sources {
            let g = Cite.citeAuthors(s, narrative: false) + "|" + s.year
            groups[g, default: []].append(s)
        }
        var out: [String: String] = [:]
        for (_, list) in groups where list.count > 1 {
            let sorted = list.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            for (i, s) in sorted.enumerated() {
                out[s.key] = String(Character(UnicodeScalar(UInt8(97 + min(i, 25)))))
            }
        }
        return out
    }

    /// 文中引用的文字
    static func render(_ c: Cluster, lib: [String: Source], suffix: [String: String], chineseDoc: Bool) -> String? {
        let sources = c.items.compactMap { lib[$0.key] }
        guard sources.count == c.items.count else { return nil }
        func year(_ s: Source) -> String {
            let y = s.year.isEmpty ? (s.isChinese ? "無日期" : "n.d.") : s.year
            return y + (s.year.isEmpty && !(suffix[s.key] ?? "").isEmpty ? "-" : "") + (suffix[s.key] ?? "")
        }
        if c.narrative, let s = sources.first {
            let name = Cite.citeAuthors(s, narrative: true)
            return s.isChinese ? "\(name)（\(year(s))）" : "\(name) (\(year(s)))"
        }
        // 括號內：中文論文、而且引用裡有中文文獻時用全形括號和「；」；每一筆裡面依那筆文獻的語言用「，」或「, 」
        let fullWidth = chineseDoc && sources.contains { $0.isChinese }
        var entries: [(author: String, text: String, zh: Bool)] = []
        for (it, s) in zip(c.items, sources) {
            let name = Cite.citeAuthors(s, narrative: false)
            let inner = s.isChinese ? "，" : ", "
            var y = year(s)
            if !it.locator.isEmpty { y += inner + it.locator }
            entries.append((it.suppressAuthor ? "" : name, y, s.isChinese))
        }
        // 多篇時依作者排序（APA），中文論文中文在前；同一作者合併年份：(Smith, 2019, 2020)
        if entries.count > 1 {
            let loc = Locale(identifier: "zh_Hant_TW@collation=stroke")
            entries.sort { a, b in
                if a.zh != b.zh { return chineseDoc ? a.zh : b.zh }
                if a.author == b.author { return a.text < b.text }
                return a.author.compare(b.author, options: [.caseInsensitive], range: nil, locale: loc) == .orderedAscending
            }
        }
        var merged: [(author: String, years: [String], zh: Bool)] = []
        for e in entries {
            if let last = merged.last, last.author == e.author, !e.author.isEmpty { merged[merged.count - 1].years.append(e.text) }
            else { merged.append((e.author, [e.text], e.zh)) }
        }
        let parts = merged.map { m -> String in
            let sep = m.zh ? "，" : ", "
            let ys = m.years.joined(separator: sep)
            return m.author.isEmpty ? ys : m.author + sep + ys
        }
        let inner = parts.joined(separator: fullWidth ? "；" : "; ")
        return fullWidth ? "（\(inner)）" : "(\(inner))"
    }

    /// 把引用換成文字，並把用到的文獻排成參考文獻加進 references。
    public static func resolve(_ doc: ThesisDocument) -> CitationResult {
        var out = doc
        guard !doc.sources.isEmpty || doc.citedTextContainsMarker else {
            return CitationResult(document: doc, missingKeys: [], citedKeys: [])
        }
        let lib = Dictionary(doc.sources.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let cited = citedKeys(in: doc)
        let missing = cited.filter { lib[$0] == nil }
        let citedExisting = cited.filter { lib[$0] != nil }
        // 有引用就只列引用到的；一篇都沒引用就整個文獻庫都列出來
        let listed: [Source] = citedExisting.isEmpty ? doc.sources : doc.sources.filter { citedExisting.contains($0.key) }
        let suffix = yearSuffixes(listed)
        let chineseDoc = doc.template.isChinese

        func replace(_ text: String) -> String {
            let cs = clusters(in: text, keys: Set(lib.keys))
            guard !cs.isEmpty else { return text }
            let ns = NSMutableString(string: text)
            for c in cs.reversed() {
                guard let r = render(c, lib: lib, suffix: suffix, chineseDoc: chineseDoc) else { continue }
                var range = c.range
                // 全形括號前後不要留半形空格（「有限 [@lin2023]。」→「有限（林美玲等人，2023）。」）
                if r.hasPrefix("（"), range.location > 0, ns.character(at: range.location - 1) == 32 {
                    range.location -= 1; range.length += 1
                }
                let end = NSMaxRange(range)
                if r.hasSuffix("）"), end + 1 < ns.length, ns.character(at: end) == 32,
                   Cite.hasCJK(ns.substring(with: NSRange(location: end + 1, length: 1))) {
                    range.length += 1
                }
                ns.replaceCharacters(in: range, with: r)
            }
            return ns as String
        }
        out.abstractZh = replace(doc.abstractZh)
        out.abstractEn = replace(doc.abstractEn)
        out.acknowledgments = replace(doc.acknowledgments)
        out.body = replace(doc.body)
        out.appendix = replace(doc.appendix)

        let generated = listed.map { Cite.reference($0, yearSuffix: suffix[$0.key] ?? "") }
        let manual = doc.references.trimmingCharacters(in: .whitespacesAndNewlines)
        out.references = (generated + (manual.isEmpty ? [] : [manual])).joined(separator: "\n")
        return CitationResult(document: out, missingKeys: missing, citedKeys: citedExisting)
    }
}

extension ThesisDocument {
    /// 文字裡有沒有 [@ 這種引用記號（文獻庫是空的也要回報找不到）
    var citedTextContainsMarker: Bool {
        Citations.citedTexts(self).contains { $0.contains("[@") || $0.contains("[-@") }
    }
}
