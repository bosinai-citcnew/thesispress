import XCTest
@testable import ThesisCore

final class CitationTests: XCTestCase {

    func testChineseInText() {
        let d = Samples.document(for: TemplateID.zhThesis)
        let r = Citations.resolve(d)
        XCTAssertTrue(r.missingKeys.isEmpty)
        XCTAssertTrue(r.document.body.contains("練習寫作（王小明，2024）。"), r.document.body)
        XCTAssertTrue(r.document.body.contains("林美玲等人（2023）的調查"), r.document.body)
        XCTAssertTrue(r.document.body.contains("仍然有限（林美玲等人，2023；Lee & Park, 2023, p. 12）。"), r.document.body)
        XCTAssertTrue(r.document.body.contains("學習歷程 (Zimmerman, 2002)。") || r.document.body.contains("學習歷程(Zimmerman, 2002)。"), r.document.body)
        XCTAssertFalse(r.document.body.contains("[@"))
    }

    func testEnglishInText() {
        let r = Citations.resolve(Samples.document(for: TemplateID.enThesis))
        XCTAssertTrue(r.document.body.contains("practice writing (Wang, 2024)."), r.document.body)
        XCTAssertTrue(r.document.body.contains("Lee and Park (2023) argued"), r.document.body)
        XCTAssertTrue(r.document.body.contains("as a result (Lee & Park, 2023, p. 12; Wang, 2024)."), r.document.body)
    }

    func testReferenceFormats() {
        XCTAssertEqual(Cite.reference(Samples.zimmerman),
                       "Zimmerman, B. J. (2002). Becoming a self-regulated learner: An overview. *Theory Into Practice, 41*(2), 64–70. https://doi.org/10.1207/s15430421tip4102_2")
        XCTAssertEqual(Cite.reference(Samples.wangZh), "王小明（2024）。生成式人工智慧與高等教育。**教育研究月刊，350**，45-60。")
        XCTAssertEqual(Cite.reference(Samples.linZh), "林美玲、張志豪、陳怡君（2023）。大學生使用聊天機器人學習的調查。**數位學習期刊，12**（3），1-20。")
        XCTAssertEqual(Cite.reference(Samples.leeBook), "Lee, K., & Park, S.-J. (2023). *Learning with AI tutors: A practical guide* (2nd ed.). Example Press.")
        let thesis = Source(key: "t", type: .thesis, authors: [Person(family: "陳怡君")], year: "2021", title: "國中生閱讀動機之研究", publisher: "國立○○大學")
        XCTAssertEqual(Cite.reference(thesis), "陳怡君（2021）。**國中生閱讀動機之研究**〔碩士論文，國立○○大學〕。")
        let chap = Source(key: "c", type: .chapter, authors: [Person(family: "Doe", given: "Jane")], editors: [Person(family: "Roe", given: "Richard")],
                          year: "2019", title: "Motivation", container: "Handbook of learning", pages: "10-20", publisher: "Example Press")
        XCTAssertEqual(Cite.reference(chap), "Doe, J. (2019). Motivation. In R. Roe (Ed.), *Handbook of learning* (pp. 10–20). Example Press.")
    }

    func testGeneratedReferenceList() {
        let c = Composer.compose(Samples.document(for: TemplateID.zhThesis))
        let refs = c.flows.first { $0.name == "references" }?.items.compactMap { item -> String? in
            if case .reference(let s) = item { return s }; return nil
        } ?? []
        XCTAssertEqual(refs.count, 4)
        XCTAssertTrue(refs[0].hasPrefix("王小明") || refs[0].hasPrefix("林美玲"), "\(refs)")
        XCTAssertTrue(refs.last!.hasPrefix("Zimmerman"), "\(refs)")
        XCTAssertTrue(c.missingCitations.isEmpty)
    }

    func testMissingKeyAndEmail() {
        var d = ThesisDocument(templateID: TemplateID.enAPA, body: "Contact a@b.com or see [@nobody2020].")
        d.sources = [Samples.zimmerman]
        let r = Citations.resolve(d)
        XCTAssertEqual(r.missingKeys, ["nobody2020"])
        XCTAssertTrue(r.document.body.contains("a@b.com"))
        XCTAssertTrue(r.document.body.contains("[@nobody2020]"))
        // 沒有引用任何一筆時，整個文獻庫都列出來
        XCTAssertTrue(r.document.references.contains("Zimmerman"))
    }

    func testYearSuffix() {
        var d = ThesisDocument(templateID: TemplateID.enAPA, body: "[@a] and [@b]")
        d.sources = [Source(key: "a", authors: [Person(family: "Smith", given: "A")], year: "2020", title: "Beta"),
                     Source(key: "b", authors: [Person(family: "Smith", given: "A")], year: "2020", title: "Alpha")]
        let r = Citations.resolve(d)
        XCTAssertEqual(r.document.body, "(Smith, 2020b) and (Smith, 2020a)")
    }

