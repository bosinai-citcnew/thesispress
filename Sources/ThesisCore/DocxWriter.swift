import Foundation

/// 把排好的內容寫成 Word 檔（.docx）。標題用 Word 內建的「標題 1～4」樣式，目錄、圖目錄、表目錄是 Word 的欄位，
/// 打開時 Word 會問要不要更新，按「是」頁碼就會是 Word 自己排出來的。
public enum DocxWriter {

    /// pageLabels：PDF 排版時算出的頁碼（標題 id → 頁碼字串），先填進目錄，Word 更新欄位後會換成 Word 的頁碼
    public static func make(_ c: ComposedDocument, assets: [String: Data], pageLabels: [String: String] = [:]) -> Data {
        var w = Builder(c: c, assets: assets, pageLabels: pageLabels)
        let body = w.body()
        var zip = ZipWriter()
        zip.add(path: "[Content_Types].xml", text: contentTypes(w.media))
        zip.add(path: "_rels/.rels", text: rootRels)
        zip.add(path: "docProps/core.xml", text: core(c))
        zip.add(path: "docProps/app.xml", text: appXML)
        zip.add(path: "word/document.xml", text: body)
        zip.add(path: "word/styles.xml", text: styles(c.template))
        zip.add(path: "word/settings.xml", text: settings)
        zip.add(path: "word/fontTable.xml", text: fontTable(c.template))
        zip.add(path: "word/footer1.xml", text: pageNumberPart(tag: "ftr", align: "center"))
        zip.add(path: "word/header1.xml", text: pageNumberPart(tag: "hdr", align: "right"))
        zip.add(path: "word/header2.xml", text: emptyPart(tag: "hdr"))
        zip.add(path: "word/footer2.xml", text: emptyPart(tag: "ftr"))
        zip.add(path: "word/_rels/document.xml.rels", text: documentRels(w.media))
        for m in w.media { zip.add(path: "word/media/\(m.file)", contents: m.data) }
        return zip.finish()
    }

    // MARK: - 小工具

    static func esc(_ s: String) -> String {
        var o = ""
        o.reserveCapacity(s.count)
        for u in s.unicodeScalars {
            switch u {
            case "&": o += "&amp;"
            case "<": o += "&lt;"
            case ">": o += "&gt;"
            case "\"": o += "&quot;"
            default:
                // XML 不允許的控制字元直接拿掉
                if u.value < 0x20 && u.value != 0x09 && u.value != 0x0A && u.value != 0x0D { continue }
                o.unicodeScalars.append(u)
            }
        }
        return o
    }

    static func twips(_ pt: Double) -> Int { Int((pt * 20).rounded()) }

    static func jc(_ a: TextAlign) -> String {
        switch a { case .left: return "left"; case .center: return "center"; case .justified: return "both" }
    }

    static let ns = #"xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture""#

    struct Media { var rid: String; var file: String; var data: Data }

    struct Builder {
        let c: ComposedDocument
        let assets: [String: Data]
        let pageLabels: [String: String]
        var t: ThesisTemplate { c.template }
        var media: [Media] = []
        var mediaByAsset: [String: Media] = [:]
        var docPrID = 0
        var bookmarkID = 0

        init(c: ComposedDocument, assets: [String: Data], pageLabels: [String: String]) {
            self.c = c; self.assets = assets; self.pageLabels = pageLabels
        }

        // 每一段 = 一個 Word「節」：頁碼樣式不同就要分節
        mutating func body() -> String {
            var x = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n<w:document \(DocxWriter.ns)><w:body>"
            // 把相連、頁碼樣式相同的 Flow 放在同一節
            var groups: [[Flow]] = []
            for f in c.flows {
                if let last = groups.last?.last, last.pageNumbers == f.pageNumbers, !f.restartNumbering {
                    groups[groups.count - 1].append(f)
                } else {
                    groups.append([f])
                }
            }
            for (gi, g) in groups.enumerated() {
                var paras: [String] = []
                for (fi, f) in g.enumerated() {
                    if fi > 0 { paras.append(pageBreakPara()) }
                    for it in f.items { paras.append(item(it)) }
                }
                if paras.isEmpty { paras.append("<w:p/>") }
                let sect = sectPr(g[0].pageNumbers, restart: g[0].restartNumbering || gi == 0)
                if gi < groups.count - 1 {
                    // 這一節的設定放在最後一段的段落屬性裡
                    paras.append("<w:p><w:pPr>\(sect)</w:pPr></w:p>")
                    x += paras.joined()
                } else {
                    x += paras.joined() + sect
                }
            }
            x += "</w:body></w:document>"
            return x
        }

