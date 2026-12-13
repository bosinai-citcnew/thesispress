import AppKit
import ThesisCore

/// 英文拼字和文法：用 macOS 內建的檢查器（和「文字編輯」「Pages」同一套），只檢查英文的部分。
enum EnglishChecker {

    static func check(_ text: String) -> [ProofIssue] {
        guard !text.isEmpty else { return [] }
        let checker = NSSpellChecker.shared
        let ns = text as NSString
        guard let re = try? NSRegularExpression(pattern: "[A-Za-z][A-Za-z0-9 ,;:'’\"()\\-.!?]{10,}", options: []) else { return [] }
        let tag = NSSpellChecker.uniqueSpellDocumentTag()
        let autoLang = checker.automaticallyIdentifiesLanguages
        let oldLang = checker.language()
        checker.automaticallyIdentifiesLanguages = false
        _ = checker.setLanguage("en")
        defer {
            checker.closeSpellDocument(withTag: tag)
            checker.automaticallyIdentifiesLanguages = autoLang
            _ = checker.setLanguage(oldLang)
        }

        var issues: [ProofIssue] = []
        let types = NSTextCheckingResult.CheckingType.spelling.rawValue | NSTextCheckingResult.CheckingType.grammar.rawValue
        for m in re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) {
            let seg = ns.substring(with: m.range)
            // 至少要有兩個英文字才檢查
            guard seg.split(separator: " ").count >= 2 else { continue }
            let segNS = seg as NSString
            let results = checker.check(seg, range: NSRange(location: 0, length: segNS.length),
                                        types: NSTextCheckingTypes(types), options: nil,
                                        inSpellDocumentWithTag: tag, orthography: nil, wordCount: nil)
            for r in results {
                if r.resultType == .spelling {
                    let word = segNS.substring(with: r.range)
                    // 大寫開頭的多半是人名、地名，略過
                    if let f = word.first, f.isUppercase { continue }
                    let guesses = checker.guesses(forWordRange: r.range, in: seg, language: "en", inSpellDocumentWithTag: tag) ?? []
                    let range = NSRange(location: m.range.location + r.range.location, length: r.range.length)
                    let msg = guesses.isEmpty ? "英文拼字可能有誤：\(word)" : "英文拼字可能有誤：\(word)，是不是「\(guesses.prefix(3).joined(separator: "、"))」？"
                    issues.append(ProofIssue(kind: .spelling, range: range, original: word, replacement: guesses.first, message: msg))
                } else if r.resultType == .grammar {
                    for detail in r.grammarDetails ?? [] {
                        guard let v = detail[NSGrammarRange] as? NSValue else { continue }
                        let dr = v.rangeValue
                        let local = NSRange(location: r.range.location + dr.location, length: dr.length)
                        guard local.location + local.length <= segNS.length, local.length > 0 else { continue }
                        let desc = (detail[NSGrammarUserDescription] as? String) ?? "英文文法可能有問題"
                        let fixes = detail[NSGrammarCorrections] as? [String] ?? []
                        let range = NSRange(location: m.range.location + local.location, length: local.length)
                        issues.append(ProofIssue(kind: .grammar, range: range, original: segNS.substring(with: local),
                                                 replacement: fixes.first, message: "英文文法：\(desc)"))
                    }
                }
            }
        }
        return issues
    }
}