    func testBibTeX() {
        let bib = """
        @string{jt = "Journal of Tests"}
        @article{smith2020,
          author = {Smith, John and Lee, Kim and {World Health Organization}},
          title = {A {Study} of Caf{\\'e}s},
          journal = jt,
          year = 2020, volume = {3}, number = {1}, pages = {1--10}, doi = {10.1000/xyz}
        }
        @book{wang2019, author = {王小明}, title = {教育研究法}, publisher = {○○出版社}, year = {2019}, edition = {3}}
        """
        let s = SourceImport.parse(bib)
        XCTAssertEqual(s.count, 2)
        XCTAssertEqual(s[0].key, "smith2020")
        XCTAssertEqual(s[0].title, "A Study of Cafés")
        XCTAssertEqual(s[0].container, "Journal of Tests")
        XCTAssertEqual(s[0].authors.count, 3)
        XCTAssertEqual(s[0].authors[2].literal, "World Health Organization")
        XCTAssertEqual(s[0].pages, "1–10")
        XCTAssertEqual(s[1].type, .book)
        XCTAssertEqual(Cite.reference(s[1]), "王小明（2019）。**教育研究法**（第3版）。○○出版社。")
        // 匯出再匯入一樣
        let again = SourceImport.parse(SourceImport.toBibTeX(s))
        XCTAssertEqual(again.map { $0.title }, s.map { $0.title })
        XCTAssertEqual(again[0].authors, s[0].authors)
    }

    func testRIS() {
        let ris = """
        TY  - JOUR
        AU  - Zimmerman, Barry J.
        PY  - 2002
        TI  - Becoming a self-regulated learner: An overview
        JO  - Theory Into Practice
        VL  - 41
        IS  - 2
        SP  - 64
        EP  - 70
        DO  - 10.1207/s15430421tip4102_2
        ER  -
        """
        let s = SourceImport.parse(ris)
        XCTAssertEqual(s.count, 1)
        var z = Samples.zimmerman; z.key = ""
        var got = s[0]; got.key = ""
        XCTAssertEqual(Cite.reference(got), Cite.reference(z))
    }

    func testCSLJSON() {
        let json = """
        [{"id":"http://zotero.org/x","type":"article-journal","title":"Becoming a self-regulated learner: An overview",
          "container-title":"Theory Into Practice","volume":"41","issue":"2","page":"64-70","DOI":"10.1207/s15430421tip4102_2",
          "author":[{"family":"Zimmerman","given":"Barry J."}],"issued":{"date-parts":[[2002,5]]}}]
        """
        let s = SourceImport.parse(json)
        XCTAssertEqual(s.count, 1)
        XCTAssertEqual(Cite.reference(s[0]), Cite.reference(Samples.zimmerman))
        XCTAssertEqual(s[0].key, "")
    }

    func testKeysAndAdd() {
        var lib: [Source] = []
        let added = SourceKeys.add([Samples.wangZh, Source(authors: [Person(family: "王大同")], year: "2024", title: "另一篇")], to: &lib)
        XCTAssertEqual(added.count, 2)
        XCTAssertEqual(lib[0].key, "wang2024")
        XCTAssertEqual(lib[1].key, "wang2024a")
        // 同一個 DOI 不重複加
        SourceKeys.add([Samples.zimmerman], to: &lib)
        XCTAssertEqual(SourceKeys.add([Samples.zimmerman], to: &lib).count, 0)
    }

    func testSentenceCase() {
        XCTAssertEqual(Cite.sentenceCase("Becoming a Self-Regulated Learner: An Overview"), "Becoming a self-regulated learner: An overview")
        XCTAssertEqual(Cite.sentenceCase("The Effects of AI Tutors on English Learning in Taiwan"), "The effects of AI tutors on English learning in Taiwan")
        // 已經是句首大寫的不動
        XCTAssertEqual(Cite.sentenceCase("Learning with iPads in the classroom"), "Learning with iPads in the classroom")
    }

    func testClassify() {
        XCTAssertEqual(SourceLookup.classify("https://doi.org/10.1207/s15430421tip4102_2."), .doi("10.1207/s15430421tip4102_2"))
        XCTAssertEqual(SourceLookup.classify("ISBN 978-957-11-1234-5"), .isbn("9789571112345"))
        XCTAssertEqual(SourceLookup.classify("self-regulated learner"), .text("self-regulated learner"))
    }

    func testOldFileWithoutSources() throws {
        let d = try ThesisDocument.decode(Data(##"{"body":"x","sources":[{"key":"a","title":"T","authors":[{"family":"F"}]}]}"##.utf8))
        XCTAssertEqual(d.sources.first?.key, "a")
        XCTAssertEqual(d.sources.first?.type, .article)
    }
}
