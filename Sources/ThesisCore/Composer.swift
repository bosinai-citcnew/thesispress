import Foundation

/// 頁碼樣式：封面沒有頁碼，前置頁用 i、ii，正文用 1、2
public enum PageNumberStyle: String { case none, roman, arabic }

public enum ListKind: String { case toc, figures, tables }

/// 排好順序、編好號碼的內容。PDF 和 Word 都從這裡畫出來，兩邊的編號才會一樣。
public enum Item: Equatable {
    /// 一行置中或靠左的文字（封面、期刊標題、作者等）
    case line(text: String, size: Double, bold: Bool, italic: Bool, align: TextAlign)
    /// 空白，單位：點
    case spacer(Double)
    /// 標題。text 已含編號；level 0 是前置頁或參考文獻這類不編號但列入目錄的大標題
    case heading(id: String, level: Int, text: String, inTOC: Bool)
    case paragraph(runs: [Run], indent: Bool, align: TextAlign?)
    case listItem(marker: String, runs: [Run])
    case quote(runs: [Run])
    /// label 例如「圖 1-1」，caption 是圖說
    case figure(id: String, asset: String, label: String, caption: String, captionAbove: Bool)
    case table(id: String, label: String, caption: String, rows: [[String]])
    /// 參考文獻：第二行起凸排
    case reference(String)
    case keywords(label: String, text: String)
    /// 目錄、圖目錄、表目錄：排完一次知道頁碼後才填進去
    case list(ListKind)
    case pageBreak
}

/// 一段從新的一頁開始的內容
public struct Flow: Equatable {
    public var name: String
    public var pageNumbers: PageNumberStyle
    /// 從這一段開始頁碼重新從 1 算
    public var restartNumbering: Bool
    public var items: [Item]
    public init(name: String, pageNumbers: PageNumberStyle, restartNumbering: Bool = false, items: [Item]) {
        self.name = name; self.pageNumbers = pageNumbers; self.restartNumbering = restartNumbering; self.items = items
    }
}

/// 目錄的一行
public struct ListEntry: Equatable {
    public var id: String
    public var level: Int
    public var text: String
}

public struct ComposedDocument: Equatable {
    public var template: ThesisTemplate
    public var flows: [Flow]
    public var toc: [ListEntry]
    public var figures: [ListEntry]
    public var tables: [ListEntry]
    /// 內文用到、但找不到的圖片名稱
    public var missingAssets: [String]
    /// 內文寫了 [@代號]、但文獻庫裡沒有的代號
    public var missingCitations: [String] = []
}

public enum Composer {

    public static func compose(_ original: ThesisDocument) -> ComposedDocument {
        // 先把 [@代號] 換成引用文字，並把文獻庫排進參考文獻
        let cited = Citations.resolve(original)
        let doc = cited.document
        let t = doc.template
        var c = Context(t: t, doc: doc)
        switch t.layout {
        case .thesis: c.composeThesis()
        case .article: c.composeArticle()
        case .apaManuscript: c.composeAPA()
        }
        return ComposedDocument(template: t, flows: c.flows, toc: c.toc, figures: c.figures,
                                tables: c.tables, missingAssets: c.missing, missingCitations: cited.missingKeys)
    }

    /// 依範本排序參考文獻：中文在前（依 Unicode 大致為筆畫／部首順序），英文依字母
    public static func sortedReferences(_ refs: [String], template: ThesisTemplate) -> [String] {
        guard template.sortReferences else { return refs }
        func isCJK(_ s: String) -> Bool {
            guard let u = s.unicodeScalars.first(where: { !CharacterSet.whitespacesAndNewlines.contains($0) }) else { return false }
            return (0x3400...0x9FFF).contains(Int(u.value)) || (0xF900...0xFAFF).contains(Int(u.value))
        }
        let zh = refs.filter { isCJK($0) }
        let en = refs.filter { !isCJK($0) }
        let loc = Locale(identifier: "zh_Hant_TW@collation=stroke")
        // 比較時不管斜體記號
        func k(_ s: String) -> String { s.replacingOccurrences(of: "\\*", with: "*").replacingOccurrences(of: "*", with: "") }
        let zhSorted = zh.sorted { k($0).compare(k($1), options: [], range: nil, locale: loc) == .orderedAscending }
        let enSorted = en.sorted { k($0).localizedCaseInsensitiveCompare(k($1)) == .orderedAscending }
        return template.isChinese ? zhSorted + enSorted : enSorted + zhSorted
    }

