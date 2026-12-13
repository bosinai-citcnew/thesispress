import AppKit
import ThesisCore

extension NSAttributedString.Key {
    /// 標題、圖表的 id，用來找出它在第幾頁
    static let tpAnchor = NSAttributedString.Key("tpAnchor")
    /// 標題和表名：不要單獨留在頁面最底下
    static let tpKeepWithNext = NSAttributedString.Key("tpKeepWithNext")
}

struct RenderResult {
    var pdf: Data
    var pageCount: Int
    /// 標題或圖表 id → 頁碼文字（i、ii、1、2…）
    var pageLabels: [String: String]
}

/// 用 macOS 的文字排版（TextKit）把論文排成 PDF：自動分頁、頁碼、目錄頁碼、標題不落單。
final class PDFRenderer {
    let c: ComposedDocument
    let assets: [String: Data]
    var t: ThesisTemplate { c.template }
    private let fakeBold: Bool

    init(_ composed: ComposedDocument, assets: [String: Data]) {
        self.c = composed
        self.assets = assets
        self.fakeBold = FontKit.needsFakeBold(composed.template)
    }

    // MARK: - 主流程

    func render() -> RenderResult {
        var labels: [String: String] = [:]
        var pages: [Page] = []
        // 目錄的頁碼要排過一次才知道；排兩三次直到頁碼不再變動
        for _ in 0..<3 {
            pages = paginate(labels: labels)
            let newLabels = collectLabels(pages)
            if newLabels == labels { break }
            labels = newLabels
        }
        let data = draw(pages)
        return RenderResult(pdf: data, pageCount: pages.count, pageLabels: labels)
    }

    struct Page {
        var seg: Segment
        var container: NSTextContainer
        var style: PageNumberStyle
        var number: Int
        var label: String {
            switch style {
            case .none: return ""
            case .roman: return PDFRenderer.roman(number)
            case .arabic: return String(number)
            }
        }
    }

    final class Segment {
        let storage: NSTextStorage
        let lm: NSLayoutManager
        var containers: [NSTextContainer] = []
        init(_ s: NSAttributedString) {
            storage = NSTextStorage(attributedString: s)
            lm = NSLayoutManager()
            storage.addLayoutManager(lm)
        }
    }

    func paginate(labels: [String: String]) -> [Page] {
        var pages: [Page] = []
        var number = 0
        for flow in c.flows {
            if flow.restartNumbering { number = 0 }
            // [換頁] 和每一章的開頭會切成新的一段，從新的一頁開始
            var chunks: [[Item]] = [[]]
            for it in flow.items {
                if case .pageBreak = it { if !(chunks.last?.isEmpty ?? true) { chunks.append([]) } }
                else { chunks[chunks.count - 1].append(it) }
            }
            for chunk in chunks {
                let seg = layout(build(chunk, labels: labels))
                for tc in seg.containers {
                    if flow.pageNumbers != .none { number += 1 }
                    pages.append(Page(seg: seg, container: tc, style: flow.pageNumbers, number: number))
                }
            }
        }
        return pages
    }

    func layout(_ s: NSAttributedString) -> Segment {
        let seg = Segment(s)
        let lm = seg.lm
        let size = CGSize(width: t.textWidth, height: t.textHeight)
        let ns = seg.storage.string as NSString
        while true {
            let tc = NSTextContainer(size: size)
            tc.lineFragmentPadding = 0
            lm.addTextContainer(tc)
            seg.containers.append(tc)
            var gr = lm.glyphRange(for: tc)
            let total = lm.numberOfGlyphs
            if gr.length > 0, NSMaxRange(gr) < total {
                // 這一頁最後一段如果是標題（或表名），把它挪到下一頁
                let lastChar = lm.characterIndexForGlyph(at: NSMaxRange(gr) - 1)
                let para = ns.paragraphRange(for: NSRange(location: lastChar, length: 0))
                if para.location < seg.storage.length,
                   seg.storage.attribute(.tpKeepWithNext, at: para.location, effectiveRange: nil) != nil {
                    // 往前找連續的「不落單」段落（例如表名下面接著表）
                    var start = para.location
                    while start > 0 {
                        let prev = ns.paragraphRange(for: NSRange(location: start - 1, length: 0))
                        if seg.storage.attribute(.tpKeepWithNext, at: prev.location, effectiveRange: nil) != nil { start = prev.location } else { break }
                    }
                    let firstGlyph = lm.glyphIndexForCharacter(at: start)
                    if firstGlyph > gr.location {
                        let rect = lm.lineFragmentRect(forGlyphAt: firstGlyph, effectiveRange: nil)
                        if rect.minY > 20 {
                            tc.size = CGSize(width: size.width, height: rect.minY - 0.5)
                            gr = lm.glyphRange(for: tc)
                        }
                    }
                }
            }
            if NSMaxRange(gr) >= total { break }
            if gr.length == 0 && seg.containers.count > 1 { break }   // 放不下的東西，避免無窮迴圈
            if seg.containers.count > 3000 { break }
        }
        return seg
    }

