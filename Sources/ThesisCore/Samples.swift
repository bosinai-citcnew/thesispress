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
        近年來，生成式人工智慧工具快速普及，許多大學生開始用它來整理筆記、查詢概念與練習寫作（王小明，2024）。
        然而，學生如何使用這些工具、使用後是否真的學得更好，目前的研究仍然有限。
        ## 研究目的
        本研究的目的如下：
        1. 了解大學生使用生成式人工智慧的頻率與目的。
        2. 探討使用頻率與學習成效之間的關係。
        # 文獻探討
        ## 自主學習
        自主學習是指學習者能夠設定目標、選擇策略並監控自己的學習歷程（Zimmerman, 2002）。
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
        d.references = """
        王小明（2024）。生成式人工智慧與高等教育。教育研究月刊，350，45-60。
        Zimmerman, B. J. (2002). Becoming a self-regulated learner: An overview. *Theory Into Practice, 41*(2), 64–70.
        """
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
        Generative AI tools have spread quickly on campus, and many students now use them to take notes, look up concepts, and practice writing (Wang, 2024).
        However, little is known about how students actually use these tools and whether they learn better as a result.
        ## Research Questions
        1. How often and for what purposes do college students use generative AI?
        2. How is frequency of use related to learning outcomes?
        # Literature Review
        Self-regulated learners set goals, choose strategies, and monitor their own progress (Zimmerman, 2002).
        [Table] Participant Demographics
        | Group | n | % |
        | Male | 150 | 48.1 |
        | Female | 162 | 51.9 |
        # Method
        Participants were 312 undergraduate students at National ○○ University.
        # Conclusion
        Purposeful, moderate use of generative AI was associated with better learning outcomes.
        """
        d.references = """
        Wang, H.-M. (2024). Generative AI in higher education. *Journal of Educational Research, 350*, 45–60.
        Zimmerman, B. J. (2002). Becoming a self-regulated learner: An overview. *Theory Into Practice, 41*(2), 64–70.
        """
        if id == TemplateID.enAPA { d.acknowledgments = "" }
        return d
    }
}
