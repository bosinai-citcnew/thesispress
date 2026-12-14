import Foundation

/// 新文件的範例內容：一打開就看得到排好的樣子，照著改就好。
public enum Samples {

    public static func document(for templateID: String) -> ThesisDocument {
        let t = ThesisTemplate.with(id: templateID)
        return t.isChinese ? chinese(templateID) : english(templateID)
    }

    public static func chinese(_ id: String) -> ThesisDocument {
        var d = ThesisDocument(templateID: id)
        d.meta = ThesisMeta(
            titleZh: "大學生使用生成式人工智慧輔助學習之研究",
            titleEn: "A Study of College Students' Use of Generative AI for Learning",
            authorZh: "王小明", authorEn: "Hsiao-Ming Wang",
            advisorZh: "陳大文 博士", advisorEn: "Dr. Ta-Wen Chen",
            school: "國立○○大學", schoolEn: "National ○○ University",
            department: "教育學系", departmentEn: "Department of Education",
            degree: "碩士", dateZh: "中華民國 115 年 6 月", dateEn: "June 2026")
        d.abstractZh = """
        本研究旨在了解大學生使用生成式人工智慧輔助學習的情形，以及使用頻率與學習成效之間的關係。研究者以問卷調查法蒐集 312 位大學生的資料，並訪談其中 12 位學生。
        結果發現，約七成學生每週至少使用一次生成式人工智慧；使用目的以整理筆記和理解概念為主。最後，本研究依據結果提出教學與後續研究的建議。
        """
        d.keywordsZh = "生成式人工智慧、自主學習、大學生"
        d.abstractEn = """
        This study examines how college students use generative AI to support their learning and how frequency of use relates to learning outcomes. Survey data were collected from 312 students, and 12 of them were interviewed.
        About 70% of the students used generative AI at least once a week, mainly for organizing notes and understanding concepts. Implications for teaching and future research are discussed.
        """
        d.keywordsEn = "generative AI, self-regulated learning, college students"
        d.acknowledgments = "感謝指導教授陳大文博士在研究過程中的耐心指導，也感謝口試委員提供的寶貴意見。最後感謝家人一路以來的支持。"
        d.body = """
        # 緒論
        ## 研究背景與動機
        近年來，生成式人工智慧工具快速普及，許多大學生開始用它來整理筆記、查詢概念與練習寫作[@wang2024]。
        @lin2023 的調查也指出，多數學生會用這類工具整理筆記，但很少回頭檢查答案是否正確。
        然而，學生如何使用這些工具、使用後是否真的學得更好，目前的研究仍然有限 [@lin2023; @lee2023, p. 12]。
        ## 研究目的
        本研究的目的如下：
        1. 了解大學生使用生成式人工智慧的頻率與目的。
        2. 探討使用頻率與學習成效之間的關係。
        # 文獻探討
        ## 自主學習
        自主學習是指學習者能夠設定目標、選擇策略並監控自己的學習歷程 [@zimmerman2002]。
        [表] 受試者基本資料
        | 項目 | 人數 | 百分比 |
        | 男 | 150 | 48.1% |
        | 女 | 162 | 51.9% |
        # 研究方法
        ## 研究對象
        本研究以國立○○大學 312 位大學部學生為對象。
        # 結論與建議
        研究結果顯示，適度且有目的地使用生成式人工智慧，與較佳的學習成效有關。
        """
        d.sources = [wangZh, linZh, zimmerman, leeBook]
        return d
    }

    public static func english(_ id: String) -> ThesisDocument {
        var d = ThesisDocument(templateID: id)
        d.meta = ThesisMeta(
            titleZh: "大學生使用生成式人工智慧輔助學習之研究",
            titleEn: "College Students' Use of Generative AI for Learning",
            authorZh: "王小明", authorEn: "Hsiao-Ming Wang",
            advisorZh: "陳大文 博士", advisorEn: "Dr. Ta-Wen Chen",
            school: "國立○○大學", schoolEn: "National ○○ University",
            department: "教育學系", departmentEn: "Department of Education",
            degree: "碩士", dateZh: "中華民國 115 年 6 月", dateEn: "June 2026")
        d.abstractEn = """
        This study examines how college students use generative AI to support their learning and how frequency of use relates to learning outcomes. Survey data were collected from 312 students, and 12 of them were interviewed.
        About 70% of the students used generative AI at least once a week, mainly for organizing notes and understanding concepts.
        """
        d.keywordsEn = "generative AI, self-regulated learning, college students"
        d.abstractZh = "本研究探討大學生使用生成式人工智慧輔助學習的情形，以問卷調查 312 位學生，並訪談其中 12 位。"
        d.keywordsZh = "生成式人工智慧、自主學習、大學生"
        d.acknowledgments = "I would like to thank my advisor, Dr. Ta-Wen Chen, for the patient guidance throughout this research."
        d.body = """
        # Introduction
        ## Background
        Generative AI tools have spread quickly on campus, and many students now use them to take notes, look up concepts, and practice writing [@wang2024].
        @lee2023 argued that AI tutors work best when students still plan and check their own work.
        However, little is known about how students actually use these tools and whether they learn better as a result [@wang2024; @lee2023, p. 12].
        ## Research Questions
        1. How often and for what purposes do college students use generative AI?
        2. How is frequency of use related to learning outcomes?
        # Literature Review
        Self-regulated learners set goals, choose strategies, and monitor their own progress [@zimmerman2002].
        [Table] Participant Demographics
        | Group | n | % |
        | Male | 150 | 48.1 |
        | Female | 162 | 51.9 |
        # Method
        Participants were 312 undergraduate students at National ○○ University.
        # Conclusion
        Purposeful, moderate use of generative AI was associated with better learning outcomes.
        """
        d.sources = [wangEn, zimmerman, leeBook]
        if id == TemplateID.enAPA { d.acknowledgments = "" }
        return d
    }

    // 範例文獻（除了 Zimmerman 那篇，其他都是虛構的）

    static let zimmerman = Source(
        key: "zimmerman2002", type: .article, authors: [Person(family: "Zimmerman", given: "Barry J.")],
        year: "2002", title: "Becoming a self-regulated learner: An overview", container: "Theory Into Practice",
        volume: "41", issue: "2", pages: "64–70", doi: "10.1207/s15430421tip4102_2")

    static let wangZh = Source(
        key: "wang2024", type: .article, authors: [Person(family: "王小明")],
        year: "2024", title: "生成式人工智慧與高等教育", container: "教育研究月刊", volume: "350", pages: "45-60")

    static let wangEn = Source(
        key: "wang2024", type: .article, authors: [Person(family: "Wang", given: "Hsiao-Ming")],
        year: "2024", title: "Generative AI in higher education", container: "Journal of Educational Research",
        volume: "350", pages: "45–60")

    static let linZh = Source(
        key: "lin2023", type: .article,
        authors: [Person(family: "林美玲"), Person(family: "張志豪"), Person(family: "陳怡君")],
        year: "2023", title: "大學生使用聊天機器人學習的調查", container: "數位學習期刊", volume: "12", issue: "3", pages: "1-20")

    static let leeBook = Source(
        key: "lee2023", type: .book, authors: [Person(family: "Lee", given: "Kim"), Person(family: "Park", given: "Soo-Jin")],
        year: "2023", title: "Learning with AI tutors: A practical guide", publisher: "Example Press", edition: "2")
}
