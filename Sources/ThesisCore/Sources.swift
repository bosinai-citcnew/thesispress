import Foundation

/// 一位作者或編者。中文姓名通常整個放在 family（例如「王小明」），機構名稱放在 literal。
public struct Person: Codable, Equatable, Hashable {
    public var family: String
    public var given: String
    /// 機構作者，或分不出姓和名的名字
    public var literal: String

    public init(family: String = "", given: String = "", literal: String = "") {
        self.family = family; self.given = given; self.literal = literal
    }

    enum CodingKeys: String, CodingKey { case family, given, literal }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        family = try c.decodeIfPresent(String.self, forKey: .family) ?? ""
        given = try c.decodeIfPresent(String.self, forKey: .given) ?? ""
        literal = try c.decodeIfPresent(String.self, forKey: .literal) ?? ""
    }

    public var isEmpty: Bool { family.isEmpty && given.isEmpty && literal.isEmpty }
    public var isChinese: Bool { Cite.hasCJK(family + given + literal) }

    /// 「王小明」「Smith」「教育部」：文中引用用的名字
    public var shortName: String {
        if !literal.isEmpty { return literal }
        if isChinese { return family + given }
        return family.isEmpty ? given : family
    }

    /// 一般寫法：中文「王小明」，英文「John Smith」
    public var displayName: String {
        if !literal.isEmpty { return literal }
        if isChinese { return family + given }
        return [given, family].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// 從一般寫法拆出姓名：「Smith, John」「John Smith」「王小明」
    public static func parse(_ raw: String) -> Person {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return Person() }
        if Cite.hasCJK(s) { return Person(family: s.replacingOccurrences(of: " ", with: "")) }
        if s.hasPrefix("{"), s.hasSuffix("}") { return Person(literal: String(s.dropFirst().dropLast())) }
        if let comma = s.firstIndex(of: ",") {
            let fam = s[..<comma].trimmingCharacters(in: .whitespaces)
            let giv = s[s.index(after: comma)...].trimmingCharacters(in: .whitespaces)
            return Person(family: fam, given: giv)
        }
        let parts = s.split(separator: " ").map(String.init)
        if parts.count == 1 { return Person(family: parts[0]) }
        // von / van / de 這類前綴算在姓裡
        var i = parts.count - 1
        while i > 1, let f = parts[i - 1].first, f.isLowercase { i -= 1 }
        return Person(family: parts[i...].joined(separator: " "), given: parts[..<i].joined(separator: " "))
    }
}

public enum SourceType: String, Codable, CaseIterable, Identifiable {
    case article, book, chapter, thesis, conference, report, web
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .article: return "期刊文章"
        case .book: return "書"
        case .chapter: return "書的一章"
        case .thesis: return "學位論文"
        case .conference: return "研討會論文"
        case .report: return "報告"
        case .web: return "網頁"
        }
    }
}

/// 一筆文獻。從 DOI、BibTeX、RIS、Zotero 匯入，或手動填寫。
public struct Source: Codable, Equatable, Identifiable {
    /// 引用時用的代號，例如 wang2024，內文寫 [@wang2024]
    public var key: String
    public var type: SourceType
    public var authors: [Person]
    public var editors: [Person]
    public var year: String
    public var title: String
    /// 期刊、書名（章節用）、網站或研討會名稱
    public var container: String
    public var volume: String
    public var issue: String
    public var pages: String
    /// 出版社；學位論文放學校名稱
    public var publisher: String
    public var place: String
    public var edition: String
    public var doi: String
    public var url: String
    /// 學位論文：碩士論文、博士論文、Master's thesis…
    public var genre: String

    public var id: String { key }

    public init(key: String = "", type: SourceType = .article, authors: [Person] = [], editors: [Person] = [],
                year: String = "", title: String = "", container: String = "", volume: String = "",
                issue: String = "", pages: String = "", publisher: String = "", place: String = "",
                edition: String = "", doi: String = "", url: String = "", genre: String = "") {
        self.key = key; self.type = type; self.authors = authors; self.editors = editors
        self.year = year; self.title = title; self.container = container; self.volume = volume
        self.issue = issue; self.pages = pages; self.publisher = publisher; self.place = place
        self.edition = edition; self.doi = doi; self.url = url; self.genre = genre
    }

