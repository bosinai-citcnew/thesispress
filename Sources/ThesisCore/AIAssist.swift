import Foundation

/// AI 協作：使用者自己選 Claude、ChatGPT 或 Gemini。
/// 只會送出「使用者選取的那段文字」和「這次要做的事」，不送姓名、學校、其他章節，也不記錄任何東西。
/// 金鑰由 App 存在 macOS 鑰匙圈，這裡只在送出當下放進連線的標頭。
public enum AIProvider: String, CaseIterable, Identifiable, Codable {
    case claude, chatgpt, gemini
    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .claude: return "Claude"
        case .chatgpt: return "ChatGPT"
        case .gemini: return "Gemini"
        }
    }

    public var company: String {
        switch self {
        case .claude: return "Anthropic"
        case .chatgpt: return "OpenAI"
        case .gemini: return "Google"
        }
    }

    /// 預設模型；使用者可以在設定裡改成別的名稱
    public var defaultModel: String {
        switch self {
        case .claude: return "claude-opus-5-5"
        case .chatgpt: return "gpt-4o-mini"
        case .gemini: return "gemini-2.5-flash"
        }
    }

    /// 沒有金鑰時，複製文字後打開的網頁版
    public var website: URL {
        switch self {
        case .claude: return URL(string: "https://claude.ai/new")!
        case .chatgpt: return URL(string: "https://chatgpt.com/")!
        case .gemini: return URL(string: "https://gemini.google.com/app")!
        }
    }

    /// 申請 API 金鑰的頁面
    public var keyPage: URL {
        switch self {
        case .claude: return URL(string: "https://console.anthropic.com/settings/keys")!
        case .chatgpt: return URL(string: "https://platform.openai.com/api-keys")!
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")!
        }
    }

    /// 這一家的連線位址（只用來顯示「會連到哪裡」）
    public var host: String {
        switch self {
        case .claude: return "api.anthropic.com"
        case .chatgpt: return "api.openai.com"
        case .gemini: return "generativelanguage.googleapis.com"
        }
    }
}

