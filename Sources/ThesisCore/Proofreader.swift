import Foundation

/// 一個校對發現
public struct ProofIssue: Equatable, Identifiable {
    public enum Kind: String {
        case typo = "錯別字"
        case simplified = "簡體字"
        case regional = "用語"
        case punctuation = "標點"
        case spacing = "空格"
        case repeated = "重複字"
        case grammar = "語法"
        case spelling = "拼字"
        case style = "寫作建議"
    }
    public var id: String { "\(range.location)-\(range.length)-\(kind.rawValue)" }
    public var kind: Kind
    /// 在原文中的位置（UTF-16，和 NSString、NSTextView 一致）
    public var range: NSRange
    public var original: String
    /// 建議改成的文字；nil 代表只有提醒、沒有固定改法
    public var replacement: String?
    public var message: String

    public init(kind: Kind, range: NSRange, original: String, replacement: String?, message: String) {
        self.kind = kind; self.range = range; self.original = original; self.replacement = replacement; self.message = message
    }
}

/// 離線的中文校對：常見錯別字、簡體字、大陸用語、中英標點混用、多餘空格、重複字、過長的句子。
/// 英文拼字和文法由 App 用 macOS 內建的檢查器處理。
public enum Proofreader {

    /// 常見錯別字（依教育部用字）
    public static let typos: [(String, String)] = ([
        ("部份", "部分"), ("身份", "身分"), ("成份", "成分"), ("份子", "分子"), ("既使", "即使"), ("即然", "既然"),
        ("在接再厲", "再接再厲"), ("再接再勵", "再接再厲"), ("一股作氣", "一鼓作氣"), ("迫不急待", "迫不及待"),
        ("按步就班", "按部就班"), ("默守成規", "墨守成規"), ("甘敗下風", "甘拜下風"), ("走頭無路", "走投無路"),
        ("穿流不息", "川流不息"), ("談笑風聲", "談笑風生"), ("無可厚飛", "無可厚非"), ("一愁莫展", "一籌莫展"),
        ("直接了當", "直截了當"), ("出奇不意", "出其不意"), ("以經", "已經"), ("己經", "已經"), ("已後", "以後"),
        ("在度", "再度"), ("在一次", "再一次"), ("在者", "再者"), ("因該", "應該"), ("鍛練", "鍛鍊"),
        ("侯選", "候選"), ("倍受", "備受"), ("必需要", "必須要"), ("必需是", "必須是"), ("必需在", "必須在"),
        ("反應意見", "反映意見"), ("反應問題", "反映問題"), ("反應出", "反映出"), ("做為", "作為"),
        ("其它", "其他"), ("分折", "分析"), ("份析", "分析"), ("影嚮", "影響"), ("影象", "影像"),
        ("建義", "建議"), ("建意", "建議"), ("意含", "意涵"), ("融恰", "融洽"), ("贊同", "贊同"),
        ("佈局", "布局"), ("佈置", "布置"), ("宣佈", "宣布"), ("公佈", "公布"), ("分佈", "分布"),
        ("盡管", "儘管"), ("重覆", "重複"), ("復雜", "複雜"),
        ("恢複", "恢復"), ("反復", "反覆"), ("記錄片", "紀錄片"), ("渡假", "度假"), ("度過難關", "渡過難關"),
        ("聯係", "聯繫"), ("連繫", "聯繫"), ("賬", "帳"), ("週遭", "周遭"), ("週圍", "周圍"),
        ("迄今未止", "迄今為止"), ("截止目前", "截至目前"), ("截止到", "截至"), ("付出代價", "付出代價"),
        ("不徑而走", "不脛而走"), ("世外桃園", "世外桃源"), ("相輔相承", "相輔相成"), ("莫明其妙", "莫名其妙"),
        ("專研", "鑽研"), ("搜尋引擊", "搜尋引擎"), ("問卷調差", "問卷調查"), ("研究方發", "研究方法"),
        ("訪淡", "訪談"), ("的目地", "的目的"), ("目地是", "目的是"), ("目地在", "目的在"), ("信效度", "信效度"), ("顯着", "顯著"), ("著重於", "著重於")
    ] as [(String, String)]).filter { $0.0 != $0.1 }

