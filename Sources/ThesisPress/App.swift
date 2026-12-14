import SwiftUI
import AppKit
import ThesisCore

struct ThesisPressApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: ThesisFile()) { file in
            ContentView(doc: file.$document.document)
        }
        .commands {
            CommandGroup(replacing: .help) {
                Button("論文排版小幫手說明") { HelpWindow.show() }
            }
        }
    }
}

@main
@MainActor
enum Entry {
    static func main() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--render-samples"), i + 1 < args.count {
            exit(SelfTest.renderSamples(to: URL(fileURLWithPath: args[i + 1])))
        }
        if let i = args.firstIndex(of: "--import"), i + 2 < args.count {
            exit(SelfTest.importFile(URL(fileURLWithPath: args[i + 1]), to: URL(fileURLWithPath: args[i + 2])))
        }
        if let i = args.firstIndex(of: "--lookup"), i + 1 < args.count {
            exit(SelfTest.lookup(to: URL(fileURLWithPath: args[i + 1])))
        }
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            Snapshot.run(to: URL(fileURLWithPath: args[i + 1]))
            exit(0)
        }
        ThesisPressApp.main()
    }
}

/// 說明視窗
@MainActor
enum HelpWindow {
    static var window: NSWindow?
    static func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 620),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            w.title = "怎麼使用"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: HelpView())
            w.center()
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
    }
}

