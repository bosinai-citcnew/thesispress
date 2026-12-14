import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ThesisCore

/// 把一筆用 *…* 標斜體的文字，畫成有斜體的 Text
func styledText(_ markup: String) -> Text {
    Markup.inline(markup).reduce(Text("")) { t, run in
        var piece = Text(run.text)
        if run.italic { piece = piece.italic() }
        if run.bold { piece = piece.bold() }
        return t + piece
    }
}

enum LibrarySheet: Identifiable {
    case lookup
    case edit(Source?)
    var id: String {
        switch self {
        case .lookup: return "lookup"
        case .edit(let s): return "edit-" + (s?.key ?? "new")
        }
    }
}

/// 參考文獻分頁：上面是文獻庫，下面是手動輸入的參考文獻
struct ReferencesPanel: View {
    @Binding var doc: ThesisDocument
    var onImportFiles: () -> Void
    @State private var filter = ""
    @State private var sheet: LibrarySheet?
    @State private var selection: String?
    @State private var confirmDelete: Source?
    @State private var showManual = false

    var cited: [String] { Citations.citedKeys(in: doc) }

    var filtered: [Source] {
        let f = filter.trimmingCharacters(in: .whitespaces).lowercased()
        guard !f.isEmpty else { return doc.sources }
        return doc.sources.filter { s in
            (s.title + " " + s.authors.map { $0.displayName }.joined(separator: " ") + " " + s.key + " " + s.year + " " + s.container)
                .lowercased().contains(f)
        }
    }