    /// 常見簡體字 → 正體字（只列不會混淆的字）
    public static let simplified: [Character: Character] = [
        "这": "這", "个": "個", "们": "們", "说": "說", "时": "時", "会": "會", "对": "對", "发": "發",
        "现": "現", "问": "問", "题": "題", "经": "經", "济": "濟", "实": "實", "验": "驗", "关": "關",
        "学": "學", "习": "習", "为": "為", "与": "與", "产": "產", "业": "業", "动": "動", "东": "東",
        "国": "國", "过": "過", "还": "還", "进": "進", "应": "應", "该": "該", "计": "計", "论": "論",
        "设": "設", "认": "認", "识": "識", "观": "觀", "开": "開", "结": "結", "构": "構", "显": "顯",
        "么": "麼", "种": "種", "样": "樣", "网": "網", "络": "絡", "统": "統", "图": "圖", "书": "書",
        "长": "長", "门": "門", "间": "間", "见": "見", "页": "頁", "让": "讓", "讨": "討", "访": "訪",
        "谈": "談", "调": "調", "评": "評", "价": "價", "响": "響", "层": "層", "级": "級", "质": "質",
        "际": "際", "项": "項", "资": "資", "数": "數", "务": "務", "历": "歷", "环": "環", "术": "術",
        "体": "體", "报": "報", "导": "導", "读": "讀", "写": "寫", "处": "處", "变": "變", "达": "達",
        "选": "選", "择": "擇", "众": "眾", "着": "著", "裏": "裡", "爲": "為", "綫": "線", "麽": "麼"
    ]

    /// 大陸用語 → 台灣常用說法
    public static let regional: [(String, String)] = [
        ("信息", "資訊"), ("軟件", "軟體"), ("硬件", "硬體"), ("網絡", "網路"), ("視頻", "影片"),
        ("數據庫", "資料庫"), ("默認", "預設"), ("鼠標", "滑鼠"), ("文檔", "文件"), ("屏幕", "螢幕"),
        ("互聯網", "網際網路"), ("計算機", "電腦"), ("服務器", "伺服器"), ("程序員", "程式設計師"),
        ("激光", "雷射"), ("打印", "列印"), ("短信", "簡訊"), ("博客", "部落格"), ("U盤", "隨身碟"),
        ("硬盤", "硬碟"), ("內存", "記憶體"), ("芯片", "晶片"), ("算法", "演算法"), ("調研", "調查研究")
    ]

    static let repeatable: Set<Character> = ["的", "了", "是", "在", "和", "與", "及", "也", "就", "都", "而", "或", "被", "將", "之", "其"]