    enum CodingKeys: String, CodingKey {
        case key, type, authors, editors, year, title, container, volume, issue, pages, publisher, place, edition, doi, url, genre
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) -> String { ((try? c.decodeIfPresent(String.self, forKey: k)) ?? nil) ?? "" }
        key = s(.key)
        type = ((try? c.decodeIfPresent(SourceType.self, forKey: .type)) ?? nil) ?? .article
        authors = ((try? c.decodeIfPresent([Person].self, forKey: .authors)) ?? nil) ?? []
        editors = ((try? c.decodeIfPresent([Person].self, forKey: .editors)) ?? nil) ?? []
        year = s(.year); title = s(.title); container = s(.container); volume = s(.volume)
        issue = s(.issue); pages = s(.pages); publisher = s(.publisher); place = s(.place)
        edition = s(.edition); doi = s(.doi); url = s(.url); genre = s(.genre)
    }

    /// 中文文獻用中文格式（APA 中文版），其餘用英文 APA 7
    public var isChinese: Bool { Cite.hasCJK(title + container + authors.map { $0.shortName }.joined()) }

    /// 去掉 https://doi.org/ 之類的前綴
    public var cleanDOI: String { Cite.cleanDOI(doi) }
}

// MARK: - 代號

public enum SourceKeys {
    /// 產生不重複的代號：姓（轉成英文字母）＋年份，重複時加 a、b…
    public static func make(for s: Source, existing: Set<String>) -> String {
        var name = s.authors.first?.shortName ?? ""
        if name.isEmpty { name = s.title.split(separator: " ").first.map(String.init) ?? "ref" }
        if Cite.hasCJK(name) {
            // 中文姓名轉拼音，只取姓（第一個字）
            let first = String(name.prefix(name.count >= 4 ? 2 : 1))
            name = first.applyingTransform(.toLatin, reverse: false) ?? "ref"
        }
        name = name.applyingTransform(.stripDiacritics, reverse: false) ?? name
        var base = name.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        if base.isEmpty { base = "ref" }
        let y = s.year.filter { $0.isNumber }
        base += y.isEmpty ? "nd" : String(y.prefix(4))
        if !existing.contains(base) { return base }
        for c in "abcdefghijklmnopqrstuvwxyz" where !existing.contains(base + String(c)) { return base + String(c) }
        var i = 2
        while existing.contains("\(base)-\(i)") { i += 1 }
        return "\(base)-\(i)"
    }

    /// 加進文獻庫：沒有代號或代號重複的，給一個新代號；同一個 DOI 已經有的就不重複加。回傳實際加入的筆數。
    @discardableResult
    public static func add(_ new: [Source], to library: inout [Source]) -> [Source] {
        var added: [Source] = []
        var keys = Set(library.map { $0.key })
        for var s in new {
            if !s.cleanDOI.isEmpty, library.contains(where: { $0.cleanDOI.lowercased() == s.cleanDOI.lowercased() }) { continue }
            if library.contains(where: { $0.title.lowercased() == s.title.lowercased() && $0.year == s.year && !s.title.isEmpty }) { continue }
            let k = s.key.trimmingCharacters(in: .whitespaces)
            if k.isEmpty || keys.contains(k) || !k.allSatisfy({ Cite.isKeyChar($0) }) {
                s.key = make(for: s, existing: keys)
            }
            keys.insert(s.key)
            library.append(s)
            added.append(s)
        }
        return added
    }
}

// MARK: - 匯入

public enum SourceImport {

    public enum Format { case bibtex, ris, cslJSON, unknown }

    public static func detect(_ text: String) -> Format {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("[") || t.hasPrefix("{") { return .cslJSON }
        if t.range(of: "@[A-Za-z]+\\s*[{(]", options: .regularExpression) != nil { return .bibtex }
        if t.range(of: "(?m)^TY  - ", options: .regularExpression) != nil { return .ris }
        return .unknown
    }

    /// 讀 .bib、.ris、.json（Zotero、Mendeley、EndNote、Google 學術都能匯出其中一種）
    public static func parse(_ text: String) -> [Source] {
        switch detect(text) {
        case .bibtex: return bibtex(text)
        case .ris: return ris(text)
        case .cslJSON:
            guard let data = text.data(using: .utf8) else { return [] }
            return cslJSON(data)
        case .unknown: return []
        }
    }

    // MARK: BibTeX

