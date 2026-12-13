import SwiftUI
import ThesisCore

// MARK: - 選範本

struct TemplateChooser: View {
    var onChoose: (String, Bool) -> Void
    @State private var selected = TemplateID.zhThesis

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("選一個範本開始").font(.title2).bold()
            Text("之後隨時可以在左上角換範本，內容不會不見。").foregroundColor(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(ThesisTemplate.all, id: \.id) { t in
                    Button { selected = t.id } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: t.layout == .thesis ? "book.closed" : "doc.richtext")
                                Text(t.name).font(.headline)
                            }
                            Text(t.summary).font(.caption).foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10)
                            .fill(selected == t.id ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .stroke(selected == t.id ? Color.accentColor : Color.clear, lineWidth: 2))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack {
                Spacer()
                Button("空白開始") { onChoose(selected, false) }
                Button("用範例內容開始") { onChoose(selected, true) }
                    .keyboardShortcut(.defaultAction)
            }
            Text("範例內容示範了章節、表格、清單和參考文獻的寫法，看一遍就會用，再換成你自己的內容。")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding(24)
        .frame(width: 620)
        .interactiveDismissDisabled()
    }
}

// MARK: - Google 文件

struct GoogleDocSheet: View {
    @State var link: String
    var onImport: (ImportResult, String, Bool) -> Void
    var onCancel: () -> Void
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("從 Google 文件匯入").font(.title2).bold()
            Text("1. 在 Google 文件按右上角「共用」，把「一般存取權」改成「知道連結的任何人」。\n2. 按「複製連結」，貼到下面。")
                .fixedSize(horizontal: false, vertical: true)
            TextField("https://docs.google.com/document/d/…", text: $link)
                .textFieldStyle(.roundedBorder)
            Text("標題樣式（標題 1、標題 2…）會變成章、節；圖片和表格也會一起帶進來。之後內容有改，按工具列的「重新同步」就能抓最新版本。")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let e = error {
                Label(e, systemImage: "exclamationmark.triangle").foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if busy { ProgressView().controlSize(.small); Text("下載中…").foregroundColor(.secondary) }
                Spacer()
                Button("取消", action: onCancel).keyboardShortcut(.cancelAction)
                Button("加到內文最後") { run(replace: false) }.disabled(busy || link.isEmpty)
                Button("取代內文") { run(replace: true) }.disabled(busy || link.isEmpty)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560)
    }

    func run(replace: Bool) {
        busy = true
        error = nil
        let l = link.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                let r = try await Importer.fetchGoogleDoc(l)
                await MainActor.run { busy = false; onImport(r, l, replace) }
            } catch {
                await MainActor.run { busy = false; self.error = error.localizedDescription }
            }
        }
    }
}

// MARK: - 校對

enum ProofField: String, CaseIterable, Identifiable {
    case body = "內文"
    case abstractZh = "中文摘要"
    case abstractEn = "英文摘要"
    case acknowledgments = "誌謝"
    case appendix = "附錄"
    var id: String { rawValue }
    var keyPath: WritableKeyPath<ThesisDocument, String> {
        switch self {
        case .body: return \.body
        case .abstractZh: return \.abstractZh
        case .abstractEn: return \.abstractEn
        case .acknowledgments: return \.acknowledgments
        case .appendix: return \.appendix
        }
    }
}

struct ProofreadSheet: View {
    @Binding var doc: ThesisDocument
    let editor: EditorController
    var onSelect: (NSRange) -> Void
    var onClose: () -> Void