    struct Context {
        let t: ThesisTemplate
        let doc: ThesisDocument
        var flows: [Flow] = []
        var toc: [ListEntry] = []
        var figures: [ListEntry] = []
        var tables: [ListEntry] = []
        var missing: [String] = []
        var counters = [0, 0, 0, 0]
        var figInChapter = 0, tabInChapter = 0, figTotal = 0, tabTotal = 0
        var nextID = 0

        init(t: ThesisTemplate, doc: ThesisDocument) { self.t = t; self.doc = doc }

        mutating func newID(_ p: String) -> String { nextID += 1; return "\(p)\(nextID)" }

        var m: ThesisMeta { doc.meta }
        var bodySize: Double { t.bodySize }

        func paragraphs(_ text: String, indent: Bool = true) -> [Item] {
            text.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { .paragraph(runs: Markup.inline($0), indent: indent, align: nil) }
        }

        /// 不編號但列入目錄的大標題（摘要、目錄、參考文獻…）
        mutating func frontHeading(_ text: String, inTOC: Bool = true) -> Item {
            let id = newID("h")
            if inTOC { toc.append(ListEntry(id: id, level: 1, text: text)) }
            return .heading(id: id, level: 0, text: text, inTOC: inTOC)
        }

        // MARK: 內文區塊 → 項目

        /// appendixMode：第一層標題寫成「附錄一」「Appendix A」
        mutating func bodyItems(_ blocks: [Block], appendixMode: Bool = false, chapterBreaks: Bool) -> [Item] {
            var items: [Item] = []
            var firstChapter = true
            for b in blocks {
                switch b {
                case .heading(let level, let text):
                    let lv = max(1, min(level, 4))
                    counters[lv - 1] += 1
                    for k in lv..<4 { counters[k] = 0 }
                    if lv == 1 { figInChapter = 0; tabInChapter = 0 }
                    var full: String
                    if appendixMode && lv == 1 {
                        let n = counters[0]
                        full = t.isChinese ? "\(t.labels.appendix)\(ChineseNumber.string(n))　\(text)"
                                           : "\(t.labels.appendix) \(Character(UnicodeScalar(64 + min(n, 26))!))  \(text)"
                    } else if appendixMode {
                        full = text
                    } else {
                        full = t.headingPrefix(level: lv, counters: counters) + text
                    }
                    full = full.trimmingCharacters(in: .whitespaces)
                    if lv == 1, chapterBreaks, !firstChapter { items.append(.pageBreak) }
                    if lv == 1 { firstChapter = false }
                    let id = newID("h")
                    let inTOC = lv <= 3
                    if inTOC { toc.append(ListEntry(id: id, level: lv, text: full)) }
                    items.append(.heading(id: id, level: lv, text: full, inTOC: inTOC))
                case .paragraph(let runs):
                    items.append(.paragraph(runs: runs, indent: true, align: nil))
                case .listItem(let marker, let runs):
                    items.append(.listItem(marker: marker, runs: runs))
                case .quote(let runs):
                    items.append(.quote(runs: runs))
                case .figure(let asset, let caption):
                    figInChapter += 1; figTotal += 1
                    let label = "\(t.labels.figure) \(t.captionNumber(chapter: counters[0], index: figInChapter, overall: figTotal))"
                    let id = newID("f")
                    figures.append(ListEntry(id: id, level: 1, text: caption.isEmpty ? label : "\(label)　\(caption)"))
                    if doc.assets[asset] == nil && !missing.contains(asset) { missing.append(asset) }
                    items.append(.figure(id: id, asset: asset, label: label, caption: caption, captionAbove: !t.isChinese))
                case .table(let caption, let rows):
                    tabInChapter += 1; tabTotal += 1
                    let label = "\(t.labels.table) \(t.captionNumber(chapter: counters[0], index: tabInChapter, overall: tabTotal))"
                    let id = newID("t")
                    tables.append(ListEntry(id: id, level: 1, text: caption.isEmpty ? label : "\(label)　\(caption)"))
                    items.append(.table(id: id, label: label, caption: caption, rows: rows))
                case .pageBreak:
                    items.append(.pageBreak)
                }
            }
            return items
        }