struct HelpView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("怎麼使用").font(.title).bold()
                Group {
                    Text("1. 開新檔案，選一個範本（中文學位論文、中文期刊、英文學位論文、英文 APA）。")
                    Text("2. 把 Word 檔、文字檔或圖片拖進「內文」，或按「匯入檔案」；Google 文件用「Google 文件」按鈕貼上分享連結。")
                    Text("3. 選一行，按「章標題」「節標題」設定層級。章節編號、目錄、圖表目錄和頁碼都會自動產生。")
                    Text("4. 在「基本資料」填題目、姓名、學校，封面就會出現；「摘要與誌謝」有自己的分頁。")
                    Text("5. 文獻：到「參考文獻」分頁貼上 DOI、ISBN 或標題自動帶出資料，或匯入 Zotero、EndNote、Google 學術的 .bib／.ris 檔。在內文按「引用」插入，參考文獻清單會照範本格式自動排好。")
                    Text("6. 按「校對」找錯別字和英文文法，按「AI 風格」看看文字像不像 AI 寫的並拿到修改建議。")
                    Text("7. AI 協作：選取一段文字，按「AI」或右鍵選「AI 協作」，自己選 Claude、ChatGPT 或 Gemini 幫忙潤飾、改學術語氣、翻譯或給建議。有自己的 API 金鑰就能在 App 裡直接拿到結果（金鑰只存在鑰匙圈）；沒有金鑰會幫你複製文字並打開網頁版。只會送出你選取的那段文字。")
                    Text("8. 左下角的「完成度」會列出還沒填的地方，按「去填」直接跳過去。")
                    Text("9. 右邊是即時預覽。完成後按「匯出」存成 PDF 或 Word。")
                }
                Divider()
                Text("內文的寫法").font(.headline)
                Text(verbatim: """
                # 第一章　緒論          → 章
                ## 第一節　研究背景     → 節
                ### 一、小標題          → 第三層
                一般文字每一行就是一段
                **粗體**　*斜體*
                - 項目符號　1. 編號清單
                > 引文
                [圖] 圖片名稱.png | 圖說
                [表] 表的名稱
                | 欄位一 | 欄位二 |
                | 內容 | 內容 |
                [換頁]
                [@wang2024]            →（王小明，2024）
                [@wang2024, 頁 12]     →（王小明，2024，頁 12）
                [@wang2024; @lee2023]  → 一次引用兩篇
                @wang2024              → 王小明（2024），當句子主詞
                """)
                .font(.system(.body, design: .monospaced))
                Text("章節編號（第一章、第一節、1.1）由範本自動加上；如果你已經自己寫了編號，也會照用不重複。")
                    .font(.caption).foregroundColor(.secondary)
                Divider()
                Text("快速鍵").font(.headline)
                Text(verbatim: """
                ⌥⌘1 / ⌥⌘2 / ⌥⌘3   章、節、小節標題
                ⌥⌘0              改回一般段落
                ⌘B  ⌘I           粗體、斜體
                ⇧⌘R              插入引用
                ⇧⌘J              AI 協作
                ⇧⌘K              校對
                ⇧⌘I              匯入檔案
                ⌘E  ⇧⌘E          匯出 PDF、Word
                """)
                .font(.system(.body, design: .monospaced))
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// CI 用的自我檢查：把四個範本的範例排成 PDF 和 Word，檢查匯入
@MainActor
enum SelfTest {
    static func chartPNG() -> Data {
        let size = NSSize(width: 800, height: 450)
        let img = NSImage(size: size)
        img.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let values: [CGFloat] = [0.35, 0.62, 0.48, 0.81, 0.7]
        let colors: [NSColor] = [.systemBlue, .systemTeal, .systemGreen, .systemOrange, .systemPurple]
        for (i, v) in values.enumerated() {
            colors[i].setFill()
            NSRect(x: 80 + CGFloat(i) * 140, y: 50, width: 90, height: 340 * v).fill()
        }
        NSColor.black.setStroke()
        let axis = NSBezierPath()
        axis.move(to: NSPoint(x: 60, y: 400)); axis.line(to: NSPoint(x: 60, y: 50)); axis.line(to: NSPoint(x: 760, y: 50))
        axis.lineWidth = 2
        axis.stroke()
        img.unlockFocus()
        guard let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return Data() }
        return png
    }

    static func renderSamples(to dir: URL) -> Int32 {
        _ = NSApplication.shared
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var log = ""
        var failed = false
        let chart = chartPNG()
        for id in TemplateID.all {
            var doc = Samples.document(for: id)
            doc.assets["chart.png"] = chart
            let zh = doc.template.isChinese
            let marker = zh ? "[圖] chart.png | 各組平均分數比較" : "[Figure] chart.png | Mean scores by group"
            // 放在第二個 ## 標題前面
            var lines = doc.body.components(separatedBy: "\n")
            let idx = lines.indices.filter { lines[$0].hasPrefix("## ") }.dropFirst().first ?? lines.count
            lines.insert(marker, at: idx)
            doc.body = lines.joined(separator: "\n")

            let (r, composed) = PreviewModel.renderNow(doc)
            let docx = DocxWriter.make(composed, assets: doc.assets, pageLabels: r.pageLabels)
            do {
                try r.pdf.write(to: dir.appendingPathComponent("\(id).pdf"))
                try docx.write(to: dir.appendingPathComponent("\(id).docx"))
                try doc.encoded().write(to: dir.appendingPathComponent("\(id).thesis"))
            } catch {
                log += "\(id): write error \(error)\n"; failed = true
            }
            log += "== \(id)\n"
            log += "pages: \(r.pageCount)  pdf bytes: \(r.pdf.count)  docx bytes: \(docx.count)\n"
            log += "cjk font: \(FontKit.cjkFamily(composed.template.cjkFont))\n"
            log += "missing: \(composed.missingAssets)\n"
            log += "toc: \(composed.toc.map { "\($0.text) … \(r.pageLabels[$0.id] ?? "?")" })\n"
            log += "figures: \(composed.figures.map { "\($0.text) … \(r.pageLabels[$0.id] ?? "?")" })\n"
            log += "tables: \(composed.tables.map { "\($0.text) … \(r.pageLabels[$0.id] ?? "?")" })\n"
            if r.pageCount < 1 || r.pdf.count < 1000 || !composed.missingAssets.isEmpty { failed = true; log += "FAIL\n" }

            // 再匯入一次自己產生的 docx
            if let back = DocxReader.read(docx, imagePrefix: "rt", inflate: Importer.inflate) {
                log += "docx re-import: \(back.body.count) chars, \(back.images.count) images\n"
            } else { log += "docx re-import FAILED\n"; failed = true }

            let refs = composed.flows.flatMap { $0.items }.compactMap { item -> String? in
                if case .reference(let s) = item { return s }; return nil
            }
            log += "references (\(refs.count)):\n" + refs.map { "  \($0)\n" }.joined()
            log += "missing citations: \(composed.missingCitations)\n"
            if !composed.missingCitations.isEmpty || refs.count < 3 { failed = true; log += "FAIL citations\n" }
            let resolvedBody = Citations.resolve(doc).document.body
            log += "body with citations:\n" + resolvedBody.components(separatedBy: "\n").filter { $0.contains("(") || $0.contains("（") }.map { "  \($0)\n" }.joined()

            let proof = Proofreader.check(doc.body) + EnglishChecker.check(doc.body)
            log += "proofread issues: \(proof.count)\n"
            for p in proof.prefix(8) { log += "  [\(p.kind.rawValue)] \(p.original) → \(p.replacement ?? "-")  \(p.message)\n" }
            let ai = AIStyle.analyze(doc.body)
            log += "ai style: \(ai.score) \(ai.level.rawValue)\n"
        }
        // 英文拼字檢查器是否運作
        let eng = EnglishChecker.check("This sentense have a error in it.")
        log += "english checker on a bad sentence: \(eng.map { "\($0.kind.rawValue):\($0.original)→\($0.replacement ?? "-")" })\n"
        try? log.write(to: dir.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        print(log)
        return failed ? 1 : 0
    }

    /// 上網查文獻（DOI、Crossref 標題搜尋、ISBN），結果寫到檔案
    static func lookup(to out: URL) -> Int32 {
        _ = NSApplication.shared
        final class Box { var text = ""; var done = false; var ok = 0 }
        let box = Box()
        let queries = ["10.1207/s15430421tip4102_2", "Becoming a self-regulated learner: An overview", "9780262035613"]
        Task.detached {
            var text = ""
            var ok = 0
            for q in queries {
                text += "== \(q)  [\(SourceLookup.classify(q))]\n"
                do {
                    let found = try await SourceLookup.search(q)
                    ok += 1
                    for s in found.prefix(3) { text += "  \(Cite.reference(s))\n" }
                } catch {
                    text += "  ERROR: \(error.localizedDescription)\n"
                }
            }
            let t = text, n = ok
            await MainActor.run { box.text = t; box.ok = n; box.done = true }
        }
        let deadline = Date().addingTimeInterval(90)
        while !box.done && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
        try? box.text.write(to: out, atomically: true, encoding: .utf8)
        print(box.text)
        return box.ok > 0 ? 0 : 1
    }

    static func importFile(_ url: URL, to out: URL) -> Int32 {
        _ = NSApplication.shared
        do {
            let r = try Importer.importDocument(url, existing: [])
            let text = "title: \(r.title ?? "-")\nimages: \(r.images.keys.sorted())\n----\n\(r.text)"
            try text.write(to: out, atomically: true, encoding: .utf8)
            print(text.prefix(2000))
            return r.text.isEmpty ? 1 : 0
        } catch {
            print("import failed: \(error.localizedDescription)")
            return 1
        }
    }
}