    public static func bibtex(_ text: String) -> [Source] {
        let chars = Array(text)
        var i = 0
        var out: [Source] = []
        var strings: [String: String] = [:]

        func skipSpace() { while i < chars.count, chars[i].isWhitespace { i += 1 } }
        func readBalanced(open: Character, close: Character) -> String {
            // 目前在 open 之後
            var depth = 1, buf = ""
            while i < chars.count {
                let ch = chars[i]
                if ch == "\\", i + 1 < chars.count { buf.append(ch); buf.append(chars[i + 1]); i += 2; continue }
                if ch == open { depth += 1 } else if ch == close { depth -= 1; if depth == 0 { i += 1; break } }
                buf.append(ch); i += 1
            }
            return buf
        }
        func readValue() -> String {
            var parts: [String] = []
            while i < chars.count {
                skipSpace()
                guard i < chars.count else { break }
                let ch = chars[i]
                if ch == "{" { i += 1; parts.append(readBalanced(open: "{", close: "}")) }
                else if ch == "\"" {
                    i += 1
                    var buf = "", depth = 0
                    while i < chars.count {
                        let c = chars[i]
                        if c == "{" { depth += 1 } else if c == "}" { depth -= 1 }
                        if c == "\"" && depth == 0 { i += 1; break }
                        buf.append(c); i += 1
                    }
                    parts.append(buf)
                } else {
                    var buf = ""
                    while i < chars.count, !",}#)".contains(chars[i]), !chars[i].isWhitespace { buf.append(chars[i]); i += 1 }
                    parts.append(strings[buf.lowercased()] ?? buf)
                }
                skipSpace()
                if i < chars.count, chars[i] == "#" { i += 1; continue }
                break
            }
            return parts.joined()
        }

        while i < chars.count {
            guard chars[i] == "@" else { i += 1; continue }
            i += 1
            var type = ""
            while i < chars.count, chars[i].isLetter { type.append(chars[i]); i += 1 }
            skipSpace()
            guard i < chars.count, chars[i] == "{" || chars[i] == "(" else { continue }
            let close: Character = chars[i] == "{" ? "}" : ")"
            i += 1
            let lt = type.lowercased()
            if lt == "comment" || lt == "preamble" { _ = readBalanced(open: close == "}" ? "{" : "(", close: close); continue }
            if lt == "string" {
                skipSpace()
                var name = ""
                while i < chars.count, chars[i] != "=", chars[i] != close { name.append(chars[i]); i += 1 }
                if i < chars.count, chars[i] == "=" { i += 1; strings[name.trimmingCharacters(in: .whitespaces).lowercased()] = readValue() }
                while i < chars.count, chars[i] != close { i += 1 }
                i += 1
                continue
            }
            skipSpace()
            var key = ""
            while i < chars.count, chars[i] != ",", chars[i] != close { key.append(chars[i]); i += 1 }
            var fields: [String: String] = [:]
            while i < chars.count {
                skipSpace()
                guard i < chars.count else { break }
                if chars[i] == "," { i += 1; continue }
                if chars[i] == close { i += 1; break }
                var name = ""
                while i < chars.count, chars[i] != "=", chars[i] != ",", chars[i] != close { name.append(chars[i]); i += 1 }
                guard i < chars.count, chars[i] == "=" else { continue }
                i += 1
                fields[name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = readValue()
            }
            out.append(fromBibFields(type: lt, key: key.trimmingCharacters(in: .whitespacesAndNewlines), fields))
        }
        return out
    }

    static func fromBibFields(type: String, key: String, _ f: [String: String]) -> Source {
        func v(_ k: String) -> String { cleanTeX(f[k] ?? "") }
        var s = Source(key: key)
        switch type {
        case "article": s.type = .article
        case "book", "booklet": s.type = .book
        case "incollection", "inbook": s.type = .chapter
        case "phdthesis": s.type = .thesis; s.genre = "博士論文"
        case "mastersthesis", "thesis": s.type = .thesis; s.genre = "碩士論文"
        case "inproceedings", "conference", "proceedings": s.type = .conference
        case "techreport", "report": s.type = .report
        case "online", "misc", "webpage", "electronic": s.type = (f["journal"] != nil ? .article : (f["url"] != nil && f["publisher"] == nil ? .web : .book))
        default: s.type = .article
        }
        s.authors = splitNames(f["author"] ?? "")
        s.editors = splitNames(f["editor"] ?? "")
        let y = v("year").isEmpty ? v("date") : v("year")
        s.year = String(y.prefix(4))
        s.title = v("title")
        s.container = [v("journal"), v("journaltitle"), v("booktitle")].first { !$0.isEmpty } ?? ""
        s.volume = v("volume")
        s.issue = v("number").isEmpty ? v("issue") : v("number")
        s.pages = v("pages").replacingOccurrences(of: "--", with: "–")
        s.publisher = [v("publisher"), v("school"), v("institution"), v("organization")].first { !$0.isEmpty } ?? ""
        s.place = v("address").isEmpty ? v("location") : v("address")
        s.edition = v("edition")
        s.doi = v("doi")
        s.url = v("url")
        if s.type == .thesis {
            let t = v("type")
            if !t.isEmpty { s.genre = t }
            if !Cite.hasCJK(s.title) { s.genre = type == "phdthesis" ? "Doctoral dissertation" : (t.isEmpty ? "Master's thesis" : t) }
        }
        if s.type == .web, s.container.isEmpty { s.container = v("howpublished").hasPrefix("\\url") ? "" : v("howpublished") }
        return s
    }

    static func splitNames(_ raw: String) -> [Person] {
        let r = raw.replacingOccurrences(of: "\n", with: " ")
        guard !r.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        // 用 " and " 分開，但大括號裡的不算
        var parts: [String] = []
        var depth = 0, buf = ""
        let chars = Array(r)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "{" { depth += 1 } else if c == "}" { depth -= 1 }
            if depth == 0, i + 5 <= chars.count, String(chars[i..<(i + 5)]).lowercased() == " and " {
                parts.append(buf); buf = ""; i += 5; continue
            }
            buf.append(c); i += 1
        }
        parts.append(buf)
        return parts.map { p -> Person in
            let t = p.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("{"), t.hasSuffix("}"), !t.dropFirst().dropLast().contains("{") {
                let inner = cleanTeX(String(t.dropFirst().dropLast()))
                return Cite.hasCJK(inner) ? Person(family: inner) : Person(literal: inner)
            }
            return Person.parse(cleanTeX(t))
        }.filter { !$0.isEmpty && $0.shortName.lowercased() != "others" }
    }