    func collectLabels(_ pages: [Page]) -> [String: String] {
        var out: [String: String] = [:]
        for p in pages {
            let gr = p.seg.lm.glyphRange(for: p.container)
            guard gr.length > 0 else { continue }
            let cr = p.seg.lm.characterRange(forGlyphRange: gr, actualGlyphRange: nil)
            p.seg.storage.enumerateAttribute(.tpAnchor, in: cr, options: []) { v, _, _ in
                if let id = v as? String, out[id] == nil { out[id] = p.label }
            }
        }
        return out
    }

    func draw(_ pages: [Page]) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: t.pageWidth, height: t.pageHeight)
        let title = firstTitle()
        let info: [CFString: Any] = [kCGPDFContextTitle: title, kCGPDFContextCreator: "論文排版小幫手"]
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &box, info as CFDictionary) else { return Data() }
        let origin = CGPoint(x: t.marginLeft, y: t.marginTop)
        for p in pages {
            ctx.beginPDFPage(nil)
            ctx.saveGState()
            ctx.translateBy(x: 0, y: CGFloat(t.pageHeight))
            ctx.scaleBy(x: 1, y: -1)
            let g = NSGraphicsContext(cgContext: ctx, flipped: true)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = g
            let gr = p.seg.lm.glyphRange(for: p.container)
            if gr.length > 0 {
                p.seg.lm.drawBackground(forGlyphRange: gr, at: origin)
                p.seg.lm.drawGlyphs(forGlyphRange: gr, at: origin)
            }
            drawPageNumber(p)
            NSGraphicsContext.restoreGraphicsState()
            ctx.restoreGState()
            ctx.endPDFPage()
        }
        if pages.isEmpty { ctx.beginPDFPage(nil); ctx.endPDFPage() }
        ctx.closePDF()
        return data as Data
    }

    func drawPageNumber(_ p: Page) {
        let label = p.label
        guard !label.isEmpty else { return }
        let font = FontKit.font(t, size: CGFloat(t.pageNumbers == .topRight ? t.bodySize : min(t.bodySize, 11)))
        let s = NSAttributedString(string: label, attributes: [.font: font, .foregroundColor: NSColor.black])
        let sz = s.size()
        let pt: CGPoint
        switch t.pageNumbers {
        case .bottomCenter:
            pt = CGPoint(x: (t.pageWidth - Double(sz.width)) / 2, y: t.pageHeight - t.marginBottom / 2 - Double(sz.height) / 2)
        case .topRight:
            pt = CGPoint(x: t.pageWidth - t.marginRight - Double(sz.width), y: t.marginTop / 2 - Double(sz.height) / 2)
        }
        s.draw(at: pt)
    }

    func firstTitle() -> String {
        for f in c.flows { for it in f.items { if case .line(let text, _, true, _, _) = it, !text.isEmpty { return text } } }
        return "論文"
    }

    static func roman(_ n: Int) -> String {
        guard n > 0 else { return "" }
        let table: [(Int, String)] = [(1000, "m"), (900, "cm"), (500, "d"), (400, "cd"), (100, "c"), (90, "xc"),
                                      (50, "l"), (40, "xl"), (10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")]
        var n = n, s = ""
        for (v, r) in table { while n >= v { s += r; n -= v } }
        return s
    }

    // MARK: - 把項目變成排版用的文字

    var lineFactor: CGFloat { t.isChinese ? 1.3 : 1.15 }

    func para(_ align: TextAlign, size: Double, spacing: Double, firstIndent: CGFloat = 0, headIndent: CGFloat = 0,
              tailIndent: CGFloat = 0, before: Double = 0, after: Double = 0, fixed: Bool = true) -> NSMutableParagraphStyle {
        let p = NSMutableParagraphStyle()
        switch align {
        case .left: p.alignment = .left
        case .center: p.alignment = .center
        case .justified: p.alignment = .justified
        }
        if fixed {
            let lh = CGFloat(size) * lineFactor * CGFloat(spacing)
            p.minimumLineHeight = lh
            p.maximumLineHeight = lh
        }
        p.firstLineHeadIndent = headIndent + firstIndent
        p.headIndent = headIndent
        if tailIndent > 0 { p.tailIndent = -tailIndent }
        p.paragraphSpacingBefore = CGFloat(before)
        p.paragraphSpacing = CGFloat(after)
        p.lineBreakMode = .byWordWrapping
        return p
    }

    /// 把文字加上去；粗體的中文字在沒有粗體字型時用描邊模擬
    func append(_ out: NSMutableAttributedString, _ text: String, size: Double, bold: Bool = false, italic: Bool = false,
                para: NSParagraphStyle, extra: [NSAttributedString.Key: Any] = [:]) {
        let font = FontKit.font(t, size: CGFloat(size), bold: bold, italic: italic)
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black, .paragraphStyle: para]
        if let ps = para as? NSMutableParagraphStyle, ps.maximumLineHeight > 0 {
            let natural = CGFloat(size) * 1.2
            attrs[.baselineOffset] = max(0, (ps.maximumLineHeight - natural) / 2.5)
        }
        for (k, v) in extra { attrs[k] = v }
        guard bold && fakeBold else { out.append(NSAttributedString(string: text, attributes: attrs)); return }
        // 拆成中文和非中文的片段
        var buf = ""
        var bufCJK: Bool?
        func flush() {
            guard !buf.isEmpty else { return }
            var a = attrs
            if bufCJK == true { a[.strokeWidth] = -3.0; a[.strokeColor] = NSColor.black }
            out.append(NSAttributedString(string: buf, attributes: a))
            buf = ""
        }
        for ch in text {
            let cjk = ch.unicodeScalars.first.map(FontKit.isCJK) ?? false
            if bufCJK != nil && bufCJK != cjk { flush() }
            bufCJK = cjk
            buf.append(ch)
        }
        flush()
    }

    func appendRuns(_ out: NSMutableAttributedString, _ runs: [Run], size: Double, para: NSParagraphStyle) {
        for r in runs { append(out, r.text, size: size, bold: r.bold, italic: r.italic, para: para) }
    }

    var bodyIndent: CGFloat { t.isChinese ? CGFloat(t.firstLineIndentEm * t.bodySize) : 36 }

    func build(_ items: [Item], labels: [String: String]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let bs = t.bodySize
        for it in items {
            switch it {
            case .line(let text, let size, let bold, let italic, let align):
                let p = para(align, size: size, spacing: 1.15, after: 4)
                append(out, text + "\n", size: size, bold: bold, italic: italic, para: p)

            case .spacer(let pt):
                let p = NSMutableParagraphStyle()
                p.minimumLineHeight = CGFloat(pt); p.maximumLineHeight = CGFloat(pt)
                out.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 1), .paragraphStyle: p]))

            case .heading(let id, let level, let text, _):
                let h = level == 0 ? t.headings[0] : t.headings[min(level, 4) - 1]
                var align = h.align
                var bold = h.bold
                if level == 0 { align = .center; bold = true }
                let p = para(align, size: h.size, spacing: t.layout == .apaManuscript ? t.lineSpacing : 1.2,
                             before: h.spaceBefore, after: h.spaceAfter)
                append(out, text + "\n", size: h.size, bold: bold, italic: h.italic, para: p,
                       extra: [.tpAnchor: id, .tpKeepWithNext: true])

            case .paragraph(let runs, let indent, let align):
                let p = para(align ?? t.bodyAlign, size: bs, spacing: t.lineSpacing, firstIndent: indent ? bodyIndent : 0,
                             after: t.paragraphSpacing)
                appendRuns(out, runs, size: bs, para: p)
                append(out, "\n", size: bs, para: p)

            case .listItem(let marker, let runs):
                let indent = CGFloat(bs * 2)
                let p = para(t.bodyAlign == .justified ? .justified : .left, size: bs, spacing: t.lineSpacing,
                             firstIndent: -CGFloat(bs * 1.5), headIndent: indent + CGFloat(bs), after: t.paragraphSpacing)
                p.tabStops = [NSTextTab(textAlignment: .left, location: indent + CGFloat(bs), options: [:])]
                p.defaultTabInterval = CGFloat(bs)
                append(out, marker + "\t", size: bs, para: p)
                appendRuns(out, runs, size: bs, para: p)
                append(out, "\n", size: bs, para: p)

            case .quote(let runs):
                let ind = CGFloat(bs * 2)
                let p = para(.justified, size: bs, spacing: t.lineSpacing, headIndent: ind, tailIndent: t.isChinese ? ind : 0,
                             before: 4, after: 4)
                appendRuns(out, runs, size: bs, para: p)
                append(out, "\n", size: bs, para: p)

            case .reference(let s):
                let hang = t.isChinese ? CGFloat(bs * 2) : 36
                let p = para(.left, size: bs, spacing: t.lineSpacing, firstIndent: -hang, headIndent: hang, after: t.isChinese ? 4 : 0)
                appendRuns(out, Markup.inline(s), size: bs, para: p)
                append(out, "\n", size: bs, para: p)

            case .keywords(let label, let text):
                let p = para(.left, size: bs, spacing: t.lineSpacing)
                append(out, label, size: bs, bold: true, para: p)
                append(out, text + "\n", size: bs, para: p)

            case .list(let kind):
                let entries: [ListEntry]
                switch kind {
                case .toc: entries = c.toc
                case .figures: entries = c.figures
                case .tables: entries = c.tables
                }
                for e in entries { appendListRow(out, e, page: labels[e.id] ?? "") }

            case .figure(let id, let asset, let label, let caption, let above):
                if above { appendCaption(out, id: id, label: label, caption: caption, figure: true) }
                appendImage(out, asset)
                if !above { appendCaption(out, id: id, label: label, caption: caption, figure: true) }

            case .table(let id, let label, let caption, let rows):
                appendCaption(out, id: id, label: label, caption: caption, figure: false)
                appendTable(out, rows)

            case .pageBreak:
                break
            }
        }
        if out.length == 0 { out.append(NSAttributedString(string: " ")) }
        return out
    }

    func appendListRow(_ out: NSMutableAttributedString, _ e: ListEntry, page: String) {
        let bs = t.bodySize
        let indent = CGFloat(Double(max(e.level, 1) - 1) * bs * 2)
        let width = CGFloat(t.textWidth)
        let p = para(.left, size: bs, spacing: min(t.lineSpacing, 1.5), headIndent: indent, tailIndent: 30)
        p.tabStops = [NSTextTab(textAlignment: .right, location: width, options: [:])]
        // 目錄的點線：量好寬度後補上
        let font = FontKit.font(t, size: CGFloat(bs))
        let titleW = NSAttributedString(string: e.text, attributes: [.font: font]).size().width
        let pageW = NSAttributedString(string: page.isEmpty ? "00" : page, attributes: [.font: font]).size().width
        let dotW = max(1, NSAttributedString(string: " .", attributes: [.font: font]).size().width)
        let avail = width - indent - titleW - pageW - 12
        var dots = ""
        if avail > dotW * 2 && titleW < width - indent - 40 { dots = " " + String(repeating: " .", count: Int(avail / dotW) - 1) }
        let tail = NSMutableParagraphStyle(); tail.setParagraphStyle(p); tail.tailIndent = 0
        append(out, e.text, size: bs, para: tail)
        append(out, dots + "\t" + page + "\n", size: bs, para: tail)
    }

    func appendCaption(_ out: NSMutableAttributedString, id: String, label: String, caption: String, figure: Bool) {
        let bs = t.bodySize
        if t.isChinese {
            let p = para(.center, size: bs, spacing: 1.2, before: figure ? 2 : 8, after: figure ? 10 : 4)
            var extra: [NSAttributedString.Key: Any] = [.tpAnchor: id]
            if !figure { extra[.tpKeepWithNext] = true }
            append(out, label + (caption.isEmpty ? "" : "　" + caption) + "\n", size: bs, para: p, extra: extra)
        } else {
            // APA：編號粗體一行，標題斜體一行
            let p1 = para(.left, size: bs, spacing: min(t.lineSpacing, 2), before: 8)
            append(out, label + "\n", size: bs, bold: true, para: p1, extra: [.tpAnchor: id, .tpKeepWithNext: true])
            if !caption.isEmpty {
                let p2 = para(.left, size: bs, spacing: min(t.lineSpacing, 2), after: 4)
                append(out, caption + "\n", size: bs, italic: true, para: p2, extra: [.tpKeepWithNext: true])
            }
        }
    }

    func appendImage(_ out: NSMutableAttributedString, _ asset: String) {
        let p = para(.center, size: t.bodySize, spacing: 1, before: 6, after: 4, fixed: false)
        guard let data = assets[asset], let img = NSImage(data: data), img.size.width > 0 else {
            append(out, "〔找不到圖片：\(asset)〕\n", size: t.bodySize, para: p, extra: [.foregroundColor: NSColor.red])
            return
        }
        // 用像素大小（72 dpi 換成 96 dpi）決定原始尺寸，再縮到版面內
        var w = CGFloat(img.size.width), h = CGFloat(img.size.height)
        if let rep = img.representations.first, rep.pixelsWide > 0 {
            w = CGFloat(rep.pixelsWide) * 0.75; h = CGFloat(rep.pixelsHigh) * 0.75
        }
        let scale = min(1, CGFloat(t.textWidth) / w, CGFloat(t.textHeight) * 0.6 / h)
        let att = NSTextAttachment()
        att.image = img
        att.bounds = CGRect(x: 0, y: 0, width: w * scale, height: h * scale)
        let s = NSMutableAttributedString(attributedString: NSAttributedString(attachment: att))
        s.addAttributes([.paragraphStyle: p, .tpKeepWithNext: true], range: NSRange(location: 0, length: s.length))
        out.append(s)
        append(out, "\n", size: t.bodySize, para: p, extra: [.tpKeepWithNext: true])
    }

    func appendTable(_ out: NSMutableAttributedString, _ rows: [[String]]) {
        let cols = max(1, rows.map { $0.count }.max() ?? 1)
        guard !rows.isEmpty else { return }
        let table = NSTextTable()
        table.numberOfColumns = cols
        table.setContentWidth(100, type: .percentageValueType)
        table.collapsesBorders = true
        table.hidesEmptyCells = false
        let size = max(9, t.bodySize - 1)
        for (r, row) in rows.enumerated() {
            for col in 0..<cols {
                let block = NSTextTableBlock(table: table, startingRow: r, rowSpan: 1, startingColumn: col, columnSpan: 1)
                block.setWidth(0.75, type: .absoluteValueType, for: .border)
                block.setBorderColor(.black)
                block.setWidth(4, type: .absoluteValueType, for: .padding)
                let p = para(.center, size: size, spacing: 1.1, fixed: true)
                p.textBlocks = [block]
                let text = col < row.count ? row[col] : ""
                if r == 0 {
                    append(out, text + "\n", size: size, bold: true, para: p)
                } else {
                    appendRuns(out, Markup.inline(text), size: size, para: p)
                    append(out, "\n", size: size, para: p)
                }
            }
        }
        let after = NSMutableParagraphStyle()
        after.minimumLineHeight = 10; after.maximumLineHeight = 10
        out.append(NSAttributedString(string: "\n", attributes: [.font: NSFont.systemFont(ofSize: 2), .paragraphStyle: after]))
    }
}
