import XCTest
@testable import ThesisCore

final class CoreTests: XCTestCase {

    func testChineseNumbers() {
        XCTAssertEqual(ChineseNumber.string(1), "一")
        XCTAssertEqual(ChineseNumber.string(10), "十")
        XCTAssertEqual(ChineseNumber.string(12), "十二")
        XCTAssertEqual(ChineseNumber.string(20), "二十")
        XCTAssertEqual(ChineseNumber.string(105), "一百零五")
        XCTAssertEqual(ChineseNumber.formal(3), "參")
    }

    func testHeadingPrefixes() {
        let zh = ThesisTemplate.zhThesis
        XCTAssertEqual(zh.headingPrefix(level: 1, counters: [2, 0, 0, 0]), "第二章　")
        XCTAssertEqual(zh.headingPrefix(level: 2, counters: [2, 3, 0, 0]), "第三節　")
        XCTAssertEqual(zh.headingPrefix(level: 3, counters: [2, 3, 1, 0]), "一、")
        let en = ThesisTemplate.enThesis
        XCTAssertEqual(en.headingPrefix(level: 2, counters: [2, 3, 0, 0]), "2.3  ")
        XCTAssertEqual(ThesisTemplate.zhArticle.headingPrefix(level: 1, counters: [1, 0, 0, 0]), "壹、")
    }

    func testMarkupParse() {
        let blocks = Markup.parse("""
        # 緒論
        ## 背景
        這是一段**粗體**文字。
        [圖] a.png | 研究架構
        [表] 樣本
        | 甲 | 乙 |
        |---|---|
        | 1 | 2 |
        - 項目
        [換頁]
        """)
        XCTAssertEqual(blocks.count, 7)
        XCTAssertEqual(blocks[0], .heading(level: 1, text: "緒論"))
        XCTAssertEqual(blocks[2], .paragraph([Run("這是一段"), Run("粗體", bold: true), Run("文字。")]))
        XCTAssertEqual(blocks[3], .figure(asset: "a.png", caption: "研究架構"))
        XCTAssertEqual(blocks[4], .table(caption: "樣本", rows: [["甲", "乙"], ["1", "2"]]))
        XCTAssertEqual(blocks[6], .pageBreak)
    }

    func testLoneAsteriskStaysText() {
        XCTAssertEqual(Markup.plain(Markup.inline("p < .05*")), "p < .05*")
    }

    func testGuessHeadings() {
        let s = Markup.guessHeadings("第一章 緒論\n第二節　研究目的\n一般文字")
        XCTAssertEqual(s, "# 緒論\n## 研究目的\n一般文字")
        XCTAssertEqual(Markup.guessHeadings("**第一章 緒論**\n**1.1 研究背景**\n**重點**"), "# 緒論\n## 研究背景\n**重點**")
    }

    func testComposeThesisNumbering() {
        let d = Samples.document(for: TemplateID.zhThesis)
        let c = Composer.compose(d)
        XCTAssertEqual(c.flows.first?.name, "cover")
        XCTAssertTrue(c.toc.contains { $0.text == "第一章　緒論" })
        XCTAssertTrue(c.toc.contains { $0.text == "第一節　研究背景與動機" })
        XCTAssertEqual(c.tables.first?.text, "表 2-1　受試者基本資料")
        // 前置頁的標題排在目錄最前面
        XCTAssertEqual(c.toc.first?.text, "誌謝")
        XCTAssertTrue(c.flows.contains { $0.name == "lot" })
        XCTAssertFalse(c.flows.contains { $0.name == "lof" })
    }

    func testAllTemplatesCompose() {
        for id in TemplateID.all {
            let c = Composer.compose(Samples.document(for: id))
            XCTAssertFalse(c.flows.isEmpty, id)
            let docx = DocxWriter.make(c, assets: [:])
            XCTAssertGreaterThan(docx.count, 1000, id)
        }
    }