        func sectPr(_ style: PageNumberStyle, restart: Bool) -> String {
            var s = "<w:sectPr>"
            switch style {
            case .none:
                s += #"<w:headerReference w:type="default" r:id="rIdHdrEmpty"/><w:footerReference w:type="default" r:id="rIdFtrEmpty"/>"#
            case .roman, .arabic:
                if t.pageNumbers == .topRight {
                    s += #"<w:headerReference w:type="default" r:id="rIdHdr"/><w:footerReference w:type="default" r:id="rIdFtrEmpty"/>"#
                } else {
                    s += #"<w:headerReference w:type="default" r:id="rIdHdrEmpty"/><w:footerReference w:type="default" r:id="rIdFtr"/>"#
                }
            }
            s += #"<w:type w:val="nextPage"/>"#
            s += #"<w:pgSz w:w="\#(twips(t.pageWidth))" w:h="\#(twips(t.pageHeight))"/>"#
            s += #"<w:pgMar w:top="\#(twips(t.marginTop))" w:right="\#(twips(t.marginRight))" w:bottom="\#(twips(t.marginBottom))" w:left="\#(twips(t.marginLeft))" w:header="720" w:footer="567" w:gutter="0"/>"#
            let fmt = style == .roman ? "lowerRoman" : "decimal"
            s += restart ? #"<w:pgNumType w:fmt="\#(fmt)" w:start="1"/>"# : #"<w:pgNumType w:fmt="\#(fmt)"/>"#
            s += "</w:sectPr>"
            return s
        }