/// 要 AI 幫忙做的事
public enum AIAction: String, CaseIterable, Identifiable {
    case polish, academic, grammar, shorten, toEnglish, toChinese, explain, custom
    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .polish: return "潤飾文句"
        case .academic: return "改成學術語氣"
        case .grammar: return "修正錯字和文法"
        case .shorten: return "精簡"
        case .toEnglish: return "翻成英文"
        case .toChinese: return "翻成中文"
        case .explain: return "說明哪裡可以改（不改寫）"
        case .custom: return "自己寫指令"
        }
    }

    public var icon: String {
        switch self {
        case .polish: return "sparkles"
        case .academic: return "graduationcap"
        case .grammar: return "text.badge.checkmark"
        case .shorten: return "arrow.down.right.and.arrow.up.left"
        case .toEnglish, .toChinese: return "character.book.closed"
        case .explain: return "lightbulb"
        case .custom: return "pencil"
        }
    }

    /// 這個動作會不會產生「可以替換原文」的結果
    public var replacesText: Bool { self != .explain }

    func task(_ custom: String) -> String {
        switch self {
        case .polish: return "請潤飾下面這段論文文字，讓句子更通順、清楚，意思不要改變。"
        case .academic: return "請把下面這段文字改成正式的學術論文語氣，意思不要改變。"
        case .grammar: return "請只修正下面這段文字的錯別字、標點和文法錯誤，其他地方保持原樣。"
        case .shorten: return "請把下面這段文字精簡，保留重點和所有引用，長度大約減少三分之一。"
        case .toEnglish: return "請把下面這段論文文字翻譯成學術英文。"
        case .toChinese: return "請把下面這段論文文字翻譯成臺灣慣用的正體中文學術用語。"
        case .explain: return "請用正體中文條列說明下面這段論文文字可以怎麼改進（用字、邏輯、清楚程度），不要直接改寫全文。"
        case .custom: return custom.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

public enum AIError: LocalizedError, Equatable {
    case noText, noKey, noInstruction, http(Int, String), refused, empty, badResponse

    public var errorDescription: String? {
        switch self {
        case .noText: return "請先在內文選取要處理的文字。"
        case .noKey: return "還沒有設定這一家的 API 金鑰。可以先到「AI 設定」貼上，或改用網頁版。"
        case .noInstruction: return "請先寫下要 AI 做什麼。"
        case .http(let code, let msg):
            var s = "連線失敗（\(code)）"
            if !msg.isEmpty { s += "：\(msg)" }
            switch code {
            case 401, 403: s += "\n金鑰可能不對或已經失效，請到「AI 設定」重新貼上。"
            case 404: s += "\n模型名稱可能已經更新，請到「AI 設定」改成新的模型名稱。"
            case 429: s += "\n用量到上限或太頻繁，請稍後再試，或檢查帳戶額度。"
            default: break
            }
            return s
        case .refused: return "這段文字 AI 不願意處理，請換個說法或改用別家。"
        case .empty: return "AI 沒有回傳內容，請再試一次。"
        case .badResponse: return "看不懂 AI 回傳的內容，請再試一次。"
        }
    }
}

public enum AIAssist {
    /// 給 AI 的共同說明：保留引用和排版記號、不要編造
    static let rules = """
    你是協助撰寫學術論文的編輯。規則：
    1. 只回傳處理後的文字本身，不要加開場白、說明或引號。
    2. 原文中的 [@代號]、@代號 引用標記、# 開頭的標題記號、**粗體**、*斜體*、[圖]、[表]、| 表格 | 這些排版記號都要原樣保留在對應位置。
    3. 不要新增原文沒有的文獻、數據或事實。
    4. 保持原文的段落分行。
    """

    /// 整個指令（不含要處理的文字）
    public static func instruction(_ action: AIAction, custom: String = "") -> String {
        let task = action.task(custom)
        if action == .explain { return rules.replacingOccurrences(of: "1. 只回傳處理後的文字本身，不要加開場白、說明或引號。\n", with: "") + "\n\n" + task }
        return rules + "\n\n" + task
    }

    /// 網頁版：複製到剪貼簿的內容
    public static func webPrompt(_ action: AIAction, custom: String = "", text: String) -> String {
        instruction(action, custom: custom) + "\n\n----- 要處理的文字 -----\n" + text
    }

    /// 組出連線要求。body 裡只有：模型名稱、指令、選取的文字。
    public static func request(provider: AIProvider, model: String, key: String, instruction: String, text: String) throws -> URLRequest {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw AIError.noText }
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { throw AIError.noKey }
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? provider.defaultModel
                                                                                 : model.trimmingCharacters(in: .whitespacesAndNewlines)
        var req: URLRequest
        let body: [String: Any]
        switch provider {
        case .claude:
            req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
            req.setValue(k, forHTTPHeaderField: "x-api-key")
            req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            body = ["model": m, "max_tokens": 16000, "system": instruction,
                    "messages": [["role": "user", "content": t]]]
        case .chatgpt:
            req = URLRequest(url: URL(string: "https://api.openai.com/v1/chat/completions")!)
            req.setValue("Bearer \(k)", forHTTPHeaderField: "Authorization")
            body = ["model": m, "messages": [["role": "system", "content": instruction],
                                             ["role": "user", "content": t]]]
        case .gemini:
            let safeModel = m.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) ?? m
            req = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(safeModel):generateContent")!)
            req.setValue(k, forHTTPHeaderField: "x-goog-api-key")
            body = ["systemInstruction": ["parts": [["text": instruction]]],
                    "contents": [["role": "user", "parts": [["text": t]]]]]
        }
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 180
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return req
    }

    /// 從回傳的資料取出文字
    public static func parse(provider: AIProvider, status: Int, data: Data) throws -> String {
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (200..<300).contains(status) else {
            var msg = ""
            if let e = json?["error"] as? [String: Any] { msg = (e["message"] as? String) ?? "" }
            else if let e = json?["error"] as? String { msg = e }
            throw AIError.http(status, String(msg.prefix(300)))
        }
        guard let j = json else { throw AIError.badResponse }
        var out = ""
        switch provider {
        case .claude:
            if (j["stop_reason"] as? String) == "refusal" { throw AIError.refused }
            let blocks = (j["content"] as? [[String: Any]]) ?? []
            out = blocks.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }.joined()
        case .chatgpt:
            let choices = (j["choices"] as? [[String: Any]]) ?? []
            if let first = choices.first, let msg = first["message"] as? [String: Any] {
                if let r = msg["refusal"] as? String, !r.isEmpty { throw AIError.refused }
                out = (msg["content"] as? String) ?? ""
            }
        case .gemini:
            let cands = (j["candidates"] as? [[String: Any]]) ?? []
            if cands.isEmpty, let fb = j["promptFeedback"] as? [String: Any], fb["blockReason"] != nil { throw AIError.refused }
            if let c = cands.first {
                if (c["finishReason"] as? String) == "SAFETY" { throw AIError.refused }
                let parts = ((c["content"] as? [String: Any])?["parts"] as? [[String: Any]]) ?? []
                out = parts.compactMap { $0["text"] as? String }.joined()
            }
        }
        out = out.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !out.isEmpty else { throw AIError.empty }
        return out
    }

    /// 送出。用不留快取、不存 cookie 的連線。
    public static func send(provider: AIProvider, model: String, key: String, instruction: String, text: String) async throws -> String {
        let req = try request(provider: provider, model: model, key: key, instruction: instruction, text: text)
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 180
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return try parse(provider: provider, status: status, data: data)
    }

    /// AI 有時會把結果包在 ``` 裡或加上「以下是…」開頭，收一下
    public static func tidy(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") {
            var lines = t.components(separatedBy: "\n")
            lines.removeFirst()
            if let last = lines.last, last.trimmingCharacters(in: .whitespaces).hasPrefix("```") { lines.removeLast() }
            t = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return t
    }
}

