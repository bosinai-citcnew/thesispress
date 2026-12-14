import XCTest
@testable import ThesisCore

final class AIAssistTests: XCTestCase {
    let fakeKey = "test-key-not-real"
    let text = "近年來，生成式人工智慧工具快速普及 [@wang2024]。"

    func bodyJSON(_ r: URLRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: r.httpBody ?? Data())) as? [String: Any] ?? [:]
    }

    /// 送出的內容只有模型、指令和選取的文字；金鑰只在標頭
    func testRequestsCarryOnlySelectedTextAndInstruction() throws {
        var doc = Samples.document(for: TemplateID.zhThesis)
        doc.meta.authorZh = "測試姓名甲"
        let instr = AIAssist.instruction(.polish)
        for p in AIProvider.allCases {
            let r = try AIAssist.request(provider: p, model: "", key: fakeKey, instruction: instr, text: text)
            XCTAssertEqual(r.httpMethod, "POST")
            XCTAssertEqual(r.url?.scheme, "https")
            XCTAssertEqual(r.url?.host, p.host)
            let raw = String(data: r.httpBody ?? Data(), encoding: .utf8) ?? ""
            XCTAssertFalse(raw.contains(fakeKey), "key must not be in the body for \(p)")
            XCTAssertFalse(raw.contains("測試姓名甲"))
            XCTAssertTrue(raw.contains("生成式人工智慧"), raw)
            let headers = r.allHTTPHeaderFields ?? [:]
            XCTAssertTrue(headers.values.contains { $0.contains(fakeKey) }, "key goes in a header for \(p)")
            let body = bodyJSON(r)
            switch p {
            case .claude:
                XCTAssertEqual(Set(body.keys), ["model", "max_tokens", "system", "messages"])
                XCTAssertEqual(body["model"] as? String, "claude-opus-5-5")
                XCTAssertEqual(headers["anthropic-version"], "2026-10-21")
                XCTAssertNil(body["temperature"])
            case .chatgpt:
                XCTAssertEqual(Set(body.keys), ["model", "messages"])
                XCTAssertEqual(headers["Authorization"], "Bearer \(fakeKey)")
            case .gemini:
                XCTAssertEqual(Set(body.keys), ["systemInstruction", "contents"])
                XCTAssertTrue(r.url!.path.hasSuffix("/models/gemini-2.5-flash:generateContent"), r.url!.path)
                XCTAssertNil(r.url?.query, "key must not be in the URL")
            }
        }
    }

    func testCustomModelAndMissingInput() throws {
        let r = try AIAssist.request(provider: .chatgpt, model: " my-model ", key: fakeKey, instruction: "x", text: "y")
        XCTAssertEqual(bodyJSON(r)["model"] as? String, "my-model")
        XCTAssertThrowsError(try AIAssist.request(provider: .claude, model: "", key: "", instruction: "x", text: "y")) {
            XCTAssertEqual($0 as? AIError, .noKey)
        }
        XCTAssertThrowsError(try AIAssist.request(provider: .claude, model: "", key: fakeKey, instruction: "x", text: "  \n")) {
            XCTAssertEqual($0 as? AIError, .noText)
        }
    }

    func testInstructionsKeepMarkup() {
        let i = AIAssist.instruction(.academic)
        XCTAssertTrue(i.contains("[@代號]"))
        XCTAssertTrue(i.contains("不要新增原文沒有的文獻"))
        XCTAssertTrue(AIAssist.instruction(.custom, custom: "改成三點").hasSuffix("改成三點"))
        XCTAssertFalse(AIAssist.instruction(.explain).contains("只回傳處理後的文字"))
        let web = AIAssist.webPrompt(.toEnglish, text: text)
        XCTAssertTrue(web.hasSuffix(text))
        XCTAssertTrue(web.contains("翻譯成學術英文"))
    }

    func testParseResponses() throws {
        let claude = #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"潤飾後的句子。"}],"stop_reason":"end_turn"}"#
        XCTAssertEqual(try AIAssist.parse(provider: .claude, status: 200, data: Data(claude.utf8)), "潤飾後的句子。")
        let refusal = #"{"content":[],"stop_reason":"refusal"}"#
        XCTAssertThrowsError(try AIAssist.parse(provider: .claude, status: 200, data: Data(refusal.utf8))) {
            XCTAssertEqual($0 as? AIError, .refused)
        }
        let openai = #"{"choices":[{"message":{"role":"assistant","content":"Polished."}}]}"#
        XCTAssertEqual(try AIAssist.parse(provider: .chatgpt, status: 200, data: Data(openai.utf8)), "Polished.")
        let gemini = #"{"candidates":[{"content":{"parts":[{"text":"第一段"},{"text":"第二段"}]},"finishReason":"STOP"}]}"#
        XCTAssertEqual(try AIAssist.parse(provider: .gemini, status: 200, data: Data(gemini.utf8)), "第一段第二段")
        let err = #"{"error":{"message":"invalid x-api-key","type":"authentication_error"}}"#
        XCTAssertThrowsError(try AIAssist.parse(provider: .claude, status: 401, data: Data(err.utf8))) { e in
            XCTAssertEqual(e as? AIError, .http(401, "invalid x-api-key"))
            XCTAssertTrue(e.localizedDescription.contains("金鑰"))
        }
        XCTAssertThrowsError(try AIAssist.parse(provider: .chatgpt, status: 200, data: Data("{}".utf8))) {
            XCTAssertEqual($0 as? AIError, .empty)
        }
    }

    func testTidy() {
        XCTAssertEqual(AIAssist.tidy("```\n第一行\n第二行\n```"), "第一行\n第二行")
        XCTAssertEqual(AIAssist.tidy("  沒有包起來  "), "沒有包起來")
    }

    func testReadiness() {
        var empty = ThesisDocument(templateID: TemplateID.zhThesis)
        empty.body = ""
        let a = Readiness.check(empty)
        XCTAssertTrue(a.contains { $0.id == "title" && !$0.done })
        XCTAssertTrue(a.contains { $0.id == "chapters" && !$0.done })
        XCTAssertTrue(a.contains { $0.id == "abstractEn" })

        let sample = Samples.document(for: TemplateID.zhThesis)
        let b = Readiness.check(sample)
        XCTAssertTrue(b.contains { $0.id == "sample" && !$0.done }, "sample cover details should be flagged")
        XCTAssertTrue(b.contains { $0.id == "chapters" && $0.done })
        XCTAssertTrue(b.contains { $0.id == "citations" && $0.done })

        var mine = sample
        mine.meta.authorZh = "陳同學"
        XCTAssertFalse(Readiness.check(mine).contains { $0.id == "sample" })

        var missing = sample
        missing.body += "\n另一句 [@nobody2020]。"
        let c = Readiness.check(missing)
        XCTAssertTrue(c.contains { $0.id == "citations" && !$0.done && $0.hint.contains("nobody2020") })

        let en = Readiness.check(Samples.document(for: TemplateID.enAPA))
        XCTAssertFalse(en.contains { $0.id == "abstractZh" })
        XCTAssertFalse(en.contains { $0.id == "advisor" })
    }

    /// 專案是公開的：程式碼裡不能有看起來像真的金鑰
    func testNoKeysInSource() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let patterns = ["sk-ant-", "sk-proj-", "AIzaSy"]
        let fm = FileManager.default
        guard let e = fm.enumerator(at: root.appendingPathComponent("Sources"), includingPropertiesForKeys: nil) else { return }
        for case let url as URL in e where url.pathExtension == "swift" {
            let s = try String(contentsOf: url, encoding: .utf8)
            for p in patterns { XCTAssertFalse(s.contains(p), "\(url.lastPathComponent) contains \(p)") }
        }
    }
}