    public static func check(_ text: String) -> [ProofIssue] {
        let ns = text as NSString
        var issues: [ProofIssue] = []
        func add(_ kind: ProofIssue.Kind, _ r: NSRange, _ rep: String?, _ msg: String) {
            guard r.location != NSNotFound, r.length > 0 else { return }
            // 同一個位置只報一次
            if issues.contains(where: { NSIntersectionRange($0.range, r).length > 0 }) { return }
            issues.append(ProofIssue(kind: kind, range: r, original: ns.substring(with: r), replacement: rep, message: msg))
        }
        func each(_ needle: String, _ body: (NSRange) -> Void) {
            var search = NSRange(location: 0, length: ns.length)
            while search.length > 0 {
                let r = ns.range(of: needle, options: [], range: search)
                if r.location == NSNotFound { break }
                body(r)
                let next = r.location + r.length
                search = NSRange(location: next, length: ns.length - next)
            }
        }

        for (wrong, right) in typos {
            each(wrong) { add(.typo, $0, right, "「\(wrong)」應為「\(right)」") }
        }
        for (cn, tw) in regional {
            each(cn) { add(.regional, $0, tw, "「\(cn)」是大陸用語，台灣通常寫「\(tw)」") }
        }
        // 簡體字：逐字看
        var idx = 0
        for ch in text {
            let len = String(ch).utf16.count
            if let t = simplified[ch] {
                add(.simplified, NSRange(location: idx, length: len), String(t), "「\(ch)」是簡體字，正體字是「\(t)」")
            }
            idx += len
        }

        let cjk = "[\\u3400-\\u9FFF\\uF900-\\uFAFF]"
        let rules: [(String, ProofIssue.Kind, (String) -> String?, String)] = [
            // 中文字旁邊的半形標點
            ("(?<=\(cjk)),|,(?=\(cjk))", .punctuation, { _ in "，" }, "中文句子裡請用全形逗號「，」"),
            ("(?<=\(cjk));|;(?=\(cjk))", .punctuation, { _ in "；" }, "中文句子裡請用全形分號「；」"),
            ("(?<=\(cjk)):(?!//)", .punctuation, { _ in "：" }, "中文句子裡請用全形冒號「：」"),
            ("(?<=\(cjk))\\?", .punctuation, { _ in "？" }, "中文句子裡請用全形問號「？」"),
            ("(?<=\(cjk))!", .punctuation, { _ in "！" }, "中文句子裡請用全形驚嘆號「！」"),
            ("(?<=\(cjk))\\.(?=\\s|$|\(cjk))", .punctuation, { _ in "。" }, "中文句子結尾請用全形句號「。」"),
            ("(?<=\(cjk))\\((?=[^)]*\(cjk))", .punctuation, { _ in "（" }, "中文括號請用全形「（」"),
            ("(?<=\(cjk))\\)|\\)(?=\(cjk))", .punctuation, { _ in "）" }, "中文括號請用全形「）」"),
            // 重複的標點
            ("([，。、；：！？])\\1+", .punctuation, { s in String(s.prefix(1)) }, "標點重複了"),
            // 中文字中間的空格
            ("(?<=\(cjk))[ \\t]+(?=\(cjk))", .spacing, { _ in "" }, "中文字之間多了空格"),
            // 英文重複單字
            ("(\\p{Han}{2})\\1", .repeated, { s in String(s.prefix(2)) }, "同一個詞連續寫了兩次"),
            ("\\b([A-Za-z]{2,})\\s+\\1\\b", .repeated, { s in String(s.split(separator: " ").first ?? "") }, "英文單字重複了"),
            // a + 母音開頭
            ("\\b[Aa] (?=[aeioAEIO][a-z])(?!one|once|eu|uni|use)", .grammar, { s in s.hasPrefix("A") ? "An " : "an " }, "母音開頭的字前面要用 an")
        ]
        for (pattern, kind, rep, msg) in rules {
            guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            for m in re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) {
                let s = ns.substring(with: m.range)
                add(kind, m.range, rep(s), msg)
            }
        }
        // 重複的虛字：「的的」「是是」
        idx = 0
        var prev: Character?
        var prev2: Character?
        var prevIdx = 0
        for ch in text {
            let len = String(ch).utf16.count
            // 「目的的」「是是非非」這類是正常的
            if let p = prev, p == ch, repeatable.contains(ch), !(ch == "的" && prev2 == "目"), !(ch == "是" && prev2 == nil) {
                add(.repeated, NSRange(location: prevIdx, length: 2 * len), String(ch), "「\(ch)」重複了")
            }
            prev2 = prev; prev = ch; prevIdx = idx
            idx += len
        }
        // 太長的句子（中文超過 120 字沒有句號）
        if let re = try? NSRegularExpression(pattern: "[^。！？\\n.!?]{120,}", options: []) {
            for m in re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) {
                let s = ns.substring(with: m.range)
                let cjkCount = s.unicodeScalars.filter { (0x3400...0x9FFF).contains(Int($0.value)) }.count
                guard cjkCount > 80 else { continue }
                add(.style, NSRange(location: m.range.location, length: min(m.range.length, 20)), nil,
                    "這一句超過 \(s.count) 字還沒有句號，讀起來會很吃力，建議拆成兩三句")
            }
        }
        return issues.sorted { $0.range.location < $1.range.location }
    }

    /// 把選定的建議套用到文字上（從後面往前改，位置才不會跑掉）
    public static func apply(_ issues: [ProofIssue], to text: String) -> String {
        let ms = NSMutableString(string: text)
        for i in issues.sorted(by: { $0.range.location > $1.range.location }) {
            guard let rep = i.replacement, i.range.location + i.range.length <= ms.length,
                  ms.substring(with: i.range) == i.original else { continue }
            ms.replaceCharacters(in: i.range, with: rep)
        }
        return ms as String
    }
}