    var body: some View {
        let citedKeys = Set(cited)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("文獻庫").font(.headline)
                Spacer()
                Text("共 \(doc.sources.count) 筆，內文引用了 \(doc.sources.filter { citedKeys.contains($0.key) }.count) 筆")
                    .font(.caption).foregroundColor(.secondary)
            }
            Text("先把文獻加進來，再到「內文」按「引用」插入。參考文獻清單會依範本格式（英文 APA 第 7 版、中文 APA 格式）自動排好；只列出內文有引用的。")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button { sheet = .lookup } label: { Label("用 DOI 或書名找", systemImage: "magnifyingglass") }
                    .buttonStyle(.borderedProminent)
                Button { onImportFiles() } label: { Label("匯入文獻檔", systemImage: "square.and.arrow.down") }
                    .help("匯入 Zotero、EndNote、Mendeley 或 Google 學術匯出的 .bib、.ris、.json 檔；也可以直接把檔案拖進視窗")
                Button { sheet = .edit(nil) } label: { Label("手動新增", systemImage: "plus") }
                Menu {
                    Button("匯出成 BibTeX（.bib）…") { exportBib() }.disabled(doc.sources.isEmpty)
                    Button("刪除內文沒引用的文獻") {
                        doc.sources.removeAll { !citedKeys.contains($0.key) }
                    }.disabled(cited.isEmpty)
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton)
                    .frame(width: 34)
            }
            .controlSize(.small)

            if doc.sources.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "books.vertical").font(.system(size: 34)).foregroundColor(.secondary)
                    Text("文獻庫還是空的").font(.headline)
                    Text("貼上 DOI（例如 10.1207/s15430421tip4102_2）、書的 ISBN 或文章標題，就會自動帶出作者、年份、期刊等資料。")
                        .font(.caption).foregroundColor(.secondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                TextField("搜尋作者、標題、年份…", text: $filter).textFieldStyle(.roundedBorder)
                List(selection: $selection) {
                    ForEach(filtered) { s in
                        SourceRow(source: s, cited: citedKeys.contains(s.key))
                            .tag(s.key)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { sheet = .edit(s) }
                            .contextMenu {
                                Button("編輯…") { sheet = .edit(s) }
                                Button("複製引用寫法 [@\(s.key)]") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString("[@\(s.key)]", forType: .string)
                                }
                                Divider()
                                Button("刪除") { askDelete(s, cited: citedKeys) }
                            }
                    }
                }
                .frame(minHeight: 160)
                .onDeleteCommand {
                    if let k = selection, let s = doc.sources.first(where: { $0.key == k }) { askDelete(s, cited: citedKeys) }
                }
                HStack {
                    Button("編輯") { if let k = selection, let s = doc.sources.first(where: { $0.key == k }) { sheet = .edit(s) } }
                        .disabled(selection == nil)
                    Button("刪除") { if let k = selection, let s = doc.sources.first(where: { $0.key == k }) { askDelete(s, cited: citedKeys) } }
                        .disabled(selection == nil)
                    Spacer()
                    Text("點兩下可以編輯").font(.caption).foregroundColor(.secondary)
                }
                .controlSize(.small)
            }

            Divider()
            DisclosureGroup(isExpanded: $showManual) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("找不到資料的文獻（例如報紙、法規、內部文件）可以直接照格式寫在這裡，一行一筆，會和上面的文獻一起排序。")
                        .font(.caption).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    TextEditor(text: $doc.references)
                        .font(.system(size: 13))
                        .frame(minHeight: 90, maxHeight: 160)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                }
            } label: {
                Text("其他參考文獻（手動輸入）\(doc.referenceEntries.isEmpty ? "" : "・\(doc.referenceEntries.count) 筆")")
                    .font(.subheadline)
            }
        }
        .padding(16)
        .onAppear { if !doc.referenceEntries.isEmpty { showManual = true } }
        .sheet(item: $sheet) { s in
            switch s {
            case .lookup:
                SourceLookupSheet(existing: doc.sources) { found in
                    SourceKeys.add(found, to: &doc.sources)
                } onClose: { sheet = nil }
            case .edit(let src):
                SourceEditorSheet(original: src, library: doc.sources, chineseDoc: doc.template.isChinese) { edited in
                    save(edited, replacing: src)
                    sheet = nil
                } onCancel: { sheet = nil }
            }
        }
        .confirmationDialog("刪除這筆文獻？", isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                            presenting: confirmDelete) { s in
            Button("刪除", role: .destructive) { doc.sources.removeAll { $0.key == s.key }; selection = nil }
            Button("取消", role: .cancel) {}
        } message: { s in
            Text("內文有引用 [@\(s.key)]，刪除後那裡會顯示成找不到的引用。")
        }
    }

    func askDelete(_ s: Source, cited: Set<String>) {
        if cited.contains(s.key) { confirmDelete = s }
        else { doc.sources.removeAll { $0.key == s.key }; selection = nil }
    }

    /// 存檔；代號改了的話，內文裡的引用也一起改
    func save(_ edited: Source, replacing old: Source?) {
        var e = edited
        let others = doc.sources.filter { $0.key != old?.key }
        if e.key.isEmpty || others.contains(where: { $0.key == e.key }) || !e.key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "_-:.".contains($0)) }) {
            e.key = SourceKeys.make(for: e, existing: Set(others.map { $0.key }))
        }
        if let o = old, let i = doc.sources.firstIndex(where: { $0.key == o.key }) {
            doc.sources[i] = e
            if o.key != e.key {
                let pattern = "@" + NSRegularExpression.escapedPattern(for: o.key) + "(?![A-Za-z0-9_])"
                func fix(_ s: String) -> String { s.replacingOccurrences(of: pattern, with: "@" + e.key, options: .regularExpression) }
                doc.body = fix(doc.body); doc.appendix = fix(doc.appendix)
                doc.abstractZh = fix(doc.abstractZh); doc.abstractEn = fix(doc.abstractEn); doc.acknowledgments = fix(doc.acknowledgments)
            }
        } else {
            doc.sources.append(e)
        }
        selection = e.key
    }

    func exportBib() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bib") ?? .plainText]
        panel.nameFieldStringValue = "references.bib"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? SourceImport.toBibTeX(doc.sources).data(using: .utf8)?.write(to: url)
    }
}