    /// 把 BibTeX 的 {\'e}、\& 之類轉回一般文字
    public static func cleanTeX(_ s: String) -> String {
        // \emph{x}、\textit{x}、\url{x} → x
        var t = s.replacingOccurrences(of: "\\\\(emph|textit|textbf|textsc|mathrm|url|text|href)\\s*", with: "", options: .regularExpression)
        let accents: [(String, String)] = [
            ("\\'", "\u{301}"), ("\\`", "\u{300}"), ("\\^", "\u{302}"), ("\\\"", "\u{308}"),
            ("\\~", "\u{303}"), ("\\=", "\u{304}"), ("\\.", "\u{307}"), ("\\c", "\u{327}"), ("\\v", "\u{30C}"), ("\\u", "\u{306}"), ("\\H", "\u{30B}"),
        ]
        for (cmd, mark) in accents {
            let escaped = NSRegularExpression.escapedPattern(for: cmd)
            // {\'e}、\'{e}、\'e
            if let re = try? NSRegularExpression(pattern: "\\{?\(escaped)\\s*\\{?([A-Za-z])\\}?\\}?") {
                let ns = t as NSString
                var result = ""
                var last = 0
                for m in re.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
                    result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                    result += (ns.substring(with: m.range(at: 1)) + mark).precomposedStringWithCanonicalMapping
                    last = NSMaxRange(m.range)
                }
                result += ns.substring(from: last)
                t = result
            }
        }
        let simple: [(String, String)] = [
            ("\\&", "&"), ("\\%", "%"), ("\\$", "$"), ("\\#", "#"), ("\\_", "_"), ("\\ss", "ß"), ("\\o", "ø"), ("\\O", "Ø"),
            ("\\aa", "å"), ("\\AA", "Å"), ("\\ae", "æ"), ("\\l", "ł"), ("\\L", "Ł"), ("---", "—"), ("--", "–"), ("~", " "),
            ("\\textendash", "–"), ("\\textemdash", "—"), ("\\textquoteright", "’"),
        ]
        for (a, b) in simple { t = t.replacingOccurrences(of: a, with: b) }
        t = t.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    // MARK: RIS