    @State private var field: ProofField = .body
    @State private var issues: [ProofIssue] = []
    @State private var chosen: Set<String> = []
    @State private var checking = false
    @State private var checkedOnce = false
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("校對").font(.title2).bold()
                Spacer()
                Picker("", selection: $field) {
                    ForEach(ProofField.allCases) { f in Text(f.rawValue).tag(f) }
                }
                .labelsHidden()
                .frame(width: 140)
                Button("重新檢查") { check() }
            }
            Text("中文會找常見錯別字、簡體字、大陸用語、標點和多餘空格；英文用 macOS 內建的拼字和文法檢查。都在這台 Mac 上處理，不會上傳。")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if checking {
                HStack { ProgressView().controlSize(.small); Text("檢查中…") }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if issues.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.seal").font(.largeTitle).foregroundColor(.green)
                    Text(checkedOnce ? "沒有找到要改的地方。" : "")
                    if let n = note { Text(n).font(.caption).foregroundColor(.secondary) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(issues) { issue in
                        HStack(alignment: .top, spacing: 8) {
                            if issue.replacement != nil {
                                Toggle("", isOn: Binding(get: { chosen.contains(issue.id) },
                                                         set: { if $0 { chosen.insert(issue.id) } else { chosen.remove(issue.id) } }))
                                    .labelsHidden()
                            } else {
                                Image(systemName: "info.circle").foregroundColor(.secondary).frame(width: 20)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(issue.kind.rawValue)
                                        .font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Capsule().fill(color(issue.kind).opacity(0.18)))
                                    Text(issue.original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "（空格）" : String(issue.original.prefix(40)))
                                        .strikethrough(issue.replacement != nil)
                                    if let r = issue.replacement {
                                        Image(systemName: "arrow.right").font(.caption)
                                        Text(r.isEmpty ? "（刪除）" : r).bold()
                                    }
                                }
                                Text(issue.message).font(.caption).foregroundColor(.secondary)
                                Text(context(issue)).font(.caption).foregroundColor(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if field == .body {
                                Button("看位置") { onSelect(issue.range) }.controlSize(.small)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            HStack {
                if !issues.isEmpty {
                    Text("共 \(issues.count) 處，勾選 \(chosen.count) 處").font(.caption).foregroundColor(.secondary)
                    Button("全選") { chosen = Set(issues.filter { $0.replacement != nil }.map(\.id)) }.controlSize(.small)
                    Button("全不選") { chosen = [] }.controlSize(.small)
                }
                Spacer()
                Button("關閉", action: onClose).keyboardShortcut(.cancelAction)
                Button("套用勾選的修改") { applyChosen() }
                    .disabled(chosen.isEmpty)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 680, height: 560)
        .onAppear { check() }
        .onChange(of: field) { _ in check() }
    }

    func color(_ k: ProofIssue.Kind) -> Color {
        switch k {
        case .typo, .spelling: return .red
        case .simplified, .regional: return .orange
        case .grammar: return .purple
        case .style: return .blue
        default: return .gray
        }
    }

    func context(_ issue: ProofIssue) -> String {
        let ns = doc[keyPath: field.keyPath] as NSString
        guard NSMaxRange(issue.range) <= ns.length else { return "" }
        let start = max(0, issue.range.location - 12)
        let end = min(ns.length, NSMaxRange(issue.range) + 12)
        return "…" + ns.substring(with: NSRange(location: start, length: end - start)).replacingOccurrences(of: "\n", with: " ") + "…"
    }

    func check() {
        checking = true
        note = nil
        let text = doc[keyPath: field.keyPath]
        DispatchQueue.main.async {
            var all = Proofreader.check(text) + EnglishChecker.check(text)
            all.sort { $0.range.location < $1.range.location }
            // 位置重疊的只留第一個
            var kept: [ProofIssue] = []
            var seen = Set<String>()
            for i in all where !seen.contains(i.id) {
                if let last = kept.last, NSMaxRange(last.range) > i.range.location { continue }
                kept.append(i); seen.insert(i.id)
            }
            issues = kept
            chosen = Set(kept.filter { $0.replacement != nil && $0.kind != .spelling }.map(\.id))
            checking = false
            checkedOnce = true
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { note = "這一欄是空的。" }
        }
    }

    func applyChosen() {
        let picked = issues.filter { chosen.contains($0.id) && $0.replacement != nil }
        let text = doc[keyPath: field.keyPath]
        let fixed = Proofreader.apply(picked, to: text)
        if field == .body, editor.textView != nil {
            editor.replace(NSRange(location: 0, length: (text as NSString).length), with: fixed, select: false)
        }
        doc[keyPath: field.keyPath] = fixed
        note = "已改好 \(picked.count) 處，可以用「編輯」→「還原」復原。"
        check()
    }
}

// MARK: - AI 寫作風格

struct AIStyleSheet: View {
    let doc: ThesisDocument
    var onClose: () -> Void

    enum Scope: String, CaseIterable, Identifiable {
        case body = "內文", abstractZh = "中文摘要", abstractEn = "英文摘要", all = "全部"
        var id: String { rawValue }
    }
    @State private var scope: Scope = .body

    var text: String {
        switch scope {
        case .body: return doc.body
        case .abstractZh: return doc.abstractZh
        case .abstractEn: return doc.abstractEn
        case .all: return [doc.abstractZh, doc.abstractEn, doc.body, doc.appendix].joined(separator: "\n")
        }
    }

    var body: some View {
        let report = AIStyle.analyze(text)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI 寫作風格").font(.title2).bold()
                Spacer()
                Picker("", selection: $scope) {
                    ForEach(Scope.allCases) { s in Text(s.rawValue).tag(s) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 320)
            }
            Text("這是粗略的提示，不是判定。沒有任何工具能確定文字是不是 AI 寫的；這裡只看 AI 文字常見的幾個特徵，在這台 Mac 上計算，不會上傳。")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center, spacing: 16) {
                        VStack {
                            Text(report.level == .unknown ? "—" : "\(report.score)")
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                                .foregroundColor(levelColor(report.level))
                            Text("AI 風格指標").font(.caption).foregroundColor(.secondary)
                        }
                        .frame(width: 110)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("程度：\(report.level.rawValue)").font(.headline)
                            ProgressView(value: Double(report.level == .unknown ? 0 : report.score), total: 100)
                                .tint(levelColor(report.level))
                            Text("分析了 \(report.characterCount) 字").font(.caption).foregroundColor(.secondary)
                        }
                    }

                    if !report.reasons.isEmpty {
                        section("為什麼是這個分數") {
                            ForEach(report.reasons, id: \.self) { r in bullet(r) }
                        }
                    }
                    if !report.suggestions.isEmpty {
                        section("修改建議") {
                            ForEach(report.suggestions, id: \.self) { s in bullet(s) }
                        }
                    }
                    if !report.phrases.isEmpty {
                        section("常見的 AI 用語") {
                            Text(report.phrases.map { "\($0.text)（\($0.count) 次）" }.joined(separator: "、"))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if !report.paragraphs.isEmpty {
                        section("最像 AI 風格的段落") {
                            ForEach(report.paragraphs, id: \.index) { p in
                                HStack(alignment: .top) {
                                    Text("\(p.score)").bold().foregroundColor(p.score >= 60 ? .red : .orange).frame(width: 30)
                                    Text(p.excerpt).font(.callout).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Spacer()
                Button("關閉", action: onClose).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 640, height: 600)
    }

    func levelColor(_ l: AIStyleReport.Level) -> Color {
        switch l {
        case .low: return .green
        case .medium: return .orange
        case .high: return .red
        case .unknown: return .secondary
        }
    }

    func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content()
        }
    }

    func bullet(_ s: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("•")
            Text(s).fixedSize(horizontal: false, vertical: true)
        }
    }
}
