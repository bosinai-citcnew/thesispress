import Foundation

/// 上網找文獻資料：DOI 用 doi.org，ISBN 用 Google 圖書，其他用 Crossref 依標題或整筆參考文獻搜尋。都不用帳號或金鑰。
public enum SourceLookup {

    public enum LookupError: LocalizedError {
        case notFound
        case network(String)
        public var errorDescription: String? {
            switch self {
            case .notFound: return "找不到這筆文獻。可以換個寫法（例如只貼標題），或用「手動新增」。"
            case .network(let m): return "連不上查詢服務：\(m)"
            }
        }
    }

    public enum Query: Equatable {
        case doi(String)
        case isbn(String)
        case text(String)
    }

    /// 判斷輸入的是 DOI、ISBN 還是一般文字
    public static func classify(_ raw: String) -> Query {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = s.range(of: "10\\.[0-9]{4,9}/[^\\s\"<>]+", options: .regularExpression) {
            var d = String(s[r])
            while let l = d.last, ".,;)]。".contains(l) { d.removeLast() }
            return .doi(d)
        }
        let digits = s.replacingOccurrences(of: "[-\\s]", with: "", options: .regularExpression)
        let isbnBody = digits.lowercased().hasPrefix("isbn") ? String(digits.dropFirst(4)).trimmingCharacters(in: CharacterSet(charactersIn: ":：")) : digits
        if isbnBody.range(of: "^(97[89][0-9]{10}|[0-9]{9}[0-9Xx])$", options: .regularExpression) != nil { return .isbn(isbnBody) }
        return .text(s)
    }

    static let userAgent = "ThesisPress/1.1 (https://github.com/bosinai-citcnew/thesispress)"

    static func get(_ url: URL, accept: String) async throws -> (Data, Int) {
        var req = URLRequest(url: url)
        req.setValue(accept, forHTTPHeaderField: "Accept")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 30
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            return (data, (resp as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw LookupError.network(error.localizedDescription)
        }
    }

    /// 查詢，回傳候選文獻（DOI、ISBN 通常只有一筆；文字搜尋最多 8 筆）
    public static func search(_ raw: String) async throws -> [Source] {
        switch classify(raw) {
        case .doi(let d):
            let s = try await byDOI(d)
            return [s]
        case .isbn(let i): return try await byISBN(i)
        case .text(let t): return try await byText(t)
        }
    }

    public static func byDOI(_ doi: String) async throws -> Source {
        let enc = doi.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? doi
        guard let url = URL(string: "https://doi.org/\(enc)") else { throw LookupError.notFound }
        let (data, status) = try await get(url, accept: "application/vnd.citationstyles.csl+json, application/json;q=0.5")
        guard status == 200, var s = SourceImport.cslJSON(data).first else { throw LookupError.notFound }
        if s.doi.isEmpty { s.doi = doi }
        s.key = ""
        return tidy(s)
    }

    public static func byText(_ text: String) async throws -> [Source] {
        var comps = URLComponents(string: "https://api.crossref.org/works")!
        comps.queryItems = [
            URLQueryItem(name: "query.bibliographic", value: String(text.prefix(300))),
            URLQueryItem(name: "rows", value: "8"),
        ]
        guard let url = comps.url else { throw LookupError.notFound }
        let (data, status) = try await get(url, accept: "application/json")
        guard status == 200 else { throw LookupError.network("HTTP \(status)") }
        let found = SourceImport.cslJSON(data).map { s -> Source in var t = s; t.key = ""; return tidy(t) }
        if found.isEmpty { throw LookupError.notFound }
        return found
    }

    /// 查到的英文標題改成 APA 的句首大寫（期刊名不改）
    static func tidy(_ s: Source) -> Source {
        var t = s
        if !Cite.hasCJK(t.title) { t.title = Cite.sentenceCase(t.title) }
        return t
    }

    /// 先問 Google 圖書，沒有結果或被限流時改問 Open Library
    public static func byISBN(_ isbn: String) async throws -> [Source] {
        if let g = try? await googleBooks(isbn), !g.isEmpty { return g }
        return try await openLibrary(isbn)
    }

    static func openLibrary(_ isbn: String) async throws -> [Source] {
        guard let url = URL(string: "https://openlibrary.org/api/books?bibkeys=ISBN:\(isbn)&format=json&jscmd=data") else { throw LookupError.notFound }
        let (data, status) = try await get(url, accept: "application/json")
        guard status == 200, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let v = obj["ISBN:\(isbn)"] as? [String: Any] else { throw LookupError.notFound }
        var s = Source(type: .book)
        s.title = SourceImport.str(v["title"])
        let sub = SourceImport.str(v["subtitle"])
        if !sub.isEmpty { s.title += (Cite.hasCJK(s.title) ? "：" : ": ") + sub }
        s.authors = ((v["authors"] as? [[String: Any]]) ?? []).map { Person.parse(SourceImport.str($0["name"])) }.filter { !$0.isEmpty }
        s.publisher = ((v["publishers"] as? [[String: Any]]) ?? []).first.map { SourceImport.str($0["name"]) } ?? ""
        let date = SourceImport.str(v["publish_date"])
        if let r = date.range(of: "[0-9]{4}", options: .regularExpression) { s.year = String(date[r]) }
        guard !s.title.isEmpty else { throw LookupError.notFound }
        return [tidy(s)]
    }

    static func googleBooks(_ isbn: String) async throws -> [Source] {
        guard let url = URL(string: "https://www.googleapis.com/books/v1/volumes?q=isbn:\(isbn)") else { throw LookupError.notFound }
        let (data, status) = try await get(url, accept: "application/json")
        guard status == 200, let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = obj["items"] as? [[String: Any]], !items.isEmpty else { throw LookupError.notFound }
        return items.prefix(3).compactMap { item -> Source? in
            guard let v = item["volumeInfo"] as? [String: Any] else { return nil }
            var s = Source(type: .book)
            s.title = SourceImport.str(v["title"])
            let sub = SourceImport.str(v["subtitle"])
            if !sub.isEmpty { s.title += (Cite.hasCJK(s.title) ? "：" : ": ") + sub }
            s.authors = ((v["authors"] as? [String]) ?? []).map(Person.parse)
            s.publisher = SourceImport.str(v["publisher"])
            let date = SourceImport.str(v["publishedDate"])
            s.year = String(date.prefix(4))
            return s.title.isEmpty ? nil : tidy(s)
        }
    }
}