/// CI 用：把主要畫面畫成圖片，確認版面正常
@MainActor
enum Snapshot {
    final class Holder: ObservableObject { @Published var doc: ThesisDocument; init(_ d: ThesisDocument) { doc = d } }

    struct Root: View {
        @ObservedObject var holder: Holder
        var tab: EditorTab = .body
        var body: some View { ContentView(doc: $holder.doc, initialTab: tab) }
    }

    static func capture(_ view: NSView, size: NSSize, wait: Double, to url: URL) {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: 40, y: 40), size: size),
                         styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = view
        w.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        guard let content = w.contentView, let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
        content.cacheDisplay(in: content.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: url) }
        // 也用系統截圖抓整個視窗（含 PDF 預覽）
        // CGWindowListCreateImage 在新版 SDK 已標成淘汰，直接呼叫可能編譯不過；改成執行時再找這個函式
        typealias WindowCapture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        if let lib = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY),
           let sym = dlsym(lib, "CGWindowListCreateImage"),
           let cg = unsafeBitCast(sym, to: WindowCapture.self)(CGRect.null, 8 /* optionIncludingWindow */,
                                                                CGWindowID(w.windowNumber), 1 /* boundsIgnoreFraming */)?.takeRetainedValue() {
            let r = NSBitmapImageRep(cgImage: cg)
            if let png = r.representation(using: .png, properties: [:]) {
                try? png.write(to: url.deletingPathExtension().appendingPathExtension("window.png"))
            }
        }
        w.orderOut(nil)
    }

    static func run(to dir: URL) {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.activate(ignoringOtherApps: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for id in [TemplateID.zhThesis, TemplateID.enAPA] {
            var doc = Samples.document(for: id)
            doc.assets["chart.png"] = SelfTest.chartPNG()
            let holder = Holder(doc)
            capture(NSHostingView(rootView: Root(holder: holder)), size: NSSize(width: 1280, height: 820), wait: 6,
                    to: dir.appendingPathComponent("main-\(id).png"))
            capture(NSHostingView(rootView: AIStyleSheet(doc: doc, onClose: {})), size: NSSize(width: 640, height: 600), wait: 2,
                    to: dir.appendingPathComponent("ai-\(id).png"))
            var typo = doc
            typo.body = id == TemplateID.zhThesis
                ? "# 第一章　緒論\n本研究的目地是探討學生的學習成效,並且在做在一次分析。这个结果很重要。\n其實其實這個部分份需要再確認確認。"
                : "# Introduction\nThis sentense have a error. Their is many reason to beleive the the result."
            let h2 = Holder(typo)
            let editor = EditorController()
            capture(NSHostingView(rootView: ProofreadSheet(doc: Binding(get: { h2.doc }, set: { h2.doc = $0 }), editor: editor,
                                                           onSelect: { _ in }, onClose: {})),
                    size: NSSize(width: 680, height: 560), wait: 3, to: dir.appendingPathComponent("proof-\(id).png"))
        }
        // 文獻庫、引用、查詢、編輯
        var zh = Samples.document(for: TemplateID.zhThesis)
        zh.assets["chart.png"] = SelfTest.chartPNG()
        capture(NSHostingView(rootView: Root(holder: Holder(zh), tab: .references)), size: NSSize(width: 1280, height: 820), wait: 5,
                to: dir.appendingPathComponent("references-zh.png"))
        capture(NSHostingView(rootView: CitePickerSheet(sources: zh.sources, chineseDoc: true, onInsert: { _ in }, onAddSources: {}, onCancel: {})),
                size: NSSize(width: 600, height: 560), wait: 2, to: dir.appendingPathComponent("cite-picker.png"))
        capture(NSHostingView(rootView: SourceLookupSheet(existing: [], onAdd: { _ in }, onClose: {})),
                size: NSSize(width: 620, height: 420), wait: 1, to: dir.appendingPathComponent("lookup.png"))
        capture(NSHostingView(rootView: SourceEditorSheet(original: zh.sources.first, library: zh.sources, chineseDoc: true, onSave: { _ in }, onCancel: {})),
                size: NSSize(width: 600, height: 720), wait: 1, to: dir.appendingPathComponent("source-editor.png"))
        // AI 協作、AI 設定、空白文件的開始畫面
        let para = zh.body.components(separatedBy: "\n").first { !$0.hasPrefix("#") && $0.count > 20 } ?? "測試段落"
        capture(NSHostingView(rootView: AIAssistSheet(text: para, chineseDoc: true, onApply: { _, _ in }, onClose: {})),
                size: NSSize(width: 640, height: 520), wait: 1, to: dir.appendingPathComponent("ai-assist.png"))
        capture(NSHostingView(rootView: AISettingsSheet(onClose: {})),
                size: NSSize(width: 560, height: 520), wait: 1, to: dir.appendingPathComponent("ai-settings.png"))
        var blank = ThesisDocument(templateID: TemplateID.zhThesis)
        blank.body = ""
        capture(NSHostingView(rootView: Root(holder: Holder(blank))), size: NSSize(width: 1280, height: 820), wait: 4,
                to: dir.appendingPathComponent("start.png"))
        capture(NSHostingView(rootView: TemplateChooser { _, _ in }), size: NSSize(width: 620, height: 520), wait: 2,
                to: dir.appendingPathComponent("chooser.png"))
        capture(NSHostingView(rootView: GoogleDocSheet(link: "", onImport: { _, _, _ in }, onCancel: {})),
                size: NSSize(width: 560, height: 320), wait: 1, to: dir.appendingPathComponent("google.png"))
    }
}