struct SourceRow: View {
    let source: Source
    var cited: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            styledText(Cite.reference(source))
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(4)
            HStack(spacing: 8) {
                Text("[@\(source.key)]").font(.system(size: 11, design: .monospaced)).foregroundColor(.purple)
                Text(source.type.name).font(.caption2).foregroundColor(.secondary)
                if cited {
                    Label("已引用", systemImage: "checkmark.circle.fill").font(.caption2).foregroundColor(.green)
                } else {
                    Text("還沒引用").font(.caption2).foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 3)
    }
}

// MARK: - 上網找文獻

struct SourceLookupSheet: View {
    let existing: [Source]
    var onAdd: ([Source]) -> Void
    var onClose: () -> Void
    @State private var query = ""
    @State private var results: [Source] = []
    @State private var added: Set<Int> = []
    @State private var busy = false
    @State private var error: String?
    @State private var fromFile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("找文獻").font(.title2).bold()
            Text("貼上 DOI、ISBN、文章標題，或從 Google 學術複製的整筆參考文獻都可以。也可以貼上 BibTeX（Google 學術的「引用」→「BibTeX」）。")
                .font(.callout).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $query)
                .font(.system(size: 13))
                .frame(height: 70)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
            HStack {
                Button("查詢") { run() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(busy || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if busy { ProgressView().controlSize(.small); Text("查詢中…").foregroundColor(.secondary) }
                Spacer()
                if results.count > 1 && fromFile {
                    Button("全部加入") { addAll() }.disabled(added.count == results.count)
                }
            }
            if let e = error {
                Label(e, systemImage: "exclamationmark.triangle").foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !results.isEmpty {
                Text(fromFile ? "讀到 \(results.count) 筆：" : "找到這些，按「加入」放進文獻庫：").font(.caption).foregroundColor(.secondary)
                List {
                    ForEach(Array(results.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top) {
                            styledText(Cite.reference(s)).font(.system(size: 12))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            if added.contains(i) || isDuplicate(s) {
                                Label("已加入", systemImage: "checkmark").foregroundColor(.green).font(.caption)
                            } else {
                                Button("加入") { onAdd([s]); added.insert(i) }
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
                .frame(minHeight: 200)
            }
            Text("英文標題會照 APA 改成只有句首大寫；人名、地名這類專有名詞加入後請再看一下，必要時點兩下修改。查詢會連到 doi.org、Crossref、Google 圖書或 Open Library，只送出你輸入的文字。中文期刊常常查不到，可以用「手動新增」。")
                .font(.caption2).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("完成", action: onClose).keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(width: 620)
        .frame(minHeight: 300)
    }

    func isDuplicate(_ s: Source) -> Bool {
        existing.contains { e in
            (!s.cleanDOI.isEmpty && e.cleanDOI.lowercased() == s.cleanDOI.lowercased()) ||
            (!s.title.isEmpty && e.title.lowercased() == s.title.lowercased() && e.year == s.year)
        }
    }

    func addAll() {
        let new = results.enumerated().filter { !added.contains($0.offset) && !isDuplicate($0.element) }
        onAdd(new.map { $0.element })
        for (i, _) in new { added.insert(i) }
    }

    func run() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        error = nil; results = []; added = []
        // 貼上的是 BibTeX／RIS／JSON：直接讀，不用上網
        if SourceImport.detect(q) != .unknown {
            let found = SourceImport.parse(q)
            fromFile = true
            if found.isEmpty { error = "看不懂這段格式。請確認是完整的 BibTeX 或 RIS。" } else { results = found }
            return
        }
        fromFile = false
        busy = true
        Task {
            do {
                let found = try await SourceLookup.search(q)
                await MainActor.run { results = found; busy = false }
            } catch {
                await MainActor.run { self.error = error.localizedDescription; busy = false }
            }
        }
    }
}

// MARK: - 手動新增／編輯一筆文獻

struct SourceEditorSheet: View {
    let original: Source?
    let library: [Source]
    let chineseDoc: Bool
    var onSave: (Source) -> Void
    var onCancel: () -> Void
    @State private var s: Source
    @State private var authorsText: String
    @State private var editorsText: String

    init(original: Source?, library: [Source], chineseDoc: Bool, onSave: @escaping (Source) -> Void, onCancel: @escaping () -> Void) {
        self.original = original
        self.library = library
        self.chineseDoc = chineseDoc
        self.onSave = onSave
        self.onCancel = onCancel
        let src = original ?? Source(type: .article)
        _s = State(initialValue: src)
        _authorsText = State(initialValue: src.authors.map(SourceEditorSheet.nameLine).joined(separator: "\n"))
        _editorsText = State(initialValue: src.editors.map(SourceEditorSheet.nameLine).joined(separator: "\n"))
    }

    static func nameLine(_ p: Person) -> String {
        if !p.literal.isEmpty { return p.literal }
        if p.isChinese { return p.family + p.given }
        return p.given.isEmpty ? p.family : "\(p.family), \(p.given)"
    }

    static func people(_ text: String) -> [Person] {
        text.components(separatedBy: CharacterSet(charactersIn: "\n;；、"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { line in
                // 「教育部」「World Health Organization」這類機構名稱：英文三個字以上又沒有逗號，當成機構
                if !Cite.hasCJK(line), !line.contains(","), line.split(separator: " ").count >= 3 { return Person(literal: line) }
                return Person.parse(line)
            }
    }

    var current: Source {
        var c = s
        c.authors = Self.people(authorsText)
        c.editors = Self.people(editorsText)
        return c
    }

    var containerLabel: String {
        switch s.type {
        case .article: return "期刊名稱"
        case .chapter: return "書名（這一章收在哪本書）"
        case .conference: return "研討會或論文集名稱"
        case .web: return "網站名稱"
        default: return ""
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(original == nil ? "新增文獻" : "編輯文獻").font(.title2).bold()
            Form {
                Picker("類型", selection: $s.type) {
                    ForEach(SourceType.allCases) { t in Text(t.name).tag(t) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("作者（一行一位。中文直接寫姓名；英文寫「姓, 名」，例如 Smith, John）").font(.caption).foregroundColor(.secondary)
                    TextEditor(text: $authorsText).font(.system(size: 13)).frame(height: 54)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
                }
                TextField("年份", text: $s.year)
                TextField("標題", text: $s.title)
                if !containerLabel.isEmpty { TextField(containerLabel, text: $s.container) }
                if s.type == .chapter || s.type == .conference {
                    TextField("編者（一行一位，可留空）", text: $editorsText)
                }
                if s.type == .article {
                    HStack {
                        TextField("卷", text: $s.volume)
                        TextField("期", text: $s.issue)
                        TextField("頁碼（例如 45-60）", text: $s.pages)
                    }
                } else if s.type == .chapter || s.type == .conference {
                    TextField("頁碼（例如 45-60）", text: $s.pages)
                }
                if [.book, .chapter, .report, .conference].contains(s.type) {
                    TextField("出版社", text: $s.publisher)
                }
                if s.type == .book || s.type == .report {
                    TextField("版次（第一版不用填）", text: $s.edition)
                }
                if s.type == .thesis {
                    TextField("學校", text: $s.publisher)
                    Picker("學位", selection: $s.genre) {
                        Text("（自動）").tag("")
                        Text("碩士論文").tag("碩士論文")
                        Text("博士論文").tag("博士論文")
                        Text("Master's thesis").tag("Master's thesis")
                        Text("Doctoral dissertation").tag("Doctoral dissertation")
                    }
                }
                TextField("DOI（有的話）", text: $s.doi)
                TextField("網址（沒有 DOI 時才需要）", text: $s.url)
                HStack {
                    TextField("引用代號", text: $s.key)
                    Text("內文寫成 [@\(s.key.isEmpty ? "代號" : s.key)]；留空會自動產生").font(.caption).foregroundColor(.secondary)
                }
            }
            GroupBox("排出來會是這樣") {
                styledText(Cite.reference(current))
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("取消", action: onCancel).keyboardShortcut(.cancelAction)
                Button("儲存") {
                    var c = current
                    if c.type == .thesis, c.genre.isEmpty { c.genre = c.isChinese ? "碩士論文" : "Master's thesis" }
                    onSave(c)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(current.title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 600)
    }
}

// MARK: - 插入引用

struct CitePickerSheet: View {
    let sources: [Source]
    let chineseDoc: Bool
    var onInsert: (String) -> Void
    var onAddSources: () -> Void
    var onCancel: () -> Void
    @State private var filter = ""
    @State private var picked: [String] = []
    @State private var locator = ""
    @State private var narrative = false

    var filtered: [Source] {
        let f = filter.trimmingCharacters(in: .whitespaces).lowercased()
        guard !f.isEmpty else { return sources }
        return sources.filter { s in
            (s.title + " " + s.authors.map { $0.displayName }.joined(separator: " ") + " " + s.key + " " + s.year).lowercased().contains(f)
        }
    }

    var markup: String {
        guard !picked.isEmpty else { return "" }
        if narrative, let k = picked.first { return "@\(k)" }
        var items = picked.map { "@\($0)" }
        let loc = locator.trimmingCharacters(in: .whitespaces)
        if !loc.isEmpty {
            let lastIsChinese = sources.first(where: { $0.key == picked.last })?.isChinese ?? false
            let p: String
            if loc.first?.isNumber == true { p = (chineseDoc && lastIsChinese) ? "頁 \(loc)" : "p. \(loc)" } else { p = loc }
            items[items.count - 1] += ", " + p
        }
        return "[" + items.joined(separator: "; ") + "]"
    }

    var preview: String {
        guard !markup.isEmpty else { return "" }
        var d = ThesisDocument(templateID: chineseDoc ? TemplateID.zhThesis : TemplateID.enThesis, body: markup)
        d.sources = sources
        return Citations.resolve(d).document.body
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("插入引用").font(.title2).bold()
            if sources.isEmpty {
                Text("文獻庫還是空的。先到「參考文獻」分頁用 DOI、書名或文獻檔把文獻加進來。")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("取消", action: onCancel).keyboardShortcut(.cancelAction)
                    Button("去新增文獻", action: onAddSources).keyboardShortcut(.defaultAction)
                }
            } else {
                TextField("搜尋作者、標題、年份…", text: $filter).textFieldStyle(.roundedBorder)
                List {
                    ForEach(filtered) { s in
                        Button {
                            if let i = picked.firstIndex(of: s.key) { picked.remove(at: i) } else { picked.append(s.key) }
                        } label: {
                            HStack(alignment: .top) {
                                Image(systemName: picked.contains(s.key) ? "checkmark.square.fill" : "square")
                                    .foregroundColor(picked.contains(s.key) ? .accentColor : .secondary)
                                styledText(Cite.reference(s)).font(.system(size: 12))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .lineLimit(3)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 2)
                    }
                }
                .frame(minHeight: 220)
                Picker("寫法", selection: $narrative) {
                    Text("放在句尾括號裡").tag(false)
                    Text("當句子的主詞").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(picked.count > 1)
                if !narrative {
                    TextField("頁碼（可留空，例如 12 或 12-15）", text: $locator).textFieldStyle(.roundedBorder)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text("會顯示成：").foregroundColor(.secondary)
                    styledText(preview.isEmpty ? "（勾選一篇或多篇）" : preview)
                }
                .font(.callout)
                HStack {
                    Button("新增文獻…", action: onAddSources)
                    Spacer()
                    Button("取消", action: onCancel).keyboardShortcut(.cancelAction)
                    Button("插入") { onInsert(markup) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(picked.isEmpty)
                }
            }
        }
        .padding(22)
        .frame(width: 600)
        .onChange(of: picked) { p in if p.count > 1 { narrative = false } }
    }
}