        func pageBreakPara() -> String { #"<w:p><w:r><w:br w:type="page"/></w:r></w:p>"# }

        func run(_ text: String, bold: Bool = false, italic: Bool = false, size: Double? = nil) -> String {
            var rpr = ""
            if bold { rpr += "<w:b/><w:bCs/>" }
            if italic { rpr += "<w:i/><w:iCs/>" }
            if let s = size { rpr += #"<w:sz w:val="\#(Int((s * 2).rounded()))"/><w:szCs w:val="\#(Int((s * 2).rounded()))"/>"# }
            let r = rpr.isEmpty ? "" : "<w:rPr>\(rpr)</w:rPr>"
            // 換行字元變成 Word 的換行
            let parts = text.components(separatedBy: "\n")
            let inner = parts.map { #"<w:t xml:space="preserve">\#(esc($0))</w:t>"# }.joined(separator: "<w:br/>")
            return "<w:r>\(r)\(inner)</w:r>"
        }

        func runs(_ rs: [Run]) -> String { rs.map { run($0.text, bold: $0.bold, italic: $0.italic) }.joined() }

        var indentXML: String {
            t.isChinese ? #"<w:ind w:firstLineChars="\#(Int(t.firstLineIndentEm * 100))" w:firstLine="\#(twips(t.firstLineIndentEm * t.bodySize))"/>"#
                        : #"<w:ind w:firstLine="720"/>"#
        }

        mutating func bookmark(_ id: String, _ inner: String) -> String {
            bookmarkID += 1
            let name = "_Toc_\(id)"
            return #"<w:bookmarkStart w:id="\#(bookmarkID)" w:name="\#(name)"/>"# + inner + #"<w:bookmarkEnd w:id="\#(bookmarkID)"/>"#
        }

        mutating func item(_ it: Item) -> String {
            switch it {
            case .line(let text, let size, let bold, let italic, let align):
                return #"<w:p><w:pPr><w:pStyle w:val="CoverLine"/><w:jc w:val="\#(jc(align))"/></w:pPr>"# + run(text, bold: bold, italic: italic, size: size) + "</w:p>"
            case .spacer(let pt):
                return #"<w:p><w:pPr><w:spacing w:before="0" w:after="\#(twips(pt))" w:line="20" w:lineRule="exact"/></w:pPr></w:p>"#
            case .heading(let id, let level, let text, let inTOC):
                let style: String
                if level == 0 { style = inTOC ? "FrontHeading" : "FrontHeadingNoTOC" } else { style = "Heading\(min(level, 4))" }
                let r = bookmark(id, run(text))
                return #"<w:p><w:pPr><w:pStyle w:val="\#(style)"/></w:pPr>"# + r + "</w:p>"
            case .paragraph(let rs, let indent, let align):
                var ppr = indent ? indentXML : ""
                if let a = align { ppr += #"<w:jc w:val="\#(jc(a))"/>"# }
                return "<w:p><w:pPr>\(ppr)</w:pPr>\(runs(rs))</w:p>"
            case .listItem(let marker, let rs):
                return #"<w:p><w:pPr><w:pStyle w:val="ListItem"/></w:pPr>"# + run(marker + "\t") + runs(rs) + "</w:p>"
            case .quote(let rs):
                return #"<w:p><w:pPr><w:pStyle w:val="Quote"/></w:pPr>"# + runs(rs) + "</w:p>"
            case .reference(let s):
                return #"<w:p><w:pPr><w:pStyle w:val="Reference"/></w:pPr>"# + runs(Markup.inline(s)) + "</w:p>"
            case .keywords(let label, let text):
                return "<w:p>" + run(label, bold: true) + run(text) + "</w:p>"
            case .pageBreak:
                return pageBreakPara()
            case .list(let kind):
                return listField(kind)
            case .figure(let id, let asset, let label, let caption, let above):
                let cap = bookmark(id, run(label, bold: !t.isChinese) + run(t.isChinese ? "　" : "  ") + run(caption, italic: !t.isChinese))
                let capPara = #"<w:p><w:pPr><w:pStyle w:val="FigureCaption"/></w:pPr>"# + cap + "</w:p>"
                let pic = picture(asset)
                return above ? capPara + pic : pic + capPara
            case .table(let id, let label, let caption, let rows):
                let cap = bookmark(id, run(label, bold: !t.isChinese) + run(t.isChinese ? "　" : "  ") + run(caption, italic: !t.isChinese))
                let capPara = #"<w:p><w:pPr><w:pStyle w:val="TableCaption"/></w:pPr>"# + cap + "</w:p>"
                return capPara + table(rows) + #"<w:p><w:pPr><w:spacing w:after="120"/></w:pPr></w:p>"#
            }
        }

        func table(_ rows: [[String]]) -> String {
            let cols = max(1, rows.map { $0.count }.max() ?? 1)
            let colW = Int(Double(twips(t.textWidth)) / Double(cols))
            var x = #"<w:tbl><w:tblPr><w:tblStyle w:val="ThesisTable"/><w:tblW w:w="5000" w:type="pct"/><w:jc w:val="center"/>"#
            x += #"<w:tblBorders><w:top w:val="single" w:sz="8" w:space="0" w:color="000000"/><w:left w:val="single" w:sz="4" w:space="0" w:color="000000"/><w:bottom w:val="single" w:sz="8" w:space="0" w:color="000000"/><w:right w:val="single" w:sz="4" w:space="0" w:color="000000"/><w:insideH w:val="single" w:sz="4" w:space="0" w:color="000000"/><w:insideV w:val="single" w:sz="4" w:space="0" w:color="000000"/></w:tblBorders>"#
            x += #"<w:tblLayout w:type="autofit"/><w:tblLook w:val="04A0" w:firstRow="1"/></w:tblPr><w:tblGrid>"#
            for _ in 0..<cols { x += #"<w:gridCol w:w="\#(colW)"/>"# }
            x += "</w:tblGrid>"
            for (ri, r) in rows.enumerated() {
                x += ri == 0 ? "<w:tr><w:trPr><w:tblHeader/></w:trPr>" : "<w:tr>"
                for ci in 0..<cols {
                    let text = ci < r.count ? r[ci] : ""
                    x += #"<w:tc><w:tcPr><w:tcW w:w="\#(colW)" w:type="dxa"/></w:tcPr><w:p><w:pPr><w:pStyle w:val="TableText"/></w:pPr>"#
                    x += ri == 0 ? run(text, bold: true) : runs(Markup.inline(text))
                    x += "</w:p></w:tc>"
                }
                x += "</w:tr>"
            }
            if rows.isEmpty { x += "<w:tr><w:tc><w:p/></w:tc></w:tr>" }
            x += "</w:tbl>"
            return x
        }

        mutating func picture(_ asset: String) -> String {
            guard let data = assets[asset] else {
                return #"<w:p><w:pPr><w:jc w:val="center"/></w:pPr>"# + run("〔找不到圖片：\(asset)〕") + "</w:p>"
            }
            let m: Media
            if let existing = mediaByAsset[asset] {
                m = existing
            } else {
                m = Media(rid: "rIdImg\(media.count + 1)", file: "image\(media.count + 1).\(ImageInfo.fileExtension(data))", data: data)
                media.append(m)
                mediaByAsset[asset] = m
            }
            let px = ImageInfo.pixelSize(data) ?? (w: 800, h: 600)
            var wPt = Double(max(px.w, 1)) * 0.75
            var hPt = Double(max(px.h, 1)) * 0.75
            let maxW = t.textWidth, maxH = t.textHeight * 0.6
            let scale = min(1, maxW / wPt, maxH / hPt)
            wPt *= scale; hPt *= scale
            let cx = Int(wPt * 12700), cy = Int(hPt * 12700)
            docPrID += 1
            let id = docPrID
            return #"<w:p><w:pPr><w:pStyle w:val="FigureBody"/></w:pPr><w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="\#(cx)" cy="\#(cy)"/><wp:docPr id="\#(id)" name="Picture \#(id)"/><wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic><pic:nvPicPr><pic:cNvPr id="\#(id)" name="\#(m.file)"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="\#(m.rid)"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="\#(cx)" cy="\#(cy)"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>"#
        }

        /// 目錄欄位。先填上目前的內容和頁碼，Word 更新欄位時會整個換掉。
        func listField(_ kind: ListKind) -> String {
            let instr: String
            let entries: [ListEntry]
            switch kind {
            case .toc: instr = #" TOC \o "1-3" \h \z \u "#; entries = c.toc
            case .figures: instr = #" TOC \h \z \t "FigureCaption,1" "#; entries = c.figures
            case .tables: instr = #" TOC \h \z \t "TableCaption,1" "#; entries = c.tables
            }
            let begin = #"<w:r><w:fldChar w:fldCharType="begin" w:dirty="true"/></w:r><w:r><w:instrText xml:space="preserve">\#(esc(instr))</w:instrText></w:r><w:r><w:fldChar w:fldCharType="separate"/></w:r>"#
            let end = #"<w:r><w:fldChar w:fldCharType="end"/></w:r>"#
            if entries.isEmpty {
                return "<w:p>" + begin + run("（按右鍵選「更新功能變數」）") + end + "</w:p>"
            }
            var x = ""
            for (i, e) in entries.enumerated() {
                let style = kind == .toc ? "TOC\(min(max(e.level, 1), 3))" : "TableofFigures"
                var p = #"<w:p><w:pPr><w:pStyle w:val="\#(style)"/></w:pPr>"#
                if i == 0 { p += begin }
                p += run(e.text) + "<w:r><w:tab/></w:r>" + run(pageLabels[e.id] ?? "")
                if i == entries.count - 1 { p += end }
                p += "</w:p>"
                x += p
            }
            return x
        }
    }

    // MARK: - 固定的部分

    static func contentTypes(_ media: [Media]) -> String {
        var exts = Set<String>()
        for m in media { exts.insert((m.file as NSString).pathExtension) }
        var x = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>"#
        for e in exts.sorted() { x += #"<Default Extension="\#(e)" ContentType="image/\#(e)"/>"# }
        x += #"<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/><Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/><Override PartName="/word/fontTable.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.fontTable+xml"/><Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/><Override PartName="/word/footer2.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/><Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/><Override PartName="/word/header2.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/><Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/><Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/></Types>"#
        return x
    }

    static let rootRels = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/></Relationships>"#

    static func documentRels(_ media: [Media]) -> String {
        var x = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">"#
        x += #"<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>"#
        x += #"<Relationship Id="rIdSettings" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/settings" Target="settings.xml"/>"#
        x += #"<Relationship Id="rIdFonts" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/fontTable" Target="fontTable.xml"/>"#
        x += #"<Relationship Id="rIdFtr" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>"#
        x += #"<Relationship Id="rIdFtrEmpty" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer2.xml"/>"#
        x += #"<Relationship Id="rIdHdr" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/>"#
        x += #"<Relationship Id="rIdHdrEmpty" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header2.xml"/>"#
        for m in media {
            x += #"<Relationship Id="\#(m.rid)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/\#(m.file)"/>"#
        }
        return x + "</Relationships>"
    }

    static func core(_ c: ComposedDocument) -> String {
        let title: String = {
            for f in c.flows { for it in f.items { if case .line(let text, _, true, _, _) = it, !text.isEmpty { return text } } }
            return ""
        }()
        return #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><dc:title>\#(esc(title))</dc:title><dc:creator>論文排版小幫手</dc:creator></cp:coreProperties>"#
    }

    static let appXML = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"><Application>ThesisPress</Application></Properties>"#

    static let settings = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:updateFields w:val="true"/><w:defaultTabStop w:val="480"/><w:characterSpacingControl w:val="compressPunctuation"/><w:compat><w:compatSetting w:name="compatibilityMode" w:uri="http://schemas.microsoft.com/office/word" w:val="15"/></w:compat></w:settings>"#

    static func cjkFontName(_ t: ThesisTemplate) -> String { t.cjkFont == .kai ? "標楷體" : "新細明體" }

    static func fontTable(_ t: ThesisTemplate) -> String {
        #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:fonts xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:font w:name="\#(esc(t.latinFont))"/><w:font w:name="\#(cjkFontName(t))"><w:charset w:val="88"/></w:font></w:fonts>"#
    }

    static func pageNumberPart(tag: String, align: String) -> String {
        #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:\#(tag) xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:p><w:pPr><w:jc w:val="\#(align)"/></w:pPr><w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText xml:space="preserve"> PAGE </w:instrText></w:r><w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>1</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p></w:\#(tag)>"#
    }

    static func emptyPart(tag: String) -> String {
        #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:\#(tag) xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:p/></w:\#(tag)>"#
    }

    static func styles(_ t: ThesisTemplate) -> String {
        let latin = esc(t.latinFont), cjk = cjkFontName(t)
        let sz = Int((t.bodySize * 2).rounded())
        let line = Int((240 * t.lineSpacing).rounded())
        let after = twips(t.paragraphSpacing)
        let fonts = #"<w:rFonts w:ascii="\#(latin)" w:hAnsi="\#(latin)" w:eastAsia="\#(cjk)" w:cs="\#(latin)"/>"#
        let hanging = t.isChinese ? #"<w:ind w:left="\#(twips(2 * t.bodySize))" w:hanging="\#(twips(2 * t.bodySize))" w:leftChars="200" w:hangingChars="200"/>"# : #"<w:ind w:left="720" w:hanging="720"/>"#

        func heading(_ level: Int) -> String {
            let h = t.headings[min(level, 4) - 1]
            let rpr = (h.bold ? "<w:b/><w:bCs/>" : "") + (h.italic ? "<w:i/><w:iCs/>" : "") + #"<w:sz w:val="\#(Int((h.size * 2).rounded()))"/><w:szCs w:val="\#(Int((h.size * 2).rounded()))"/>"#
            return #"<w:style w:type="paragraph" w:styleId="Heading\#(level)"><w:name w:val="heading \#(level)"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:uiPriority w:val="9"/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/><w:spacing w:before="\#(twips(h.spaceBefore))" w:after="\#(twips(h.spaceAfter))"/><w:jc w:val="\#(jc(h.align))"/><w:outlineLvl w:val="\#(level - 1)"/></w:pPr><w:rPr>\#(rpr)</w:rPr></w:style>"#
        }
        let h1 = t.headings[0]
        let frontSz = Int((h1.size * 2).rounded())
        let frontAlign = t.layout == .article ? "center" : jc(h1.align == .left && t.layout != .article ? .center : h1.align)
        let toc1 = #"<w:tabs><w:tab w:val="right" w:leader="dot" w:pos="\#(twips(t.textWidth))"/></w:tabs>"#

        var x = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">"#
        x += #"<w:docDefaults><w:rPrDefault><w:rPr>\#(fonts)<w:sz w:val="\#(sz)"/><w:szCs w:val="\#(sz)"/><w:lang w:val="en-US" w:eastAsia="zh-TW"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="\#(after)" w:line="\#(line)" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>"#
        x += #"<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/><w:pPr><w:widowControl/><w:jc w:val="\#(jc(t.bodyAlign))"/></w:pPr><w:rPr>\#(fonts)</w:rPr></w:style>"#
        for l in 1...4 { x += heading(l) }
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="FrontHeading"><w:name w:val="Front Heading"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before="0" w:after="\#(twips(h1.spaceAfter))"/><w:jc w:val="\#(frontAlign)"/><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/><w:bCs/><w:sz w:val="\#(frontSz)"/><w:szCs w:val="\#(frontSz)"/></w:rPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="FrontHeadingNoTOC"><w:name w:val="Front Heading (no TOC)"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="0" w:after="\#(twips(h1.spaceAfter))"/><w:jc w:val="\#(frontAlign)"/></w:pPr><w:rPr><w:b/><w:bCs/><w:sz w:val="\#(frontSz)"/><w:szCs w:val="\#(frontSz)"/></w:rPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="CoverLine"><w:name w:val="Cover Line"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:before="0" w:after="120" w:line="300" w:lineRule="auto"/></w:pPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="Reference"><w:name w:val="Reference"/><w:basedOn w:val="Normal"/><w:pPr>\#(hanging)<w:jc w:val="left"/></w:pPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="ListItem"><w:name w:val="List Item"/><w:basedOn w:val="Normal"/><w:pPr><w:tabs><w:tab w:val="left" w:pos="\#(twips(3 * t.bodySize))"/></w:tabs><w:ind w:left="\#(twips(3 * t.bodySize))" w:hanging="\#(twips(1.5 * t.bodySize))"/></w:pPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:styleId="Quote"><w:name w:val="Quote"/><w:basedOn w:val="Normal"/><w:pPr><w:ind w:left="\#(twips(2 * t.bodySize))" w:right="\#(twips(2 * t.bodySize))"/></w:pPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="FigureBody"><w:name w:val="Figure"/><w:basedOn w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="120" w:after="60" w:line="240" w:lineRule="auto"/><w:jc w:val="center"/></w:pPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="FigureCaption"><w:name w:val="FigureCaption"/><w:basedOn w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="60" w:after="200"/><w:jc w:val="\#(t.isChinese ? "center" : "left")"/></w:pPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="TableCaption"><w:name w:val="TableCaption"/><w:basedOn w:val="Normal"/><w:pPr><w:keepNext/><w:spacing w:before="200" w:after="60"/><w:jc w:val="\#(t.isChinese ? "center" : "left")"/></w:pPr></w:style>"#
        x += #"<w:style w:type="paragraph" w:customStyle="1" w:styleId="TableText"><w:name w:val="Table Text"/><w:basedOn w:val="Normal"/><w:pPr><w:spacing w:before="40" w:after="40" w:line="240" w:lineRule="auto"/><w:jc w:val="center"/></w:pPr></w:style>"#
        for l in 1...3 {
            x += #"<w:style w:type="paragraph" w:styleId="TOC\#(l)"><w:name w:val="toc \#(l)"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:uiPriority w:val="39"/><w:pPr>\#(toc1)<w:ind w:left="\#(twips(Double(l - 1) * 2 * t.bodySize))"/><w:jc w:val="left"/></w:pPr></w:style>"#
        }
        x += #"<w:style w:type="paragraph" w:styleId="TableofFigures"><w:name w:val="table of figures"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:pPr>\#(toc1)<w:jc w:val="left"/></w:pPr></w:style>"#
        x += #"<w:style w:type="table" w:default="1" w:styleId="TableNormal"><w:name w:val="Normal Table"/><w:tblPr><w:tblInd w:w="0" w:type="dxa"/><w:tblCellMar><w:top w:w="0" w:type="dxa"/><w:left w:w="108" w:type="dxa"/><w:bottom w:w="0" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>"#
        x += #"<w:style w:type="table" w:customStyle="1" w:styleId="ThesisTable"><w:name w:val="Thesis Table"/><w:basedOn w:val="TableNormal"/></w:style>"#
        x += "</w:styles>"
        return x
    }
}
