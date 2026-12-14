import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ThesisCore

enum EditorTab: String, CaseIterable, Identifiable {
    case info = "基本資料"
    case abstract = "摘要與誌謝"
    case body = "內文"
    case references = "參考文獻"
    case appendix = "附錄"
    case layout = "版面"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .info: return "person.text.rectangle"
        case .abstract: return "text.quote"
        case .body: return "doc.text"
        case .references: return "books.vertical"
        case .appendix: return "paperclip"
        case .layout: return "ruler"
        }
    }
}

enum ActiveSheet: Identifiable, Hashable {
    case chooser, google, proofread, aiStyle, cite, ai(AIAction), aiSettings
    var id: Int { hashValue }
}

struct ContentView: View {
    @Binding var doc: ThesisDocument
    @StateObject private var preview = PreviewModel()
    @State private var tab: EditorTab = .body
    @State private var sheet: ActiveSheet?
    @State private var message: String?
    @State private var dropTargeted = false
    @State private var syncing = false
    @State private var confirmSync = false
    @State private var editor = EditorController()
    @State private var aiTarget: (range: NSRange, text: String)?
    @State private var showChecklist = false

    init(doc: Binding<ThesisDocument>, initialTab: EditorTab = .body) {
        _doc = doc
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    ForEach(EditorTab.allCases) { t in Text(t.rawValue).tag(t) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(10)
                Divider()
                Group {
                    switch tab {
                    case .info: InfoPanel(doc: $doc)
                    case .abstract: AbstractPanel(doc: $doc)
                    case .body: bodyPanel
                    case .references: ReferencesPanel(doc: $doc) { importFile(references: true) }
                    case .appendix: AppendixPanel(doc: $doc)
                    case .layout: LayoutPanel(doc: $doc, fontName: preview.cjkFontName)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minWidth: 460, idealWidth: 560)

            VStack(spacing: 0) {
                PDFPreview(data: preview.pdf)
                Divider()
                statusBar
            }
            .frame(minWidth: 420, idealWidth: 620)
        }
        .frame(minWidth: 1000, minHeight: 680)
        .overlay(dropOverlay)
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted) { providers in
            loadURLs(providers) { urls in handleFiles(urls, at: nil) }
            return true
        }
        .toolbar { toolbarItems }
        .sheet(item: $sheet) { s in
            switch s {
            case .chooser:
                TemplateChooser { id, withSample in
                    if withSample {
                        let keepAssets = doc.assets
                        doc = Samples.document(for: id)
                        doc.assets.merge(keepAssets) { a, _ in a }
                    } else {
                        doc.templateID = id
                    }
                    sheet = nil
                }
            case .google:
                GoogleDocSheet(link: doc.googleDocURL) { result, link, replace in
                    applyGoogle(result, link: link, replace: replace)
                    sheet = nil
                } onCancel: { sheet = nil }
            case .proofread:
                ProofreadSheet(doc: $doc, editor: editor) { range in
                    sheet = nil
                    tab = .body
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { editor.select(range) }
                } onClose: { sheet = nil }
            case .aiStyle:
                AIStyleSheet(doc: doc) { sheet = nil }
            case .cite:
                CitePickerSheet(sources: doc.sources, chineseDoc: doc.template.isChinese) { markup in
                    sheet = nil
                    DispatchQueue.main.async { editor.insertCitation(markup, chinese: doc.template.isChinese) }
                } onAddSources: {
                    sheet = nil
                    tab = .references
                } onCancel: { sheet = nil }
            case .ai(let action):
                AIAssistSheet(text: aiTarget?.text ?? "", chineseDoc: doc.template.isChinese, startAction: action) { result, replace in
                    sheet = nil
                    applyAI(result, replace: replace)
                } onClose: { sheet = nil }
            case .aiSettings:
                AISettingsSheet { sheet = nil }
            }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("好") { message = nil }
        }
        .onAppear {
            if doc.templateID.isEmpty { sheet = .chooser }
            preview.schedule(doc, delay: 0.05)
        }
        .onChange(of: doc) { newValue in preview.schedule(newValue) }
    }

    // MARK: 內文