        func keywordItems(zh: Bool) -> [Item] {
            let words = ThesisDocument.splitKeywords(zh ? doc.keywordsZh : doc.keywordsEn)
            guard !words.isEmpty else { return [] }
            return [.spacer(bodySize), .keywords(label: zh ? t.labels.keywordsZh : t.labels.keywordsEn,
                                                text: words.joined(separator: zh ? "、" : ", "))]
        }

        mutating func referenceFlow(pageNumbers: PageNumberStyle) -> Flow? {
            let refs = Composer.sortedReferences(doc.referenceEntries, template: t)
            guard !refs.isEmpty else { return nil }
            var items: [Item] = [frontHeading(t.labels.references)]
            items += refs.map { .reference($0) }
            return Flow(name: "references", pageNumbers: pageNumbers, items: items)
        }

        mutating func appendixFlow(pageNumbers: PageNumberStyle) -> Flow? {
            let blocks = Markup.parse(doc.appendix)
            guard !blocks.isEmpty else { return nil }
            let saved = counters
            counters = [0, 0, 0, 0]
            var items: [Item] = []
            if !blocks.contains(where: { if case .heading(1, _) = $0 { return true }; return false }) {
                items.append(frontHeading(t.labels.appendix))
            }
            items += bodyItems(blocks, appendixMode: true, chapterBreaks: true)
            counters = saved
            return Flow(name: "appendix", pageNumbers: pageNumbers, items: items)
        }

        // MARK: 學位論文

        mutating func composeThesis() {
            let zh = t.isChinese
            flows.append(Flow(name: "cover", pageNumbers: .none, items: coverItems()))

            var front: [Flow] = []
            if !doc.acknowledgments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                front.append(Flow(name: "acknowledgments", pageNumbers: .roman,
                                  items: [frontHeading(t.labels.acknowledgments)] + paragraphs(doc.acknowledgments)))
            }
            let zhAbs = doc.abstractZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil :
                Flow(name: "abstract-zh", pageNumbers: .roman,
                     items: [frontHeading(t.labels.abstractZh)] + paragraphs(doc.abstractZh) + keywordItems(zh: true))
            let enAbs = doc.abstractEn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil :
                Flow(name: "abstract-en", pageNumbers: .roman,
                     items: [frontHeading(t.labels.abstractEn)] + paragraphs(doc.abstractEn) + keywordItems(zh: false))
            // 中文論文：中文摘要在前；英文論文：英文摘要在前
            for f in (zh ? [zhAbs, enAbs] : [enAbs, zhAbs]) { if let f = f { front.append(f) } }

            // 目錄本身不列入目錄
            front.append(Flow(name: "toc", pageNumbers: .roman,
                              items: [frontHeading(t.labels.toc, inTOC: false), .list(.toc)]))
            // 先排正文，才知道有沒有圖和表
            let body = bodyItems(Markup.parse(doc.body), chapterBreaks: t.chapterNewPage)
            if !figures.isEmpty {
                front.append(Flow(name: "lof", pageNumbers: .roman,
                                  items: [frontHeading(t.labels.lof), .list(.figures)]))
            }
            if !tables.isEmpty {
                front.append(Flow(name: "lot", pageNumbers: .roman,
                                  items: [frontHeading(t.labels.lot), .list(.tables)]))
            }
            if !front.isEmpty { front[0].restartNumbering = true }
            flows += front

            // 目錄順序要照頁面順序：前置頁的標題在前、正文在後。圖表目錄的標題是後來才加的，重排一次。
            reorderTOC(frontFlows: front)

            flows.append(Flow(name: "body", pageNumbers: .arabic, restartNumbering: true,
                              items: body.isEmpty ? [.paragraph(runs: [Run("")], indent: false, align: nil)] : body))
            if let r = referenceFlow(pageNumbers: .arabic) { flows.append(r) }
            if let a = appendixFlow(pageNumbers: .arabic) { flows.append(a) }
        }

        mutating func reorderTOC(frontFlows: [Flow]) {
            var frontIDs: [String] = []
            for f in frontFlows { for it in f.items { if case .heading(let id, _, _, true) = it { frontIDs.append(id) } } }
            let front = frontIDs.compactMap { id in toc.first { $0.id == id } }
            let rest = toc.filter { !frontIDs.contains($0.id) }
            toc = front + rest
        }

