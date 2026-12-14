import Foundation

/// 一份論文的全部資料。存檔時整份轉成 JSON（圖片也一起放進去），所以檔案搬到哪裡都能打開。
public struct ThesisDocument: Codable, Equatable {
    public var templateID: String
    public var meta: ThesisMeta
    /// 中文摘要、英文摘要
    public var abstractZh: String
    public var abstractEn: String
    /// 關鍵詞，用頓號、逗號或分號分開都可以
    public var keywordsZh: String
    public var keywordsEn: String
    public var acknowledgments: String
    /// 內文，用簡單標記寫成（見 Markup.swift）
    public var body: String
    /// 參考文獻，一行一筆（手動輸入的；文獻庫裡的會自動排好加進去）
    public var references: String
    /// 文獻庫：從 DOI、BibTeX、RIS、Zotero 匯入或手動新增，內文用 [@代號] 引用
    public var sources: [Source]
    /// 附錄，和內文一樣的標記
    public var appendix: String
    /// 圖片：名稱 → 檔案內容
    public var assets: [String: Data]
    /// 最近一次匯入的 Google 文件連結，「重新同步」會用到
    public var googleDocURL: String
    /// 使用者在「進階」裡改過的設定；沒改的就用範本預設值
    public var overrides: StyleOverrides

    public init(templateID: String = TemplateID.zhThesis,
                meta: ThesisMeta = ThesisMeta(),
                abstractZh: String = "", abstractEn: String = "",
                keywordsZh: String = "", keywordsEn: String = "",
                acknowledgments: String = "", body: String = "",
                references: String = "", sources: [Source] = [], appendix: String = "",
                assets: [String: Data] = [:], googleDocURL: String = "",
                overrides: StyleOverrides = StyleOverrides()) {
        self.templateID = templateID
        self.meta = meta
        self.abstractZh = abstractZh
        self.abstractEn = abstractEn
        self.keywordsZh = keywordsZh
        self.keywordsEn = keywordsEn
        self.acknowledgments = acknowledgments
        self.body = body
        self.references = references
        self.sources = sources
        self.appendix = appendix
        self.assets = assets
        self.googleDocURL = googleDocURL
        self.overrides = overrides
    }

    // 讀舊檔或缺欄位的檔案時，缺的欄位用預設值，不要整個打不開
    enum CodingKeys: String, CodingKey {
        case templateID, meta, abstractZh, abstractEn, keywordsZh, keywordsEn, acknowledgments,
             body, references, sources, appendix, assets, googleDocURL, overrides
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        templateID = try c.decodeIfPresent(String.self, forKey: .templateID) ?? TemplateID.zhThesis
        meta = try c.decodeIfPresent(ThesisMeta.self, forKey: .meta) ?? ThesisMeta()
        abstractZh = try c.decodeIfPresent(String.self, forKey: .abstractZh) ?? ""
        abstractEn = try c.decodeIfPresent(String.self, forKey: .abstractEn) ?? ""
        keywordsZh = try c.decodeIfPresent(String.self, forKey: .keywordsZh) ?? ""
        keywordsEn = try c.decodeIfPresent(String.self, forKey: .keywordsEn) ?? ""
        acknowledgments = try c.decodeIfPresent(String.self, forKey: .acknowledgments) ?? ""
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        references = try c.decodeIfPresent(String.self, forKey: .references) ?? ""
        sources = ((try? c.decodeIfPresent([Source].self, forKey: .sources)) ?? nil) ?? []
        appendix = try c.decodeIfPresent(String.self, forKey: .appendix) ?? ""
        assets = try c.decodeIfPresent([String: Data].self, forKey: .assets) ?? [:]
        googleDocURL = try c.decodeIfPresent(String.self, forKey: .googleDocURL) ?? ""
        overrides = try c.decodeIfPresent(StyleOverrides.self, forKey: .overrides) ?? StyleOverrides()
    }

    public var template: ThesisTemplate {
        ThesisTemplate.with(id: templateID).applying(overrides)
    }

    public func encoded() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(self)
    }

    public static func decode(_ data: Data) throws -> ThesisDocument {
        try JSONDecoder().decode(ThesisDocument.self, from: data)
    }

    /// 把關鍵詞字串拆開
    public static func splitKeywords(_ s: String) -> [String] {
        let seps = CharacterSet(charactersIn: "、,，;；\n")
        return s.components(separatedBy: seps)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// 參考文獻：一行一筆，空行略過
    public var referenceEntries: [String] {
        references.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

public struct ThesisMeta: Codable, Equatable {
    public var titleZh: String
    public var titleEn: String
    public var authorZh: String
    public var authorEn: String
    public var advisorZh: String
    public var advisorEn: String
    public var school: String
    public var schoolEn: String
    public var department: String
    public var departmentEn: String
    /// 碩士、博士
    public var degree: String
    /// 例如「中華民國 115 年 6 月」或 "June 2026"
    public var dateZh: String
    public var dateEn: String

    public init(titleZh: String = "", titleEn: String = "", authorZh: String = "", authorEn: String = "",
                advisorZh: String = "", advisorEn: String = "", school: String = "", schoolEn: String = "",
                department: String = "", departmentEn: String = "", degree: String = "碩士",
                dateZh: String = "", dateEn: String = "") {
        self.titleZh = titleZh; self.titleEn = titleEn
        self.authorZh = authorZh; self.authorEn = authorEn
        self.advisorZh = advisorZh; self.advisorEn = advisorEn
        self.school = school; self.schoolEn = schoolEn
        self.department = department; self.departmentEn = departmentEn
        self.degree = degree; self.dateZh = dateZh; self.dateEn = dateEn
    }

    enum CodingKeys: String, CodingKey {
        case titleZh, titleEn, authorZh, authorEn, advisorZh, advisorEn, school, schoolEn,
             department, departmentEn, degree, dateZh, dateEn
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) throws -> String { try c.decodeIfPresent(String.self, forKey: k) ?? "" }
        titleZh = try s(.titleZh); titleEn = try s(.titleEn)
        authorZh = try s(.authorZh); authorEn = try s(.authorEn)
        advisorZh = try s(.advisorZh); advisorEn = try s(.advisorEn)
        school = try s(.school); schoolEn = try s(.schoolEn)
        department = try s(.department); departmentEn = try s(.departmentEn)
        degree = try c.decodeIfPresent(String.self, forKey: .degree) ?? "碩士"
        dateZh = try s(.dateZh); dateEn = try s(.dateEn)
    }
}

/// 「進階」設定：nil 代表用範本預設值
public struct StyleOverrides: Codable, Equatable {
    public var bodySize: Double?
    public var lineSpacing: Double?
    public var paper: String?          // "A4" 或 "Letter"
    public var marginTopCM: Double?
    public var marginBottomCM: Double?
    public var marginLeftCM: Double?
    public var marginRightCM: Double?
    public var sortReferences: Bool?

    public init() {}
}