    func testDocxRoundTrip() throws {
        let d = Samples.document(for: TemplateID.zhThesis)
        let docx = DocxWriter.make(Composer.compose(d), assets: [:])
        let imported = try XCTUnwrap(DocxReader.read(docx, inflate: { _, _ in nil }))
        XCTAssertTrue(imported.body.contains("# 第一章　緒論"), imported.body)
        XCTAssertTrue(imported.body.contains("## 第一節　研究背景與動機"))
        XCTAssertTrue(imported.body.contains("[表] 受試者基本資料"), imported.body)
        // document.xml 必須是合法的 XML
        let zip = try XCTUnwrap(ZipReader(docx))
        for name in ["word/document.xml", "word/styles.xml", "[Content_Types].xml"] {
            let xml = try XCTUnwrap(zip.read(name, inflate: { _, _ in nil }), name)
            XCTAssertTrue(XMLParser(data: xml).parse(), name)
        }
    }

    func testZipCRC() {
        XCTAssertEqual(CRC32.checksum(Data("123456789".utf8)), 0xCBF43926)
    }

    func testReferenceSorting() {
        let refs = ["Zimmerman, B. (2002).", "王小明（2024）。", "Anderson, J. (2010).", "毛大同（2020）。"]
        let sorted = Composer.sortedReferences(refs, template: .zhThesis)
        XCTAssertEqual(sorted.last, "Zimmerman, B. (2002).")
        XCTAssertEqual(sorted[2], "Anderson, J. (2010).")
    }

    func testProofreader() {
        let text = "這部份的分折結果,顯示 研究的的重要性。这是信息。"
        let issues = Proofreader.check(text)
        let kinds = Set(issues.map { $0.kind })
        XCTAssertTrue(kinds.contains(.typo))
        XCTAssertTrue(kinds.contains(.punctuation))
        XCTAssertTrue(kinds.contains(.spacing))
        XCTAssertTrue(kinds.contains(.repeated))
        XCTAssertTrue(kinds.contains(.simplified))
        XCTAssertTrue(kinds.contains(.regional))
        let fixed = Proofreader.apply(issues, to: text)
        XCTAssertEqual(fixed, "這部分的分析結果，顯示研究的重要性。這是資訊。")
        // 「目的的」不算重複
        XCTAssertFalse(Proofreader.check("研究目的的達成").contains { $0.kind == .repeated })
        // 同一個詞寫兩次
        XCTAssertEqual(Proofreader.apply(Proofreader.check("需要再確認確認。"), to: "需要再確認確認。"), "需要再確認。")
        // 標題裡的全形空格是刻意的，不算多餘空格
        XCTAssertFalse(Proofreader.check("第一章　緒論").contains { $0.kind == .spacing })
        XCTAssertEqual(Proofreader.apply(Proofreader.check("本研究的目地是探討"), to: "本研究的目地是探討"), "本研究的目的是探討")
    }

    func testAIStyle() {
        let ai = String(repeating: "此外，隨著科技的快速發展，人工智慧在教育領域扮演著重要的角色。值得注意的是，這不僅提升了學習效率，也為教師提供了寶貴的參考。綜上所述，人工智慧對教育具有重要意義。", count: 4)
        let human = "我們在 2023 年 3 月訪談了 12 位學生。有三位說完全不用。小林（化名）說：「老師不准。」另外九位每週用兩到五次，多半在考前。表 4-2 列出各組的平均分數，差距只有 1.8 分，比我們預期的小很多，可能和樣本只有一個學系有關。"
        let a = AIStyle.analyze(ai)
        let h = AIStyle.analyze(human + human + human)
        XCTAssertGreaterThan(a.score, h.score)
        XCTAssertEqual(a.level, .high)
        XCTAssertEqual(AIStyle.analyze("太短").level, .unknown)
    }

    func testDocumentCodableIsLenient() throws {
        let d = try ThesisDocument.decode(Data(##"{"body":"# 你好"}"##.utf8))
        XCTAssertEqual(d.templateID, TemplateID.zhThesis)
        XCTAssertEqual(d.body, "# 你好")
    }
}