        func coverItems() -> [Item] {
            var items: [Item] = []
            if t.isChinese {
                let school = m.school.isEmpty ? "○○大學" : m.school
                let dept = m.department.isEmpty ? "○○學系" : m.department
                let degree = m.degree.isEmpty ? "碩士" : m.degree
                items.append(.spacer(36))
                items.append(.line(text: school + dept, size: 20, bold: true, italic: false, align: .center))
                items.append(.spacer(12))
                items.append(.line(text: "\(degree)論文", size: 20, bold: true, italic: false, align: .center))
                let enDegree = degree.contains("博") ? "Doctoral Dissertation" : "Master's Thesis"
                items.append(.line(text: [m.departmentEn, m.schoolEn].filter { !$0.isEmpty }.joined(separator: ", "),
                                   size: 14, bold: false, italic: false, align: .center))
                items.append(.line(text: enDegree, size: 14, bold: false, italic: false, align: .center))
                items.append(.spacer(90))
                items.append(.line(text: m.titleZh.isEmpty ? "論文題目" : m.titleZh, size: 22, bold: true, italic: false, align: .center))
                if !m.titleEn.isEmpty {
                    items.append(.spacer(12))
                    items.append(.line(text: m.titleEn, size: 16, bold: true, italic: false, align: .center))
                }
                items.append(.spacer(110))
                items.append(.line(text: "研究生：\(m.authorZh)", size: 16, bold: false, italic: false, align: .center))
                items.append(.spacer(8))
                items.append(.line(text: "指導教授：\(m.advisorZh)", size: 16, bold: false, italic: false, align: .center))
                items.append(.spacer(110))
                items.append(.line(text: m.dateZh, size: 16, bold: false, italic: false, align: .center))
            } else {
                let isPhD = m.degree.contains("博") || m.degree.lowercased().contains("doctor") || m.degree.lowercased().contains("ph")
                items.append(.spacer(60))
                items.append(.line(text: m.titleEn.isEmpty ? "Title of the Thesis" : m.titleEn, size: 20, bold: true, italic: false, align: .center))
                if !m.titleZh.isEmpty {
                    items.append(.spacer(10))
                    items.append(.line(text: m.titleZh, size: 16, bold: true, italic: false, align: .center))
                }
                items.append(.spacer(70))
                items.append(.line(text: "by", size: 14, bold: false, italic: true, align: .center))
                items.append(.line(text: m.authorEn.isEmpty ? m.authorZh : m.authorEn, size: 16, bold: false, italic: false, align: .center))
                items.append(.spacer(50))
                items.append(.line(text: isPhD ? "A Dissertation Submitted to the" : "A Thesis Submitted to the",
                                   size: 13, bold: false, italic: false, align: .center))
                items.append(.line(text: m.departmentEn.isEmpty ? m.department : m.departmentEn, size: 13, bold: false, italic: false, align: .center))
                items.append(.line(text: "in Partial Fulfillment of the Requirements", size: 13, bold: false, italic: false, align: .center))
                items.append(.line(text: "for the Degree of \(isPhD ? "Doctor of Philosophy" : "Master")", size: 13, bold: false, italic: false, align: .center))
                items.append(.spacer(50))
                let adv = m.advisorEn.isEmpty ? m.advisorZh : m.advisorEn
                if !adv.isEmpty { items.append(.line(text: "Advisor: \(adv)", size: 14, bold: false, italic: false, align: .center)) }
                items.append(.spacer(50))
                items.append(.line(text: m.schoolEn.isEmpty ? m.school : m.schoolEn, size: 14, bold: false, italic: false, align: .center))
                items.append(.line(text: m.dateEn, size: 14, bold: false, italic: false, align: .center))
            }
            return items
        }

        // MARK: 期刊