/// 論文完成度檢查：哪些地方還沒填
public struct ReadinessItem: Identifiable, Equatable {
    public enum Place: String { case info, abstract, body, references }
    public var id: String
    public var title: String
    public var done: Bool
    public var hint: String
    public var place: Place
}

public enum Readiness {
    public static func check(_ doc: ThesisDocument) -> [ReadinessItem] {
        let t = doc.template
        let zh = t.isChinese
        let thesis = t.layout == .thesis
        let m = doc.meta
        func filled(_ s: String) -> Bool { !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var items: [ReadinessItem] = []

        let sample = Samples.document(for: doc.templateID)
        let looksLikeSample = m == sample.meta && (filled(m.authorZh) || filled(m.authorEn))
        items.append(ReadinessItem(id: "title", title: zh ? "論文題目" : "Title",
                                   done: zh ? filled(m.titleZh) : filled(m.titleEn),
                                   hint: "在「基本資料」填題目，封面會自動出現。", place: .info))
        if thesis && zh {
            items.append(ReadinessItem(id: "titleEn", title: "英文題目", done: filled(m.titleEn),
                                       hint: "學位論文封面通常要有英文題目。", place: .info))
        }
        items.append(ReadinessItem(id: "author", title: zh ? "作者姓名" : "Author",
                                   done: zh ? filled(m.authorZh) : filled(m.authorEn),
                                   hint: "在「基本資料」填姓名。", place: .info))
        if thesis {
            items.append(ReadinessItem(id: "advisor", title: zh ? "指導教授" : "Advisor",
                                       done: zh ? filled(m.advisorZh) : filled(m.advisorEn),
                                       hint: "在「基本資料」填指導教授。", place: .info))
            items.append(ReadinessItem(id: "school", title: zh ? "學校和系所" : "School and department",
                                       done: zh ? filled(m.school) && filled(m.department) : filled(m.schoolEn) && filled(m.departmentEn),
                                       hint: "在「基本資料」填學校和系所。", place: .info))
        }
        if looksLikeSample {
            items.append(ReadinessItem(id: "sample", title: zh ? "換掉範例的封面資料" : "Replace the sample cover details",
                                       done: false, hint: "封面還是範例的名字和學校。", place: .info))
        }
        if zh {
            items.append(ReadinessItem(id: "abstractZh", title: "中文摘要", done: filled(doc.abstractZh),
                                       hint: "在「摘要與誌謝」填寫。", place: .abstract))
            items.append(ReadinessItem(id: "keywordsZh", title: "中文關鍵詞", done: filled(doc.keywordsZh),
                                       hint: "在「摘要與誌謝」填寫，用頓號分開。", place: .abstract))
        }
        if !zh || thesis {
            items.append(ReadinessItem(id: "abstractEn", title: zh ? "英文摘要" : "Abstract", done: filled(doc.abstractEn),
                                       hint: zh ? "學位論文通常也要英文摘要。" : "Fill it in on the abstract tab.", place: .abstract))
            items.append(ReadinessItem(id: "keywordsEn", title: zh ? "英文關鍵詞" : "Keywords", done: filled(doc.keywordsEn),
                                       hint: zh ? "在「摘要與誌謝」填寫，用逗號分開。" : "Separate with commas.", place: .abstract))
        }
        let hasChapter = doc.body.components(separatedBy: "\n").contains { $0.hasPrefix("#") && !$0.hasPrefix("##") }
        items.append(ReadinessItem(id: "chapters", title: zh ? "內文有章標題" : "Body has headings", done: hasChapter,
                                   hint: zh ? "選一行按「章標題」，目錄和章節編號才會出現。" : "Select a line and press the heading button.",
                                   place: .body))
        let cited = Citations.resolve(doc)
        items.append(ReadinessItem(id: "citations", title: zh ? "引用都找得到文獻" : "Every citation has a source",
                                   done: cited.missingKeys.isEmpty,
                                   hint: cited.missingKeys.isEmpty ? "" : (zh ? "找不到：" : "Missing: ") + cited.missingKeys.joined(separator: zh ? "、" : ", "),
                                   place: .references))
        items.append(ReadinessItem(id: "references", title: zh ? "有參考文獻" : "Has references",
                                   done: !doc.sources.isEmpty || !doc.referenceEntries.isEmpty,
                                   hint: zh ? "到「參考文獻」貼上 DOI、ISBN 或匯入 .bib 檔。" : "Add sources on the references tab.",
                                   place: .references))
        return items
    }
}