    public static func ris(_ text: String) -> [Source] {
        var out: [Source] = []
        var cur: [(String, String)] = []
        func finish() {
            guard !cur.isEmpty else { return }
            out.append(fromRIS(cur))
            cur = []
        }
        for raw in text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
            let line = raw.replacingOccurrences(of: "\u{FEFF}", with: "")
            guard line.count >= 5, let r = line.range(of: "^[A-Z][A-Z0-9]  -( |$)", options: .regularExpression) else {
                // 上一行的續行
                if !cur.isEmpty, !line.trimmingCharacters(in: .whitespaces).isEmpty {
                    cur[cur.count - 1].1 += " " + line.trimmingCharacters(in: .whitespaces)
                }
                continue
            }
            let tag = String(line.prefix(2))
            let value = String(line[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            if tag == "TY" { finish() }
            if tag == "ER" { finish(); continue }
            cur.append((tag, value))
        }
        finish()
        return out
    }

    static func fromRIS(_ tags: [(String, String)]) -> Source {
        func first(_ names: [String]) -> String {
            for n in names { if let v = tags.first(where: { $0.0 == n && !$0.1.isEmpty })?.1 { return v } }
            return ""
        }
        func all(_ names: [String]) -> [String] { tags.filter { names.contains($0.0) }.map { $0.1 }.filter { !$0.isEmpty } }
        var s = Source()
        switch first(["TY"]) {
        case "JOUR", "JFULL", "MGZN", "NEWS", "EJOUR": s.type = .article
        case "BOOK", "EBOOK", "EDBOOK": s.type = .book
        case "CHAP", "ECHAP": s.type = .chapter
        case "THES": s.type = .thesis
        case "CONF", "CPAPER": s.type = .conference
        case "RPRT", "GOVDOC": s.type = .report
        case "ELEC", "WEB", "BLOG": s.type = .web
        default: s.type = .article
        }
        s.key = first(["ID"])
        s.authors = all(["AU", "A1"]).map(Person.parse)
        s.editors = all(["ED", "A2"]).map(Person.parse)
        if s.type == .book, s.authors.isEmpty, !s.editors.isEmpty { s.authors = s.editors; s.editors = [] }
        let y = first(["PY", "Y1", "DA"])
        if let r = y.range(of: "[0-9]{4}", options: .regularExpression) { s.year = String(y[r]) }
        s.title = first(["TI", "T1", "CT"])
        if s.type == .chapter || s.type == .conference {
            s.container = first(["T2", "BT", "JF", "JO"])
        } else {
            s.container = first(["JF", "JO", "T2", "JA", "J2"])
        }
        if s.type == .book && s.container == s.title { s.container = "" }
        s.volume = first(["VL"])
        s.issue = first(["IS", "CP"])
        let sp = first(["SP"]), ep = first(["EP"])
        s.pages = ep.isEmpty || sp.contains("-") ? sp : "\(sp)–\(ep)"
        s.publisher = first(["PB"])
        s.place = first(["CY", "PP"])
        s.edition = first(["ET"])
        s.doi = first(["DO"])
        s.url = first(["UR", "L2"])
        if s.type == .thesis {
            s.genre = first(["M3"])
            if s.genre.isEmpty { s.genre = Cite.hasCJK(s.title) ? "碩士論文" : "Master's thesis" }
        }
        return s
    }

    // MARK: CSL-JSON（Zotero 匯出、DOI 查詢結果、Crossref）

    public static func cslJSON(_ data: Data) -> [Source] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return [] }
        if let arr = obj as? [[String: Any]] { return arr.compactMap(fromCSL) }
        if let dict = obj as? [String: Any] {
            // Crossref 的搜尋結果：{"message": {"items": [...]}}；單篇：{"message": {...}}
            if let msg = dict["message"] as? [String: Any] {
                if let items = msg["items"] as? [[String: Any]] { return items.compactMap(fromCSL) }
                return [fromCSL(msg)].compactMap { $0 }
            }
            if let items = dict["items"] as? [[String: Any]] { return items.compactMap(fromCSL) }
            return [fromCSL(dict)].compactMap { $0 }
        }
        return []
    }

    static func str(_ v: Any?) -> String {
        if let s = v as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let a = v as? [Any], let f = a.first { return str(f) }
        if let n = v as? NSNumber { return n.stringValue }
        return ""
    }

    static func fromCSL(_ d: [String: Any]) -> Source? {
        var s = Source()
        s.key = str(d["citation-key"]).isEmpty ? str(d["id"]) : str(d["citation-key"])
        if s.key.hasPrefix("http") || s.key.count > 40 { s.key = "" }
        switch str(d["type"]).lowercased() {
        case "article-journal", "journal-article", "article", "article-magazine", "article-newspaper": s.type = .article
        case "book", "monograph", "edited-book", "reference-book": s.type = .book
        case "chapter", "book-chapter", "book-section", "entry-encyclopedia", "entry-dictionary": s.type = .chapter
        case "thesis", "dissertation": s.type = .thesis
        case "paper-conference", "proceedings-article": s.type = .conference
        case "report": s.type = .report
        case "webpage", "post-weblog", "post", "website": s.type = .web
        default: s.type = .article
        }
        func people(_ k: String) -> [Person] {
            guard let arr = d[k] as? [[String: Any]] else { return [] }
            return arr.map { p in
                let lit = str(p["literal"]).isEmpty ? str(p["name"]) : str(p["literal"])
                let fam = str(p["family"]), giv = str(p["given"])
                if !lit.isEmpty && fam.isEmpty { return Cite.hasCJK(lit) ? Person(family: lit) : Person(literal: lit) }
                return Person(family: fam, given: giv)
            }.filter { !$0.isEmpty }
        }
        s.authors = people("author")
        s.editors = people("editor")
        if s.type == .book, s.authors.isEmpty, !s.editors.isEmpty { s.authors = s.editors; s.editors = [] }
        for k in ["issued", "published-print", "published-online", "published", "created"] {
            if let issued = d[k] as? [String: Any] {
                if let parts = issued["date-parts"] as? [[Any]], let y = parts.first?.first {
                    let ys = str(y)
                    if !ys.isEmpty { s.year = ys; break }
                }
                let raw = str(issued["raw"]) + str(issued["literal"])
                if let r = raw.range(of: "[0-9]{4}", options: .regularExpression) { s.year = String(raw[r]); break }
            }
        }
        s.title = str(d["title"])
        if let sub = d["subtitle"] as? [String], let st = sub.first, !st.isEmpty, !s.title.contains(st) { s.title += ": " + st }
        s.container = str(d["container-title"])
        s.volume = str(d["volume"])
        s.issue = str(d["issue"])
        s.pages = str(d["page"]).replacingOccurrences(of: "-", with: "–")
        s.publisher = str(d["publisher"])
        s.place = str(d["publisher-place"])
        s.edition = str(d["edition"])
        s.doi = str(d["DOI"]).isEmpty ? str(d["doi"]) : str(d["DOI"])
        s.url = str(d["URL"]).isEmpty ? str(d["url"]) : str(d["URL"])
        if !s.doi.isEmpty, s.url.lowercased().contains("doi.org") { s.url = "" }
        s.genre = str(d["genre"])
        if s.type == .thesis, s.genre.isEmpty { s.genre = Cite.hasCJK(s.title) ? "碩士論文" : "Master's thesis" }
        // Crossref 的標題有時候帶 HTML 標記
        s.title = s.title.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        guard !s.title.isEmpty || !s.authors.isEmpty else { return nil }
        return s
    }

    // MARK: 輸出成 BibTeX（讓使用者帶去別的軟體）

    public static func toBibTeX(_ sources: [Source]) -> String {
        sources.map { s in
            let type: String
            switch s.type {
            case .article: type = "article"
            case .book: type = "book"
            case .chapter: type = "incollection"
            case .thesis: type = (s.genre.contains("博") || s.genre.lowercased().contains("doctor")) ? "phdthesis" : "mastersthesis"
            case .conference: type = "inproceedings"
            case .report: type = "techreport"
            case .web: type = "online"
            }
            func names(_ p: [Person]) -> String {
                p.map { $0.literal.isEmpty ? ($0.isChinese ? "{\($0.family)\($0.given)}" : "\($0.family), \($0.given)") : "{\($0.literal)}" }
                    .joined(separator: " and ")
            }
            var f: [(String, String)] = []
            if !s.authors.isEmpty { f.append(("author", names(s.authors))) }
            if !s.editors.isEmpty { f.append(("editor", names(s.editors))) }
            f.append(("title", s.title))
            let containerField = s.type == .article ? "journal" : (s.type == .web ? "howpublished" : "booktitle")
            if !s.container.isEmpty { f.append((containerField, s.container)) }
            for (k, v) in [("year", s.year), ("volume", s.volume), ("number", s.issue), ("pages", s.pages.replacingOccurrences(of: "–", with: "--")),
                           (s.type == .thesis ? "school" : "publisher", s.publisher), ("address", s.place), ("edition", s.edition),
                           ("doi", s.cleanDOI), ("url", s.url)] where !v.isEmpty { f.append((k, v)) }
            let body = f.map { "  \($0.0) = {\($0.1)}" }.joined(separator: ",\n")
            return "@\(type){\(s.key),\n\(body)\n}"
        }.joined(separator: "\n\n") + "\n"
    }
}