    var bodyPanel: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button("章標題") { editor.setHeading(1) }.help("把這一行設成章標題（第一章、Chapter 1）　⌥⌘1")
                        .keyboardShortcut("1", modifiers: [.command, .option])
                    Button("節標題") { editor.setHeading(2) }.help("把這一行設成節標題（第一節、1.1）　⌥⌘2")
                        .keyboardShortcut("2", modifiers: [.command, .option])
                    Button("小節") { editor.setHeading(3) }.help("第三層標題（一、、1.1.1）　⌥⌘3")
                        .keyboardShortcut("3", modifiers: [.command, .option])
                    Button("一般段落") { editor.setHeading(0) }.help("改回一般段落　⌥⌘0")
                        .keyboardShortcut("0", modifiers: [.command, .option])
                    Divider().frame(height: 18)
                    Button { editor.wrap("**") } label: { Image(systemName: "bold") }.help("粗體　⌘B").keyboardShortcut("b", modifiers: [.command])
                    Button { editor.wrap("*") } label: { Image(systemName: "italic") }.help("斜體　⌘I（匯入檔案改成 ⇧⌘I）").keyboardShortcut("i", modifiers: [.command])
                    Divider().frame(height: 18)
                    Button { pickImage() } label: { Label("圖片", systemImage: "photo") }
                    Button { editor.insertLine(tableTemplate) } label: { Label("表格", systemImage: "tablecells") }
                    Button { editor.insertLine("[換頁]") } label: { Label("換頁", systemImage: "arrow.down.doc") }
                    Divider().frame(height: 18)
                    Button { sheet = .cite } label: { Label("引用", systemImage: "quote.opening") }
                        .help("從文獻庫插入引用，參考文獻會自動產生").keyboardShortcut("r", modifiers: [.command, .shift])
                    Button { openAI(.polish) } label: { Label("AI", systemImage: "sparkles") }
                        .help("把選取的文字交給 Claude、ChatGPT 或 Gemini 潤飾、翻譯或給建議　⇧⌘J")
                        .keyboardShortcut("j", modifiers: [.command, .shift])
                    outlineMenu
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            Divider()
            ZStack {
                BodyEditor(text: $doc.body, controller: editor, onDropFiles: { urls, index in handleFiles(urls, at: index) },
                           onPasteImage: { data, index in pasteImage(data, at: index) },
                           onContextAction: { id in contextAction(id) })
                if doc.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { startCard }
            }
            Divider()
            Text("提示：從 Word、Google 文件或網頁複製貼上，標題和粗體會一起轉過來；圖片可以直接拖進來或貼上。按右鍵有常用功能。藍色是標題，綠色是圖和表，紫色是引用。")
                .font(.caption).foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
        }
    }

    var tableTemplate: String {
        doc.template.isChinese ? "[表] 表的名稱\n| 欄位一 | 欄位二 | 欄位三 |\n| 內容 | 內容 | 內容 |\n"
                               : "[Table] Table Title\n| Column 1 | Column 2 | Column 3 |\n| Value | Value | Value |\n"
    }

    /// 內文是空的時候，告訴使用者從哪裡開始
    var startCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "doc.badge.plus").font(.system(size: 36)).foregroundColor(.accentColor)
            Text("從這裡開始").font(.title2).bold()
            Text("把 Word 檔、文字檔或圖片拖進來，或選一種方式：").foregroundColor(.secondary)
            VStack(spacing: 8) {
                Button { importFile() } label: { Label("匯入 Word 或文字檔", systemImage: "square.and.arrow.down").frame(width: 230) }
                Button { sheet = .google } label: { Label("從 Google 文件匯入", systemImage: "link").frame(width: 230) }
                Button {
                    let keep = doc.assets
                    let meta = doc.meta
                    doc = Samples.document(for: doc.templateID)
                    doc.assets.merge(keep) { a, _ in a }
                    if !meta.authorZh.isEmpty || !meta.authorEn.isEmpty || !meta.titleZh.isEmpty || !meta.titleEn.isEmpty { doc.meta = meta }
                } label: { Label("先看範例內容", systemImage: "doc.richtext").frame(width: 230) }
            }
            .controlSize(.large)
            Text("也可以直接開始打字，或從別的地方複製貼上。").font(.caption).foregroundColor(.secondary)
        }
        .padding(26)
        .background(.regularMaterial)
        .cornerRadius(14)
        .shadow(radius: 6)
    }

    var readiness: [ReadinessItem] { Readiness.check(doc) }

    var checklistButton: some View {
        let items = readiness
        let done = items.filter(\.done).count
        return Button { showChecklist.toggle() } label: {
            Label("完成度 \(done)/\(items.count)", systemImage: done == items.count ? "checkmark.circle.fill" : "checklist")
                .foregroundColor(done == items.count ? .green : .primary)
        }
        .buttonStyle(.borderless)
        .help("看看論文還有哪些地方沒填")
        .popover(isPresented: $showChecklist, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text(done == items.count ? "都填好了，可以匯出了" : "還差 \(items.count - done) 項").font(.headline)
                ForEach(items) { item in
                    HStack(alignment: .top) {
                        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(item.done ? .green : .orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                            if !item.done && !item.hint.isEmpty {
                                Text(item.hint).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer()
                        if !item.done {
                            Button("去填") { showChecklist = false; go(item.place) }.controlSize(.small)
                        }
                    }
                }
            }
            .padding(16)
            .frame(width: 340)
        }
    }

    func go(_ place: ReadinessItem.Place) {
        switch place {
        case .info: tab = .info
        case .abstract: tab = .abstract
        case .body: tab = .body
        case .references: tab = .references
        }
    }

    // MARK: AI 協作與右鍵選單

    func openAI(_ action: AIAction) {
        tab = .body
        DispatchQueue.main.async {
            guard let target = editor.selectionOrParagraph() else {
                message = "請先在內文選取要交給 AI 的文字（或把游標放在那一段）。"
                return
            }
            aiTarget = target
            sheet = .ai(action)
        }
    }

    func applyAI(_ result: String, replace: Bool) {
        guard let target = aiTarget else { return }
        let ns = doc.body as NSString
        let r = target.range
        guard NSMaxRange(r) <= ns.length, ns.substring(with: r) == target.text else {
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(result, forType: .string)
            message = "原本選取的文字已經改過了，所以沒有自動套用。結果已經複製好，可以自己貼上。"
            return
        }
        if replace {
            editor.replace(r, with: result, select: true)
        } else {
            let piece = (target.text.hasSuffix("\n") ? "" : "\n") + result + (target.text.hasSuffix("\n") ? "\n" : "")
            editor.replace(NSRange(location: NSMaxRange(r), length: 0), with: piece, select: true)
        }
        aiTarget = nil
    }

    func contextAction(_ id: String) {
        switch id {
        case "h1": editor.setHeading(1)
        case "h2": editor.setHeading(2)
        case "h3": editor.setHeading(3)
        case "h0": editor.setHeading(0)
        case "bold": editor.wrap("**")
        case "cite": sheet = .cite
        case "image": pickImage()
        case "table": editor.insertLine(tableTemplate)
        default:
            if id.hasPrefix("ai."), let a = AIAction(rawValue: String(id.dropFirst(3))) { openAI(a) }
        }
    }

    var statusBar: some View {
        HStack(spacing: 10) {
            if preview.rendering { ProgressView().controlSize(.small) }
            checklistButton
            Text("\(doc.template.name)・共 \(preview.pageCount) 頁・\(wordCount)")
            if !preview.missingCitations.isEmpty {
                Label("找不到文獻：\(preview.missingCitations.joined(separator: "、"))", systemImage: "exclamationmark.triangle")
                    .foregroundColor(.orange)
                    .lineLimit(1)
                    .help("內文寫了這些引用代號，但文獻庫裡沒有。到「參考文獻」分頁新增，或改成正確的代號。")
            }
            if !preview.missingImages.isEmpty {
                Label("找不到圖片：\(preview.missingImages.joined(separator: "、"))", systemImage: "exclamationmark.triangle")
                    .foregroundColor(.orange)
                    .lineLimit(1)
            }
            Spacer()
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .alert("重新同步 Google 文件？", isPresented: $confirmSync) {
            Button("取代內文") { syncGoogle() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("會用 Google 文件裡最新的內容取代目前的內文。可以用「編輯」→「還原」復原。")
        }
    }

    @ViewBuilder var dropOverlay: some View {
        if dropTargeted {
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8]))
                .background(Color.accentColor.opacity(0.06))
                .overlay(Text("放開就會加到內文（.bib、.ris 文獻檔會加到文獻庫）").font(.title2).padding(14).background(.regularMaterial).cornerRadius(10))
                .padding(6)
                .allowsHitTesting(false)
        }
    }

    // MARK: 工具列

    @ToolbarContentBuilder var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Picker("範本", selection: $doc.templateID) {
                ForEach(ThesisTemplate.all, id: \.id) { t in Text(t.name).tag(t.id) }
            }
            .frame(width: 210)
            .help("換範本：內容不變，只改排版格式")
        }
        ToolbarItemGroup {
            Button { importFile() } label: { Label("匯入檔案", systemImage: "square.and.arrow.down") }
                .labelStyle(.titleAndIcon)
                .help("匯入 Word、文字檔或圖片　⇧⌘I").keyboardShortcut("i", modifiers: [.command, .shift])
            Button { sheet = .google } label: { Label("Google 文件", systemImage: "link") }
                .labelStyle(.titleAndIcon)
                .help("用分享連結匯入 Google 文件")
            if !doc.googleDocURL.isEmpty {
                Button { confirmSync = true } label: {
                    if syncing { ProgressView().controlSize(.small) } else { Label("重新同步", systemImage: "arrow.triangle.2.circlepath") }
                }
                .help("重新抓 Google 文件最新的內容").disabled(syncing)
            }
            Button { sheet = .proofread } label: { Label("校對", systemImage: "text.badge.checkmark") }
                .labelStyle(.titleAndIcon)
                .help("找錯別字、標點和英文文法").keyboardShortcut("k", modifiers: [.command, .shift])
            Button { sheet = .aiStyle } label: { Label("AI 風格", systemImage: "wand.and.stars") }
                .labelStyle(.titleAndIcon)
                .help("粗略看看文字像不像 AI 寫的，並給修改建議")
            Menu {
                ForEach(AIAction.allCases) { a in
                    Button { openAI(a) } label: { Label(a.name, systemImage: a.icon) }
                }
                Divider()
                Button("AI 設定（金鑰、模型）…") { sheet = .aiSettings }
            } label: { Label("AI 協作", systemImage: "sparkles") }
                .labelStyle(.titleAndIcon)
                .help("把選取的文字交給你選的 Claude、ChatGPT 或 Gemini 潤飾、翻譯或給建議　⇧⌘J")
            Menu {
                Button("匯出 PDF…") { exportPDF() }.keyboardShortcut("e", modifiers: [.command])
                Button("匯出 Word（.docx）…") { exportWord() }.keyboardShortcut("e", modifiers: [.command, .shift])
            } label: { Label("匯出", systemImage: "square.and.arrow.up") }
                .labelStyle(.titleAndIcon)
        }
    }

    // MARK: 動作

    func loadURLs(_ providers: [NSItemProvider], _ done: @escaping ([URL]) -> Void) {
        // 各檔案的回呼可能同時在不同執行緒進來，用鎖保護收集的結果
        final class Collected { var urls: [URL] = []; let lock = NSLock() }
        let collected = Collected()
        let group = DispatchGroup()
        for p in providers where p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            group.enter()
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                var found: URL?
                if let d = item as? Data, let u = URL(dataRepresentation: d, relativeTo: nil) { found = u }
                else if let u = item as? URL { found = u }
                if let u = found { collected.lock.lock(); collected.urls.append(u); collected.lock.unlock() }
            }
        }
        group.notify(queue: .main) { done(collected.urls) }
    }

    /// 拖進來或選進來的檔案：圖片插入成圖，文件把內容插進內文
    func handleFiles(_ urls: [URL], at index: Int?) {
        var failures: [String] = []
        var insertAt = index
        var addedSources = 0
        var gotBodyContent = false
        for url in urls {
            let ext = url.pathExtension.lowercased()
            if Importer.referenceExtensions.contains(ext) {
                guard let data = try? Data(contentsOf: url), let text = Importer.decodeText(data) else {
                    failures.append("讀不出「\(url.lastPathComponent)」。"); continue
                }
                let found = SourceImport.parse(text)
                if found.isEmpty { failures.append("「\(url.lastPathComponent)」裡沒有讀到文獻。請確認是 BibTeX、RIS 或 CSL JSON 格式。"); continue }
                addedSources += SourceKeys.add(found, to: &doc.sources).count
                continue
            }
            gotBodyContent = true
            if Importer.imageExtensions.contains(ext) {
                guard let (data, kind) = Importer.imageData(url) else { failures.append(url.lastPathComponent); continue }
                var base = url.deletingPathExtension().lastPathComponent
                if base.isEmpty { base = "image" }
                let name = Importer.uniqueName("\(base).\(kind == "jpeg" ? "jpg" : kind)", existing: Set(doc.assets.keys))
                doc.assets[name] = data
                let caption = url.deletingPathExtension().lastPathComponent
                insertText(doc.template.isChinese ? "[圖] \(name) | \(caption)" : "[Figure] \(name) | \(caption)", at: &insertAt)
            } else {
                do {
                    let r = try Importer.importDocument(url, existing: Set(doc.assets.keys))
                    for (k, v) in r.images { doc.assets[k] = v }
                    fillTitle(r.title)
                    insertText(r.text, at: &insertAt)
                } catch {
                    failures.append(error.localizedDescription)
                }
            }
        }
        if gotBodyContent { tab = .body } else if addedSources > 0 { tab = .references }
        var notes = failures
        if addedSources > 0 { notes.insert("已經把 \(addedSources) 筆文獻加進文獻庫。到內文按「引用」就能插入。", at: 0) }
        if !notes.isEmpty { message = notes.joined(separator: "\n") }
    }

    /// 貼上的圖片：存成圖檔，插入一行 [圖]
    func pasteImage(_ data: Data, at index: Int) {
        let name = Importer.uniqueName("pasted-image.png", existing: Set(doc.assets.keys))
        doc.assets[name] = data
        var i: Int? = index
        insertText(doc.template.isChinese ? "[圖] \(name) | 圖說" : "[Figure] \(name) | Caption", at: &i)
    }

    /// 內文字數：中文算字，英文算詞
    var wordCount: String {
        var plain = 0, words = 0
        for line in doc.body.components(separatedBy: "\n") {
            let l = line.trimmingCharacters(in: .whitespaces)
            if l.hasPrefix("[圖]") || l.hasPrefix("[表]") || l.hasPrefix("|") || l.lowercased().hasPrefix("[figure]") || l.lowercased().hasPrefix("[table]") { continue }
            let text = l.replacingOccurrences(of: "\\[-?@[^\\]]*\\]", with: "", options: .regularExpression)
            plain += text.unicodeScalars.filter { FontKit.isCJK($0) }.count
            words += text.split { !($0.isLetter || $0.isNumber) || ($0.unicodeScalars.first.map { FontKit.isCJK($0) } ?? false) }.count
        }
        return doc.template.isChinese ? "內文約 \(plain + words) 字" : "\(words) words"
    }

    /// 內文的章節，給「跳到」選單用
    var outline: [(level: Int, title: String, location: Int)] {
        var out: [(Int, String, Int)] = []
        let ns = doc.body as NSString
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines]) { line, range, _, _ in
            guard let l = line, l.hasPrefix("#") else { return }
            let level = l.prefix { $0 == "#" }.count
            let title = l.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
            if level <= 3, !title.isEmpty { out.append((level, title, range.location)) }
        }
        return out.map { (level: $0.0, title: $0.1, location: $0.2) }
    }

    var outlineMenu: some View {
        Menu {
            let items = outline
            if items.isEmpty { Text("還沒有標題") }
            ForEach(Array(items.enumerated()), id: \.offset) { _, h in
                Button(String(repeating: "　", count: h.level - 1) + h.title) {
                    let ns = doc.body as NSString
                    editor.select(ns.lineRange(for: NSRange(location: h.location, length: 0)))
                }
            }
        } label: { Label("跳到", systemImage: "list.bullet.indent") }
            .help("跳到某一章或某一節")
            .fixedSize()
    }

    func insertText(_ text: String, at index: inout Int?) {
        let t = text.trimmingCharacters(in: .newlines)
        guard !t.isEmpty else { return }
        if doc.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            doc.body = t + "\n"
            index = (doc.body as NSString).length
            return
        }
        let ns = doc.body as NSString
        if let i = index, i < ns.length {
            // 插在拖放位置那一行的後面
            let line = ns.lineRange(for: NSRange(location: min(i, ns.length), length: 0))
            let at = NSMaxRange(line)
            var piece = t + "\n"
            if at > 0, ns.character(at: at - 1) != 10 { piece = "\n" + piece }
            doc.body = ns.replacingCharacters(in: NSRange(location: at, length: 0), with: piece)
            index = at + (piece as NSString).length
        } else {
            var b = doc.body
            if !b.hasSuffix("\n") { b += "\n" }
            doc.body = b + t + "\n"
            index = nil
        }
    }

    func fillTitle(_ title: String?) {
        guard let t = title?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return }
        let isCJK = t.unicodeScalars.contains { FontKit.isCJK($0) }
        if isCJK, doc.meta.titleZh.isEmpty || doc.meta.titleZh == Samples.chinese(doc.templateID).meta.titleZh { doc.meta.titleZh = t }
        if !isCJK, doc.meta.titleEn.isEmpty { doc.meta.titleEn = t }
    }

    func importFile(references: Bool = false) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        let exts = references ? Importer.referenceExtensions
                              : Importer.documentExtensions.union(Importer.imageExtensions).union(Importer.referenceExtensions)
        panel.allowedContentTypes = exts.compactMap { UTType(filenameExtension: $0) }
        panel.message = references ? "選擇文獻檔（Zotero、EndNote、Mendeley、Google 學術匯出的 .bib、.ris 或 .json）"
                                   : "選擇 Word 檔、文字檔、圖片或文獻檔"
        if panel.runModal() == .OK { handleFiles(panel.urls, at: nil) }
    }

    func pickImage() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = Importer.imageExtensions.compactMap { UTType(filenameExtension: $0) }
        panel.message = "選擇要插入的圖片"
        if panel.runModal() == .OK {
            let index = editor.textView?.selectedRange().location
            handleFiles(panel.urls, at: index)
        }
    }

    func applyGoogle(_ r: ImportResult, link: String, replace: Bool) {
        doc.googleDocURL = link
        if replace {
            for k in doc.assets.keys where k.hasPrefix("gdoc-img") { doc.assets.removeValue(forKey: k) }
            doc.body = r.text + "\n"
        } else {
            var i: Int? = nil
            insertText(r.text, at: &i)
        }
        for (k, v) in r.images { doc.assets[k] = v }
        fillTitle(r.title)
        tab = .body
    }

    func syncGoogle() {
        let link = doc.googleDocURL
        syncing = true
        Task {
            do {
                let r = try await Importer.fetchGoogleDoc(link)
                await MainActor.run { applyGoogle(r, link: link, replace: true); syncing = false; message = "已經同步成 Google 文件最新的內容。" }
            } catch {
                await MainActor.run { syncing = false; message = error.localizedDescription }
            }
        }
    }

    var baseFileName: String {
        let t = doc.template.isChinese ? doc.meta.titleZh : doc.meta.titleEn
        let clean = t.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return clean.isEmpty ? "論文" : String(clean.prefix(60))
    }

    func exportPDF() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = baseFileName + ".pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let (r, _) = PreviewModel.renderNow(doc)
        do { try r.pdf.write(to: url); NSWorkspace.shared.activateFileViewerSelecting([url]) }
        catch { message = "存檔失敗：\(error.localizedDescription)" }
    }

    func exportWord() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "docx") ?? .data]
        panel.nameFieldStringValue = baseFileName + ".docx"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let (r, composed) = PreviewModel.renderNow(doc)
        let data = DocxWriter.make(composed, assets: doc.assets, pageLabels: r.pageLabels)
        do {
            try data.write(to: url)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            message = "已存成 Word 檔。用 Word 打開時如果問要不要更新欄位，請按「是」，目錄頁碼就會更新。"
        } catch { message = "存檔失敗：\(error.localizedDescription)" }
    }
}