        mutating func composeArticle() {
            var items: [Item] = []
            let title = m.titleZh.isEmpty ? "論文題目" : m.titleZh
            items.append(.line(text: title, size: 18, bold: true, italic: false, align: .center))
            items.append(.spacer(8))
            if !m.authorZh.isEmpty { items.append(.line(text: m.authorZh, size: 13, bold: false, italic: false, align: .center)) }
            let aff = [m.school, m.department].filter { !$0.isEmpty }.joined()
            if !aff.isEmpty { items.append(.line(text: aff, size: 11, bold: false, italic: false, align: .center)) }
            items.append(.spacer(14))
            if !doc.abstractZh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                items.append(.line(text: t.labels.abstractZh, size: 13, bold: true, italic: false, align: .center))
                items += paragraphs(doc.abstractZh)
                items += keywordItems(zh: true)
                items.append(.spacer(14))
            }
            if !doc.abstractEn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if !m.titleEn.isEmpty { items.append(.line(text: m.titleEn, size: 14, bold: true, italic: false, align: .center)) }
                if !m.authorEn.isEmpty { items.append(.line(text: m.authorEn, size: 12, bold: false, italic: false, align: .center)) }
                items.append(.spacer(6))
                items.append(.line(text: t.labels.abstractEn, size: 13, bold: true, italic: false, align: .center))
                items += paragraphs(doc.abstractEn)
                items += keywordItems(zh: false)
                items.append(.spacer(14))
            }
            items += bodyItems(Markup.parse(doc.body), chapterBreaks: false)
            let refs = Composer.sortedReferences(doc.referenceEntries, template: t)
            if !refs.isEmpty {
                counters[0] += 1
                let text = t.headingPrefix(level: 1, counters: counters) + t.labels.references
                let id = newID("h")
                toc.append(ListEntry(id: id, level: 1, text: text))
                items.append(.heading(id: id, level: 1, text: text, inTOC: true))
                items += refs.map { .reference($0) }
            }
            if !doc.acknowledgments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                items.append(frontHeading(t.labels.acknowledgments))
                items += paragraphs(doc.acknowledgments)
            }
            flows.append(Flow(name: "article", pageNumbers: .arabic, restartNumbering: true, items: items))
            if let a = appendixFlow(pageNumbers: .arabic) { flows.append(a) }
        }

        // MARK: APA 稿件

        mutating func composeAPA() {
            var title: [Item] = [.spacer(t.bodySize * t.lineSpacing * 3)]
            title.append(.line(text: m.titleEn.isEmpty ? "Title of the Paper" : m.titleEn, size: t.bodySize, bold: true, italic: false, align: .center))
            title.append(.spacer(t.bodySize * t.lineSpacing))
            let author = m.authorEn.isEmpty ? m.authorZh : m.authorEn
            if !author.isEmpty { title.append(.line(text: author, size: t.bodySize, bold: false, italic: false, align: .center)) }
            let dept = m.departmentEn.isEmpty ? m.department : m.departmentEn
            let school = m.schoolEn.isEmpty ? m.school : m.schoolEn
            let aff = [dept, school].filter { !$0.isEmpty }.joined(separator: ", ")
            if !aff.isEmpty { title.append(.line(text: aff, size: t.bodySize, bold: false, italic: false, align: .center)) }
            let adv = m.advisorEn.isEmpty ? m.advisorZh : m.advisorEn
            if !adv.isEmpty { title.append(.line(text: adv, size: t.bodySize, bold: false, italic: false, align: .center)) }
            if !m.dateEn.isEmpty { title.append(.line(text: m.dateEn, size: t.bodySize, bold: false, italic: false, align: .center)) }
            if !doc.acknowledgments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                title.append(.spacer(t.bodySize * t.lineSpacing * 3))
                title.append(.line(text: t.labels.acknowledgments, size: t.bodySize, bold: true, italic: false, align: .center))
                title += paragraphs(doc.acknowledgments)
            }
            flows.append(Flow(name: "title", pageNumbers: .arabic, restartNumbering: true, items: title))

            if !doc.abstractEn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                var abs: [Item] = [frontHeading(t.labels.abstractEn, inTOC: false)]
                abs += paragraphs(doc.abstractEn, indent: false)
                let words = ThesisDocument.splitKeywords(doc.keywordsEn)
                if !words.isEmpty {
                    abs.append(.paragraph(runs: [Run("Keywords: ", italic: true), Run(words.joined(separator: ", "))], indent: true, align: nil))
                }
                flows.append(Flow(name: "abstract", pageNumbers: .arabic, items: abs))
            }

            var body: [Item] = [.line(text: m.titleEn.isEmpty ? "Title of the Paper" : m.titleEn, size: t.bodySize, bold: true, italic: false, align: .center)]
            body += bodyItems(Markup.parse(doc.body), chapterBreaks: false)
            flows.append(Flow(name: "body", pageNumbers: .arabic, items: body))
            if let r = referenceFlow(pageNumbers: .arabic) { flows.append(r) }
            if let a = appendixFlow(pageNumbers: .arabic) { flows.append(a) }
        }
    }
}
